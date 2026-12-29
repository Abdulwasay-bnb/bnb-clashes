class_name OfficeBake
## Baked light for the office floors (what premium browser scenes do: light worked out once, ahead of
## time, and stored in a texture, so the browser shows soft light and shadow for free).
##
## The web renderer can't bake (LightmapGI needs a GPU path it doesn't have) and the office is built in
## code, so this is our own small baker: `godot --headless --path . scenes/office.tscn -- --bake-light`
## builds the office, turns everything standing in it into physics shapes and, for each 0.25 m of floor,
## casts rays at the sky (what's blocked by walls and furniture stays darker) and at every room lamp
## (with its shadow). Two maps per level: "top" (the view from above: low walls, open sky) and "fpp"
## (first person: walls to the ceiling, the ceiling over you). They're saved as PNGs in LIGHT_DIR and
## laid over the floors with a multiply blend (apply()).

const LIGHT_DIR := "res://assets/office/light/"
const TEXEL := 0.25            # metres per pixel
const RAYS := 48               # sky rays per pixel
const LAMP_K := 7.0            # how bright a lamp's pool is against open sky
const FLOOR_MIN := 0.32        # the darkest a corner gets
const MASK_TOP := 1
const MASK_FPP := 2


## The floor area a level's map covers (the same rect office_main lays the level's floor on).
static func area(l: int) -> Rect2:
	var ox := float(OfficeFloors.X[l])
	return Rect2(ox - 31, -21, 62, 29.3 if l == 0 else 42.0)


static func path(l: int, view: String) -> String:
	return LIGHT_DIR + "L%d_%s.png" % [l, view]


# ---------------------------------------------------------------- at runtime

## Lays each level's baked light over its floor: the "top" map in `top_parent` (shown from above),
## the "fpp" map in `fpp_parent` (shown in first person). Returns false if nothing has been baked.
static func apply(top_parent: Node3D, fpp_parent: Node3D) -> bool:
	var any := false
	for l in OfficeFloors.LEVELS:
		for view in ["top", "fpp"]:
			var p := path(l, view)
			if not ResourceLoader.exists(p): continue
			var m := ShaderMaterial.new(); m.shader = _shader()
			m.set_shader_parameter("light", load(p))
			m.render_priority = -2
			var r := area(l)
			var mi := MeshInstance3D.new()
			var pm := PlaneMesh.new(); pm.size = r.size
			mi.mesh = pm; mi.material_override = m
			mi.position = Vector3(r.get_center().x, 0.03, r.get_center().y)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.name = "BakedLight%d_%s" % [l, view]
			(top_parent if view == "top" else fpp_parent).add_child(mi)
			any = true
	return any


static var _sh: Shader
## Darkens the floor under it to the baked light: black, as see-through as the light is bright.
## (The multiply blend comes out black in the web renderer: alpha does the same multiply.)
static func _shader() -> Shader:
	if _sh == null:
		_sh = Shader.new()
		_sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled, shadows_disabled;
