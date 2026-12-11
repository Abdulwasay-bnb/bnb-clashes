#!/usr/bin/env python3
"""The neighbourhood round the office (DHA Rahbar, Lahore) for the BNB Virtual Office's ground level.

Reads OpenStreetMap data (tools/data/dha_rahbar.osm.gz: the OSM API "map" call for the box round the
office, (c) OpenStreetMap contributors, ODbL) and writes assets/office/city.json, which OfficeCity
(scripts/office/office_city.gd) builds into roads, houses, plazas, trees and the canal.

OSM has the real roads but hardly any buildings here, so the buildings are made up to fit them: DHA-style
houses (boundary wall, gate, two storeys, flat roof) on plots along the residential streets, some plots
left empty, and four- or five-storey plazas along the boulevards.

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

from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
from shapely.strtree import STRtree
from shapely import affinity

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, 'data', 'dha_rahbar.osm.gz')
OUT = os.path.join(HERE, '..', 'assets', 'office', 'city.json')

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

    # --- plots along the streets: houses, plazas near the boulevards, some left empty
    placed = []
    tree_pts = []
    houses = []
    shops = []
    empty = []
    taken = []

    def free(poly):
        if not poly.within(area) or poly.intersects(PLOT) or poly.intersects(road_area):
            return False
        for q in taken_tree_query(poly):
            if q.intersects(poly):
                return False
        return True

    grid = {}

    def cells(poly):
        x0, z0, x1, z1 = poly.bounds
        for i in range(int(math.floor(x0 / 40)), int(math.floor(x1 / 40)) + 1):
            for j in range(int(math.floor(z0 / 40)), int(math.floor(z1 / 40)) + 1):
                yield (i, j)

    def taken_tree_query(poly):
        seen = set()
        for c in cells(poly):
            for idx in grid.get(c, ()):
                if idx not in seen:
                    seen.add(idx)
                    yield taken[idx]

    def take(poly):
        taken.append(poly)
        for c in cells(poly):
            grid.setdefault(c, []).append(len(taken) - 1)

    marks, islands, signals, keepout = landmarks(out_roads, road_area)
    for m in marks:
        take(m.pop('poly'))
    for r in sorted(out_roads, key=lambda r: -r['o']):
        if r['k'] in ('path', 'footway', 'construction'):
            continue
        line = r['line']
        L = line.length
        for side in (1, -1):
            s = random.uniform(2.0, 8.0)
            while s < L - 6.0:
                a = line.interpolate(s)
                b = line.interpolate(min(s + 1.0, L))
                dx, dz = b.x - a.x, b.y - a.y
                n = math.hypot(dx, dz) or 1.0
                ux, uz = dx / n, dz / n
                nx, nz = -uz * side, ux * side         # away from the road
                near_big = min((g.distance(a) for g in big_tree.geometries.take(big_tree.query(a.buffer(70)))), default=999)
                shop = near_big < 55.0 or r['k'] in BIG
                width = random.choice([18.0, 20.0, 22.0]) if shop else random.choice([11.0, 11.0, 13.5, 13.5, 16.0, 20.0])
                depth = random.uniform(18.0, 22.0) if shop else (width * 1.75 if width < 15 else random.uniform(24.0, 28.0))
                front = r['w'] / 2.0 + 3.0
                cx = a.x + ux * width / 2.0 + nx * (front + depth / 2.0)
                cz = a.y + uz * width / 2.0 + nz * (front + depth / 2.0)
                poly = affinity.rotate(box(-width / 2, -depth / 2, width / 2, depth / 2), math.atan2(uz, ux), origin=(0, 0), use_radians=True)
                poly = affinity.translate(poly, cx, cz)
                if free(poly):
                    take(poly)
                    # Godot yaw: local +x along the road, the front (gate) on local -z, facing the road
                    yaw = math.atan2(-uz, ux) + (math.pi if side == -1 else 0.0)
                    if shop:
                        floors = random.choice([4, 4, 5, 5, 3])
                        shops.append([r1(cx), r1(cz), round(yaw, 3), r1(width), r1(depth), floors, random.randrange(8)])
                    elif random.random() < 0.22:
                        empty.append([r1(cx), r1(cz), round(yaw, 3), r1(width), r1(depth)])
                    else:
                        floors = 2 if random.random() < 0.8 else (1 if random.random() < 0.5 else 3)
                        houses.append([r1(cx), r1(cz), round(yaw, 3), r1(width), r1(depth), floors, random.randrange(10)])
                    s += width + (0.0 if shop else random.choice([0.0, 0.0, 0.0, 0.5]))
                else:
                    s += 3.0
            # trees along the verge
            t = random.uniform(3.0, 12.0)
            while t < L and r['k'] not in ('service',):
                a = line.interpolate(t)
                b = line.interpolate(min(t + 1.0, L))
                dx, dz = b.x - a.x, b.y - a.y
                n = math.hypot(dx, dz) or 1.0
                off = r['w'] / 2.0 + 1.4
                p = Point(a.x - dz / n * off * side, a.y + dx / n * off * side)
                if area.contains(p) and not PLOT.buffer(2).contains(p) and random.random() < 0.6:
                    tree_pts.append([r1(p.x), r1(p.y), random.randrange(3)])
                t += random.uniform(9.0, 16.0)
    # big roads: palms in the middle of the boulevards (between the two carriageways)
    for park in parks:
        park = park.intersection(area)
        if park.is_empty:
            continue
        x0, z0, x1, z1 = park.bounds
        for i in range(int((x1 - x0) / 9) + 1):
            for j in range(int((z1 - z0) / 9) + 1):
                p = Point(x0 + i * 9 + random.uniform(-3, 3), z0 + j * 9 + random.uniform(-3, 3))
                if park.contains(p) and not road_area.contains(p) and random.random() < 0.7:
                    tree_pts.append([r1(p.x), r1(p.y), random.randrange(3)])

    # no tree on a carriageway (a narrow median puts one side's verge on the other carriageway)
    carriage = unary_union([r['line'].buffer(r['w'] / 2.0 + 0.5, cap_style=2) for r in out_roads if r['k'] not in ('path', 'footway')])
    tree_pts = [t for t in tree_pts if not carriage.contains(Point(t[0], t[1]))]
    # nothing growing on the landmarks, the islands' monuments, the signals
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
    for hs in houses + shops:
        cx, cz, yaw, wd, dp = hs[:5]
        ux, uz = math.cos(yaw), -math.sin(yaw)      # the box's width axis (along the road)
        walls.append([cx, cz, round(ux, 3), round(uz, 3), r1(wd / 2), r1(dp / 2)])
    walls += water_walls

    out = {
        'credit': 'Roads: (c) OpenStreetMap contributors, ODbL. Buildings made up to fit them.',
        'roads': [{'k': r['k'], 'w': r['w'], 'o': r['o'], 'ow': 1 if r['ow'] else 0,
                   'p': [v for xy in r['line'].coords for v in (r1(xy[0]), r1(xy[1]))]} for r in out_roads],
        'marks': marks, 'islands': islands, 'signals': signals, 'lights': lights,
        'houses': houses, 'shops': shops, 'empty': empty, 'trees': tree_pts, 'water': out_water, 'walls': walls,
        'bounds': [-LIMIT_X, -LIMIT_Z, LIMIT_X, LIMIT_Z],
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w') as f:
        json.dump(out, f, separators=(',', ':'))
    print('roads', len(out_roads), 'houses', len(houses), 'shops', len(shops), 'empty', len(empty),
          'trees', len(tree_pts), 'marks', len(marks), 'islands', len(islands), 'lights', len(lights), 'water', len(out_water), 'walls', len(walls), 'bytes', os.path.getsize(OUT))


# ---------------------------------------------------------------- landmarks
# Where the real ones are, in game coordinates (see the module doc): the chowk where Main Boulevard
# Khayaban-e-Amin and Valencia's boulevard meet Ali Akbar Road (Defence Road), about 210 m north of the
# office, the two societies' gates on their boulevards either side of it, and the petrol pump and
# Bhatti Hotel on Ali Akbar Road by the chowk. OSM doesn't have these, so they were placed by hand.
KHAYABAN_GATE = (-160.0, 26.0)          # on Khayaban-e-Amin's boulevard, before the chowk
VALENCIA_GATE = (-262.0, 59.5)          # on Valencia's boulevard, past the chowk
CHOWK = (-206.0, 40.0)                  # the middle of the junction
CHOWK_ISLAND = (-229.0, 59.8)           # the monument at the head of Valencia's boulevard median
SIGNALS = [(-192.0, 31.3), (-224.0, 52.4), (-194.0, -26.0), (-226.0, 98.0)]   # on each carriageway into the chowk
FUEL = (-175.0, -90.0, 34.0, 26.0)      # (near x, z, width along the road, depth)
BHATTI = (-180.0, 80.0, 22.0, 17.0)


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
    islands.append([r1(ic[0]), r1(ic[1]), r1(min((hi - lo) / 2.0 - 0.4, 4.0)), 1])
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
    # the petrol pump and Bhatti Hotel, on Ali Akbar Road
    primary = [r['line'] for r in roads if r['k'] == 'primary']
    for kind, (x, z, W, D), name in (('fuel', FUEL, 'PETROL PUMP'), ('hotel', BHATTI, 'BHATTI HOTEL')):
        cx, cz, yaw, poly = _beside((x, z), primary, road_area, W, D)
        marks.append({'k': kind, 'name': name, 'x': r1(cx), 'z': r1(cz), 'yaw': round(yaw, 3), 'w': W, 'd': D, 'poly': poly})
        keepout.append(poly.buffer(1.0))
    return marks, islands, signals, keepout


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
