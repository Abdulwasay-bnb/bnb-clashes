#!/usr/bin/env python3
"""The neighbourhood round the office (DHA Rahbar, Lahore) for the BNB Virtual Office's ground level.

Reads OpenStreetMap data (tools/data/dha_rahbar.osm.gz: the OSM API "map" call for the box round the
office, (c) OpenStreetMap contributors, ODbL) and writes assets/office/city.json, which OfficeCity
(scripts/office/office_city.gd) builds into roads, houses, plazas, trees and the canal.

The buildings are the real ones: Overture Maps' footprints (tools/data/overture_buildings.json.gz, traced
from satellite imagery by Google and Microsoft), each made a box the shape of its footprint, its front to
the nearest road: houses (with their front yard's wall and gate), shops and plazas along the big roads,
sheds. Named places (tools/data/overture_places.json) put their name up on their building. Near the
office the trees are the real ones too (tools/data/ground_trees.json, from tools/office_ground.py); further
out they line the streets.

Coordinates in the output are metres, relative to the parking's middle (OfficeFloors.X[0]), in the game's
frame: x along Main Boulevard Khayaban-e-Amin (south is +x), z across it (the road side of the office is
+z, the plaza -z), turned and shifted so the real service road in front of the office lands on the
parking's service lane (z 10.4).

    python3 tools/office_city.py        # needs shapely and numpy (pip install shapely numpy)
"""
import gzip
import json
import math
import os
import random
import xml.etree.ElementTree as ET

from shapely import wkt

from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
from shapely.strtree import STRtree
from shapely import affinity

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, 'data', 'dha_rahbar.osm.gz')
OUT = os.path.join(HERE, '..', 'assets', 'office', 'city.json')
BUILDINGS = os.path.join(HERE, 'data', 'overture_buildings.json.gz')
PLACES = os.path.join(HERE, 'data', 'overture_places.json')
NEAR_TREES = os.path.join(HERE, 'data', 'ground_trees.json')
NEAR_GROUND = os.path.join(HERE, 'data', 'ground_near.png')

PIN = (31.389132, 74.2607402)            # the office (Google Maps pin)
TILT = math.atan(0.0513)                 # the boulevard's lean off north, measured from OSM
SHIFT_Z = 10.4 - 8.8 * math.cos(TILT)    # the service road (8.8 m west of the pin) onto the game's lane
LIMIT_X = 1480.0                         # the level boundary is 1600 m away (OfficeFloors.level_of)
LIMIT_Z = 1700.0
PLOT = box(-34.0, -23.0, 34.0, 8.3)      # the hand-built parking, the office plaza and its footpath (the back street is real)

# carriageway width (m) and drawing order of each road class
ROADS = {
    'primary': (13.0, 6), 'primary_link': (6.5, 5), 'secondary': (10.5, 5), 'secondary_link': (6.5, 4),
    'tertiary': (8.5, 4), 'tertiary_link': (6.0, 3), 'unclassified': (6.5, 2), 'residential': (7.5, 2),
    'construction': (7.0, 1), 'service': (5.0, 1), 'path': (2.0, 0), 'footway': (2.0, 0),
}
BIG = ('primary', 'secondary', 'tertiary')

random.seed(1102)


def project(lat, lon):
    """Lat/lon to the game frame (metres from the parking's middle)."""
    k = 111320.0
    x_e = (lon - PIN[1]) * k * math.cos(math.radians(PIN[0]))
    z_s = -(lat - PIN[0]) * 110574.0
    gx, gz = z_s, -x_e
    c, s = math.cos(TILT), math.sin(TILT)
    return (gx * c + gz * s, -gx * s + gz * c + SHIFT_Z)


def en(e, n):
    """Metres east and north of the pin to the game frame."""
    lat = PIN[0] + n / 110574.0
    lon = PIN[1] + e / (111320.0 * math.cos(math.radians(PIN[0])))
    return project(lat, lon)


def r1(v):
    return round(v, 1)


