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
    "mini":  dict(L=3.3,  W=1.45, wr=0.26, hood=0.82, belt=0.93, roof=1.42, wy=0.82, rf=0.32, rr=-1.34, rb=-1.42, tail=0.95),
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
    t = cyl(tag + "_tyre", r, 0.2, (x, y, r), M["tyre"], verts=32, bevel=0.05)
    rim = cyl(tag + "_rim", r * 0.64, 0.205, (x, y, r), M["chrome"], verts=28)
    lip = cyl(tag + "_lip", r * 0.56, 0.212, (x, y, r), M["dark_alloy"], verts=28)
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
    # inside (seen through the glass when someone's driving): dashboard, steering wheel on the right
    # (Pakistan drives on the left), two front seats and a rear bench
    M["cabin"] = mat("cabin", (0.09, 0.085, 0.08), 0.8)
    M["seat"] = mat("seat", (0.16, 0.14, 0.12), 0.85)
    dy = s["wy"] - 0.2
    box("dash", (W - 0.22, 0.4, 0.16), (0, dy, s["belt"] - 0.07), M["cabin"], bevel=0.03)
    import mathutils
    sw = (0.36, dy - 0.32, s["belt"] + 0.02)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.17, minor_radius=0.018, major_segments=20, minor_segments=6,
                                     location=sw, rotation=(math.radians(62), 0, 0))
    t = bpy.context.object; t.name = "steer"; t.data.materials.append(M["black"])
    rod("column", sw, (0.36, dy - 0.05, s["belt"] - 0.1), 0.025, M["black"])
    for sx in (-1, 1):
        box("cush%d" % sx, (0.5, 0.5, 0.14), (sx * 0.36, -0.12, 0.42), M["seat"], bevel=0.04)
        box("back%d" % sx, (0.5, 0.12, 0.62), (sx * 0.36, -0.42, 0.75), M["seat"], rot=(math.radians(-12), 0, 0), bevel=0.04)
        box("head%d" % sx, (0.26, 0.1, 0.16), (sx * 0.36, -0.5, 1.14), M["seat"], bevel=0.03)
    rbz = s["rb"] + 0.45
    if rbz < -0.75:
        box("rbench", (W - 0.3, 0.45, 0.14), (0, rbz, 0.44), M["seat"], bevel=0.04)
        box("rback", (W - 0.3, 0.12, 0.5), (0, rbz - 0.25, 0.72), M["seat"], rot=(math.radians(-12), 0, 0), bevel=0.04)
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
             head=mat("head", (1.0, 0.97, 0.88), 0.2, 0.0, 2.0), tail=mat("tail", (0.75, 0.04, 0.04), 0.3, 0.0, 1.2),
             amber=mat("amber", (1.0, 0.55, 0.05), 0.3, 0.0, 0.8), plate=mat("plate", (0.92, 0.92, 0.88), 0.5),
             dial=mat("dial", (0.85, 0.85, 0.8), 0.4))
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
        g = bpy.context.object; g.name = name + "_guard"; g.data.materials.append(M["chrome"] if name == "front" else M["paint"])
        g.scale = (1.6, 1, 1)
        bm = bmesh.new(); bm.from_mesh(g.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x > -0.02], context="VERTS")     # keep the upper half (local +x points down after the turn)
        bm.to_mesh(g.data); bm.free()
    # fork and handlebar
    for sx in (-1, 1):
        rod("fork%d" % sx, (sx * 0.06, 0.64, r), (sx * 0.06, 0.5, 0.92), 0.018, M["chrome"])
    rod("bar", (-0.34, 0.47, 1.0), (0.34, 0.47, 1.0), 0.013, M["chrome"])
    for sx in (-1, 1):
        rod("grip%d" % sx, (sx * 0.26, 0.47, 1.0), (sx * 0.36, 0.47, 1.0), 0.02, M["black"])
        box("mirror%d" % sx, (0.08, 0.02, 0.05), (sx * 0.28, 0.44, 1.2), M["chrome"])
        rod("mstem%d" % sx, (sx * 0.24, 0.46, 1.0), (sx * 0.28, 0.44, 1.18), 0.006, M["chrome"], 4)
    # CD-70 front: round chrome headlight shell, speedo on top, rubber fork gaiters
    cyl("headlight", 0.09, 0.12, (0, 0.6, 0.88), M["chrome"], axis="Y", verts=20, bevel=0.02)
    cyl("lens", 0.075, 0.02, (0, 0.665, 0.88), M["head"], axis="Y", verts=20)
    cyl("speedo", 0.05, 0.05, (0, 0.52, 1.02), M["black"], axis="Z", verts=14)
    cyl("speedo_face", 0.042, 0.005, (0, 0.52, 1.047), M["dial"], axis="Z", verts=14)
    for sx in (-1, 1):
        rod("gaiter%d" % sx, (sx * 0.06, 0.6, 0.55), (sx * 0.06, 0.56, 0.68), 0.026, M["black"], 10)
        box("ind%d" % sx, (0.05, 0.04, 0.035), (sx * 0.13, 0.6, 0.86), M["amber"])
        # leg guard: a chrome hoop in front of the engine
        rod("guard_up%d" % sx, (sx * 0.08, 0.36, 0.62), (sx * 0.2, 0.38, 0.44), 0.012, M["chrome"])
        rod("guard_dn%d" % sx, (sx * 0.2, 0.38, 0.44), (sx * 0.12, 0.2, 0.24), 0.012, M["chrome"])
        # foot pegs (rider) and pillion pegs
        rod("peg%d" % sx, (sx * 0.1, -0.02, 0.28), (sx * 0.22, -0.02, 0.28), 0.014, M["black"], 6)
        rod("ppeg%d" % sx, (sx * 0.1, -0.42, 0.36), (sx * 0.2, -0.42, 0.36), 0.012, M["black"], 6)
        # tank knee pads, the CD's chrome badge strip
        box("knee%d" % sx, (0.012, 0.16, 0.07), (sx * 0.125, 0.12, 0.8), M["black"], bevel=0.005)
        box("badge%d" % sx, (0.008, 0.12, 0.025), (sx * 0.135, 0.28, 0.84), M["chrome"])
    # the frame: the backbone down to the engine
    rod("down", (0, 0.5, 0.92), (0, 0.2, 0.42), 0.03, M["paint"])
    rod("back", (0, 0.12, 0.44), (0, -0.55, 0.74), 0.025, M["black"])
    for sx in (-1, 1):
        rod("swing%d" % sx, (sx * 0.08, 0.0, 0.36), (sx * 0.08, -0.64, r), 0.02, M["black"])
        rod("shock%d" % sx, (sx * 0.1, -0.5, 0.36), (sx * 0.1, -0.38, 0.76), 0.022, M["chrome"], 10)
        rod("spring%d" % sx, (sx * 0.1, -0.48, 0.42), (sx * 0.1, -0.41, 0.68), 0.03, M["black"], 10)
    # long flat-topped teardrop tank
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1, location=(0, 0.2, 0.8))
    tank = bpy.context.object; tank.name = "tank"; tank.scale = (0.13, 0.3, 0.11); tank.data.materials.append(M["paint"])
    bm = bmesh.new(); bm.from_mesh(tank.data)
    for v in bm.verts:
        if v.co.z > 0.55: v.co.z = 0.55 + (v.co.z - 0.55) * 0.35       # flatter on top
        if v.co.y < 0: v.co.z += v.co.y * 0.25                           # dips towards the seat
    bm.to_mesh(tank.data); bm.free()
    cyl("cap", 0.03, 0.02, (0, 0.24, 0.87), M["chrome"], axis="Z", verts=12)
    # long flat seat with a chrome trim strip
    box("seat", (0.24, 0.7, 0.09), (0, -0.26, 0.8), M["seat"], bevel=0.035)
    box("seat_trim", (0.245, 0.7, 0.015), (0, -0.26, 0.755), M["chrome"])
    box("sidecover", (0.24, 0.24, 0.17), (0, -0.12, 0.6), M["paint"], bevel=0.04)
    # engine: crankcase, the forward-leaning finned cylinder, the kickstart
    box("engine", (0.24, 0.3, 0.2), (0, 0.08, 0.32), M["engine"], bevel=0.04)
    for k in range(5):
        box("fin%d" % k, (0.2, 0.14, 0.012), (0, 0.27, 0.36 + k * 0.03), M["engine"], rot=(math.radians(-50), 0, 0))
    cyl("clutch", 0.09, 0.03, (-0.13, 0.06, 0.32), M["chrome"], axis="X", verts=16)
    rod("kick", (0.14, -0.06, 0.38), (0.16, -0.22, 0.28), 0.01, M["chrome"], 6)
    # chain case along the left swing arm
    box("chain", (0.04, 0.6, 0.1), (-0.12, -0.33, 0.32), M["black"], rot=(math.radians(-6), 0, 0), bevel=0.02)
    # exhaust: header down under the engine, a long chrome silencer with its heat shield
    rod("header", (0.04, 0.28, 0.3), (0.12, 0.05, 0.2), 0.022, M["chrome"], 10)
    rod("exhaust", (0.12, 0.05, 0.2), (0.14, -0.72, 0.34), 0.038, M["chrome"], 14)
    box("shield", (0.012, 0.28, 0.07), (0.18, -0.25, 0.27), M["black"], rot=(math.radians(-10), 0, 0))
    # rear: chrome carrier, tail light, number plate
    box("taillight", (0.1, 0.06, 0.06), (0, -0.7, 0.72), M["tail"], bevel=0.01)
    box("plate", (0.18, 0.01, 0.1), (0, -0.74, 0.62), M["plate"])
    for sx in (-1, 1):
        rod("rack%d" % sx, (sx * 0.1, -0.45, 0.88), (sx * 0.1, -0.78, 0.88), 0.01, M["chrome"], 6)
        rod("grab%d" % sx, (sx * 0.12, -0.28, 0.84), (sx * 0.12, -0.62, 0.86), 0.012, M["chrome"], 6)
    for y in (-0.5, -0.64, -0.78): rod("rackx%s" % y, (-0.1, y, 0.88), (0.1, y, 0.88), 0.008, M["chrome"], 4)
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