uniform sampler2D light : filter_linear_mipmap, repeat_disable;
void fragment() {
	vec3 c = texture(light, UV).rgb;
	ALBEDO = vec3(0.0);
	ALPHA = 1.0 - dot(c, vec3(0.299, 0.587, 0.114));
}"""
	return _sh


# ---------------------------------------------------------------- baking (desktop, once)

var main: Node
var _q := PhysicsRayQueryParameters3D.new()
var _space: PhysicsDirectSpaceState3D
var _dirs: Array[Vector3] = []


func bake(m: Node) -> void:
	main = m
	var t0 := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LIGHT_DIR))
	_build_shapes()
	for i in 3: await main.get_tree().physics_frame
	_space = (main.world as Node3D).get_world_3d().direct_space_state
	_q.hit_back_faces = true
	_q.hit_from_inside = true
	# cosine-weighted directions over the hemisphere (Hammersley), turned per pixel
	for i in RAYS:
		var u := (float(i) + 0.5) / RAYS
		var v := _radical(i)
		var r := sqrt(u); var phi := TAU * v
		_dirs.append(Vector3(r * cos(phi), sqrt(1.0 - u), r * sin(phi)))
	for l in OfficeFloors.LEVELS:
		var views := ["top"] if l in OfficeFloors.OPEN else ["top", "fpp"]
		for view in views:
			var t1 := Time.get_ticks_msec()
			var img := _bake_level(l, view)
			img.save_png(ProjectSettings.globalize_path(path(l, view)))
			if l in OfficeFloors.OPEN:     # outdoors there's no ceiling: the same light both ways
				img.save_png(ProjectSettings.globalize_path(path(l, "fpp")))
			print("BAKE level %d %s: %d ms" % [l, view, Time.get_ticks_msec() - t1])
	print("BAKE done in %d s" % ((Time.get_ticks_msec() - t0) / 1000))


static func _radical(i: int) -> float:
	var b := i; var f := 0.5; var r := 0.0
	while b > 0:
		if b & 1: r += f
		b >>= 1; f *= 0.5
	return r


## Everything that stands in the office becomes a (double-sided) physics shape: layer 1 for what's
## there from above, layer 2 for what only first person has (the walls up to the ceiling, the ceiling).
func _build_shapes() -> void:
	var world: Node3D = main.world
	var shell: Node3D = main.fpp_shell
	var was := shell.visible; shell.visible = true
	var faces := {MASK_TOP: PackedVector3Array(), MASK_FPP: PackedVector3Array()}
	var boxes: Array[Rect2] = []
	for l in OfficeFloors.LEVELS: boxes.append(area(l).grow(4.0))
	var n := 0
	for node in world.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree(): continue
		if mi.mesh is PlaneMesh or mi.mesh is QuadMesh or mi.has_meta("floor"): continue
		if _moves(mi) or _see_through(mi): continue
		var bb: AABB = mi.global_transform * mi.get_aabb()
		if bb.size.y < 0.03: continue        # flat: rugs, floors, signs on the floor
		var c := Vector2(bb.get_center().x, bb.get_center().z)
		var near := false
		for b in boxes:
			if b.has_point(c): near = true; break
		if not near: continue
		var mask := MASK_FPP if shell.is_ancestor_of(mi) else MASK_TOP
		faces[mask].append_array(mi.global_transform * mi.mesh.get_faces())
		n += 1
	shell.visible = was
	for mask in faces:
		var f: PackedVector3Array = faces[mask]
		if f.is_empty(): continue
		var sh := ConcavePolygonShape3D.new(); sh.set_faces(f); sh.backface_collision = true
		var body := StaticBody3D.new(); body.collision_layer = mask; body.collision_mask = 0
		var cs := CollisionShape3D.new(); cs.shape = sh
		body.add_child(cs); world.add_child(body)
	print("BAKE occluders: %d meshes, %d + %d triangles" % [n, faces[MASK_TOP].size() / 3, faces[MASK_FPP].size() / 3])


func _moves(n: Node) -> bool:
	var p := n
	while p != null and p != main.world:
		if p is RigidBody3D or p is AnimatableBody3D or p is CharacterBody3D: return true
		p = p.get_parent()
	return false


func _see_through(mi: MeshInstance3D) -> bool:
	var m := mi.material_override
	if m == null and mi.mesh.get_surface_count() > 0: m = mi.get_active_material(0)
	if m is ShaderMaterial: return true
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	return false


func _bake_level(l: int, view: String) -> Image:
	var r := area(l)
	var w := int(r.size.x / TEXEL); var h := int(r.size.y / TEXEL)
	var mask := MASK_TOP if view == "top" else MASK_TOP | MASK_FPP
	_q.collision_mask = mask
	var hole := OfficeFloors.stair_hole(l)
	var lamps: Array = []
	for om in main.floors.lights.get(l, []):
		var o := om as OmniLight3D
		lamps.append([o.global_position, o.omni_range, o.light_energy, o.light_color])
	var rng := RandomNumberGenerator.new(); rng.seed = 7 + l
	var lum := PackedFloat32Array(); lum.resize(w * h)
	var col := PackedColorArray(); col.resize(w * h)
	var skip := PackedByteArray(); skip.resize(w * h)
	for j in h:
		for i in w:
			var x := r.position.x + (i + 0.5) * TEXEL
			var z := r.position.y + (j + 0.5) * TEXEL
			var k := j * w + i
			if hole.has_area() and hole.grow(0.3).has_point(Vector2(x, z)):
				skip[k] = 1; continue
			var p := Vector3(x, 0.06, z)
			# sky: what share of it this spot sees; light off walls and ceiling for the rest,
			# less of it the closer they are (the dark under a desk, along the foot of a wall)
			var rot := rng.randf() * TAU
			var cs := cos(rot); var sn := sin(rot)
			var e := 0.0
			for d in _dirs:
				var dir := Vector3(d.x * cs - d.z * sn, d.y, d.x * sn + d.z * cs)
				_q.from = p; _q.to = p + dir * 40.0
				var hit := _space.intersect_ray(_q)
				if hit.is_empty(): e += 1.0
				else: e += 0.38 * clampf(p.distance_to(hit.position) / 2.6, 0.0, 1.0)
			e /= RAYS
			var c := Color(e, e, e)
			# the room lamps, with their shadows
			for lp in lamps:
				var lpos: Vector3 = lp[0]
				var d := lpos.distance_to(p)
				if d > float(lp[1]): continue
				var ct := (lpos.y - p.y) / d
				if ct <= 0.0: continue
				_q.from = p; _q.to = lpos.lerp(p, 0.04)
				if not _space.intersect_ray(_q).is_empty(): continue
				var fall := pow(clampf(1.0 - pow(d / float(lp[1]), 4.0), 0.0, 1.0), 2.0)
				var amt := LAMP_K * float(lp[2]) * ct * fall / (d * d + 1.0)
				var lc: Color = lp[3]
				c += Color(lc.r * amt, lc.g * amt, lc.b * amt)
			col[k] = c
			lum[k] = c.get_luminance()
	# soften the ray noise, then scale so the open, well-lit floor is 1 (left as it is) and the rest darker
	col = _blur(_blur(col, w, h), w, h)
	var sorted := PackedFloat32Array()
	for k in w * h:
		if not skip[k]: sorted.append(col[k].get_luminance())
	sorted.sort()
	var ref := maxf(sorted[int(sorted.size() * 0.9)], 0.001) if sorted.size() > 0 else 1.0
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for j in h:
		for i in w:
			var k := j * w + i
			if skip[k]: img.set_pixel(i, j, Color.WHITE); continue
			var c: Color = col[k] / ref
			var y := c.get_luminance()
			var t := clampf(y, FLOOR_MIN, 1.0)
			# keep the lamp's tint, but never brighter than the floor itself
			var tint := c / maxf(y, 0.001)
			tint = tint.lerp(Color.WHITE, 0.55)
			var o := Color(clampf(tint.r * t, 0, 1), clampf(tint.g * t, 0, 1), clampf(tint.b * t, 0, 1))
			img.set_pixel(i, j, o)
	return img


static func _blur(src: PackedColorArray, w: int, h: int) -> PackedColorArray:
	var out := PackedColorArray(); out.resize(w * h)
	for j in h:
		for i in w:
			var s := Color(0, 0, 0, 0); var n := 0.0
			for dj in range(-1, 2):
				var jj := j + dj
				if jj < 0 or jj >= h: continue
				for di in range(-1, 2):
					var ii := i + di
					if ii < 0 or ii >= w: continue
					var wt := 2.0 if di == 0 and dj == 0 else 1.0
					s += src[jj * w + ii] * wt; n += wt
			out[j * w + i] = s / n
	return out
