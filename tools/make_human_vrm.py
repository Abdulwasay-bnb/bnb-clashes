# Build a semi-realistic office person (MakeHuman body via MPFB) and export it as VRM 1.0, shaped like
# the VRoid bases the office already uses: same material names (Body_00_SKIN, Hair, Tops, Bottoms, Shoes,
# EyeIris...), a VRM humanoid bone map, and a T-pose rest (the Mixamo clips assume one).
#
#   blender -b -P tools/make_human_vrm.py -- male   characters/_base/real_male.vrm
#   blender -b -P tools/make_human_vrm.py -- female characters/_base/real_female.vrm
#
# Needs Blender 5.x with the MPFB 2 and VRM add-ons, and the MakeHuman system assets (CC0) installed in
# MPFB's user data folder. All MakeHuman assets used here are CC0.
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.locationservice import LocationService

argv = sys.argv[sys.argv.index("--") + 1:]
SEX, OUT = argv[0], os.path.abspath(argv[1])
FEMALE = SEX == "female"
DATA = LocationService.get_user_data()

LOOK = {
    # South Asian look: mostly "asian" + some "caucasian" in MakeHuman's macro space
    "male": dict(macro={"gender": 1.0, "age": 0.5, "muscle": 0.55, "weight": 0.5, "proportions": 0.6, "height": 0.55,
                        "cupsize": 0.5, "firmness": 0.5, "race": {"asian": 0.45, "caucasian": 0.45, "african": 0.1}},
                 skin="young_asian_male", hair="short02", brows="eyebrow001", shoes="shoes02"),
    "female": dict(macro={"gender": 0.0, "age": 0.48, "muscle": 0.45, "weight": 0.48, "proportions": 0.6, "height": 0.45,
                          "cupsize": 0.5, "firmness": 0.6, "race": {"asian": 0.45, "caucasian": 0.45, "african": 0.1}},
                   skin="young_asian_female", hair="long01", brows="eyebrow010", shoes="shoes03"),
}[SEX]


def path(*p):
    return os.path.join(DATA, *p)


def first(folder, ext):
    for f in sorted(os.listdir(folder)):
        if f.endswith(ext):
            return os.path.join(folder, f)
    raise FileNotFoundError(f"no {ext} in {folder}")


for o in list(bpy.data.objects):   # start from an empty scene (keeps the add-ons loaded)
    bpy.data.objects.remove(o)
import addon_utils
addon_utils.enable("bl_ext.user_default.vrm", default_set=True)
import bmesh

ctx = bpy.context

# haircuts in the file; the game shows the one matching a person's hair style (vrm_rig.gd REAL_HAIR)
HAIRS = {"male": ["short02", "short01", "short03", "short04", "afro01", "long01", "ponytail01"],
         "female": ["long01", "ponytail01", "braid01", "bob01", "bob02", "short02", "afro01"]}[SEX]
# outfits in the file: MakeHuman suits (CC0), each "Wear_<id>_Tops/Bottoms"; plus a shalwar kameez made here
# ("kurta" for men, "kameez" for women) and, for women, a hijab. The game shows one outfit and
# hides the body pieces under it ("BodyHide_<ids>"), see vrm_rig.gd _real_variety.
WEAR = {"male": {"shirt": "male_casualsuit03", "tee": "male_casualsuit06", "jacket": "male_casualsuit05", "suit": "male_elegantsuit01"},
        "female": {"tee": "female_casualsuit01", "blouse": "female_elegantsuit01"}}[SEX]
KAMEEZ = "kameez" if FEMALE else "kurta"
TEES = ["tee"]                     # printed logos removed from these
PLAIN = ["shirt", "blouse"]        # woven stripes smoothed out of these (plain cloth, the game colours it)
# body shapes, as blend shapes on every mesh: MakeHuman's macros moved from the base look
SHAPES = {"slim": {"weight": 0.18, "muscle": 0.4}, "heavy": {"weight": 0.92, "muscle": 0.5},
          "muscular": {"weight": 0.55, "muscle": 0.95}}


def bake_shape(o):
    """MakeHuman's body sliders are shape keys: keep their mix as the plain mesh."""
    keys = o.data.shape_keys
    if not keys:
        return
    tmp = o.shape_key_add(name="__mix", from_mix=True)
    co = [d.co.copy() for d in tmp.data]
    o.shape_key_clear()
    for v, c in zip(o.data.vertices, co):
        v.co = c


def apply_mod(o, m):
    with ctx.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.object.modifier_apply(modifier=m.name)


