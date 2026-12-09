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
                 skin="young_asian_male", hair="short02", brows="eyebrow001", suit="male_casualsuit03", shoes="shoes02"),
    "female": dict(macro={"gender": 0.0, "age": 0.48, "muscle": 0.45, "weight": 0.48, "proportions": 0.6, "height": 0.45,
                          "cupsize": 0.5, "firmness": 0.6, "race": {"asian": 0.45, "caucasian": 0.45, "african": 0.1}},
                   skin="young_asian_female", hair="long01", brows="eyebrow010", suit="female_casualsuit01", shoes="shoes03"),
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
body = HumanService.create_human(macro_detail_dict=LOOK["macro"], detailed_helpers=True, extra_vertex_groups=True)
rig = HumanService.add_builtin_rig(body, "mixamo")
HumanService.set_character_skin(first(path("skins", LOOK["skin"]), ".mhmat"), body, skin_type="GAMEENGINE")


def add(kind, folder, name=None):
    f = first(path(kind, folder), ".mhclo")
    return HumanService.add_mhclo_asset(f, body, asset_type=name or kind.capitalize(), subdiv_levels=0, material_type="MAKESKIN")


eyes = add("eyes", "low-poly", "Eyes")
brows = add("eyebrows", LOOK["brows"], "Eyebrows")
lashes = add("eyelashes", "eyelashes01", "Eyelashes")
hair = add("hair", LOOK["hair"], "Hair")
suit = add("clothes", LOOK["suit"], "Clothes")
shoes = add("clothes", LOOK["shoes"], "Clothes")


# ---------------------------------------------------------------- bake: one plain mesh per part, T-pose rest
import bmesh

ctx = bpy.context
meshes = [o for o in bpy.data.objects if o.type == "MESH"]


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


for o in meshes:
    bake_shape(o)
    # masks (helpers, body hidden under clothes) and the like become real geometry; the armature stays
    for m in list(o.modifiers):
        if m.type != "ARMATURE":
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
for o in meshes:
    for m in list(o.modifiers):
        if m.type == "ARMATURE":
            apply_mod(o, m)
ctx.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="POSE")
bpy.ops.pose.armature_apply(selected=False)
bpy.ops.object.mode_set(mode="OBJECT")
for o in meshes:
    o.parent = rig
    o.matrix_parent_inverse = rig.matrix_world.inverted()
    m = o.modifiers.new("Armature", "ARMATURE")
    m.object = rig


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


# the face as its own mesh (the game measures it to fit hats, glasses and beards)
head_gi = body.vertex_groups["mixamorig:Head"].index
face = partition(body, lambda f, dl: all(v[dl].get(head_gi, 0.0) > 0.5 for v in f.verts), "Face")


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


hips_z = (rig.matrix_world @ rig.data.bones["mixamorig:Hips"].head_local).z
top_faces = set()
parts = islands(suit)
for idx, z in parts:
    if z > hips_z:
        top_faces |= idx
print("suit islands", [(len(i), round(z, 2)) for i, z in parts], "hips", round(hips_z, 2))
bottoms = partition(suit, lambda f, dl: f.index not in top_faces, "Bottoms")
suit.name = "Tops"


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
plain_material(hair, "Hair", alpha=True)
plain_material(suit, "Tops")
plain_material(bottoms, "Bottoms")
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