def main():
    root = ET.fromstring(gzip.open(SRC).read())
    nodes = {n.get('id'): project(float(n.get('lat')), float(n.get('lon'))) for n in root.iter('node')}
    roads, waters, parks = [], [], []
    for w in root.iter('way'):
        tags = {t.get('k'): t.get('v') for t in w.findall('tag')}
        pts = [nodes[nd.get('ref')] for nd in w.findall('nd') if nd.get('ref') in nodes]
        if len(pts) < 2:
            continue
        hw = tags.get('highway')
        if hw in ROADS:
            width, order = ROADS[hw]
            if tags.get('oneway') != 'yes' and hw in ('primary', 'secondary'):
                width *= 1.6
            ring = tags.get('junction') in ('roundabout', 'circular')
            roads.append({'k': hw, 'w': width, 'o': order, 'name': tags.get('name', ''), 'line': LineString(pts),
                          'ow': tags.get('oneway') == 'yes' or ring, 'ring': ring})
        elif tags.get('waterway') in ('canal', 'drain'):
            waters.append({'w': 14.0 if tags['waterway'] == 'canal' else 5.0, 'line': LineString(pts)})
        elif tags.get('leisure') == 'park' and pts[0] == pts[-1] and len(pts) > 3:
            parks.append(Polygon(pts))

    area = box(-LIMIT_X, -LIMIT_Z, LIMIT_X, LIMIT_Z)
    out_roads = []
    for r in roads:
        g = r['line'].intersection(area)
        if g.is_empty:
            continue
        for part in getattr(g, 'geoms', [g]):
            if part.geom_type != 'LineString' or part.length < 1.0:
                continue
            out_roads.append({**r, 'line': part})
    road_area = unary_union([r['line'].buffer(r['w'] / 2.0 + 2.6, cap_style=2) for r in out_roads])   # with the footpaths
    big_lines = [r['line'] for r in out_roads if r['k'] in BIG]
    big_tree = STRtree(big_lines)

    marks, islands, signals, keepout = landmarks(out_roads, road_area)
    drive = [r for r in out_roads if r['k'] not in ('path', 'footway', 'construction')]
    carriage = unary_union([r['line'].buffer(r['w'] / 2.0 + 0.5, cap_style=2) for r in drive])
    blds, solid = real_buildings(drive, area, unary_union([m['poly'] for m in marks] + [PLOT]))
    signs = place_signs(blds, area)
    for m in marks:
        m.pop('poly')

    # --- trees: near the office the real ones, further out along the streets' verges
    near = Polygon([en(-REACH_NEAR, -REACH_NEAR), en(REACH_NEAR, -REACH_NEAR), en(REACH_NEAR, REACH_NEAR), en(-REACH_NEAR, REACH_NEAR)])
    tree_pts = []
    for e, n, rad in json.load(open(NEAR_TREES))['trees']:
        x, z = en(e, n)
        tree_pts.append([r1(x), r1(z), 0 if rad < 2.2 else (1 if rad > 2.9 else 2)])
    for r in drive:
        if r['k'] == 'service':
            continue
        line, L = r['line'], r['line'].length
        for side in (1, -1):
            t = random.uniform(3.0, 12.0)
            while t < L:
                a = line.interpolate(t)
                b = line.interpolate(min(t + 1.0, L))
                dx, dz = b.x - a.x, b.y - a.y
                n = math.hypot(dx, dz) or 1.0
                off = r['w'] / 2.0 + 1.4
                p = Point(a.x - dz / n * off * side, a.y + dx / n * off * side)
                # near the office the imagery has the trees, but not the boulevards' palms (too small to pick out)
                if area.contains(p) and (r['k'] in BIG or not near.contains(p)) and not PLOT.buffer(2).contains(p) and random.random() < 0.6:
                    # palms along the boulevards and main roads (kind 3), tall narrow Ashoka "pines" along the rest (4)
                    random.randrange(3)        # (kept: the same draws as before, so nothing else moves)
                    tree_pts.append([r1(p.x), r1(p.y), 3 if r['k'] in BIG else 4])
                t += random.uniform(9.0, 16.0)
    for park in parks:
        park = park.intersection(area)
        if park.is_empty:
            continue
        x0, z0, x1, z1 = park.bounds
        for i in range(int((x1 - x0) / 9) + 1):
            for j in range(int((z1 - z0) / 9) + 1):
                p = Point(x0 + i * 9 + random.uniform(-3, 3), z0 + j * 9 + random.uniform(-3, 3))
                if park.contains(p) and not near.contains(p) and not road_area.contains(p) and random.random() < 0.7:
                    tree_pts.append([r1(p.x), r1(p.y), random.randrange(3)])
    # none on a carriageway, in a building or its yard, on a landmark or in the parking
    st = STRtree(solid)
    keep = []
    for t in tree_pts:
        p = Point(t[0], t[1])
        if carriage.contains(p) or PLOT.buffer(1.5).contains(p) or any(solid[i].buffer(0.6).contains(p) for i in st.query(p.buffer(1))):
            continue
        keep.append(t)
    tree_pts = keep
    # palms down the boulevards' medians: along the right-hand kerb of each one-way half of a main road
    # (the median side, driving on the left), its own random draws so nothing else moves
    mrng = random.Random(3107)
    from shapely.prepared import prep
    taken = {}        # 4 m grid: the other half of the boulevard puts its row in the same median, keep one
    bare = prep(unary_union([r['line'].buffer(r['w'] / 2.0 + 0.15, cap_style=2) for r in drive]))     # the tarmac itself
    for r in drive:
        if r['k'] not in BIG or not r.get('ow'):
            continue
        line, L = r['line'], r['line'].length
        t = mrng.uniform(2.0, 8.0)
        while t < L:
            a = line.interpolate(t)
            b = line.interpolate(min(t + 1.0, L))
            dx, dz = b.x - a.x, b.y - a.y
            n = math.hypot(dx, dz) or 1.0
            off = r['w'] / 2.0 + 0.3
            p = Point(a.x - dz / n * off, a.y + dx / n * off)
            if area.contains(p) and not bare.contains(p) and not PLOT.buffer(1.5).contains(p) \
                    and not any(solid[i].buffer(0.6).contains(p) for i in st.query(p.buffer(1))):
                gk = (int(p.x // 4), int(p.y // 4))
                if not any(math.hypot(q[0] - p.x, q[1] - p.y) < 5.0 for i in (-1, 0, 1) for j in (-1, 0, 1)
                           for q in taken.get((gk[0] + i, gk[1] + j), [])):
                    taken.setdefault(gk, []).append((p.x, p.y))
                    tree_pts.append([r1(p.x), r1(p.y), 3])
            t += mrng.uniform(9.0, 12.0)
    if keepout:
        ko = STRtree(keepout)
        tree_pts = [t for t in tree_pts if not any(keepout[i].contains(Point(t[0], t[1])) for i in ko.query(Point(t[0], t[1])))]
    lights = street_lights(out_roads, keepout, area)

    # --- the canal: water, and walls along it except where a road crosses
    out_water, water_walls = [], []
    for w in waters:
        g = w['line'].intersection(area)
        for part in getattr(g, 'geoms', [g]):
            if part.is_empty or part.geom_type != 'LineString':
                continue
            out_water.append({'w': w['w'], 'p': [v for xy in part.coords for v in (r1(xy[0]), r1(xy[1]))]})
            dry = part.difference(road_area.buffer(1.0))
            for seg in getattr(dry, 'geoms', [dry]):
                if seg.is_empty:
                    continue
                c = list(seg.coords)
                for a, b in zip(c, c[1:]):
                    water_walls.append(obb_of_segment(a, b, w['w'] / 2.0 + 0.5))

    # --- collision: boxes [cx, cz, ux, uz, half_len, half_wid] (u: the box's long axis)
    walls = []
    for b in blds:     # the building and its front yard
        cx, cz, yaw, wd, dp, yd = b[0], b[1], b[2], b[3], b[4], b[8]
        ux, uz = math.cos(yaw), -math.sin(yaw)       # along its front
        fx, fz = math.sin(yaw), math.cos(yaw)        # to its back
        walls.append([r1(cx - fx * yd / 2), r1(cz - fz * yd / 2), round(ux, 3), round(uz, 3), r1(wd / 2), r1(dp / 2 + yd / 2)])
    walls += water_walls

    out = {
        'credit': 'Roads: (c) OpenStreetMap contributors (ODbL). Buildings and places: Overture Maps Foundation.',
        'roads': [{'k': r['k'], 'w': r['w'], 'o': r['o'], 'ow': 1 if r['ow'] else 0,
                   'p': [v for xy in r['line'].coords for v in (r1(xy[0]), r1(xy[1]))]} for r in out_roads],
        'marks': marks, 'islands': islands, 'signals': signals, 'lights': lights,
        'blds': blds, 'signs': signs, 'trees': tree_pts, 'water': out_water, 'walls': walls,
        'ground': ground_classes(),
        'bounds': [-LIMIT_X, -LIMIT_Z, LIMIT_X, LIMIT_Z],
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w') as f:
        json.dump(out, f, separators=(',', ':'))
    print('roads', len(out_roads), 'buildings', len(blds), 'signs', len(signs),
          'trees', len(tree_pts), 'marks', len(marks), 'islands', len(islands), 'lights', len(lights), 'water', len(out_water), 'walls', len(walls), 'bytes', os.path.getsize(OUT))


# ---------------------------------------------------------------- landmarks
# The real things OSM doesn't have, placed by hand from satellite imagery (game coordinates unless EN:
# metres east and north of the office pin): the chowk where Main Boulevard Khayaban-e-Amin and Valencia's
# boulevard meet Ali Akbar Road (Defence Road), about 210 m north of the office; the two societies' gates
# either side of it (Valencia's double arch is in the imagery); the petrol pump on the chowk's south-east
# corner (its forecourt, the long canopy, the shop, the little mosque). Bhatti Hotel and the other shops
# are Overture places: their names go up on their own buildings (place_signs).
KHAYABAN_GATE = (-160.0, 26.0)          # on Khayaban-e-Amin's boulevard, before the chowk
VALENCIA_GATE = (-252.0, 60.0)          # on Valencia's boulevard, just past the chowk
CHOWK = (-206.0, 40.0)                  # the middle of the junction
CHOWK_ISLAND = (-229.0, 59.8)           # the grass at the head of Valencia's boulevard median
SIGNALS = [(-192.0, 31.3), (-224.0, 52.4), (-194.0, -26.0), (-226.0, 98.0)]   # on each carriageway into the chowk
FUEL_EN = (32.5, 155.0, 55.0, 60.0)     # the petrol pump's compound: centre east, north; along the road, deep
REACH_NEAR = 420.0                      # the ground and trees from the imagery reach this far each way (office_ground.py)


def _unit(dx, dz):
    n = math.hypot(dx, dz) or 1.0
    return dx / n, dz / n


def _dir_at(line, pt):
    s = line.project(pt)
    a = line.interpolate(max(s - 2.0, 0.0))
    b = line.interpolate(min(s + 2.0, line.length))
    return _unit(b.x - a.x, b.y - a.y)


def _span(c, v, carriage, reach=40.0, gap=9.0):
    """Along v through c: where the carriageways round c start and end (gaps under 9 m are medians)."""
    cut = LineString([(c[0] - v[0] * reach, c[1] - v[1] * reach), (c[0] + v[0] * reach, c[1] + v[1] * reach)]).intersection(carriage)
    ts = []
    for g in getattr(cut, 'geoms', [cut]):
        if g.is_empty:
            continue
        cs = list(g.coords)
        t = sorted(((x - c[0]) * v[0] + (z - c[1]) * v[1]) for x, z in cs)
        ts.append((t[0], t[-1]))
    ts.sort()
    # the run of pieces round t = 0
    best = None
    for a, b in ts:
        if best is None:
            best = [a, b]
        elif a - best[1] < gap:
            best[1] = max(best[1], b)
        elif best[1] < 0.0:
            best = [a, b]
        else:
            break
    return best


def _free_gap(c, v, carriage, reach=20.0):
    """Along v through c (which is off the road): the open ground between the carriageways round it."""
    cut = LineString([(c[0] - v[0] * reach, c[1] - v[1] * reach), (c[0] + v[0] * reach, c[1] + v[1] * reach)]).intersection(carriage)
    lo, hi = -reach, reach
    for g in getattr(cut, 'geoms', [cut]):
        if g.is_empty:
            continue
        for x, z in g.coords:
            t = (x - c[0]) * v[0] + (z - c[1]) * v[1]
            if t < 0:
                lo = max(lo, t)
            else:
                hi = min(hi, t)
    return lo, hi


def _beside(target, lines, road_area, W, D):
    """A plot W along the nearest of lines, D deep, on target's side of it, its front clear of the footpath."""
    t = Point(target)
    line = min(lines, key=lambda l: l.distance(t))
    ux, uz = _dir_at(line, t)
    p = line.interpolate(line.project(t))
    side = 1 if (-uz * (t.x - p.x) + ux * (t.y - p.y)) > 0 else -1
    nx, nz = -uz * side, ux * side
    for off in range(2, 80):
        cx, cz = p.x + nx * (off + D / 2.0), p.y + nz * (off + D / 2.0)
        poly = affinity.translate(affinity.rotate(box(-W / 2, -D / 2, W / 2, D / 2), math.atan2(uz, ux), origin=(0, 0), use_radians=True), cx, cz)
        if not poly.intersects(road_area):
            yaw = math.atan2(-uz, ux) + (math.pi if side == -1 else 0.0)
            return cx, cz, yaw, poly
    raise SystemExit('no room for a landmark near %s' % (target,))


def landmarks(roads, road_area):
    big = [r for r in roads if r['k'] in BIG]
    carriage = unary_union([r['line'].buffer(r['w'] / 2.0, cap_style=2) for r in roads if r['k'] not in ('path', 'footway')])
    only = {k: unary_union([r['line'].buffer(r['w'] / 2.0, cap_style=2) for r in roads if r['k'] == k]) for k in BIG}
    marks, islands, signals, keepout = [], [], [], []

    def nearest(c):
        return min(big, key=lambda r: r['line'].distance(Point(c)))

    def gate(c, name, style, gap, pillar):
        rd = nearest(c)
        u = _dir_at(rd['line'], Point(c))
        v = (-u[1], u[0])
        a, b = _span(c, v, only[rd['k']], gap=gap)      # its own carriageways, not the service roads alongside
        m = (a + b) / 2.0
        cx, cz = c[0] + v[0] * m, c[1] + v[1] * m
        half = (b - a) / 2.0 + pillar + 0.15     # the pillars stand just off the carriageways either side
        yaw = math.atan2(-v[1], v[0])       # local +x across the road
        marks.append({'k': 'gate', 'name': name, 'style': style, 'x': r1(cx), 'z': r1(cz), 'yaw': round(yaw, 3), 'half': r1(half),
                      'p': pillar,
                      'poly': Point(cx + v[0] * half, cz + v[1] * half).buffer(pillar).union(Point(cx - v[0] * half, cz - v[1] * half).buffer(pillar))})
        keepout.append(marks[-1]['poly'].buffer(1.5))

    gate(KHAYABAN_GATE, 'KHAYABAN-E-AMIN', 0, 1.0, 0.6)     # the service roads run close either side
    gate(VALENCIA_GATE, 'VALENCIA', 1, 8.0, 1.1)
    # the chowk's monument, in the median at the head of Valencia's boulevard
    line = min((r['line'] for r in big), key=lambda l: l.distance(Point(CHOWK_ISLAND)))
    u = _dir_at(line, Point(CHOWK_ISLAND))
    v = (-u[1], u[0])
    lo, hi = _free_gap(CHOWK_ISLAND, v, carriage)
    m = (lo + hi) / 2.0
    ic = (CHOWK_ISLAND[0] + v[0] * m, CHOWK_ISLAND[1] + v[1] * m)
    islands.append([r1(ic[0]), r1(ic[1]), r1(min((hi - lo) / 2.0 - 0.4, 4.0)), 0])
    keepout.append(Point(ic).buffer(3.0))
    # the roundabouts OSM has: an island inside each ring
    rings = [r for r in roads if r['ring']]
    if rings:
        band = unary_union([r['line'].buffer(2.0) for r in rings])
        w = max(r['w'] for r in rings)
        for g in getattr(band, 'geoms', [band]):
            for hole in g.interiors:
                isl = Polygon(hole).buffer(-(w / 2.0 + 0.3 - 2.0))
                if isl.is_empty:
                    continue
                c = isl.centroid
                rad = math.sqrt(isl.area / math.pi)
                if rad >= 2.0:
                    islands.append([r1(c.x), r1(c.y), r1(rad), 0])
                    keepout.append(Point(c.x, c.y).buffer(min(rad, 3.0)))
    # traffic signals: a pole at the kerb on the left of each road into the chowk, facing the traffic
    # coming in (left-hand traffic), and where that traffic stops
    for s in SIGNALS:
        rd = nearest(s)
        u = _dir_at(rd['line'], Point(s))
        # coming in: towards the chowk
        if (CHOWK[0] - s[0]) * u[0] + (CHOWK[1] - s[1]) * u[1] < 0:
            u = (-u[0], -u[1])
        left = (u[1], -u[0])
        a, b = _span(s, left, rd['line'].buffer(rd['w'] / 2.0, cap_style=2), gap=0.5)     # this carriageway alone
        t = b + 0.9
        px, pz = s[0] + left[0] * t, s[1] + left[1] * t
        signals.append([r1(px), r1(pz), round(u[0], 3), round(u[1], 3), r1(b - a)])
        keepout.append(Point(px, pz).buffer(1.2))
    # the petrol pump: its frame runs along Ali Akbar Road (local +x east), its back to the south
    e, n, W, D = FUEL_EN
    cx, cz = en(e, n)
    east = _unit(*(b - a for a, b in zip(en(e, n), en(e + 1, n))))
    line = min((r['line'] for r in roads if r['k'] == 'primary'), key=lambda l: l.distance(Point(cx, cz)))
    ux, uz = _dir_at(line, Point(cx, cz))
    if ux * east[0] + uz * east[1] < 0:
        ux, uz = -ux, -uz
    poly = affinity.translate(affinity.rotate(box(-W / 2, -D / 2, W / 2, D / 2), math.atan2(uz, ux), origin=(0, 0), use_radians=True), cx, cz)
    marks.append({'k': 'fuel', 'name': 'PETROL PUMP', 'x': r1(cx), 'z': r1(cz), 'yaw': round(math.atan2(-uz, ux), 3), 'w': W, 'd': D, 'poly': poly})
    keepout.append(poly.buffer(1.0))
    return marks, islands, signals, keepout


# ---------------------------------------------------------------- the real buildings
SIGN_NAMES = {'Bhatti Karahi Tikka and Fish Seller': 'BHATTI HOTEL\nKarahi · Tikka · Fish'}


def real_buildings(drive, area, avoid):
    """Overture's footprints as boxes: [cx, cz, yaw, width, depth, floors, style, kind, yard] (kind 0 house,
    1 shop or plaza, 2 shed; yard: how deep the walled front yard is), and each one's solid outline."""
    tree = STRtree([r['line'] for r in drive])
    rng = random.Random(2412)
    out, solid = [], []
    for b in json.load(gzip.open(BUILDINGS, 'rt'))['buildings']:
        g = wkt.loads(b['wkt'])
        for poly in getattr(g, 'geoms', [g]):
            p = Polygon([project(lat, lon) for lon, lat in poly.exterior.coords])
            if not p.is_valid:
                p = p.buffer(0)
            if p.is_empty or p.area < 20.0 or not p.within(area) or p.intersects(avoid):
                continue
            rect = p.minimum_rotated_rectangle
            if p.area > 600.0 and p.area / rect.area < 0.8:
                # several houses or shops traced as one shape: a plot-sized building in each part that's built on
                for q in _split(p, rect):
                    _add(q, q.minimum_rotated_rectangle, drive, tree, rng, out, solid)
                continue
            _add(p, rect, drive, tree, rng, out, solid)
    return out, solid


def _on_big(geom, drive, tree, reach):
    """Is a boulevard or main road's kerb within reach of geom?"""
    return any(drive[j]['k'] in BIG and drive[j]['line'].distance(geom) < drive[j]['w'] / 2.0 + reach
               for j in tree.query(geom.buffer(reach + 20)))


def _split(p, rect):
    """A merged footprint cut into house plots (about 11 x 20 m) along its rectangle; the plots it mostly covers."""
    c = list(rect.exterior.coords)[:4]
    ax = _unit(c[1][0] - c[0][0], c[1][1] - c[0][1]); L1 = math.dist(c[0], c[1])
    az = _unit(c[3][0] - c[0][0], c[3][1] - c[0][1]); L2 = math.dist(c[0], c[3])
    if L1 < L2:
        ax, az, L1, L2 = az, ax, L2, L1
    n1 = max(1, round(L1 / 11.0)); n2 = max(1, round(L2 / 20.0))
    o = min(c, key=lambda q: ((q[0] - rect.centroid.x) * ax[0] + (q[1] - rect.centroid.y) * ax[1]) + ((q[0] - rect.centroid.x) * az[0] + (q[1] - rect.centroid.y) * az[1]))
    out = []
    for i in range(n1):
        for j in range(n2):
            a, b = L1 / n1, L2 / n2
            pts = [(o[0] + ax[0] * (i + u) * a + az[0] * (j + v) * b, o[1] + ax[1] * (i + u) * a + az[1] * (j + v) * b)
                   for u, v in ((0.08, 0.06), (0.92, 0.06), (0.92, 0.94), (0.08, 0.94))]
            cell = Polygon(pts)
            if cell.is_valid and cell.intersection(p).area > 0.55 * cell.area:
                out.append(cell)
    return out


def _add(p, rect, drive, tree, rng, out, solid):
    """One building: its box, kind, floors and front yard (see real_buildings)."""
    c = list(rect.exterior.coords)[:4]
    cen = rect.centroid
    area_m2 = p.area
    on_big = _on_big(rect, drive, tree, 12.0 if area_m2 < 600 else 30.0)
    # the front: the side nearest a road (a shop on a main road: the side nearest the main road)
    best = None
    for i in range(4):
        a, b2 = c[i], c[(i + 1) % 4]
        mid = Point((a[0] + b2[0]) / 2, (a[1] + b2[1]) / 2)
        near = [(drive[j]['line'].distance(mid), drive[j]) for j in tree.query(mid.buffer(80))
                if not on_big or drive[j]['k'] in BIG]
        d, rd = min(near, key=lambda t: t[0]) if near else (999.0, None)
        if best is None or d < best[0]:
            best = (d, i, mid, rd)
    d, i, mid, rd = best
    w = math.dist(c[i], c[(i + 1) % 4])
    dp = math.dist(c[(i + 1) % 4], c[(i + 2) % 4])
    nx, nz = _unit(mid.x - cen.x, mid.y - cen.y)          # out of the front
    yaw = math.atan2(-nx, -nz)                            # local -z out of the front
    road_w = rd['w'] if rd else 6.0
    if on_big:
        kind, floors = 1, (2 if area_m2 < 150 else rng.choice([3, 3, 4, 2]))
    elif area_m2 > 1000.0:
        kind, floors = 2, 1
    else:
        kind, floors = 0, (1 if area_m2 < 90 else (3 if rng.random() < 0.1 else 2))
    yard = 0.0
    if kind == 0 and rd is not None:
        gap = d - road_w / 2.0 - 2.9
        yard = min(gap, 9.0) if gap >= 1.5 else 0.0
    out.append([r1(cen.x), r1(cen.y), round(yaw, 3), r1(w), r1(dp), floors, rng.randrange(10), kind, r1(yard)])
    solid.append(rect.union(affinity.translate(rect, nx * yard, nz * yard)).convex_hull if yard else rect)


def ground_classes():
    """The ground near the office (office_ground.py): where its square sits, and its classes, one byte a
    2 m square, gzipped and base64'd."""
    import base64
    import numpy as np
    from PIL import Image
    cls = np.asarray(Image.open(NEAR_GROUND))[..., 0].astype(np.uint8)
    x, z = en(0, 0)
    return {'x': r1(x), 'z': r1(z), 'tilt': round(TILT, 5), 'reach': REACH_NEAR, 'size': int(cls.shape[0]),
            'cls': base64.b64encode(gzip.compress(cls.tobytes(), 9)).decode()}


def place_signs(blds, area):
    """Overture's named places (shops, restaurants, the school...): the name on the nearest building's
    front, within 25 m, up to three on one (a row of shops is often one footprint). [building index, text]."""
    pts = [Point(b[0], b[1]) for b in blds]
    tree = STRtree(pts)
    used, out = {}, []
    places = sorted(json.load(open(PLACES))['places'], key=lambda p: -p['conf'])
    for pl in places:
        if pl['conf'] < 0.45 or not pl['name']:
            continue
        p = Point(*project(pl['lat'], pl['lon']))
        if not area.contains(p):
            continue
        near = [(pts[i].distance(p), int(i)) for i in tree.query(p.buffer(25))]
        near = [t for t in near if used.get(t[1], 0) < (3 if blds[t[1]][3] > 14 else 1) and t[0] < 25]
        if not near:
            continue
        i = min(near)[1]
        used[i] = used.get(i, 0) + 1
        out.append([i, SIGN_NAMES.get(pl['name'], pl['name'])[:48]])
    return out


def street_lights(roads, keepout, area):
    """Lamp posts on the footpaths of the bigger roads, one every 30 m or so, alternating sides; none on
    a median too narrow for them."""
    big = [r for r in roads if r['k'] in BIG]
    bt = STRtree([r['line'] for r in big])
    ko = STRtree(keepout) if keepout else None
    out = []
    for r in big:
        line, L = r['line'], r['line'].length
        t, side = 6.0, 1
        while t < L:
            a = line.interpolate(t)
            ux, uz = _dir_at(line, a)
            nx, nz = -uz * side, ux * side
            off = r['w'] / 2.0 + 0.7
            p = Point(a.x + nx * off, a.y + nz * off)
            crowded = any(bt.geometries.take([i])[0].distance(p) < big[i]['w'] / 2.0 + 0.4 for i in bt.query(p.buffer(12)))
            blocked = ko is not None and any(keepout[i].contains(p) for i in ko.query(p))
            if area.contains(p) and not crowded and not blocked and not PLOT.buffer(3).contains(p):
                out.append([r1(p.x), r1(p.y), round(math.atan2(nx, nz), 3)])     # yaw: the arm reaches over the road (local -z)
            t += 30.0
            side = -side
    return out


def obb_of_segment(a, b, half_w):
    dx, dz = b[0] - a[0], b[1] - a[1]
    n = math.hypot(dx, dz) or 1.0
    return [r1((a[0] + b[0]) / 2), r1((a[1] + b[1]) / 2), round(dx / n, 3), round(dz / n, 3), r1(n / 2), r1(half_w)]


if __name__ == '__main__':
    main()