def joint(name, loc, r, material):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=8, radius=r, location=loc)
    o = bpy.context.object; o.name = name; o.data.materials.append(material)
    return o


def limb(name, p, q, r, material):
    """A capsule from p to q: a rod with round ends."""
    rod(name, p, q, r, material, 10)
    joint(name + "_a", p, r, material); joint(name + "_b", q, r, material)


def person(tag, M, hip, grip, foot, lean=0.15, helmet=True):
    """A seated rider: hips at `hip` (x=0), hands on grips at (+-gx, gy, gz), feet at (+-fx, fy, fz).
    Front is +Y. Materials: shirt (recoloured per rider), pants, skin, hair, helmet."""
    hx, hy, hz = hip
    # pelvis and thighs forward to the knees, shins down to the feet
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=1, location=(0, hy, hz + 0.06))
    pv = bpy.context.object; pv.name = tag + "pelvis"; pv.scale = (0.17, 0.13, 0.1); pv.data.materials.append(M["pants"])
    for sx in (-1, 1):
        knee = (sx * 0.15, hy + 0.42, hz + 0.08)
        limb(tag + "thigh%d" % sx, (sx * 0.1, hy, hz + 0.05), knee, 0.075, M["pants"])
        f = (sx * foot[0], foot[1], foot[2])
        limb(tag + "shin%d" % sx, knee, (f[0], f[1], f[2] + 0.06), 0.06, M["pants"])
        box(tag + "shoe%d" % sx, (0.1, 0.24, 0.08), (f[0], f[1] + 0.05, f[2] + 0.04), M["shoe"], bevel=0.03)
    # torso leaning forward
    top = (0, hy + lean, hz + 0.56)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=10, radius=1, location=(0, hy + lean * 0.5, hz + 0.33))
    t = bpy.context.object; t.name = tag + "torso"; t.scale = (0.2, 0.13, 0.3)
    t.rotation_euler = (-math.atan2(lean, 0.56), 0, 0); t.data.materials.append(M["shirt"])
    joint(tag + "chest", (0, hy + lean * 0.8, hz + 0.47), 0.15, M["shirt"]).scale = (1.3, 0.85, 0.75)
    limb(tag + "neck", (0, top[1], top[2]), (0, top[1] + 0.02, top[2] + 0.1), 0.05, M["skin"])
    head = (0, top[1] + 0.04, top[2] + 0.22)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=10, radius=1, location=head)
    h = bpy.context.object; h.name = tag + "head"; h.scale = (0.095, 0.11, 0.12); h.data.materials.append(M["skin"])
    joint(tag + "nose", (0, head[1] + 0.105, head[2] - 0.01), 0.018, M["skin"])
    if helmet:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=10, radius=1, location=(0, head[1] - 0.01, head[2] + 0.03))
        hm = bpy.context.object; hm.name = tag + "helmet"; hm.scale = (0.135, 0.15, 0.14); hm.data.materials.append(M["helmet"])
        bm = bmesh.new(); bm.from_mesh(hm.data)     # open the face: cut the front lower quarter
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > 0.25 and v.co.z < 0.35], context="VERTS")
        bm.to_mesh(hm.data); bm.free()
    else:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=10, radius=1, location=(0, head[1] - 0.015, head[2] + 0.035))
        hr = bpy.context.object; hr.name = tag + "hair"; hr.scale = (0.1, 0.112, 0.1); hr.data.materials.append(M["hair"])
        bm = bmesh.new(); bm.from_mesh(hr.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.1 or (v.co.y > 0.55 and v.co.z < 0.6)], context="VERTS")
        bm.to_mesh(hr.data); bm.free()
        box(tag + "moustache", (0.07, 0.015, 0.018), (0, head[1] + 0.1, head[2] - 0.045), M["hair"])
    # arms from the shoulders to the grips
    for sx in (-1, 1):
        sh = (sx * 0.2, top[1] - 0.02, top[2] - 0.05)
        g = (sx * grip[0], grip[1], grip[2])
        el = (sx * (grip[0] + 0.08), (sh[1] + g[1]) / 2 - 0.02, (sh[2] + g[2]) / 2 - 0.08)
        limb(tag + "upper%d" % sx, sh, el, 0.055, M["shirt"])
        limb(tag + "fore%d" % sx, el, g, 0.045, M["skin"])
        joint(tag + "hand%d" % sx, g, 0.05, M["skin"])


