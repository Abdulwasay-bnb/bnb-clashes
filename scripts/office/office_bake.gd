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
const GROUND_TOP := 0.6        # outdoors, ground raised up to this (pavements, lawns) is baked on its top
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


# ---------------------------------------------------------------- walls
## Each long side of every wall gets a strip in one texture per level and view (its light, 0.25 m
## along by ~0.2 m up), laid out the same way when baking and in game (_wall_layout).

const WALL_ATLAS_W := 1024
const WALL_OUT := 0.02           # the overlay stands this far off the wall (over the skirting)
const WALL_LOW := 1.35           # the walls seen from above (office_main.gd)
const CAP := Vector2(1.31, 1.41) # the cap and the cyan line along the top of the low wall: left bright


static func wall_path(l: int, view: String) -> String:
	return LIGHT_DIR + "W%d_%s.png" % [l, view]


static func wall_height(l: int, view: String, ceil_y: float) -> float:
	return WALL_LOW if view == "top" or l in OfficeFloors.OPEN else ceil_y


## Faces: {o (start, on the face), t (along it), n (out of it), len, w (texels along), rows, h, ax, ay}.
static func _wall_layout(l: int, walls: Array, h: float) -> Dictionary:
	var faces: Array = []
	var x := 0; var y := 0; var shelf := 0
	var rows := int(ceil(h / 0.2))
	for wv in walls:
		var r: Rect2 = wv
		if OfficeFloors.level_of(r.get_center().x) != l: continue
		var sides: Array = []
		if r.size.x < r.size.y:
			sides.append([Vector3(r.position.x, 0, r.end.y), Vector3(0, 0, -1), Vector3(-1, 0, 0), r.size.y])
			sides.append([Vector3(r.end.x, 0, r.position.y), Vector3(0, 0, 1), Vector3(1, 0, 0), r.size.y])
		else:
			sides.append([Vector3(r.position.x, 0, r.position.y), Vector3(1, 0, 0), Vector3(0, 0, -1), r.size.x])
			sides.append([Vector3(r.end.x, 0, r.end.y), Vector3(-1, 0, 0), Vector3(0, 0, 1), r.size.x])
		for sd in sides:
			var ln: float = sd[3]
			if ln < 0.2: continue
			var w := int(ceil(ln / 0.25))
			if x + w + 2 > WALL_ATLAS_W: x = 0; y += shelf; shelf = 0
			faces.append({o = sd[0], t = sd[1], n = sd[2], len = ln, w = w, rows = rows, h = h, ax = x + 1, ay = y + 1})
			x += w + 2; shelf = maxi(shelf, rows + 2)
	return {faces = faces, size = Vector2i(WALL_ATLAS_W, maxi(y + shelf, 1))}


## The overlay mesh: a quad just off each wall face, its UVs on that face's strip.
static func _wall_mesh(lay: Dictionary, view: String) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sz: Vector2i = lay.size
	var bands := [Vector2(0.0, CAP.x)] if view == "top" else [Vector2(0.0, CAP.x), Vector2(CAP.y, 99.0)]
	for f in lay.faces:
		var h: float = f.h
		for b in bands:
			var y0: float = b.x; var y1: float = minf(b.y, h)
			if y1 <= y0: continue
			var o: Vector3 = f.o + f.n * WALL_OUT
			var t: Vector3 = f.t; var ln: float = f.len
			var pts := [o + Vector3(0, y0, 0), o + t * ln + Vector3(0, y0, 0), o + t * ln + Vector3(0, y1, 0), o + Vector3(0, y1, 0)]
			var uv := []
			for q in [[0.0, y0], [ln, y0], [ln, y1], [0.0, y1]]:
				var u: float = (float(f.ax) + q[0] / ln * float(f.w)) / sz.x
				var v: float = (float(f.ay) + (1.0 - q[1] / h) * float(f.rows)) / sz.y
				uv.append(Vector2(u, v))
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_uv(uv[idx]); st.add_vertex(pts[idx])
	return st.commit()


