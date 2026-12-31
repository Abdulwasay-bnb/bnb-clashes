# Fits downloaded Sketchfab vehicles (CC-BY 4.0, credits in assets/vehicles/CREDITS.md) to the office's
# traffic and parking, replacing the hand-built ones from make_vehicles.py:
#
#   SRC=/path/to/unzipped ~/Applications/blender-5.3.1-linux-x64/blender -b --python tools/import_sketchfab.py
#
# SRC holds one folder per model (its zip unpacked: scene.gltf, scene.bin, textures/). Each model is joined
# into one mesh, turned to face +Y (-Z in Godot, the way the office's vehicles face), scaled to its real
# length, centred on the ground, thinned out if it's heavy, its textures shrunk for the browser, and its
# materials renamed so the game can work with them: "paint" (recoloured per car), "glass" (made
# see-through when someone's driving, so you see them inside).
import bpy, bmesh, math, os, mathutils

SRC = os.environ["SRC"]
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "vehicles")

# out name: source folder, turn (degrees about up, to face +Y), real length (m), triangle budget,
#           material renames, texture size, find_glass (windows painted in a texture atlas)
MODELS = {
    # cab: the inside the shells don't have (seats, dash, a right-hand steering wheel), so a driver sits in
    # something: hip = the driver's hip (y, +front), seat = cushion top, wheel = (y, z); the game's seats
    # (OfficeStreet.SEATS) match these
    "car_mini":  dict(src="2000_suzuki_alto", turn=180, length=3.4, budget=4000, tex=512, find_glass=True,
                      cab=dict(hip=-0.25, seat=0.5, wheel=(0.22, 0.92), width=1.6)),
    "car_sedan": dict(src="toyota_corolla_1994", turn=0, length=4.27, budget=4000, tex=1024, find_glass=True,
                      cab=dict(hip=-0.1, seat=0.48, wheel=(0.35, 0.9), width=1.55)),
    "car_hatch": dict(src="low-poly_toyota_corolla_e80_sedan", turn=-90, length=4.2, budget=5000,
                      rename={"black": "paint", "gray": "trim"}, cab=dict(hip=-0.35, seat=0.5, wheel=(0.1, 0.94), width=1.6)),
    "car_tall":  dict(src="suzuki_bolan", turn=180, length=3.3, budget=7000,
                      rename={"Material": "paint", "Glass": "glass"}, cab=dict(hip=0.85, seat=0.82, wheel=(1.2, 1.18), width=1.5, van=True)),
    "bike":      dict(src="bike", turn=180, length=1.9, budget=5000, tex=1024),
    "rickshaw":  dict(src="tuk_tuk_rikshaw", turn=180, length=2.65, budget=12000, tex=512,
                      rename={"Glass": "glass"}),
}


def load(m):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, m["src"], "scene.gltf"))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in bpy.context.scene.objects: o.select_set(o in meshes)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1: bpy.ops.object.join()
    o = bpy.context.object
    for x in list(bpy.context.scene.objects):
        if x != o: bpy.data.objects.remove(x, do_unlink=True)
    return o


def fit(o, m):
    rot = mathutils.Matrix.Rotation(math.radians(m["turn"]), 4, "Z")
    o.data.transform(o.matrix_world); o.matrix_world = mathutils.Matrix.Identity(4)
    o.data.transform(rot)
    vs = [v.co for v in o.data.vertices]
    lo = mathutils.Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = mathutils.Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    s = m["length"] / (hi.y - lo.y)
    for v in o.data.vertices:
        v.co = mathutils.Vector(((v.co.x - (lo.x + hi.x) / 2) * s, (v.co.y - (lo.y + hi.y) / 2) * s, (v.co.z - lo.z) * s))
    o.data.update()
    d = (hi - lo) * s
    print("FIT", o.name, "size %.2f x %.2f x %.2f" % (d.x, d.y, d.z))


def thin(o, budget):
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if tris <= budget: return
    md = o.modifiers.new("dec", "DECIMATE"); md.ratio = budget / tris; md.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="dec")
    print("THIN", tris, "->", sum(len(p.vertices) - 2 for p in o.data.polygons))


def materials(o, m):
    for old, new in m.get("rename", {}).items():
        mt = bpy.data.materials.get(old)
        if mt: mt.name = new
    for mt in o.data.materials:
        if mt is None or not mt.use_nodes: continue
        nodes = mt.node_tree.nodes
        for n in list(nodes):      # the browser build gets the colour only: no normal / metal maps
            if n.type == "TEX_IMAGE" and n.image and any(k in n.image.name.lower() for k in ("normal", "metallic", "roughness", "specular")):
                nodes.remove(n)
        b = nodes.get("Principled BSDF")
        if b:
            b.inputs["Metallic"].default_value = 0.0 if mt.name not in ("paint",) else 0.3
            b.inputs["Roughness"].default_value = 0.35 if mt.name == "paint" else 0.6
        if mt.name == "paint" and b:      # a light base, so the game's colour reads true
            b.inputs["Base Color"].default_value = (0.8, 0.8, 0.8, 1.0)