def people_mats():
    return dict(shirt=mat("shirt", (0.3, 0.35, 0.45), 0.8), pants=mat("pants", (0.12, 0.12, 0.15), 0.85),
                skin=mat("skin", (0.55, 0.36, 0.25), 0.6), hair=mat("hair", (0.04, 0.035, 0.03), 0.7),
                shoe=mat("shoe", (0.08, 0.06, 0.05), 0.6), helmet=mat("helmet", (0.9, 0.85, 0.2), 0.25, 0.1),
                visor=mat("visor", (0.05, 0.06, 0.08), 0.1, 0.4))


def rider():
    """The bike's rider on his own (parked bikes have none), on the CD-70 (import_sketchfab.py): seat at
    y -0.3 z 0.8, grips at y 0.25 z 1.12."""
    clear()
    person("r_", people_mats(), hip=(0, -0.3, 0.86), grip=(0.33, 0.25, 1.12), foot=(0.18, -0.05, 0.3), lean=0.2)
    export("rider")


def rick_driver():
    """The rickshaw's driver on his own (import_sketchfab.py's rickshaw has none), far off in place of
    the real one: seat at y 0.2 z 0.68, handlebar y 0.55 z 1.02."""
    clear()
    P = people_mats()
    P["shirt"] = mat("shirt", (0.75, 0.72, 0.62), 0.8); P["pants"] = mat("pants", (0.75, 0.72, 0.62), 0.85)
    person("d_", P, hip=(0, 0.2, 0.74), grip=(0.28, 0.55, 1.02), foot=(0.15, 0.62, 0.3), lean=0.08, helmet=False)
    export("rick_driver")