## Lays the walls' baked light on them (like apply() for the floors). `walls`: the drawn wall rects.
static func apply_walls(walls: Array, ceil_y: float, top_parent: Node3D, fpp_parent: Node3D) -> void:
	for l in OfficeFloors.LEVELS:
		for view in ["top", "fpp"]:
			var p := wall_path(l, view)
			if not ResourceLoader.exists(p): continue
			var tex: Texture2D = load(p)
			var lay := _wall_layout(l, walls, wall_height(l, view, ceil_y))
			if lay.faces.is_empty() or Vector2i(tex.get_size()) != lay.size:
				push_warning("baked wall light %s doesn't fit the walls: re-bake (-- --bake-light)" % p); continue
			var m := ShaderMaterial.new(); m.shader = _shader(true)
			m.set_shader_parameter("light", tex)
			m.render_priority = -2
			var mi := MeshInstance3D.new(); mi.mesh = _wall_mesh(lay, view); mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.name = "BakedWalls%d_%s" % [l, view]
			(top_parent if view == "top" else fpp_parent).add_child(mi)


## The ceilings' baked light (first person), just under each indoor ceiling. False if not baked.
static func apply_ceilings(ceil_y: float, parent: Node3D) -> bool:
	var any := false
	for l in OfficeFloors.LEVELS:
		var p := path(l, "ceil")
		if l in OfficeFloors.OPEN or not ResourceLoader.exists(p): continue
		var sh := Shader.new(); sh.code = CEIL_SHADER
		var m := ShaderMaterial.new(); m.shader = sh
		var r := area(l)
		m.set_shader_parameter("light", load(p))
		m.set_shader_parameter("area", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
		m.render_priority = -2
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new(); pm.size = r.size
		mi.mesh = pm; mi.material_override = m
		mi.position = Vector3(r.get_center().x, ceil_y - 0.006, r.get_center().y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.name = "BakedCeiling%d" % l
		parent.add_child(mi)
		any = true
	return any


const CEIL_SHADER := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D light : filter_linear, repeat_disable;
uniform vec4 area;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 c = texture(light, (wp.xz - area.xy) / area.zw).rgb;
	ALBEDO = vec3(0.0);
	ALPHA = 0.75 * (1.0 - dot(c, vec3(0.299, 0.587, 0.114)));
}"""


static var _sh: Shader
static var _sh_wall: Shader
## Darkens the floor under it to the baked light: black, as see-through as the light is bright.
## (The multiply blend comes out black in the web renderer: alpha does the same multiply.)
static func _shader(wall := false) -> Shader:
	if wall and _sh_wall != null: return _sh_wall
	if not wall and _sh != null: return _sh
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, %s, fog_disabled, shadows_disabled;
uniform sampler2D light : %s, repeat_disable;
void fragment() {
	vec3 c = texture(light, UV).rgb;
	ALBEDO = vec3(0.0);
	ALPHA = %s * (1.0 - dot(c, vec3(0.299, 0.587, 0.114)));
}""" % (["cull_disabled", "filter_linear", "0.3"] if wall else ["cull_back", "filter_linear_mipmap", "1.0"])
	if wall: _sh_wall = sh
	else: _sh = sh
	return sh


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
	if OS.get_cmdline_user_args().has("--near-only"):     # just the near city map
		await _bake_city()
		print("BAKE done in %d s" % ((Time.get_ticks_msec() - t0) / 1000))
		return
	if OS.get_cmdline_user_args().has("--far-only"):      # just the far city map
		await _bake_city_far()
		print("BAKE done in %d s" % ((Time.get_ticks_msec() - t0) / 1000))
		return
	for l in OfficeFloors.LEVELS:
		var views := ["top"] if l in OfficeFloors.OPEN else ["top", "fpp"]
		for view in views:
			var t1 := Time.get_ticks_msec()
			var img := _bake_level(l, view)
			img.save_png(ProjectSettings.globalize_path(path(l, view)))
			if l in OfficeFloors.OPEN:     # outdoors there's no ceiling: the same light both ways
				img.save_png(ProjectSettings.globalize_path(path(l, "fpp")))
			print("BAKE level %d %s: %d ms" % [l, view, Time.get_ticks_msec() - t1])
			if view == "fpp":          # the ceiling over it, lit by what comes back off that floor
				var t2 := Time.get_ticks_msec()
				_bake_level(l, "ceil", img).save_png(ProjectSettings.globalize_path(path(l, "ceil")))
				print("BAKE ceiling %d: %d ms" % [l, Time.get_ticks_msec() - t2])
	for l in OfficeFloors.LEVELS:
		var views := ["top"] if l in OfficeFloors.OPEN else ["top", "fpp"]
		for view in views:
			var t1 := Time.get_ticks_msec()
			var img := _bake_walls(l, view)
			if img == null: continue
			img.save_png(ProjectSettings.globalize_path(wall_path(l, view)))
			if l in OfficeFloors.OPEN: img.save_png(ProjectSettings.globalize_path(wall_path(l, "fpp")))
			print("BAKE walls %d %s: %d ms" % [l, view, Time.get_ticks_msec() - t1])
	if not OS.get_cmdline_user_args().has("--no-city"):
		await _bake_city()
		await _bake_city_far()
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
		if _moves(mi) or _see_through(null, mi): continue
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
	for l in OfficeFloors.LEVELS:        # the floor itself (walls see it below them)
		var r := area(l)
		var f := PackedVector3Array()
		var a := Vector3(r.position.x, 0.0, r.position.y); var b := Vector3(r.end.x, 0.0, r.position.y)
		var c := Vector3(r.end.x, 0.0, r.end.y); var d := Vector3(r.position.x, 0.0, r.end.y)
		f.append_array([a, b, c, a, c, d])
		faces[MASK_TOP].append_array(f)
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


static func _see_through(_self, mi: MeshInstance3D) -> bool:
	var m := mi.material_override
	if m == null and mi.mesh.get_surface_count() > 0: m = mi.get_active_material(0)
	if m is ShaderMaterial: return true
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	return false


func _bake_level(l: int, view: String, below: Image = null) -> Image:
	var r := area(l)
	var w := int(r.size.x / TEXEL); var h := int(r.size.y / TEXEL)
	var mask := MASK_TOP if view == "top" else MASK_TOP | MASK_FPP
	var is_ceil := view == "ceil"
	var cy: float = main.FPP_CEIL - 0.03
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
			var p := Vector3(x, cy if is_ceil else 0.06, z)
			if l in OfficeFloors.OPEN and not is_ceil:     # outdoors: on top of a pavement, a lawn, a kerb
				_q.from = Vector3(x, 2.5, z); _q.to = Vector3(x, -0.05, z)
				var g := _space.intersect_ray(_q)
				if not g.is_empty() and g.position.y > 0.04 and g.position.y < GROUND_TOP and g.normal.y > 0.9:
					p.y = g.position.y + 0.06
			# sky: what share of it this spot sees; light off walls and ceiling for the rest,
			# less of it the closer they are (the dark under a desk, along the foot of a wall)
			var rot := rng.randf() * TAU
			var cs := cos(rot); var sn := sin(rot)
			var e := 0.0
			for d in _dirs:
				var dir := Vector3(d.x * cs - d.z * sn, -d.y if is_ceil else d.y, d.x * sn + d.z * cs)
				_q.from = p; _q.to = p + dir * 40.0
				var hit := _space.intersect_ray(_q)
				if hit.is_empty(): e += 1.0
				elif is_ceil:
					var hp: Vector3 = hit.position
					var near := clampf(p.distance_to(hp) / 2.6, 0.0, 1.0)
					if hp.y < 0.1:     # the floor: as bright as its own baked light there
						var fi := clampi(int((hp.x - r.position.x) / TEXEL), 0, w - 1)
						var fj := clampi(int((hp.z - r.position.y) / TEXEL), 0, h - 1)
						e += below.get_pixel(fi, fj).get_luminance() * near
					else: e += 0.45 * near
				else: e += 0.38 * clampf(p.distance_to(hit.position) / 2.6, 0.0, 1.0)
			e /= RAYS
			var c := Color(e, e, e)
			# the room lamps, with their shadows (not on the ceiling: they shine down from it)
			for lp in (lamps if not is_ceil else []):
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


## Light on each wall face: sky (from above, as far as the walls, furniture and ceiling let it in) and
## light back off the floor and the walls around, less of it close to something; plus the lamps.
func _bake_walls(l: int, view: String) -> Image:
	var h := wall_height(l, view, main.FPP_CEIL)
	var lay := _wall_layout(l, main.wall_rects, h)
	if lay.faces.is_empty(): return null
	_q.collision_mask = MASK_TOP if view == "top" else MASK_TOP | MASK_FPP
	var lamps: Array = []
	for om in main.floors.lights.get(l, []):
		var o := om as OmniLight3D
		lamps.append([o.global_position, o.omni_range, o.light_energy, o.light_color])
	var sz: Vector2i = lay.size
	var img := Image.create(sz.x, sz.y, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	var rng := RandomNumberGenerator.new(); rng.seed = 99 + l
	var all: Array = []      # [face, PackedFloat32Array of luminance, rows x w]
	var lums := PackedFloat32Array()
	for f in lay.faces:
		var w: int = f.w; var rows: int = f.rows
		var n: Vector3 = f.n; var t: Vector3 = f.t
		var vals := PackedFloat32Array(); vals.resize(w * rows)
		for j in rows:
			var y := (float(j) + 0.5) / rows * h
			for i in w:
				var p: Vector3 = f.o + t * ((float(i) + 0.5) / w * f.len) + Vector3(0, y, 0) + n * 0.03
				var rot := rng.randf() * TAU
				var cs := cos(rot); var sn := sin(rot)
				var e := 0.0
				for d in _dirs:
					# the hemisphere turned to face out of the wall: d.y (up in the floor's frame) along n
					var a := d.x * cs - d.z * sn; var b := d.x * sn + d.z * cs
					var dir: Vector3 = n * d.y + t * a + Vector3(0, b, 0)
					_q.from = p; _q.to = p + dir * 40.0
					var hit := _space.intersect_ray(_q)
					if hit.is_empty(): e += 1.0 if dir.y > 0.0 else 0.4
					else: e += 0.38 * clampf(p.distance_to(hit.position) / 2.6, 0.0, 1.0)
				e /= RAYS
				for lp in lamps:
					var lpos: Vector3 = lp[0]
					var to := lpos - p
					var dd := to.length()
					if dd > float(lp[1]) or dd < 0.01: continue
					var ct := to.dot(n) / dd
					if ct <= 0.0: continue
					_q.from = p; _q.to = lpos.lerp(p, 0.04)
					if not _space.intersect_ray(_q).is_empty(): continue
					var fall := pow(clampf(1.0 - pow(dd / float(lp[1]), 4.0), 0.0, 1.0), 2.0)
					e += LAMP_K * float(lp[2]) * ct * fall / (dd * dd + 1.0) * lp[3].get_luminance()
				vals[j * w + i] = e
		# soften the noise along the face
		var sm := vals.duplicate()
		for j in rows:
			for i in w:
				var s := 0.0; var c := 0.0
				for dj in range(-1, 2):
					for di in range(-1, 2):
						var ii := i + di; var jj := j + dj
						if ii < 0 or jj < 0 or ii >= w or jj >= rows: continue
						var wt := 2.0 if di == 0 and dj == 0 else 1.0
						s += vals[jj * w + ii] * wt; c += wt
				sm[j * w + i] = s / c
				lums.append(sm[j * w + i])
		all.append([f, sm])
	lums.sort()
	var ref := maxf(lums[int(lums.size() * 0.9)], 0.001)
	for it in all:
		var f: Dictionary = it[0]; var sm: PackedFloat32Array = it[1]
		var w: int = f.w; var rows: int = f.rows
		for j in rows:
			for i in w:
				var v := clampf(sm[j * w + i] / ref, FLOOR_MIN + 0.1, 1.0)
				# image rows run top down: row 0 of the strip is the top of the wall
				img.set_pixel(f.ax + i, f.ay + (rows - 1 - j), Color(v, v, v))
		# a border copied from the edge (no bleed from the next strip when filtering)
		for j in range(-1, rows + 1):
			for i in range(-1, w + 1):
				if i >= 0 and i < w and j >= 0 and j < rows: continue
				var ci := clampi(i, 0, w - 1); var cj := clampi(j, 0, rows - 1)
				img.set_pixel(f.ax + i, f.ay + j, img.get_pixel(f.ax + ci, f.ay + cj))
	return img


# ---------------------------------------------------------------- furniture
## Furniture is built from models when the office loads, so it has no texture of its own to bake into.
## Instead each piece gets a see-through second coat (material_overlay) that reads the floor's baked
## light where it stands: darker in a dark corner or tucked under a desk, darker low down and on its
## undersides (the light off the floor doesn't reach there), hardly at all on tops facing up.

const FURN_SHADER := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled, shadows_disabled;
uniform sampler2D light : filter_linear, repeat_disable;
uniform vec4 area;          // the level's floor: x, z, width, depth
uniform float strength = 0.7;
uniform bool ground = false;   // raised ground outdoors: its top takes the map in full, like the floor
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 uv = (wp.xz - area.xy) / area.zw;
	float l = dot(texture(light, uv).rgb, vec3(0.299, 0.587, 0.114));
	float low = 1.0 - clamp(wp.y / 1.5, 0.0, 1.0);
	float dark = (1.0 - l) * (0.35 + 0.65 * low);
	dark += 0.3 * clamp(-wn.y, 0.0, 1.0) + 0.12 * low;
	dark *= 1.0 - 0.85 * clamp(wn.y, 0.0, 1.0);
	ALBEDO = vec3(0.0);
	ALPHA = strength * clamp(dark, 0.0, 1.0);
	if (ground && wn.y > 0.7) { ALPHA = 1.0 - l; }
}"""

static var _furn: Dictionary = {}      # level -> [ShaderMaterial, top texture, fpp texture]


static func apply_furniture(main: Node, fpp: bool) -> int:
	_furn.clear()
	var sh := Shader.new(); sh.code = FURN_SHADER
	for l in OfficeFloors.LEVELS:
		if not ResourceLoader.exists(path(l, "top")): continue
		var m := ShaderMaterial.new(); m.shader = sh
		var r := area(l)
		m.set_shader_parameter("area", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
		var top: Texture2D = load(path(l, "top"))
		var fp: Texture2D = load(path(l, "fpp")) if ResourceLoader.exists(path(l, "fpp")) else top
		var gm := m.duplicate() as ShaderMaterial
		gm.set_shader_parameter("ground", true)
		_furn[l] = [m, top, fp, gm]
	if _furn.is_empty(): return 0
	set_view(fpp)
	var world: Node3D = main.world
	var shell: Node3D = main.fpp_shell
	var wall_m: Material = main.wall_rects_material if "wall_rects_material" in main else null
	var n := 0
	for node in world.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.material_overlay != null: continue
		if mi.mesh is PlaneMesh or mi.mesh is QuadMesh or mi.has_meta("floor"): continue
		if shell.is_ancestor_of(mi) or mi.name.begins_with("Baked"): continue
		if wall_m != null and mi.material_override == wall_m: continue
		var bb: AABB = mi.global_transform * mi.get_aabb()
		var gc := bb.get_center()
		var gl := OfficeFloors.level_of(gc.x)
		if gl in OfficeFloors.OPEN and _furn.has(gl) and bb.end.y < GROUND_TOP and bb.end.y > 0.04 and maxf(bb.size.x, bb.size.z) > 1.5 \
				and area(gl).grow(1.0).has_point(Vector2(gc.x, gc.z)) and not _see_through(null, mi):
			mi.material_overlay = _furn[gl][3]; n += 1      # raised ground outdoors
			continue
		if bb.size.y < 0.05 or bb.position.y > 2.4: continue          # flat, or up on the ceiling
		if bb.size.x > 7.0 or bb.size.z > 7.0: continue                 # floors and big shells
		if bb.size.x < 0.5 and bb.size.z > 2.0 or bb.size.z < 0.5 and bb.size.x > 2.0: continue   # walls (baked on their own)
		var c := bb.get_center()
		var l := OfficeFloors.level_of(c.x)
		if not _furn.has(l) or not area(l).has_point(Vector2(c.x, c.z)): continue
		if _see_through(null, mi): continue
		mi.material_overlay = _furn[l][0]
		n += 1
	print("BAKE furniture overlays: ", n)
	return n


## The view from above and first person have their own floor light: furniture follows it.
static func set_view(fpp: bool) -> void:
	for l in _furn:
		for k in [0, 3]:
			(_furn[l][k] as ShaderMaterial).set_shader_parameter("light", _furn[l][2] if fpp else _furn[l][1])


# ---------------------------------------------------------------- the city streets
## The streets round the parking (office_city.gd): 1 m a pixel out to CITY_R, sky only (what the
## houses, shops and trees leave of it). City ground lies just under the parking's floor, so one
## overlay a few millimetres over the streets darkens them and the parking's floor hides it there.

const CITY_R := 400.0
const CITY_TEXEL := 1.0
const CITY_RAYS := 32
const MASK_CITY := 4


static func city_area() -> Rect2:
	var ox := float(OfficeFloors.X[0])
	return Rect2(ox - CITY_R, -CITY_R, CITY_R * 2.0, CITY_R * 2.0)


static func apply_city(city) -> void:
	var p := LIGHT_DIR + "city.png"
	if city == null or city.root == null or not ResourceLoader.exists(p): return
	var r := city_area()
	var m := ShaderMaterial.new(); m.shader = Shader.new(); m.shader.code = CEIL_SHADER.replace("0.75 *", "1.0 *").replace("cull_disabled", "cull_back")
	m.set_shader_parameter("light", load(p))
	m.set_shader_parameter("area", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	m.render_priority = -2
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = r.size
	mi.mesh = pm; mi.material_override = m
	mi.position = Vector3(r.get_center().x, -0.006, r.get_center().y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "BakedCity"
	(city.root as Node3D).add_child(mi)


func _bake_city() -> void:
	var city = main.city
	if city == null or city.data.is_empty(): return
	var t0 := Time.get_ticks_msec()
	# build every chunk near the parking, then make its buildings and tree crowns solid
	var reach := CITY_R + OfficeCity.CHUNK
	for k in city.chunks:
		var kk: Vector2i = k
		var c := (Vector2(kk) + Vector2(0.5, 0.5)) * OfficeCity.CHUNK
		if c.length() < reach and not city.built.has(kk): city._build(kk)
	var f := PackedVector3Array()
	for node in (city.root as Node3D).find_children("*", "", true, false):
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.material_override != city.bld_m or mi.mesh == null: continue
			f.append_array(mi.global_transform * mi.mesh.get_faces())
		elif node is MultiMeshInstance3D:
			var mm: MultiMesh = (node as MultiMeshInstance3D).multimesh
			if mm == null or mm.mesh != city.crown_mesh: continue
			var faces: PackedVector3Array = mm.mesh.get_faces()
			var base: Transform3D = (node as Node3D).global_transform
			for i in mm.instance_count:
				f.append_array(base * mm.get_instance_transform(i) * faces)
	var sh := ConcavePolygonShape3D.new(); sh.set_faces(f); sh.backface_collision = true
	var body := StaticBody3D.new(); body.collision_layer = MASK_CITY; body.collision_mask = 0
	var cs := CollisionShape3D.new(); cs.shape = sh
	body.add_child(cs); (main.world as Node3D).add_child(body)
	print("BAKE city occluders: %d triangles" % (f.size() / 3))
	for i in 3: await main.get_tree().physics_frame
	_q.collision_mask = MASK_CITY | MASK_TOP
	var r := city_area()
	var w := int(r.size.x / CITY_TEXEL); var h := int(r.size.y / CITY_TEXEL)
	var park := area(0)
	var dirs: Array[Vector3] = []
	for i in CITY_RAYS:
		var u := (float(i) + 0.5) / CITY_RAYS
		var rr := sqrt(u); var phi := TAU * _radical(i)
		dirs.append(Vector3(rr * cos(phi), sqrt(1.0 - u), rr * sin(phi)))
	var rng := RandomNumberGenerator.new(); rng.seed = 2026
	var vals := PackedFloat32Array(); vals.resize(w * h)
	for j in h:
		for i in w:
			var x := r.position.x + (i + 0.5) * CITY_TEXEL
			var z := r.position.y + (j + 0.5) * CITY_TEXEL
			if park.grow(-0.5).has_point(Vector2(x, z)): vals[j * w + i] = -1.0; continue
			var p := Vector3(x, 0.05, z)
			var rot := rng.randf() * TAU
			var cs2 := cos(rot); var sn := sin(rot)
			var e := 0.0
			for d in dirs:
				var dir := Vector3(d.x * cs2 - d.z * sn, d.y, d.x * sn + d.z * cs2)
				_q.from = p; _q.to = p + dir * 80.0
				var hit := _space.intersect_ray(_q)
				if hit.is_empty(): e += 1.0
				else: e += 0.12 * clampf(p.distance_to(hit.position) / 28.0, 0.0, 1.0)
			vals[j * w + i] = e / CITY_RAYS
		if j % 100 == 0: print("BAKE city row %d / %d" % [j, h])
	var img := Image.create(w, h, true, Image.FORMAT_RGB8)
	for j in h:
		for i in w:
			var k := j * w + i
			if vals[k] < 0.0: img.set_pixel(i, j, Color.WHITE); continue
			var s := 0.0; var n := 0.0
			for dj in range(-2, 3):
				for di in range(-2, 3):
					var ii := i + di; var jj := j + dj
					if ii < 0 or jj < 0 or ii >= w or jj >= h or vals[jj * w + ii] < 0.0: continue
					var wt := 2.0 if di == 0 and dj == 0 else 1.0
					s += vals[jj * w + ii] * wt; n += wt
			var v := clampf(pow((s / n) / 0.92, 2.2), 0.22, 1.0)
			img.set_pixel(i, j, Color(v, v, v))
	img.save_png(ProjectSettings.globalize_path(LIGHT_DIR + "city.png"))
	print("BAKE city: %d s" % ((Time.get_ticks_msec() - t0) / 1000))


## The rest of the city: 2 m a pixel over all of it (the near map, 1 m, stays where it is: this one
## is left clear there). Baked in TILE-sized squares, each with only the buildings round it made solid.
const FAR_TEXEL := 2.0
const FAR_RAYS := 24
const TILE := 400.0


static func city_far_area(city) -> Rect2:
	var b: Array = city.data.bounds
	var ox := float(OfficeFloors.X[0])
	return Rect2(ox + float(b[0]), float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1]))


static func apply_city_far(city) -> void:
	var p := LIGHT_DIR + "city_far.png"
	if city == null or city.root == null or city.data.is_empty() or not ResourceLoader.exists(p): return
	var r := city_far_area(city)
	var m := ShaderMaterial.new(); m.shader = Shader.new(); m.shader.code = CEIL_SHADER.replace("0.75 *", "1.0 *").replace("cull_disabled", "cull_back")
	m.set_shader_parameter("light", load(p))
	m.set_shader_parameter("area", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	m.render_priority = -2
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = r.size
	mi.mesh = pm; mi.material_override = m
	mi.position = Vector3(r.get_center().x, -0.007, r.get_center().y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "BakedCityFar"
	(city.root as Node3D).add_child(mi)


func _city_faces(city, region: Rect2) -> PackedVector3Array:
	# region in the city's own coordinates (x without the parking's offset)
	var f := PackedVector3Array()
	for k in city.chunks:
		var kk: Vector2i = k
		var cr := Rect2(Vector2(kk) * OfficeCity.CHUNK, Vector2(OfficeCity.CHUNK, OfficeCity.CHUNK))
		if not cr.intersects(region): continue
		if not city.built.has(kk): city._build(kk)
		var node: Node3D = city.built[kk]
		for n in node.find_children("*", "", true, false):
			if n is MeshInstance3D:
				var mi := n as MeshInstance3D
				if mi.material_override != city.bld_m or mi.mesh == null: continue
				f.append_array(mi.global_transform * mi.mesh.get_faces())
			elif n is MultiMeshInstance3D:
				var mm: MultiMesh = (n as MultiMeshInstance3D).multimesh
				if mm == null or mm.mesh != city.crown_mesh: continue
				var faces: PackedVector3Array = mm.mesh.get_faces()
				var base: Transform3D = (n as Node3D).global_transform
				for i in mm.instance_count: f.append_array(base * mm.get_instance_transform(i) * faces)
	return f


func _bake_city_far() -> void:
	var city = main.city
	if city == null or city.data.is_empty(): return
	var t0 := Time.get_ticks_msec()
	var r := city_far_area(city)
	var near := city_area()
	var ox := float(OfficeFloors.X[0])
	var w := int(r.size.x / FAR_TEXEL); var h := int(r.size.y / FAR_TEXEL)
	var vals := PackedFloat32Array(); vals.resize(w * h); vals.fill(-1.0)
	var dirs: Array[Vector3] = []
	for i in FAR_RAYS:
		var u := (float(i) + 0.5) / FAR_RAYS
		var rr := sqrt(u); var phi := TAU * _radical(i)
		dirs.append(Vector3(rr * cos(phi), sqrt(1.0 - u), rr * sin(phi)))
	var rng := RandomNumberGenerator.new(); rng.seed = 2027
	_q.collision_mask = MASK_CITY
	var tiles_x := int(ceil(r.size.x / TILE)); var tiles_z := int(ceil(r.size.y / TILE))
	for tz in tiles_z:
		for tx in tiles_x:
			var tr := Rect2(r.position + Vector2(tx, tz) * TILE, Vector2(TILE, TILE)).intersection(r)
			if near.encloses(tr): continue
			var f := _city_faces(city, Rect2(tr.position - Vector2(ox, 0), tr.size).grow(90.0))
			if f.is_empty():
				# nothing here to shade the ground: leave it open sky
				var i0 := int((tr.position.x - r.position.x) / FAR_TEXEL); var j0 := int((tr.position.y - r.position.y) / FAR_TEXEL)
				for j in range(j0, mini(h, j0 + int(tr.size.y / FAR_TEXEL))):
					for i in range(i0, mini(w, i0 + int(tr.size.x / FAR_TEXEL))): vals[j * w + i] = 1.0
				continue
			var sh := ConcavePolygonShape3D.new(); sh.set_faces(f); sh.backface_collision = true
			var body := StaticBody3D.new(); body.collision_layer = MASK_CITY; body.collision_mask = 0
			var cs := CollisionShape3D.new(); cs.shape = sh
			body.add_child(cs); (main.world as Node3D).add_child(body)
			for k in 2: await main.get_tree().physics_frame
			var i0 := int((tr.position.x - r.position.x) / FAR_TEXEL); var j0 := int((tr.position.y - r.position.y) / FAR_TEXEL)
			var i1 := mini(w, i0 + int(ceil(tr.size.x / FAR_TEXEL))); var j1 := mini(h, j0 + int(ceil(tr.size.y / FAR_TEXEL)))
			for j in range(j0, j1):
				for i in range(i0, i1):
					var x := r.position.x + (i + 0.5) * FAR_TEXEL
					var z := r.position.y + (j + 0.5) * FAR_TEXEL
					if near.grow(-1.0).has_point(Vector2(x, z)): continue
					var p := Vector3(x, 0.05, z)
					var rot := rng.randf() * TAU
					var c2 := cos(rot); var sn := sin(rot)
					var e := 0.0
					for d in dirs:
						var dir := Vector3(d.x * c2 - d.z * sn, d.y, d.x * sn + d.z * c2)
						_q.from = p; _q.to = p + dir * 80.0
						var hit := _space.intersect_ray(_q)
						if hit.is_empty(): e += 1.0
						else: e += 0.12 * clampf(p.distance_to(hit.position) / 28.0, 0.0, 1.0)
					vals[j * w + i] = e / FAR_RAYS
			body.queue_free()
			for k in 2: await main.get_tree().physics_frame
			print("BAKE city far tile %d,%d: %d triangles" % [tx, tz, f.size() / 3])
	var img := Image.create(w, h, true, Image.FORMAT_RGB8)
	for j in h:
		for i in w:
			var k := j * w + i
			if vals[k] < 0.0: img.set_pixel(i, j, Color.WHITE); continue
			var s := 0.0; var n := 0.0
			for dj in range(-2, 3):
				for di in range(-2, 3):
					var ii := i + di; var jj := j + dj
					if ii < 0 or jj < 0 or ii >= w or jj >= h or vals[jj * w + ii] < 0.0: continue
					var wt := 2.0 if di == 0 and dj == 0 else 1.0
					s += vals[jj * w + ii] * wt; n += wt
			var v := clampf(pow((s / n) / 0.92, 2.2), 0.22, 1.0)
			img.set_pixel(i, j, Color(v, v, v))
	img.save_png(ProjectSettings.globalize_path(LIGHT_DIR + "city_far.png"))
	print("BAKE city far: %d s" % ((Time.get_ticks_msec() - t0) / 1000))