def shrink_textures(size):
    for im in bpy.data.images:
        if im.size[0] > size or im.size[1] > size:
            im.scale(min(size, im.size[0]), min(size, im.size[1]))
        im.pack()


def find_glass(o):
    """Windows painted into a one-texture model: faces up the body's top half whose texture is dark and
    smooth become "glass", so the game can show the driver through them."""
    import numpy as np
    me = o.data
    if not me.uv_layers or not me.materials: return
    mt = me.materials[0]
    tex = next((n.image for n in mt.node_tree.nodes if n.type == "TEX_IMAGE" and n.image), None)
    if tex is None: return
    w, h = tex.size
    px = np.empty(w * h * 4, dtype=np.float32); tex.pixels.foreach_get(px); px = px.reshape(h, w, 4)
    top = max(v.co.z for v in me.vertices)
    glass = bpy.data.materials.new("glass"); glass.use_nodes = True
    gb = glass.node_tree.nodes["Principled BSDF"]
    gb.inputs["Base Color"].default_value = (0.04, 0.05, 0.07, 1); gb.inputs["Roughness"].default_value = 0.05
    me.materials.append(glass); gi = len(me.materials) - 1
    uv = me.uv_layers.active.data
    n = 0
    for p in me.polygons:
        cz = sum(me.vertices[i].co.z for i in p.vertices) / len(p.vertices)
        if cz < top * 0.5 or abs(p.normal.z) > 0.85 and cz > top * 0.93: continue      # below the waist, or the roof
        u = sum(uv[li].uv.x for li in p.loop_indices) / len(p.loop_indices)
        v = sum(uv[li].uv.y for li in p.loop_indices) / len(p.loop_indices)
        c = px[int((v % 1.0) * (h - 1)), int((u % 1.0) * (w - 1))]
        lum = 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]
        if lum < 0.16:
            p.material_index = gi; n += 1
    print("GLASS faces", n)


def cabin(o, c):
    """Seats, a dash and a right-hand steering wheel (Pakistan drives on the left), joined into o."""
    def mat(name, col):
        m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (*col, 1); b.inputs["Roughness"].default_value = 0.85
        return m
    seat_m, dark_m = mat("seat", (0.16, 0.14, 0.12)), mat("cabin", (0.06, 0.06, 0.06))
    parts = []
    def box(size, loc, m, rot=(0, 0, 0)):
        bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
        b = bpy.context.object; b.scale = size; b.data.materials.append(m); parts.append(b)
    hy, sz, (wy, wz), W = c["hip"], c["seat"], c["wheel"], c["width"]
    for sx in (-1, 1):
        box((0.5, 0.5, 0.12), (sx * 0.36, hy + 0.05, sz - 0.06), seat_m)
        box((0.5, 0.12, 0.6), (sx * 0.36, hy - 0.26, sz + 0.3), seat_m, rot=(math.radians(-12), 0, 0))
        box((0.26, 0.1, 0.16), (sx * 0.36, hy - 0.33, sz + 0.68), seat_m)
    if not c.get("van"):
        box((W - 0.2, 0.45, 0.12), (0, hy - 0.95, sz - 0.04), seat_m)
        box((W - 0.2, 0.12, 0.5), (0, hy - 1.2, sz + 0.26), seat_m, rot=(math.radians(-12), 0, 0))
    else:      # the van's rear benches
        for k in range(2):
            box((W - 0.2, 0.42, 0.12), (0, hy - 0.9 - k * 0.8, sz - 0.06), seat_m)
            box((W - 0.2, 0.1, 0.45), (0, hy - 1.12 - k * 0.8, sz + 0.2), seat_m)
    box((W - 0.2, 0.3, 0.14), (0, wy + 0.25, wz - 0.06), dark_m)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.17, minor_radius=0.018, major_segments=16, minor_segments=5,
                                     location=(0.36, wy, wz), rotation=(math.radians(62), 0, 0))
    t = bpy.context.object; t.data.materials.append(dark_m); parts.append(t)
    bpy.ops.object.select_all(action="DESELECT")
    for x in parts: x.select_set(True)
    o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    return bpy.context.object


def export(o, name):
    o.name = name
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.shade_auto_smooth(angle=math.radians(40))
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_image_format="JPEG" if name != "rickshaw" else "AUTO", export_jpeg_quality=85)
    print("WROTE", path, sum(len(p.vertices) - 2 for p in o.data.polygons), "tris", os.path.getsize(path) // 1024, "KB")


ONLY = [x for x in os.environ.get("ONLY", "").split(",") if x]
for name, m in MODELS.items():
    if ONLY and name not in ONLY: continue
    o = load(m)
    fit(o, m)
    thin(o, m["budget"])
    materials(o, m)
    if m.get("find_glass"): find_glass(o)
    if m.get("cab"): o = cabin(o, m["cab"])
    shrink_textures(m.get("tex", 1024))
    export(o, name)