def rickshaw():
    """A Pakistani CNG auto-rickshaw: one front wheel under a rounded nose, a windscreen, a black
    canvas canopy on posts, a rear bench for three, two rear wheels; its driver in front."""
    clear()
    M = dict(paint=mat("paint", (0.12, 0.5, 0.22), 0.35, 0.2), trim=mat("trim", (0.95, 0.8, 0.12), 0.35, 0.2),
             roof=mat("roof", (0.03, 0.03, 0.035), 0.85), black=mat("black", (0.03, 0.03, 0.035), 0.6),
             chrome=mat("chrome", (0.78, 0.79, 0.8), 0.15, 0.95), tyre=mat("tyre", (0.02, 0.02, 0.02), 0.9),
             dark_alloy=mat("dark_alloy", (0.25, 0.25, 0.27), 0.4, 0.8), glass=mat("glass", (0.12, 0.16, 0.2), 0.05, 0.3),
             seat=mat("seat", (0.35, 0.06, 0.06), 0.7), floor=mat("floor", (0.15, 0.15, 0.16), 0.8),
             head=mat("head", (1.0, 0.97, 0.88), 0.2, 0.0, 2.0), tail=mat("tail", (0.75, 0.04, 0.04), 0.3, 0.0, 1.2),
             plate=mat("plate", (0.95, 0.95, 0.92), 0.4))
    W = 0.66
    # rear tub: low side panels and the back, full width; its floor
    tub = prism("tub", [(-1.32, 0.4), (-0.05, 0.4), (-0.05, 0.78), (-0.35, 0.86), (-1.25, 0.95), (-1.34, 0.9)], -W, W, M["paint"])
    tm = tub.modifiers.new("b", "BEVEL"); tm.width = 0.04; tm.segments = 3
    box("tub_hollow", (1.2, 1.15, 0.5), (0, -0.7, 0.92), M["floor"])          # dark inside, seen from above
    box("stripe_l", (0.012, 1.3, 0.06), (-W - 0.005, -0.7, 0.7), M["trim"])
    box("stripe_r", (0.012, 1.3, 0.06), (W + 0.005, -0.7, 0.7), M["trim"])
    box("back_band", (1.3, 0.012, 0.06), (0, -1.345, 0.7), M["trim"])
    # front: a nose that narrows to the front wheel, up to the windscreen
    # (it stops in front of the driver's seat: the driver sits behind it, feet on the floor under it)
    nose = prism("nose", [(-0.08, 0.42), (0.95, 0.42), (1.18, 0.62), (1.16, 0.9), (0.95, 1.08), (0.6, 1.12), (0.34, 1.06),
                          (0.34, 0.56), (-0.08, 0.56)], -0.5, 0.5, M["paint"])
    for v in nose.data.vertices:          # taper towards the front
        f = max(0.0, min(1.0, (v.co.y - 0.2) / 0.98))
        v.co.x *= 1.0 - 0.45 * f
    nm = nose.modifiers.new("b", "BEVEL"); nm.width = 0.06; nm.segments = 3
    box("nose_stripe", (0.6, 0.012, 0.05), (0, 1.17, 0.78), M["trim"], rot=(0, 0, 0))
    hl = cyl("headlight", 0.075, 0.06, (0, 1.17, 0.95), M["chrome"], axis="Y", verts=16)
    cyl("lens", 0.062, 0.02, (0, 1.2, 0.95), M["head"], axis="Y", verts=16)
    for sx in (-1, 1):
        box("ind%d" % sx, (0.06, 0.03, 0.04), (sx * 0.22, 1.12, 0.98), M["trim"])
    box("plate_f", (0.32, 0.01, 0.1), (0, 1.185, 0.6), M["plate"])
    # windscreen and its frame, the roof over the driver
    box("screen", (0.98, 0.025, 0.62), (0, 0.6, 1.43), M["glass"], rot=(math.radians(-14), 0, 0))
    box("screen_top", (1.02, 0.05, 0.05), (0, 0.55, 1.77), M["black"])
    rod("wiper", (0.05, 0.69, 1.14), (-0.25, 0.65, 1.4), 0.008, M["black"], 4)
    # canopy: a shallow arched canvas roof from the windscreen to the back
    prof = []
    for i in range(13):
        x = -0.72 + i * 0.12
        prof.append((x, 1.8 + 0.1 * (1 - (x / 0.72) ** 2)))
    inner = [(x, z - 0.035) for x, z in reversed(prof)]
    can = prism("canopy", [(x, z) for x, z in prof] + inner, -0.62, 1.42, M["roof"])
    can.rotation_euler = (0, 0, -math.pi / 2)
    bpy.ops.object.select_all(action="DESELECT"); can.select_set(True); bpy.context.view_layer.objects.active = can
    bpy.ops.object.transform_apply(rotation=True)
    can.location.y -= 0.0
    # its canvas back and the valance strips along the sides
    box("canvas_back", (1.38, 0.03, 0.88), (0, -1.38, 1.36), M["roof"])
    box("rear_window", (0.6, 0.035, 0.18), (0, -1.38, 1.55), M["glass"])
    for sx in (-1, 1):
        box("valance%d" % sx, (0.02, 2.0, 0.1), (sx * 0.71, -0.4, 1.75), M["roof"])
        box("rear_side%d" % sx, (0.025, 0.42, 0.85), (sx * 0.695, -1.15, 1.36), M["roof"])
        # posts: behind the windscreen, mid, and at the back
        for y in (0.5, -0.1, -1.3):
            rod("post%d_%s" % (sx, y), (sx * 0.64, y, 0.85 if y < 0 else 1.05), (sx * 0.66, y, 1.8), 0.018, M["chrome"])
        rod("grab%d" % sx, (sx * 0.64, -0.1, 1.35), (sx * 0.64, -1.0, 1.35), 0.012, M["chrome"])
    # driver's seat, the rear bench and backrest
    box("dseat", (0.42, 0.32, 0.1), (0, 0.12, 0.86), M["seat"], bevel=0.03)
    box("dseat_base", (0.34, 0.26, 0.26), (0, 0.1, 0.68), M["black"], bevel=0.02)
    box("bench", (1.18, 0.42, 0.14), (0, -0.92, 0.88), M["seat"], bevel=0.04)
    box("backrest", (1.18, 0.1, 0.42), (0, -1.22, 1.15), M["seat"], bevel=0.04, rot=(math.radians(-8), 0, 0))
    # handlebar from a column behind the screen
    rod("column", (0, 0.68, 0.95), (0, 0.55, 1.12), 0.025, M["black"])
    rod("bar", (-0.34, 0.5, 1.12), (0.34, 0.5, 1.12), 0.015, M["chrome"])
    for sx in (-1, 1):
        rod("grip%d" % sx, (sx * 0.26, 0.5, 1.12), (sx * 0.36, 0.5, 1.12), 0.022, M["black"])
        box("mirror%d" % sx, (0.1, 0.02, 0.07), (sx * 0.62, 0.62, 1.45), M["chrome"])
        rod("mstem%d" % sx, (sx * 0.5, 0.6, 1.2), (sx * 0.6, 0.62, 1.42), 0.008, M["black"], 4)
    # wheels: one at the front under a mudguard, two at the back
    r = 0.24
    wheel("fw", 0, 1.0, r, M, 1)
    bpy.ops.mesh.primitive_torus_add(major_radius=r + 0.05, minor_radius=0.04, major_segments=24, minor_segments=4,
                                     location=(0, 1.0, r), rotation=(0, math.pi / 2, 0))
    g = bpy.context.object; g.name = "guard"; g.data.materials.append(M["black"])
    bm = bmesh.new(); bm.from_mesh(g.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x > -0.02], context="VERTS")
    bm.to_mesh(g.data); bm.free()
    for sx in (-1, 1):
        wheel("rw%d" % sx, sx * 0.6, -0.85, r, M, sx)
        box("arch%d" % sx, (0.24, 0.62, 0.05), (sx * 0.6, -0.85, 0.56), M["black"], bevel=0.02)
        box("tail%d" % sx, (0.1, 0.02, 0.12), (sx * 0.5, -1.36, 0.62), M["tail"])
    box("plate_r", (0.36, 0.01, 0.12), (0, -1.355, 0.55), M["plate"])
    box("bumper", (1.2, 0.06, 0.06), (0, -1.38, 0.43), M["chrome"])
    cyl("spare", 0.2, 0.12, (0, -1.47, 0.85), M["tyre"], axis="Y", verts=20)
    cyl("spare_rim", 0.12, 0.13, (0, -1.47, 0.85), M["dark_alloy"], axis="Y", verts=16)
    # the driver, in a shalwar kameez, no helmet
    P = people_mats(); P["shirt"] = mat("kameez", (0.85, 0.83, 0.78), 0.8); P["pants"] = P["shirt"]
    person("d_", P, hip=(0, 0.12, 0.84), grip=(0.31, 0.5, 1.12), foot=(0.16, 0.6, 0.44), lean=0.08, helmet=False)
    export("rickshaw")


