# Builds the parked cars and the motorbike for the BNB Virtual Office as small GLB models.
#
#   ~/Applications/blender-5.3.1-linux-x64/blender -b --python tools/make_vehicles.py
#
# Writes assets/vehicles/car_<style>.glb (mini, tall, hatch, sedan, ev) and bike.glb. Each car is a
# rounded body extruded from a side profile with cut-out wheel arches, a tinted glass cabin that
# narrows towards the roof, a roof and pillars, lights, plates, mirrors and alloy wheels.
# The body's material is named "paint" and the roof's "roof", so the game recolours them per car.
# Front is +Y here, which is -Z in Godot (the way the office's cars face).
import bpy, bmesh, math, os

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "vehicles")
os.makedirs(OUT, exist_ok=True)

# style: L, W, wheel r, hood front z, belt z (hood rear / window line), roof z,
#        windscreen base y, roof front y, roof rear y, rear glass base y, tail top z
STYLES = {
    "mini":  dict(L=3.3,  W=1.45, wr=0.26, hood=0.82, belt=0.93, roof=1.42, wy=0.82, rf=0.32, rr=-1.38, rb=-1.55, tail=0.95),
    "tall":  dict(L=3.4,  W=1.5,  wr=0.27, hood=0.8,  belt=0.92, roof=1.52, wy=0.88, rf=0.3,  rr=-1.36, rb=-1.6,  tail=0.98),
    "hatch": dict(L=3.75, W=1.6,  wr=0.29, hood=0.8,  belt=0.92, roof=1.44, wy=0.95, rf=0.25, rr=-1.38, rb=-1.75, tail=0.96),
    "sedan": dict(L=4.3,  W=1.72, wr=0.31, hood=0.82, belt=0.95, roof=1.44, wy=0.98, rf=0.18, rr=-0.85, rb=-1.42, tail=0.98),
    "ev":    dict(L=3.95, W=1.72, wr=0.31, hood=0.76, belt=0.92, roof=1.47, wy=1.05, rf=0.12, rr=-1.3,  rb=-1.84, tail=0.98),
}


def clear():
    for o in list(bpy.data.objects): bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes): bpy.data.meshes.remove(m)
    for m in list(bpy.data.materials): bpy.data.materials.remove(m)