def build(macro, skin=True):
    """A MakeHuman person in a T-pose with everything baked into plain meshes: {role: object}, rig."""
    body = HumanService.create_human(macro_detail_dict=macro, detailed_helpers=True, extra_vertex_groups=True)
    rig = HumanService.add_builtin_rig(body, "mixamo")
    if skin:
        HumanService.set_character_skin(first(path("skins", LOOK["skin"]), ".mhmat"), body, skin_type="GAMEENGINE")

    def add(kind, folder, name=None):
        f = first(path(kind, folder), ".mhclo")
        return HumanService.add_mhclo_asset(f, body, asset_type=name or kind.capitalize(), subdiv_levels=0, material_type="MAKESKIN")

    parts = {"body": body, "eyes": add("eyes", "low-poly", "Eyes"), "brows": add("eyebrows", LOOK["brows"], "Eyebrows"),
             "lashes": add("eyelashes", "eyelashes01", "Eyelashes")}
    for h in HAIRS:
        parts["hair:" + h] = add("hair", h, "Hair")
    for wid, asset in WEAR.items():
        parts["wear:" + wid] = add("clothes", asset, "Clothes")
    parts["shoes"] = add("clothes", LOOK["shoes"], "Clothes")
    outfit_masks = {"Delete." + a for a in WEAR.values()}
    for o in parts.values():
        bake_shape(o)
        # masks (helpers, body hidden under the shoes) and the like become real geometry; the armature stays.
        # The outfits' masks don't: the body stays whole and is split by outfit later.
        for m in list(o.modifiers):
            if m.type == "MASK" and m.vertex_group in outfit_masks:
                o.modifiers.remove(m)
            elif m.type != "ARMATURE":
                apply_mod(o, m)
    # T-pose: arms, forearms and hands straight out to the sides (Blender: the person faces -Y, their left is +X)
    ctx.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    for side, sgn in (("Left", 1), ("Right", -1)):
        for part in ("Arm", "ForeArm", "Hand"):
            pb = rig.pose.bones[f"mixamorig:{side}{part}"]
            ctx.view_layer.update()
            cur = pb.matrix.to_3x3() @ Vector((0, 1, 0))
            rot = cur.rotation_difference(Vector((sgn, 0, 0))).to_matrix().to_4x4()
            t = pb.matrix.to_translation()
            pb.matrix = Matrix.Translation(t) @ rot @ Matrix.Translation(-t) @ pb.matrix
    ctx.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in parts.values():
        for m in list(o.modifiers):
            if m.type == "ARMATURE":
                apply_mod(o, m)
    return parts, rig


# the body shapes first: build each, keep its vertex positions, throw it away
shape_co = {}
for sname, change in SHAPES.items():
    macro = dict(LOOK["macro"]); macro.update(change)
    vparts, vrig = build(macro, skin=False)
    shape_co[sname] = {role: [v.co.copy() for v in o.data.vertices] for role, o in vparts.items()}
    for o in list(vparts.values()) + [vrig]:
        bpy.data.objects.remove(o, do_unlink=True)
    for o in [o for o in bpy.data.objects]:     # anything else the variant left behind (helpers)
        bpy.data.objects.remove(o, do_unlink=True)

parts, rig = build(LOOK["macro"])
body, eyes, brows, lashes, shoes = (parts[k] for k in ("body", "eyes", "brows", "lashes", "shoes"))
wear = {k[5:]: o for k, o in parts.items() if k.startswith("wear:")}
hairs = {k[5:]: o for k, o in parts.items() if k.startswith("hair:")}
meshes = list(parts.values())
ctx.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="POSE")
bpy.ops.pose.armature_apply(selected=False)
bpy.ops.object.mode_set(mode="OBJECT")
for o in meshes:
    o.parent = rig
    o.matrix_parent_inverse = rig.matrix_world.inverted()
    m = o.modifiers.new("Armature", "ARMATURE")
    m.object = rig
# the shapes as blend shapes (only where the vertex counts match: they should everywhere)
for role, o in parts.items():
    for sname, cos in shape_co.items():
        co = cos.get(role)
        if co is None or len(co) != len(o.data.vertices):
            print("shape", sname, "skipped on", role, None if co is None else len(co), len(o.data.vertices))
            continue
        if not o.data.shape_keys:
            o.shape_key_add(name="Basis", from_mix=False)
        k = o.shape_key_add(name="body_" + sname, from_mix=False)
        for d, c in zip(k.data, co):
            d.co = c


# ---------------------------------------------------------------- split parts the game colours separately
def partition(o, take, name):
    """Move the faces where take(face, bm) is true into a new object called name."""
    new = o.copy()
    new.data = o.data.copy()
    new.name = name
    ctx.collection.objects.link(new)
    for obj, keep in ((o, False), (new, True)):
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bm.faces.ensure_lookup_table()
        dl = bm.verts.layers.deform.active
        gone = [f for f in bm.faces if take(f, dl) != keep]
        bmesh.ops.delete(bm, geom=gone, context="FACES")
        bm.to_mesh(obj.data)
        bm.free()
    return new


# ---------------------------------------------------------------- the shalwar kameez and hijab
import numpy as np


def joint(name):
    return rig.matrix_world @ rig.data.bones["mixamorig:" + name].head_local


hips_z = joint("Hips").z
knee_z = joint("LeftLeg").z
ankle_z = joint("LeftFoot").z
neck_z = joint("Neck").z
chest_z = joint("Spine2").z
shoulder = joint("LeftArm")
wrist_x = abs(joint("LeftHand").x)
head_gi = body.vertex_groups["mixamorig:Head"].index
hv = [body.matrix_world @ v.co for v in body.data.vertices if any(g.group == head_gi and g.weight > 0.5 for g in v.groups)]
nose = min(hv, key=lambda c: c.y)                       # the nose tip sticks out furthest (the person faces -Y)
eyes_w = [eyes.matrix_world @ v.co for v in eyes.data.vertices]
eye_z = sum(c.z for c in eyes_w) / len(eyes_w)
head_mid_y = (min(c.y for c in hv) + max(c.y for c in hv)) / 2
mouth_z = nose.z - 0.045
print("joints: hips", round(hips_z, 3), "knee", round(knee_z, 3), "ankle", round(ankle_z, 3), "neck", round(neck_z, 3),
      "shoulder", tuple(round(x, 3) for x in shoulder), "wrist x", round(wrist_x, 3))


_hand_gi = {g.index for g in body.vertex_groups if "Hand" in g.name}
HANDS = {tuple(round(x, 4) for x in body.data.vertices[i].co) for i in range(len(body.data.vertices))
         if sum(g.weight for g in body.data.vertices[i].groups if g.group in _hand_gi) > 0.3}