def heli():
    """A light civilian helicopter (JetRanger-like): an egg-shaped cabin with a glass nose, the engine
    on top, a tapering tail boom with fin and stabiliser, skids. The rotors are added in the game, so
    they can spin. Front +Y; the main rotor's hub is at z 2.5, the tail rotor's at (0.16, -5.6, 1.95)."""
    clear()
    M = dict(paint=mat("paint", (0.93, 0.93, 0.92), 0.3, 0.2), trim=mat("trim", (0.05, 0.35, 0.62), 0.3, 0.2),
             glass=mat("glass", (0.1, 0.14, 0.18), 0.05, 0.4), black=mat("black", (0.03, 0.03, 0.035), 0.6),
             chrome=mat("chrome", (0.7, 0.71, 0.72), 0.2, 0.9), seat=mat("seat", (0.12, 0.1, 0.09), 0.7),
             tail=mat("tail", (0.8, 0.05, 0.05), 0.3, 0.0, 1.5), nav=mat("nav", (0.1, 0.9, 0.2), 0.3, 0.0, 1.5))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1, location=(0, 0.1, 1.2))
    b = bpy.context.object; b.name = "cabin"; b.scale = (0.74, 1.55, 0.74); b.data.materials.append(M["paint"])
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1, location=(0, 0.62, 1.4))
    g = bpy.context.object; g.name = "canopy"; g.scale = (0.7, 1.1, 0.64); g.data.materials.append(M["glass"])
    bm = bmesh.new(); bm.from_mesh(g.data)      # glass only on the front and the upper sides
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y < -0.35 or v.co.z < -0.45], context="VERTS")
    bm.to_mesh(g.data); bm.free()
    for sx in (-1, 1):     # side windows in the doors behind
        box("win%d" % sx, (0.02, 0.62, 0.36), (sx * 0.715, -0.35, 1.42), M["glass"])
        box("stripe%d" % sx, (0.02, 2.2, 0.1), (sx * 0.735, -0.1, 1.05), M["trim"])
    box("belly", (1.0, 2.0, 0.2), (0, -0.05, 0.62), M["paint"], bevel=0.08)
    # engine, exhaust and the mast
    box("engine", (0.62, 1.5, 0.42), (0, -0.55, 1.98), M["paint"], bevel=0.12)
    box("intake", (0.5, 0.05, 0.2), (0, 0.2, 2.05), M["black"])
    cyl("exhaust", 0.09, 0.3, (0, -1.32, 2.0), M["black"], axis="Y", verts=12)
    cyl("mast", 0.07, 0.38, (0, -0.25, 2.3), M["chrome"], axis="Z", verts=12)
    cyl("hub", 0.16, 0.12, (0, -0.25, 2.5), M["black"], axis="Z", verts=16)
    # tail boom: a cone from the cabin back to the fin
    bpy.ops.mesh.primitive_cone_add(vertices=20, radius1=0.3, radius2=0.1, depth=4.6, location=(0, -3.3, 1.62),
                                    rotation=(math.pi / 2 + 0.045, 0, 0))
    t = bpy.context.object; t.name = "boom"; t.data.materials.append(M["paint"])
    box("boom_stripe", (0.02, 3.8, 0.07), (0.2, -3.0, 1.6), M["trim"], rot=(0.045, 0, 0))
    box("fin", (0.06, 0.55, 1.0), (0, -5.5, 2.05), M["trim"], rot=(-0.35, 0, 0), bevel=0.02)
    box("fin_low", (0.06, 0.4, 0.45), (0, -5.55, 1.45), M["trim"], rot=(0.35, 0, 0), bevel=0.02)
    box("stab", (1.5, 0.38, 0.05), (0, -4.6, 1.72), M["paint"], bevel=0.015)
    for sx in (-1, 1): box("stab_end%d" % sx, (0.04, 0.32, 0.26), (sx * 0.75, -4.6, 1.78), M["trim"])
    cyl("tr_hub", 0.06, 0.12, (0.1, -5.6, 1.95), M["black"], axis="X", verts=10)
    joint("beacon", (0, -1.15, 2.22), 0.05, M["tail"])
    joint("nav_r", (0.75, -4.6, 1.75), 0.03, M["nav"])
    joint("nav_l", (-0.75, -4.6, 1.75), 0.03, M["tail"])
    # skids and their struts
    for sx in (-1, 1):
        rod("skid%d" % sx, (sx * 0.88, -1.35, 0.06), (sx * 0.88, 1.35, 0.06), 0.045, M["chrome"], 10)
        rod("skid_tip%d" % sx, (sx * 0.88, 1.35, 0.06), (sx * 0.88, 1.6, 0.22), 0.045, M["chrome"], 10)
        for y in (0.85, -0.75):
            rod("strut%d_%s" % (sx, y), (sx * 0.88, y, 0.06), (sx * 0.42, y, 0.66), 0.04, M["chrome"], 8)
    for y in (0.85, -0.75): rod("cross%s" % y, (-0.42, y, 0.66), (0.42, y, 0.66), 0.04, M["chrome"], 8)
    # inside: two seats in front, a bench behind, the controls
    for sx in (-1, 1): box("seat%d" % sx, (0.42, 0.45, 0.12), (sx * 0.3, 0.55, 0.85), M["seat"], bevel=0.03)
    box("bench", (1.1, 0.45, 0.12), (0, -0.4, 0.85), M["seat"], bevel=0.03)
    box("panel", (0.8, 0.18, 0.22), (0, 1.05, 1.1), M["black"], rot=(0.5, 0, 0))
    rod("cyclic", (0.3, 0.95, 0.72), (0.3, 1.05, 1.15), 0.015, M["black"], 6)
    export("heli")


ONLY = os.environ.get("ONLY", "")
if ONLY:
    for name in ONLY.split(","):
        if name in STYLES: car(name)
        else: globals()[name]()
else:
    for st in STYLES: car(st)
    bike(); rider(); rickshaw(); heli()