def mat(name, col, rough=0.5, metal=0.0, emit=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit > 0:
        b.inputs["Emission Color"].default_value = (*col, 1.0)
        b.inputs["Emission Strength"].default_value = emit
    return m


def prism(name, prof, x0, x1, material, top_scale=None, split_z=None):
    """A solid from a side profile [(y, z)...] (counter-clockwise), from x0 to x1. top_scale narrows
    the verts above split_z towards the middle (a cabin's tumblehome)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    a = [bm.verts.new((x0, y, z)) for y, z in prof]
    b = [bm.verts.new((x1, y, z)) for y, z in prof]
    n = len(prof)
    bm.faces.new(list(reversed(a)))
    bm.faces.new(b)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([a[i], a[j], b[j], b[i]])
    if top_scale:
        for v in bm.verts:
            if v.co.z > split_z + 0.01:
                v.co.x *= top_scale
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(material)
    return o


def box(name, size, loc, material, rot=(0, 0, 0), bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object; o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    o.data.materials.append(material)
    if bevel > 0:
        md = o.modifiers.new("b", "BEVEL"); md.width = bevel; md.segments = 2
    return o


def cyl(name, r, depth, loc, material, axis="X", verts=20, bevel=0.0):
    rot = {"X": (0, math.pi / 2, 0), "Y": (math.pi / 2, 0, 0), "Z": (0, 0, 0)}[axis]
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    o = bpy.context.object; o.name = name
    o.data.materials.append(material)
    if bevel > 0:
        md = o.modifiers.new("b", "BEVEL"); md.width = bevel; md.segments = 2
    return o


def rod(name, p, q, r, material, verts=8):
    """A thin cylinder from p to q."""
    import mathutils
    p = mathutils.Vector(p); q = mathutils.Vector(q)
    d = q - p
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=d.length, location=(p + q) / 2)
    o = bpy.context.object; o.name = name
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = d.to_track_quat("Z", "Y")
    o.data.materials.append(material)
    return o


def wheel(tag, x, y, r, M, side):
    t = cyl(tag + "_tyre", r, 0.2, (x, y, r), M["tyre"], verts=24, bevel=0.05)
    rim = cyl(tag + "_rim", r * 0.6, 0.205, (x, y, r), M["chrome"], verts=20)
    hub = cyl(tag + "_hub", r * 0.16, 0.215, (x, y, r), M["black"], verts=10)
    for k in range(5):     # alloy spokes
        a = k * math.tau / 5
        s = box(tag + "_sp%d" % k, (0.02, r * 0.5, 0.05), (x + side * 0.108, y + math.cos(a) * r * 0.3, r + math.sin(a) * r * 0.3),
                M["dark_alloy"], rot=(a + math.pi / 2, 0, 0))


def car(style):
    clear()
    s = STYLES[style]
    L, W, wr = s["L"], s["W"], s["wr"]
    M = dict(paint=mat("paint", (0.8, 0.8, 0.8), 0.25, 0.4), roof=mat("roof", (0.8, 0.8, 0.8), 0.25, 0.4),
             glass=mat("glass", (0.05, 0.07, 0.1), 0.05, 0.6), black=mat("black", (0.03, 0.03, 0.035), 0.6),
             chrome=mat("chrome", (0.75, 0.76, 0.78), 0.2, 0.9), dark_alloy=mat("dark_alloy", (0.35, 0.36, 0.38), 0.3, 0.8),
             tyre=mat("tyre", (0.02, 0.02, 0.02), 0.9), head=mat("head", (1.0, 0.97, 0.88), 0.2, 0.0, 2.0),
             tail=mat("tail", (0.75, 0.04, 0.04), 0.3, 0.0, 1.2), plate=mat("plate", (0.92, 0.92, 0.88), 0.5),
             amber=mat("amber", (1.0, 0.55, 0.05), 0.3, 0.0, 0.8))
    f, r = L / 2, -L / 2
    lo = 0.24
    # the body (below the window line)
    prof = [(r + 0.12, lo), (f - 0.12, lo), (f, lo + 0.12), (f + 0.01, s["hood"] - 0.18), (f - 0.12, s["hood"]),
            (s["wy"], s["belt"]), (s["rb"], s["belt"]), (r + 0.18, s["tail"]), (r, s["tail"] - 0.1), (r - 0.01, lo + 0.12)]
    body = prism("body", prof, -W / 2, W / 2, M["paint"])
    bv = body.modifiers.new("bevel", "BEVEL"); bv.width = 0.07; bv.segments = 3; bv.limit_method = "ANGLE"
    wy = f - wr - 0.48 if style != "sedan" else f - wr - 0.62
    ry = r + wr + 0.42 if style != "sedan" else r + wr + 0.62
    for i, y in enumerate((wy, ry)):     # wheel arches
        c = cyl("arch%d" % i, wr + 0.07, W + 0.4, (0, y, wr), M["black"], verts=24)
        bo = body.modifiers.new("arch%d" % i, "BOOLEAN"); bo.operation = "DIFFERENCE"; bo.object = c; bo.solver = "EXACT"
        c.hide_set(True); c.hide_render = True
    # arch liners so you don't see into the body
    for i, y in enumerate((wy, ry)):
        for sx in (-1, 1):
            cyl("liner%d%d" % (i, sx), wr + 0.065, 0.02, (sx * (W / 2 - 0.25), y, wr), M["black"], verts=24)
    # the cabin: tinted glass, narrowing towards the roof
    cab_prof = [(s["wy"] - 0.02, s["belt"] - 0.02), (s["rf"], s["roof"]), (s["rr"], s["roof"]), (s["rb"] + 0.02, s["belt"] - 0.02)]
    top = 0.8
    cab = prism("cabin", cab_prof, -(W / 2 - 0.06), W / 2 - 0.06, M["glass"], top_scale=top, split_z=s["belt"])
    # roof: a painted cap a touch bigger than the cabin's top
    hw = (W / 2 - 0.06) * top
    rf_prof = [(s["rf"] - 0.04, s["roof"] - 0.03), (s["rr"] + 0.02, s["roof"] - 0.03), (s["rr"] + 0.06, s["roof"] + 0.035), (s["rf"] - 0.1, s["roof"] + 0.035)]
    roof = prism("roof", rf_prof, -hw - 0.02, hw + 0.02, M["roof"])
    rb = roof.modifiers.new("bevel", "BEVEL"); rb.width = 0.03; rb.segments = 2
    # pillars: A (along the windscreen), B (middle), C (rear) on both sides, in the roof's colour
    bw = W / 2 - 0.06
    mid = (s["rf"] + s["rr"]) / 2 - 0.1
    for sx in (-1, 1):
        rod("A%d" % sx, (sx * bw, s["wy"] - 0.02, s["belt"]), (sx * hw * 1.01, s["rf"], s["roof"]), 0.035, M["roof"])
        rod("C%d" % sx, (sx * bw, s["rb"] + 0.05, s["belt"]), (sx * hw * 1.01, s["rr"] - 0.02, s["roof"]), 0.06, M["roof"])
        rod("B%d" % sx, (sx * (bw + 0.005), mid, s["belt"]), (sx * (hw + 0.01), mid, s["roof"]), 0.04, M["black"])
        # mirrors
        box("mirror%d" % sx, (0.14, 0.07, 0.1), (sx * (W / 2 + 0.05), s["wy"] - 0.2, s["belt"] + 0.08), M["roof"], bevel=0.02)
        # door handles
        for y in (mid + 0.35, mid - 0.45):
            box("handle%d_%.1f" % (sx, y), (0.02, 0.14, 0.03), (sx * (W / 2 + 0.005), y, s["belt"] - 0.12), M["chrome"])
        # lights
        box("head%d" % sx, (0.34, 0.06, 0.11), (sx * (W / 2 - 0.27), f - 0.04, s["hood"] - 0.13), M["head"], bevel=0.02)
        box("ind%d" % sx, (0.08, 0.05, 0.06), (sx * (W / 2 - 0.06), f - 0.07, s["hood"] - 0.13), M["amber"])
        box("tail%d" % sx, (0.3, 0.06, 0.12), (sx * (W / 2 - 0.22), r + 0.02, s["tail"] - 0.2), M["tail"], bevel=0.02)
    # grille, bumpers' black lips, plates
    box("grille", (W * 0.36, 0.05, 0.12), (0, f + 0.0, s["hood"] - 0.16), M["black"], bevel=0.015)
    box("lip_f", (W - 0.1, 0.1, 0.07), (0, f - 0.04, lo + 0.06), M["black"])
    box("lip_r", (W - 0.1, 0.1, 0.07), (0, r + 0.04, lo + 0.06), M["black"])
    box("plate_f", (0.46, 0.03, 0.12), (0, f + 0.02, lo + 0.2), M["plate"])
    box("plate_r", (0.46, 0.03, 0.12), (0, r - 0.02, s["tail"] - 0.38), M["plate"])
    # wheels
    for y in (wy, ry):
        for sx in (-1, 1):
            wheel("w%d_%.1f" % (sx, y), sx * (W / 2 - 0.16), y, wr, M, sx)
    export("car_" + style)


def bike():
    """A 70cc commuter motorbike: spoked wheels, teardrop tank, long seat, chrome exhaust."""
    clear()
    M = dict(paint=mat("paint", (0.75, 0.08, 0.08), 0.3, 0.3), black=mat("black", (0.03, 0.03, 0.035), 0.6),
             chrome=mat("chrome", (0.78, 0.79, 0.8), 0.15, 0.95), tyre=mat("tyre", (0.02, 0.02, 0.02), 0.9),
             seat=mat("seat", (0.05, 0.05, 0.05), 0.8), engine=mat("engine", (0.45, 0.46, 0.48), 0.4, 0.7),
             head=mat("head", (1.0, 0.97, 0.88), 0.2, 0.0, 2.0), tail=mat("tail", (0.75, 0.04, 0.04), 0.3, 0.0, 1.2))
    r = 0.3
    for name, y in (("front", 0.64), ("rear", -0.64)):
        bpy.ops.mesh.primitive_torus_add(major_radius=r - 0.04, minor_radius=0.045, major_segments=28, minor_segments=8,
                                         location=(0, y, r), rotation=(0, math.pi / 2, 0))
        t = bpy.context.object; t.name = name + "_tyre"; t.data.materials.append(M["tyre"])
        bpy.ops.mesh.primitive_torus_add(major_radius=r - 0.085, minor_radius=0.012, major_segments=28, minor_segments=6,
                                         location=(0, y, r), rotation=(0, math.pi / 2, 0))
        rr = bpy.context.object; rr.name = name + "_rim"; rr.data.materials.append(M["chrome"])
        cyl(name + "_hub", 0.06, 0.1, (0, y, r), M["engine"], verts=12)
        for k in range(12):     # spokes
            a = k * math.tau / 12
            rod(name + "_sp%d" % k, (0.03 * (1 if k % 2 else -1), y, r), (0, y + math.cos(a) * (r - 0.09), r + math.sin(a) * (r - 0.09)), 0.004, M["chrome"], 4)
        # mudguards: a half ring over the top
        bpy.ops.mesh.primitive_torus_add(major_radius=r + 0.03, minor_radius=0.035, major_segments=24, minor_segments=4,
                                         location=(0, y, r), rotation=(0, math.pi / 2, 0))
        g = bpy.context.object; g.name = name + "_guard"; g.data.materials.append(M["paint"] if name == "front" else M["black"])
        g.scale = (1.6, 1, 1)
        bm = bmesh.new(); bm.from_mesh(g.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x < 0.02], context="VERTS")     # keep the upper half (local x up after the turn)
        bm.to_mesh(g.data); bm.free()
    # fork and handlebar
    for sx in (-1, 1):
        rod("fork%d" % sx, (sx * 0.06, 0.64, r), (sx * 0.06, 0.5, 0.92), 0.018, M["chrome"])
    rod("bar", (-0.34, 0.47, 1.0), (0.34, 0.47, 1.0), 0.013, M["chrome"])
    for sx in (-1, 1):
        rod("grip%d" % sx, (sx * 0.26, 0.47, 1.0), (sx * 0.36, 0.47, 1.0), 0.02, M["black"])
        box("mirror%d" % sx, (0.08, 0.02, 0.05), (sx * 0.28, 0.44, 1.2), M["chrome"])
        rod("mstem%d" % sx, (sx * 0.24, 0.46, 1.0), (sx * 0.28, 0.44, 1.18), 0.006, M["chrome"], 4)
    hl = cyl("headlight", 0.085, 0.08, (0, 0.58, 0.88), M["chrome"], axis="Y", verts=16)
    cyl("lens", 0.07, 0.02, (0, 0.625, 0.88), M["head"], axis="Y", verts=16)
    # the frame: a down tube to the engine, the tank on top, the seat behind it
    rod("down", (0, 0.5, 0.88), (0, 0.18, 0.4), 0.03, M["paint"])
    rod("back", (0, 0.12, 0.42), (0, -0.55, 0.72), 0.025, M["black"])
    for sx in (-1, 1):
        rod("swing%d" % sx, (sx * 0.08, 0.0, 0.38), (sx * 0.08, -0.64, r), 0.02, M["black"])
        rod("shock%d" % sx, (sx * 0.09, -0.45, 0.4), (sx * 0.09, -0.35, 0.75), 0.018, M["chrome"])
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=10, radius=1, location=(0, 0.2, 0.82))
    tank = bpy.context.object; tank.name = "tank"; tank.scale = (0.14, 0.27, 0.1); tank.data.materials.append(M["paint"])
    box("seat", (0.24, 0.66, 0.09), (0, -0.28, 0.8), M["seat"], bevel=0.035)
    box("sidecover", (0.2, 0.22, 0.16), (0, -0.12, 0.62), M["paint"], bevel=0.03)
    box("engine", (0.22, 0.32, 0.24), (0, 0.15, 0.36), M["engine"], bevel=0.03)
    rod("exhaust", (0.12, 0.2, 0.27), (0.13, -0.72, 0.38), 0.035, M["chrome"], 12)
    box("taillight", (0.1, 0.05, 0.05), (0, -0.66, 0.78), M["tail"])
    box("rack", (0.2, 0.25, 0.02), (0, -0.62, 0.86), M["black"])
    rod("stand", (0.09, -0.2, 0.3), (0.2, -0.25, 0.0), 0.01, M["black"], 4)
    export("bike")


def export(name):
    for o in bpy.data.objects:
        if not o.visible_get():
            continue
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
    # apply modifiers (bevels, the arch cuts), then drop the cutters
    for o in list(bpy.data.objects):
        if o.hide_render:
            continue
        bpy.context.view_layer.objects.active = o
        for md in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=md.name)
    for o in list(bpy.data.objects):
        if o.hide_render: bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = bpy.data.objects[0]
    bpy.ops.object.join()
    o = bpy.context.object; o.name = name
    bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True)
    print("WROTE", path, len(o.data.polygons), "faces")


for st in STYLES: car(st)
bike()