def no_hand(c):
    return tuple(round(x, 4) for x in c) not in HANDS


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def shell(src, keep, name, lift, uv_scale=14.0, smooth=0):
    """A copy of the faces of src whose verts all pass keep(co), pushed out along the normals by lift
    (a number, or a function of the position), every shape key too, optionally smoothed like cloth,
    with a flat front-on UV."""
    o = src.copy(); o.data = src.data.copy(); o.name = name
    ctx.collection.objects.link(o)
    bm = bmesh.new(); bm.from_mesh(o.data)
    bm.normal_update()
    gone = [f for f in bm.faces if not all(keep(v.co) and no_hand(v.co) for v in f.verts)]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.normal_update()
    layers = list(bm.verts.layers.shape.values())
    for v in bm.verts:
        n = v.normal.copy()
        d = lift(v.co) if callable(lift) else lift
        v.co += n * d
        for layer in layers:
            v[layer] += n * d
    for _ in range(smooth):     # relax the inner points (cloth doesn't follow every dip of the body); edges stay put
        moves = {}
        for v in bm.verts:
            if v.is_boundary or not v.link_edges:
                continue
            avg = sum((e.other_vert(v).co for e in v.link_edges), Vector()) / len(v.link_edges)
            moves[v] = (avg - v.co) * 0.5
        for v, dv in moves.items():
            v.co += dv
            for layer in layers:
                v[layer] += dv
    for _ in range(smooth * 3):   # the cut edge follows the body's triangles: straighten it like a hem
        moves = {}
        for v in bm.verts:
            if not v.is_boundary:
                continue
            nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            if len(nb) == 2:
                moves[v] = ((nb[0].co + nb[1].co) / 2 - v.co) * 0.5
        for v, dv in moves.items():
            v.co += dv
            for layer in layers:
                v[layer] += dv
    uv = bm.loops.layers.uv.active or bm.loops.layers.uv.new()
    for f in bm.faces:
        for l in f.loops:
            l[uv].uv = (l.vert.co.x * uv_scale, l.vert.co.z * uv_scale)
    bm.to_mesh(o.data); bm.free()
    return o


def delete_group(name, pick):
    """A "Delete.<name>" vertex group on the body: what the garment covers (hidden while it's worn)."""
    g = body.vertex_groups.new(name="Delete." + name)
    g.add([v.index for v in body.data.vertices if pick(body.matrix_world @ v.co) and no_hand(v.co)], 1.0, "REPLACE")


def key_coords():
    """The body's vertex positions per shape key: {key name: [Vector]} ("Basis" first)."""
    return {k.name: [d.co.copy() for d in k.data] for k in body.data.shape_keys.key_blocks}


def section(cos, z, lo=0.012):
    pts = [c for c in cos if abs(c.z - z) < lo and abs(c.x) < 0.34 and no_hand(c) and c.z > 0]
    if not pts:
        return None
    return max(abs(c.x) for c in pts), (min(c.y for c in pts) + max(c.y for c in pts)) / 2, (max(c.y for c in pts) - min(c.y for c in pts)) / 2


def skirt(name, top_z, hem_z, rings=10, segs=48):
    """The kameez below the waist: rings round the hips and both legs, flaring towards the hem, following
    each body shape (a blend shape per shape key), weighted to the hips and, lower down, the legs. Each
    ring goes round everything of the body at its height (its convex outline), plus room."""
    zs = [top_z + (hem_z - top_z) * i / (rings - 1) for i in range(rings)]
    dirs = [(math.cos(math.tau * j / segs), math.sin(math.tau * j / segs)) for j in range(segs)]
    keys = key_coords()
    shapes = {}
    for kname, cos in keys.items():
        verts = []
        top = section(cos, top_z)
        cy = top[1]
        prev = [0.0] * segs
        for i, z in enumerate(zs):
            t = i / (rings - 1)
            pts = [c for c in cos if abs(c.z - z) < 0.015 and abs(c.x) < 0.34 and no_hand(c) and c.z > 0] or \
                  [c for c in cos if abs(c.z - top_z) < 0.015 and abs(c.x) < 0.34 and no_hand(c)]
            for j, (dx, dy) in enumerate(dirs):
                h = max(p.x * dx + (p.y - cy) * dy for p in pts)
                r = max(h + 0.016 + 0.055 * t, prev[j] * (1.0 + 0.02 * (i > 0)))
                prev[j] = r
                verts.append(Vector((dx * r, cy + dy * r, z)))
        shapes[kname] = verts
    me = bpy.data.meshes.new(name)
    base = shapes["Basis"]
    faces = []
    for i in range(rings - 1):
        for j in range(segs):
            a, b = i * segs + j, i * segs + (j + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    me.from_pydata([tuple(v) for v in base], [], faces)
    me.update()
    o = bpy.data.objects.new(name, me)
    ctx.collection.objects.link(o)
    uv = me.uv_layers.new()
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            j, i = vi % segs, vi // segs
            uv.data[li].uv = (j / segs * 4.0, base[vi].z * 6.0)
    o.shape_key_add(name="Basis", from_mix=False)
    for kname, verts in shapes.items():
        if kname == "Basis":
            continue
        k = o.shape_key_add(name=kname, from_mix=False)
        for d, c in zip(k.data, verts):
            d.co = c
    gh = o.vertex_groups.new(name="mixamorig:Hips")
    gl = o.vertex_groups.new(name="mixamorig:LeftUpLeg")
    gr = o.vertex_groups.new(name="mixamorig:RightUpLeg")
    for vi, c in enumerate(base):
        t = (vi // segs) / (rings - 1)
        rx = max(abs(base[(vi // segs) * segs + j].x) for j in range(0, segs, segs // 4))
        leg = 0.55 * t * min(1.0, abs(c.x) / max(rx, 0.01))
        gh.add([vi], 1.0 - leg, "REPLACE")
        (gl if c.x > 0 else gr).add([vi], leg, "REPLACE")
    return o


def join(objs, name):
    with ctx.temp_override(active_object=objs[0], selected_editable_objects=objs, selected_objects=objs):
        bpy.ops.object.join()
    objs[0].name = name
    return objs[0]


# ---- tubes: garments that hang from the body instead of hugging it. Each ring goes round everything of
# the body at its height (its convex outline from a centre), and never comes in again below a wider ring,
# so cloth falls straight from the bust, the hips or the knee the way real cloth does. Built for every
# body shape key, so it fits the slim, heavy and muscular builds too.
SPINE = [(n, joint(n).z) for n in ("Neck", "Spine2", "Spine1", "Spine", "Hips")]     # top down


def spine_weights(z):
    """Which spine bones carry a point at height z (above the hips)."""
    if z >= SPINE[0][1]:
        return {SPINE[0][0]: 1.0}
    for (a, za), (b, zb) in zip(SPINE, SPINE[1:]):
        if zb <= z <= za:
            t = (za - z) / max(za - zb, 1e-4)
            return {a: 1.0 - t, b: t}
    return {"Hips": 1.0}


def tube(name, zs, segs, sel, centre, radius, weights, cut=None, uv_u=4.0, uv_v=6.0, hem_lift=None):
    """Rings at heights zs round the body points sel(c, z) picks, about centre(pts) -> (cx, cy).
    radius(i, j, h, prev, z) -> the ring's radius in direction j (h: the body's extent that way, prev: the
    ring above's). weights(z, x) -> {bone: weight}. cut(i, j) -> leave that face out (slits)."""
    dirs = [(math.cos(math.tau * j / segs), math.sin(math.tau * j / segs)) for j in range(segs)]
    shapes = {}
    for kname, cos in key_coords().items():
        arr = np.array([tuple(c) for c in cos])
        ok = np.array([no_hand(c) for c in cos]) & (arr[:, 2] > 0)
        verts = []
        prev = None
        cx = cy = None
        for i, z in enumerate(zs):
            band = arr[ok & (np.abs(arr[:, 2] - z) < 0.014)]
            band = band[[sel(Vector(p), z) for p in band]] if len(band) else band
            if len(band) == 0:
                band = last
            last = band
            if cx is None or i == 0:
                cx, cy = centre(band)
            hs = [float(np.max((band[:, 0] - cx) * dx + (band[:, 1] - cy) * dy)) for dx, dy in dirs]
            rs = [radius(i, j, hs[j], None if prev is None else prev[j], z) for j in range(segs)]
            prev = rs
            t = i / max(len(zs) - 1, 1)
            verts += [Vector((cx + dx * r, cy + dy * r, z + (hem_lift(dx, dy, t) if hem_lift else 0.0))) for (dx, dy), r in zip(dirs, rs)]
        shapes[kname] = verts
    rings = len(zs)
    me = bpy.data.meshes.new(name)
    base = shapes["Basis"]
    faces = [(i * segs + j, i * segs + (j + 1) % segs, (i + 1) * segs + (j + 1) % segs, (i + 1) * segs + j)
             for i in range(rings - 1) for j in range(segs) if not (cut and cut(i, j))]
    me.from_pydata([tuple(v) for v in base], [], faces)
    me.update()
    o = bpy.data.objects.new(name, me)
    ctx.collection.objects.link(o)
    uv = me.uv_layers.new()
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            uv.data[li].uv = ((vi % segs) / segs * uv_u, base[vi].z * uv_v)
    o.shape_key_add(name="Basis", from_mix=False)
    for kname, verts in shapes.items():
        if kname == "Basis":
            continue
        k = o.shape_key_add(name=kname, from_mix=False)
        for d, c in zip(k.data, verts):
            d.co = c
    groups = {}
    for vi, c in enumerate(base):
        for bone, w in weights(c.z, c.x).items():
            if w <= 0.0:
                continue
            if bone not in groups:
                groups[bone] = o.vertex_groups.new(name="mixamorig:" + bone)
            groups[bone].add([vi], w, "REPLACE")
    return o


def lerp(a, b, t):
    return a + (b - a) * t


# ---- the kameez: a loose shirt to the knee (women: below it) with slits up the sides, sleeves to the wrist
hem_z = knee_z - (0.09 if FEMALE else -0.01)
cuff_x = wrist_x - 0.04
armpit_z = shoulder.z - 0.11
slit_z = hips_z - 0.03
K_RINGS, K_SEGS = 22, 64
kz = [armpit_z - (armpit_z - hem_z) * i / (K_RINGS - 1) for i in range(K_RINGS)]


def kameez_r(i, j, h, prev, z):
    t = i / (K_RINGS - 1)
    want = h + 0.016 + 0.01 * t + 0.035 * smoothstep(slit_z, hem_z, z)      # room to move, flaring a little to the hem
    return want if prev is None else max(want, prev * 0.975)                  # it hangs from the bust, only a little shaped at the waist


def kameez_w(z, x):
    if z >= hips_z:
        return spine_weights(z)
    leg = 0.5 * smoothstep(hips_z, hem_z, z) * min(1.0, abs(x) / 0.12)
    return {"Hips": 1.0 - leg, ("LeftUpLeg" if x > 0 else "RightUpLeg"): leg}


slit = {0, K_SEGS - 1, K_SEGS // 2 - 1, K_SEGS // 2}        # the faces either side of +x and -x


def kameez_cut(i, j):
    return kz[i + 1] < slit_z and j in slit


body_tube = tube("kameez_body", kz, K_SEGS, lambda c, z: abs(c.x) < shoulder.x + 0.01, lambda b: (0.0, float(np.mean(b[:, 1]))),
                 kameez_r, kameez_w, kameez_cut, uv_u=8.0)
upper = shell(body, lambda c: armpit_z - 0.045 < c.z < neck_z - 0.028 and abs(c.x) < cuff_x, "kameez_upper",
              lambda c: 0.012 + 0.014 * smoothstep(shoulder.x + 0.02, cuff_x, abs(c.x)), 6.0, smooth=2)   # sleeves a bit loose at the cuff
kameez_top = join([upper, body_tube], f"Wear_{KAMEEZ}_Tops")

# ---- the shalwar: close under the kameez, then wide legs falling from the knee, gathered at the ankle
s_top = shell(body, lambda c: hem_z - 0.12 < c.z < hips_z + 0.06 and abs(c.x) < 0.34, "shalwar_top", 0.012, 6.0, smooth=2)
S_RINGS, S_SEGS = 16, 32
legs = []
for side in (1, -1):
    sz = [hem_z - 0.06 - (hem_z - 0.06 - (ankle_z + 0.03)) * i / (S_RINGS - 1) for i in range(S_RINGS)]

    def shalwar_r(i, j, h, prev, z, sz=sz):
        gather = smoothstep(ankle_z + 0.16, ankle_z + 0.04, z)              # drawn in to the ankle cuff
        pleat = 1.0 + 0.07 * math.sin(j * math.tau * 5 / S_SEGS + i * 0.7) * (1.0 - gather)
        loose = h + 0.03 + 0.03 * smoothstep(sz[0], sz[0] - 0.15, z)
        r = loose if prev is None else max(loose, prev * (1.0 if gather == 0 else 0.0) + loose * (gather > 0))
        return lerp(r * pleat, h + 0.012, gather)

    def shalwar_w(z, x, side=side):
        lo = smoothstep(knee_z + 0.06, knee_z - 0.06, z)
        nm = "Left" if side > 0 else "Right"
        return {nm + "UpLeg": 1.0 - lo, nm + "Leg": lo}

    legs.append(tube(f"shalwar_leg{side}", sz, S_SEGS, lambda c, z, side=side: c.x * side > 0.01 and abs(c.x) < 0.34,
                     lambda b: (float(np.mean(b[:, 0])), float(np.mean(b[:, 1]))), shalwar_r, shalwar_w))
shalwar = join([s_top] + legs, f"Wear_{KAMEEZ}_Bottoms")
delete_group(KAMEEZ, lambda c: (hips_z + 0.01 < c.z < neck_z - 0.05 and abs(c.x) < cuff_x - 0.03)
             or (ankle_z + 0.06 < c.z <= hips_z + 0.01 and abs(c.x) < 0.34))
custom_wear = {KAMEEZ: (kameez_top, shalwar)}
# the mascot suit: a fleece onesie from the neck to the wrists and ankles, for the animal and mascot
# costumes (the game paints it fur, scales or wool and puts their head on)
onesie_top = shell(body, lambda c: hips_z - 0.03 < c.z < neck_z - 0.012 and abs(c.x) < wrist_x - 0.012, "Wear_onesie_Tops",
                   lambda c: 0.017 + 0.006 * smoothstep(shoulder.x, wrist_x, abs(c.x)), 6.0, smooth=3)
onesie_bottom = shell(body, lambda c: ankle_z + 0.004 < c.z < hips_z + 0.02 and abs(c.x) < 0.34, "Wear_onesie_Bottoms",
                      lambda c: 0.018 + 0.008 * smoothstep(knee_z, ankle_z + 0.05, c.z), 6.0, smooth=3)
delete_group("onesie", lambda c: ankle_z + 0.03 < c.z < neck_z - 0.035 and abs(c.x) < wrist_x - 0.045)
custom_wear["onesie"] = (onesie_top, onesie_bottom)
extras_wear = []
if FEMALE:
    # the hijab: wrapped round the head with room over the crown and a fuller back, the face framed, then
    # draped over the neck, shoulders and chest
    chin_z = mouth_z - 0.05

    def face_oval(c):
        return c.y < head_mid_y - 0.005 and abs(c.x) < 0.064 and chin_z + 0.004 < c.z < eye_z + 0.048
    wrap = shell(body, lambda c: c.z > chin_z - 0.01 and abs(c.x) < 0.2 and not face_oval(c), "hijab_wrap",
                 lambda c: 0.014 + 0.012 * smoothstep(eye_z - 0.02, eye_z + 0.1, c.z) + 0.03 * smoothstep(head_mid_y, head_mid_y + 0.09, c.y),
                 6.0, smooth=6)
    H_RINGS, H_SEGS = 16, 64

    def hem_lift(dx, dy, t):
        """The drape is longer down the front and back than over the arms: a rounded hem."""
        return dx * dx * 0.11 * smoothstep(0.25, 1.0, t)
    drape_bot = chest_z - (0.04 if FEMALE else 0.0)
    hz = [chin_z + 0.01 - (chin_z + 0.01 - drape_bot) * i / (H_RINGS - 1) for i in range(H_RINGS)]

    def drape_r(i, j, h, prev, z):
        if z > shoulder.z + 0.03:                       # wrapped snugly under the chin and round the neck
            return h + 0.016
        want = h + 0.02 + 0.015 * i / (H_RINGS - 1)     # then over the shoulders, falling from them
        return want if prev is None else max(want, prev)

    def drape_w(z):
        t = smoothstep(chin_z, drape_bot, z)
        return {"Neck": 1.0 - t, "Spine2": t}
    drape = tube("hijab_drape", hz, H_SEGS, lambda c, z: abs(c.x) < shoulder.x + 0.03,
                 lambda b: (0.0, float(np.mean(b[:, 1]))), drape_r, lambda z, x: drape_w(z), uv_u=6.0, hem_lift=hem_lift)
    hijab = join([wrap, drape], "Hijab")
    extras_wear = [hijab]


# the face as its own mesh (the game measures it to fit hats, glasses and beards)
face = partition(body, lambda f, dl: all(v[dl].get(head_gi, 0.0) > 0.5 for v in f.verts), "Face")


# ---------------------------------------------------------------- facial hair and glasses, fitted to this face
# (hidden unless the person has them: vrm_rig.gd _real_variety)
def strand_texture(name, size=256, seed=1):
    """Short dark hair strands on a clear background (the game tints them the person's hair colour)."""
    rng = np.random.default_rng(seed)
    a = np.zeros((size, size), np.float32)
    for _ in range(6500):
        x, y = rng.integers(0, size, 2)
        ang = math.pi / 2 + rng.normal(0, 0.35)
        ln = rng.integers(4, 10)
        for t in range(ln):
            xx = int(x + math.cos(ang) * t) % size
            yy = int(y + math.sin(ang) * t) % size
            for dx in (0, 1):
                a[yy, (xx + dx) % size] = max(a[yy, (xx + dx) % size], 0.75 + 0.25 * rng.random())
    img = bpy.data.images.new(name, size, size, alpha=True)
    px = np.zeros((size, size, 4), np.float32)
    px[..., 0] = px[..., 1] = px[..., 2] = 0.35
    px[..., 3] = a
    img.pixels = px.ravel()
    img.pack()
    return img


fv = [face.matrix_world @ v.co for v in face.data.vertices]
eye_l = sum((c for c in eyes_w if c.x > 0), Vector()) / max(1, sum(1 for c in eyes_w if c.x > 0))
eye_r = sum((c for c in eyes_w if c.x < 0), Vector()) / max(1, sum(1 for c in eyes_w if c.x < 0))
eye_z = (eye_l.z + eye_r.z) / 2
nose_base = nose.z - 0.018
print("face landmarks: nose", tuple(round(x, 3) for x in nose), "eyes z", round(eye_z, 3), "mid y", round(head_mid_y, 3))


def in_beard(c):
    if c.y > head_mid_y - 0.005:                         # only the front of the head (not round the back of the neck)
        return False
    lips = abs(c.x) < 0.028 and mouth_z - 0.014 < c.z < nose_base
    if lips:
        return False
    if c.z < nose_base - 0.004:
        return True
    return c.z < eye_z - 0.03 and abs(c.x) > 0.052      # up the cheeks to the sideburns


def in_mustache(c):
    return c.y < nose.y + 0.035 and abs(c.x) < 0.032 and mouth_z + 0.004 < c.z < nose_base - 0.003


if not FEMALE:
    hair_mat = mat_strands = None
    beard = shell(face, in_beard, "Beard", 0.0035)
    mustache = shell(face, in_mustache, "Mustache", 0.004)
    beard_img = strand_texture("beard_strands", seed=3)


def glasses_mesh():
    """Thin black frames round both eyes, a bridge, and arms back to the ears."""
    import mathutils
    parts = []
    front_y = min(c.y for c in eyes_w) - 0.016
    half_w = max(abs(c.x) for c in fv if abs(c.z - eye_z) < 0.02 and c.y < head_mid_y) + 0.003     # the temples, not the ears
    for e in (eye_l, eye_r):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.023, minor_radius=0.0018, major_segments=28, minor_segments=6,
                                         location=(e.x, front_y, e.z - 0.002), rotation=(math.pi / 2, 0, 0))
        ring = bpy.context.object; ring.scale = (1.15, 0.8, 1.0)
        parts.append(ring)
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.022, depth=0.001, location=(e.x, front_y, e.z - 0.002),
                                            rotation=(math.pi / 2, 0, 0))
        lens = bpy.context.object; lens.scale = (1.15, 0.8, 1.0); lens.name = "lens"
        parts.append(lens)
    def bar(p, q, r=0.0016):
        p = mathutils.Vector(p); q = mathutils.Vector(q); d = q - p
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=r, depth=d.length, location=(p + q) / 2)
        b = bpy.context.object; b.rotation_mode = "QUATERNION"; b.rotation_quaternion = d.to_track_quat("Z", "Y")
        parts.append(b)
    bar((eye_r.x + 0.026, front_y, eye_z + 0.004), (eye_l.x - 0.026, front_y, eye_z + 0.004))
    for sx, e in ((1, eye_l), (-1, eye_r)):
        hinge = (e.x + sx * 0.026, front_y, eye_z + 0.003)
        bar(hinge, (sx * half_w, front_y + 0.02, eye_z + 0.003))
        bar((sx * half_w, front_y + 0.02, eye_z + 0.003), (sx * (half_w - 0.002), head_mid_y + 0.035, eye_z - 0.012))
    frame_m = bpy.data.materials.new("GlassesFrame"); frame_m.use_nodes = True
    frame_m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.02, 0.02, 0.025, 1)
    frame_m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.3
    lens_m = bpy.data.materials.new("GlassesLens"); lens_m.use_nodes = True
    lb = lens_m.node_tree.nodes["Principled BSDF"]
    lb.inputs["Base Color"].default_value = (0.75, 0.85, 0.95, 1); lb.inputs["Alpha"].default_value = 0.18
    lb.inputs["Roughness"].default_value = 0.05
    if hasattr(lens_m, "surface_render_method"): lens_m.surface_render_method = "BLENDED"
    for o in parts:
        o.data.materials.clear()
        o.data.materials.append(lens_m if o.name.startswith("lens") else frame_m)
    with ctx.temp_override(active_object=parts[0], selected_editable_objects=parts, selected_objects=parts):
        bpy.ops.object.join()
    g = parts[0]; g.name = "Glasses"
    with ctx.temp_override(object=g, active_object=g, selected_objects=[g]):
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    vg = g.vertex_groups.new(name="mixamorig:Head")
    vg.add(list(range(len(g.data.vertices))), 1.0, "REPLACE")
    g.parent = rig
    g.matrix_parent_inverse = rig.matrix_world.inverted()
    m = g.modifiers.new("Armature", "ARMATURE"); m.object = rig
    return g


glasses = glasses_mesh()


# the suit: shirt and trousers are separate pieces of cloth; the higher ones are the top
def islands(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    seen, out = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, part = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop()
            part.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        z = sum(v.co.z for g in part for v in g.verts) / max(1, sum(len(g.verts) for g in part))
        out.append(({g.index for g in part}, z))
    bm.free()
    return out


pieces = {}     # outfit id -> (tops, bottoms)
for wid, o in wear.items():
    top_faces = set()
    isl = islands(o)
    for idx, z in isl:
        if z > hips_z:
            top_faces |= idx
    print("outfit", wid, "islands", [(len(i), round(z, 2)) for i, z in isl])
    b_ = partition(o, lambda f, dl: f.index not in top_faces, f"Wear_{wid}_Bottoms")
    o.name = f"Wear_{wid}_Tops"
    pieces[wid] = (o, b_)
if FEMALE:     # the blouse comes with a short skirt: office women wear it with the tee outfit's trousers
    tb = pieces["tee"][1]
    bpy.data.objects.remove(pieces["blouse"][1], do_unlink=True)
    nb = tb.copy(); nb.data = tb.data.copy(); ctx.collection.objects.link(nb)
    nb.name = "Wear_blouse_Bottoms"
    pieces["blouse"] = (pieces["blouse"][0], nb)
    gt, gb = body.vertex_groups["Delete." + WEAR["tee"]], body.vertex_groups["Delete." + WEAR["blouse"]]
    legs = [v.index for v in body.data.vertices if v.co.z < hips_z and any(g.group == gt.index for g in v.groups)]
    gb.add(legs, 1.0, "REPLACE")


# the body, split by which outfits cover it: "BodyHide_<id+id>" pieces the game hides under those outfits
masks = {wid: body.vertex_groups["Delete." + a].index for wid, a in WEAR.items()}
masks[KAMEEZ] = body.vertex_groups["Delete." + KAMEEZ].index
masks["onesie"] = body.vertex_groups["Delete.onesie"].index


def covered_by(f, dl):
    return tuple(sorted(w for w, gi in masks.items() if any(v[dl].get(gi, 0.0) > 0.0 for v in f.verts)))


bm_ = bmesh.new(); bm_.from_mesh(body.data); dl_ = bm_.verts.layers.deform.active
sigs = sorted({covered_by(f, dl_) for f in bm_.faces} - {()})
bm_.free()
body_pieces = []
for sig in sigs:
    body_pieces.append(partition(body, lambda f, dl, sig=sig: covered_by(f, dl) == sig, "BodyHide_" + "+".join(sig)))
print("body pieces", [p.name for p in body_pieces])


# ---------------------------------------------------------------- simple materials the game understands
def plain_material(o, name, alpha=False, size=1024):
    src = o.active_material
    img = None
    if src and src.node_tree:
        imgs = [n.image for n in src.node_tree.nodes if n.type == "TEX_IMAGE" and n.image]
        pick = [i for i in imgs if "diffuse" in i.name.lower() or "color" in i.name.lower()] or \
               [i for i in imgs if "normal" not in i.name.lower() and "ao" not in i.name.lower().split("_")[-1]]
        img = pick[0] if pick else None
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.6
    if img is not None:
        if max(img.size) > size:
            img.scale(size, size)
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha:
            nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    if alpha:
        m.blend_method = "BLEND" if hasattr(m, "blend_method") else m.blend_method
        m.surface_render_method = "BLENDED" if hasattr(m, "surface_render_method") else None
    o.data.materials.clear()
    o.data.materials.append(m)
    o.name = name
    return m


plain_material(body, "Body_00_SKIN", size=2048)
plain_material(face, "Face_00_SKIN", size=2048)
plain_material(eyes, "EyeBall", size=512)
plain_material(brows, "FaceBrow", alpha=True, size=512)
plain_material(lashes, "FaceEyelash", alpha=True, size=512)
if not FEMALE:
    for o in (beard, mustache):     # "Hair" in the name: the game gives it the person's hair colour
        m = bpy.data.materials.new("HairFacial" + o.name)
        m.use_nodes = True
        nt = m.node_tree; b = nt.nodes["Principled BSDF"]
        tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = beard_img
        nt.links.new(tex.outputs["Color"], b.inputs["Base Color"]); nt.links.new(tex.outputs["Alpha"], b.inputs["Alpha"])
        b.inputs["Roughness"].default_value = 0.8
        if hasattr(m, "surface_render_method"): m.surface_render_method = "BLENDED"
        o.data.materials.clear(); o.data.materials.append(m)
for h, o in hairs.items():
    plain_material(o, "Hair", alpha=True, size=512)
    o.name = "Hair_" + h          # the game shows one of these (vrm_rig.gd REAL_HAIR)
def piece_mean(o, img):
    """Mean brightness of img where o's UVs land (one garment of a shared texture)."""
    w, h = img.size
    px = np.array(img.pixels[:], np.float32).reshape(h, w, 4)
    uv = o.data.uv_layers.active.data
    xs = np.array([int((l.uv[0] % 1.0) * (w - 1)) for l in uv]); ys = np.array([int((l.uv[1] % 1.0) * (h - 1)) for l in uv])
    lum = px[..., 0] * 0.299 + px[..., 1] * 0.587 + px[..., 2] * 0.114
    return float(lum[ys, xs].mean()), px, lum, xs, ys


def blur(a, r):
    """Box blur (three passes: near enough Gaussian) of a 2D array."""
    for _ in range(3):
        for ax in (0, 1):
            c = np.cumsum(np.pad(a, [(r + 1, r) if i == ax else (0, 0) for i in range(2)], mode="edge"), axis=ax)
            a = (np.take(c, range(2 * r + 1, c.shape[ax]), axis=ax) - np.take(c, range(0, c.shape[ax] - 2 * r - 1), axis=ax)) / (2 * r + 1)
    return a


import tempfile
TMP = tempfile.mkdtemp(prefix="mhvrm_")


def saved(img, size=None):
    """img written to its own PNG: the VRM exporter takes an image's file, not its pixels in memory."""
    if size and max(img.size) > size:
        img.scale(size, size)
    img.filepath_raw = os.path.join(TMP, img.name.replace("/", "_") + ".png")
    img.file_format = "PNG"
    img.save()
    return img


def cloth(o, name, size=1024, delogo=False, plain=False):
    """A garment for the game: its texture turned grey with the average at 0.75, so the person's colour
    (vrm_rig.gd) comes out as that colour with the fabric's weave, folds and seams still showing."""
    m = plain_material(o, name, size=size)
    texn = [n for n in m.node_tree.nodes if n.type == "TEX_IMAGE"]
    if not texn:
        return m
    img = texn[0].image.copy(); img.name = o.name + "_tex"
    if max(img.size) > size:
        img.scale(size, size)
    mean, px, lum, xs, ys = piece_mean(o, img)
    if delogo:   # printed logos: anything far from the garment's usual colour gets its usual shade
        med = np.median(px[ys, xs, :3], axis=0)
        far = np.linalg.norm(px[..., :3] - med, axis=-1) > 0.22
        lum = np.where(far, float(np.median(lum[ys, xs])), lum)
        mean = float(lum[ys, xs].mean())
    if plain:    # keep the folds and seams (broad shading), lose the printed stripes (fine detail)
        used = (px[..., 3] > 0.5).astype(np.float32) if px[..., 3].min() < 0.5 else (lum > 0.03).astype(np.float32)
        r = max(2, img.size[0] // 160)
        lum = blur(lum * used, r) / np.maximum(blur(used, r), 1e-3)
        lum += np.random.default_rng(5).normal(0, 0.006, lum.shape)
        mean = float(lum[ys, xs].mean())
    g = np.clip(lum * (0.75 / max(mean, 0.05)), 0.0, 1.0)
    px[..., 0] = px[..., 1] = px[..., 2] = g
    img.pixels = px.ravel()
    texn[0].image = saved(img)
    return m


def fabric(name, seed):
    """A plain woven cotton for the garments made here (grey; the game tints it)."""
    rng = np.random.default_rng(seed)
    n = 256
    x = np.arange(n)
    weave = 0.04 * np.sin(x[None, :] * math.pi / 2) * np.sin(x[:, None] * math.pi / 2)
    noise = rng.normal(0, 0.025, (n, n))
    g = np.clip(0.75 + weave + noise, 0, 1).astype(np.float32)
    img = bpy.data.images.new(name, n, n)
    px = np.ones((n, n, 4), np.float32); px[..., 0] = px[..., 1] = px[..., 2] = g
    img.pixels = px.ravel(); saved(img)
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = 0.85
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = img
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    m.use_backface_culling = False
    return m


for wid, (tp, bt) in pieces.items():
    cloth(tp, "Tops", size=512, delogo=wid in TEES, plain=wid in PLAIN)
    cloth(bt, "Bottoms", size=512)
    tp.name, bt.name = f"Wear_{wid}_Tops", f"Wear_{wid}_Bottoms"
for wid, (tp, bt) in custom_wear.items():
    for o, mname, seed in ((tp, "Tops", 1), (bt, "Bottoms", 2)):
        nm = o.name
        o.data.materials.clear(); o.data.materials.append(fabric(mname, seed)); o.name = nm
for o in extras_wear:      # the hijab: its own colour (the "Hijab" tint)
    nm = o.name
    o.data.materials.clear(); o.data.materials.append(fabric(nm, 3)); o.name = nm
plain_material(shoes, "Shoes", size=512)
print("tris", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH"})
bpy.ops.wm.save_as_mainfile(filepath=OUT.replace(".vrm", ".blend"))

# ---------------------------------------------------------------- VRM 1.0
ext = rig.data.vrm_addon_extension
ext.spec_version = "1.0"
meta = ext.vrm1.meta
meta.vrm_name = f"BNB office person ({SEX})"
if not meta.authors:
    meta.authors.add()
meta.authors[0].value = "Bit and Bytes (MakeHuman CC0 assets)"

ctx.view_layer.objects.active = rig
bpy.ops.vrm.assign_vrm1_humanoid_human_bones_automatically(armature_object_name=rig.name)
bpy.ops.object.select_all(action="SELECT")
res = bpy.ops.export_scene.vrm(filepath=OUT, ignore_warning=True)
print("EXPORT", res, OUT, os.path.getsize(OUT) if os.path.exists(OUT) else "missing")
