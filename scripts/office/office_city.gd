class_name OfficeCity
extends RefCounted
## The neighbourhood round the office on the ground level: about 1.5 km of DHA Rahbar's real roads in
## every direction (OpenStreetMap), with houses, plazas, trees and the canal made to fit them
## (tools/office_city.py writes assets/office/city.json). Walk, ride or drive anywhere in it.
##
## It is built in square chunks as you come near (a few a frame) and each chunk hides past SHOW metres,
## so the browser only ever draws the part round you. Collision is the plots (houses and plazas behind
## their boundary walls) and the canal's banks, looked up in a grid.
##
## Buildings use one shader: plain walls, windows per floor for houses, shop fronts and sign boards for
## plazas, and in the high camera (not first person) anything between the camera and you is cut away so
## you never lose sight of yourself between houses.

const CHUNK := 160.0
const SHOW := 560.0             # metres: chunks further than this aren't drawn
const BUILD_R := 640.0          # build chunks this close to the camera
const CELL := 32.0              # collision grid
const HOUSE_COLS := [Color(0.93, 0.9, 0.82), Color(0.96, 0.95, 0.92), Color(0.86, 0.8, 0.68), Color(0.8, 0.8, 0.78),
	Color(0.72, 0.42, 0.3), Color(0.9, 0.84, 0.66), Color(0.95, 0.9, 0.72), Color(0.82, 0.86, 0.84), Color(0.62, 0.6, 0.58), Color(0.9, 0.78, 0.7)]
const SHOP_COLS := [Color(0.85, 0.85, 0.86), Color(0.78, 0.74, 0.68), Color(0.56, 0.6, 0.66), Color(0.9, 0.88, 0.82),
	Color(0.7, 0.5, 0.4), Color(0.66, 0.68, 0.7), Color(0.92, 0.9, 0.86), Color(0.5, 0.52, 0.56)]
const ROAD := Color(0.2, 0.2, 0.22)
const VERGE := Color(0.62, 0.6, 0.56)
const GROUND := Color(0.5, 0.5, 0.38)

var main
var ox := 0.0
var data: Dictionary = {}
var grid := {}                  # Vector2i -> PackedFloat32Array, 6 floats a box (cx, cz, ux, uz, half along u, half across)
var chunks := {}                # Vector2i -> {roads, houses, shops, empty, trees, water}
var built := {}                 # Vector2i -> Node3D
var root: Node3D
var flat_m: StandardMaterial3D
var water_m: StandardMaterial3D
var bld_m: ShaderMaterial
var trunk_mesh: Mesh
var crown_mesh: Mesh


func setup(m) -> void:
	main = m
	ox = float(OfficeFloors.X[0])
	var f := FileAccess.open("res://assets/office/city.json", FileAccess.READ)
	if f == null: push_warning("no city.json"); return
	data = JSON.parse_string(f.get_as_text())
	root = Node3D.new(); root.name = "City"; main.world.add_child(root)
	_materials()
	_index()
	# the ground under it all (the parking's own floor sits just above it)
	var b: Array = data.bounds
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new()
	pm.size = Vector2(float(b[2]) - float(b[0]) + 400.0, float(b[3]) - float(b[1]) + 400.0)
	g.mesh = pm; g.material_override = _flat(GROUND, 1.0); g.position = Vector3(ox, -0.06, 0)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(g)


func _flat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough
	return m


func _materials() -> void:
	flat_m = StandardMaterial3D.new(); flat_m.vertex_color_use_as_albedo = true; flat_m.roughness = 0.95
	water_m = StandardMaterial3D.new(); water_m.albedo_color = Color(0.22, 0.36, 0.38); water_m.roughness = 0.08; water_m.metallic = 0.2
	bld_m = ShaderMaterial.new(); bld_m.shader = load("res://scripts/office/office_city.gdshader")
	var trunk := CylinderMesh.new(); trunk.top_radius = 0.14; trunk.bottom_radius = 0.22; trunk.height = 2.6; trunk.radial_segments = 6; trunk.rings = 1
	trunk.material = _flat(Color(0.36, 0.26, 0.18), 0.9)
	trunk_mesh = trunk
	var crown := SphereMesh.new(); crown.radius = 2.0; crown.height = 3.2; crown.radial_segments = 8; crown.rings = 5
	crown.material = bld_m       # the building shader (plain, coloured per tree): cut away too when it would hide you
	crown_mesh = crown


# ---------------------------------------------------------------- collision
func _key(x: float, z: float, size: float) -> Vector2i:
	return Vector2i(floori(x / size), floori(z / size))


func _index() -> void:
	for w in data.walls:
		var cx: float = w[0]; var cz: float = w[1]; var ux: float = w[2]; var uz: float = w[3]; var a: float = w[4]; var b: float = w[5]
		var ex := absf(ux) * a + absf(uz) * b + 1.0; var ez := absf(uz) * a + absf(ux) * b + 1.0
		for i in range(floori((cx - ex) / CELL), floori((cx + ex) / CELL) + 1):
			for j in range(floori((cz - ez) / CELL), floori((cz + ez) / CELL) + 1):
				var k := Vector2i(i, j)
				if not grid.has(k): grid[k] = PackedFloat32Array()
				grid[k].append_array(PackedFloat32Array([cx, cz, ux, uz, a, b]))
	for kind in ["houses", "shops", "empty", "trees"]:
		for h in data[kind]: _chunk(float(h[0]), float(h[1]))[kind].append(h)
	for r in data.roads:
		var p: Array = r.p
		for i in range(0, p.size() - 2, 2):     # each segment goes to the chunk of its middle
			var c := _chunk((float(p[i]) + float(p[i + 2])) / 2.0, (float(p[i + 1]) + float(p[i + 3])) / 2.0)
			c.roads.append([r, i])
	for w in data.water:
		var p: Array = w.p
		for i in range(0, p.size() - 2, 2):
			_chunk((float(p[i]) + float(p[i + 2])) / 2.0, (float(p[i + 1]) + float(p[i + 3])) / 2.0).water.append([w, i])


func _chunk(x: float, z: float) -> Dictionary:
	var k := _key(x, z, CHUNK)
	if not chunks.has(k): chunks[k] = {roads = [], houses = [], shops = [], empty = [], trees = [], water = []}
	return chunks[k]


## Is p (map coordinates) inside a plot, a plaza or the canal? r: your radius.
func blocked(p: Vector2, r: float) -> bool:
	if data.is_empty(): return false
	var x := p.x - ox; var z := p.y
	var b: Array = data.bounds
	if x < float(b[0]) or x > float(b[2]) or z < float(b[1]) or z > float(b[3]): return true     # the edge of the map
	var boxes = grid.get(_key(x, z, CELL))
	if boxes == null: return false
	var bx: PackedFloat32Array = boxes
	for i in range(0, bx.size(), 6):
		var dx := x - bx[i]; var dz := z - bx[i + 1]
		var a := dx * bx[i + 2] + dz * bx[i + 3]
		var c := -dx * bx[i + 3] + dz * bx[i + 2]
		if absf(a) < bx[i + 4] + r and absf(c) < bx[i + 5] + r: return true
	return false


# ---------------------------------------------------------------- building, a few chunks a frame
## Each frame: build what's near the camera (nearest first), cut away what's between it and you.
func tick(cam: Camera3D, focus: Vector3, cut: bool) -> void:
	if data.is_empty(): return
	var here := OfficeFloors.level_of(cam.global_position.x) == 0
	root.visible = here
	if not here: return
	bld_m.set_shader_parameter("focus", focus)
	bld_m.set_shader_parameter("cut", 1.0 if cut else 0.0)
	var c := Vector2(cam.global_position.x - ox, cam.global_position.z)
	var want := []
	var n := int(ceil(BUILD_R / CHUNK))
	var ck := _key(c.x, c.y, CHUNK)
	for i in range(ck.x - n, ck.x + n + 1):
		for j in range(ck.y - n, ck.y + n + 1):
			var k := Vector2i(i, j)
			if built.has(k) or not chunks.has(k): continue
			var d := c.distance_to((Vector2(k) + Vector2(0.5, 0.5)) * CHUNK)
			if d < BUILD_R: want.append([d, k])
	want.sort_custom(func(a, b): return a[0] < b[0])
	var start := Time.get_ticks_msec()
	for w in want:
		_build(w[1])
		if Time.get_ticks_msec() - start > 12: break


func _build(k: Vector2i) -> void:
	var ch: Dictionary = chunks[k]
	var node := Node3D.new(); node.position = Vector3(ox, 0, 0)
	root.add_child(node); built[k] = node
	var flat := Mesher.new()
	var bld := Mesher.new()
	var wet := Mesher.new()
	for rs in ch.roads: _road(flat, rs[0], int(rs[1]))
	for ws in ch.water: _water(flat, wet, ws[0], int(ws[1]))
	for e in ch.empty: _empty(flat, e)
	for h in ch.houses: _house(flat, bld, h)
	for s in ch.shops: _shop(flat, bld, s)
	for m in [[flat, flat_m, false], [bld, bld_m, true], [wet, water_m, false]]:
		var ms: Mesher = m[0]
		if ms.v.is_empty(): continue
		var mi := MeshInstance3D.new(); mi.mesh = ms.commit(); mi.material_override = m[1]
		mi.visibility_range_end = SHOW; mi.visibility_range_end_margin = 20.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if m[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	if not ch.trees.is_empty():
		for part in [[trunk_mesh, 1.3], [crown_mesh, 3.6]]:
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
			mm.mesh = part[0]; mm.instance_count = ch.trees.size()
			for i in ch.trees.size():
				var t: Array = ch.trees[i]
				var s: float = [1.0, 1.25, 0.8][int(t[2]) % 3]
				var y: float = part[1] * s
				var tr := Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3(float(t[0]), y, float(t[1])))
				mm.set_instance_transform(i, tr)
				mm.set_instance_color(i, [Color(0.2, 0.38, 0.16), Color(0.26, 0.42, 0.18), Color(0.18, 0.33, 0.17)][int(t[2]) % 3])
			var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm
			mmi.visibility_range_end = SHOW * 0.7
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			node.add_child(mmi)


func _seg(p: Array, i: int) -> Array:
	return [Vector2(float(p[i]), float(p[i + 1])), Vector2(float(p[i + 2]), float(p[i + 3]))]


## One segment of a road: the footpath either side, the carriageway, lane dashes on the wide ones. The
## ends are pushed past the joint by half the width so bends and junctions close up.
func _road(f: Mesher, r: Dictionary, i: int) -> void:
	var ab := _seg(r.p, i)
	var a: Vector2 = ab[0]; var b: Vector2 = ab[1]
	var w: float = r.w; var o: float = r.o
	var d := (b - a).normalized()
	f.ribbon(a - d * (w * 0.5 + 2.0), b + d * (w * 0.5 + 2.0), w + 5.0, -0.04 + o * 0.001, VERGE)
	f.ribbon(a - d * w * 0.5, b + d * w * 0.5, w, -0.03 + o * 0.002, ROAD.lightened(0.02 * o))
	if w >= 8.0:
		var L := a.distance_to(b)
		var t := 2.0
		while t + 3.0 < L:
			f.ribbon(a + d * t, a + d * (t + 3.0), 0.14, -0.015 + o * 0.002, Color(0.9, 0.9, 0.86))
			t += 8.0


func _water(f: Mesher, wet: Mesher, w: Dictionary, i: int) -> void:
	var ab := _seg(w.p, i)
	var d: Vector2 = (ab[1] - ab[0]).normalized()
	var ww: float = w.w
	f.ribbon(ab[0] - d * 2.0, ab[1] + d * 2.0, ww + 4.0, -0.036, Color(0.42, 0.4, 0.34))
	wet.ribbon(ab[0] - d * ww * 0.5, ab[1] + d * ww * 0.5, ww, -0.02, Color(1, 1, 1))


## A plot's frame: centre, along (local +x), front (local -z, towards the road).
func _frame(h: Array) -> Array:
	var yaw: float = h[2]
	var ax := Vector2(cos(yaw), -sin(yaw))
	var fz := Vector2(sin(yaw), cos(yaw))      # local +z (the back)
	return [Vector2(float(h[0]), float(h[1])), ax, fz]


func _empty(f: Mesher, e: Array) -> void:
	var fr := _frame(e)
	f.quad_flat(fr[0], fr[1], fr[2], float(e[3]) * 0.5 - 0.3, float(e[4]) * 0.5 - 0.3, 0.008, Color(0.56, 0.48, 0.36))


## A DHA house on its plot: boundary wall with a gate, a front lawn and driveway, the house at the back
## with a porch slab over the door and a parapet round the flat roof.
func _house(f: Mesher, b: Mesher, h: Array) -> void:
	var fr := _frame(h)
	var c: Vector2 = fr[0]; var ax: Vector2 = fr[1]; var fz: Vector2 = fr[2]
	var W: float = float(h[3]) * 0.5; var D: float = float(h[4]) * 0.5
	var floors: int = h[5]; var style: int = h[6]
	var col: Color = HOUSE_COLS[style % HOUSE_COLS.size()]
	var wallc := col.darkened(0.12)
	var P := func(x: float, z: float) -> Vector2: return c + ax * x + fz * z
	# the yard: lawn, and a paved drive on the gate side
	f.quad_flat(c, ax, fz, W - 0.2, D - 0.2, 0.008, Color(0.33, 0.45, 0.22) if style % 3 != 0 else Color(0.6, 0.58, 0.54))
	var gx := -W + 2.2 if style % 2 == 0 else W - 2.2
	f.quad_flat(P.call(gx, -D * 0.45), ax, fz, 1.8, D * 0.55, 0.012, Color(0.55, 0.54, 0.52))
	# the boundary wall, the gate in the front wall
	var bh := 1.9
	b.box(P.call(0, D - 0.1), ax, fz, W, 0.12, 0.0, bh, wallc, 0)
	b.box(P.call(-W + 0.1, 0), ax, fz, 0.12, D, 0.0, bh, wallc, 0)
	b.box(P.call(W - 0.1, 0), ax, fz, 0.12, D, 0.0, bh, wallc, 0)
	var g0 := gx - 1.8; var g1 := gx + 1.8
	if g0 > -W: b.box(P.call((-W + g0) * 0.5, -D + 0.1), ax, fz, (g0 + W) * 0.5, 0.12, 0.0, bh, wallc, 0)
	if g1 < W: b.box(P.call((g1 + W) * 0.5, -D + 0.1), ax, fz, (W - g1) * 0.5, 0.12, 0.0, bh, wallc, 0)
	b.box(P.call(gx, -D + 0.1), ax, fz, 1.8, 0.05, 0.0, 1.8, Color(0.16, 0.16, 0.17), 0)      # the steel gate
	# the house: across the plot's width, set back behind the lawn
	var hz0 := -D + D * 0.72; var hz1 := D - 1.2
	var top := 3.3 * floors
	b.box(P.call(0, (hz0 + hz1) * 0.5), ax, fz, W - 1.0, (hz1 - hz0) * 0.5, 0.0, top, col, 1)
	b.box(P.call(0, (hz0 + hz1) * 0.5), ax, fz, W - 1.0, (hz1 - hz0) * 0.5, top, top + 0.9, col.darkened(0.05), 0)   # the parapet
	b.box(P.call(0, (hz0 + hz1) * 0.5), ax, fz, W - 1.25, (hz1 - hz0) * 0.5 - 0.25, top + 0.86, top + 0.88, Color(0.55, 0.52, 0.5), 0)   # the roof inside it
	b.box(P.call(0, hz0 - 1.0), ax, fz, W - 1.0, 1.0, 3.0, 3.25, col.darkened(0.2), 0)          # porch slab
	if floors > 1:     # a stair tower on the roof and a water tank
		b.box(P.call(W * 0.45, hz1 - 2.0), ax, fz, 1.6, 1.6, top, top + 2.6, col, 1)
		b.box(P.call(-W * 0.4, hz1 - 1.5), ax, fz, 0.6, 0.6, top + 0.9, top + 2.1, Color(0.15, 0.15, 0.16), 0)


## A plaza along the boulevard: shops behind glass on the ground floor under sign boards, offices above.
func _shop(f: Mesher, b: Mesher, s: Array) -> void:
	var fr := _frame(s)
	var c: Vector2 = fr[0]; var ax: Vector2 = fr[1]; var fz: Vector2 = fr[2]
	var W: float = float(s[3]) * 0.5; var D: float = float(s[4]) * 0.5
	var floors: int = s[5]; var style: int = s[6]
	var col: Color = SHOP_COLS[style % SHOP_COLS.size()]
	var top := 4.4 + 3.4 * (floors - 1)
	f.quad_flat(c - fz * (D + 1.5), ax, fz, W, 1.5, 0.014, Color(0.6, 0.58, 0.55))     # the paved front
	b.box(c, ax, fz, W - 0.1, D, 0.0, top, col, 2, float(style))
	b.box(c, ax, fz, W - 0.1, D, top, top + 1.0, col.darkened(0.1), 0)
	b.box(c, ax, fz, W - 0.35, D - 0.25, top + 0.96, top + 0.98, Color(0.5, 0.5, 0.5), 0)
	b.box(c - fz * (D + 0.9), ax, fz, W - 0.1, 0.9, 4.25, 4.45, col.darkened(0.3), 0)    # the canopy over the shop fronts


# ---------------------------------------------------------------- mesh building
class Mesher:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()

	func tri(a: Vector3, b: Vector3, d: Vector3, nn: Vector3, col: Color, ta := Vector2.ZERO, tb := Vector2.ZERO, td := Vector2.ZERO, k := Vector2.ZERO) -> void:
		v.append(a); v.append(b); v.append(d)
		for _i in 3: n.append(nn); c.append(col); uv2.append(k)
		uv.append(ta); uv.append(tb); uv.append(td)

	## a quad a b c d, clockwise seen from the front
	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, col: Color, u0 := Vector2.ZERO, u1 := Vector2.ZERO, k := Vector2.ZERO) -> void:
		var nn := (d - a).cross(b - a).normalized()
		tri(a, b, cc, nn, col, Vector2(u0.x, u0.y), Vector2(u1.x, u0.y), Vector2(u1.x, u1.y), k)     # Godot: clockwise is the front
		tri(a, cc, d, nn, col, Vector2(u0.x, u0.y), Vector2(u1.x, u1.y), Vector2(u0.x, u1.y), k)

	func ribbon(a: Vector2, b: Vector2, w: float, y: float, col: Color) -> void:
		var d := (b - a).normalized(); var s := Vector2(-d.y, d.x) * w * 0.5
		quad(Vector3(a.x - s.x, y, a.y - s.y), Vector3(b.x - s.x, y, b.y - s.y), Vector3(b.x + s.x, y, b.y + s.y), Vector3(a.x + s.x, y, a.y + s.y), col)

	func quad_flat(cen: Vector2, ax: Vector2, fz: Vector2, hw: float, hd: float, y: float, col: Color) -> void:
		var p := func(x: float, z: float) -> Vector3:
			var q := cen + ax * x + fz * z
			return Vector3(q.x, y, q.y)
		quad(p.call(-hw, -hd), p.call(hw, -hd), p.call(hw, hd), p.call(-hw, hd), col)

	## A box over the ground: centre, its axes, half sizes along them, from y0 to y1. kind: 0 plain, 1
	## house walls (windows), 2 plaza walls (shop fronts, sign boards, office windows). UV: metres along
	## the wall and up from the ground, so the shader can lay the windows out.
	func box(cen: Vector2, ax: Vector2, fz: Vector2, hw: float, hd: float, y0: float, y1: float, col: Color, kind: int, style := 0.0) -> void:
		var corners := []
		for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			corners.append(cen + ax * s.x * hw + fz * s.y * hd)
		var k := Vector2(float(kind), style)
		var along := 0.0
		for i in 4:
			var p: Vector2 = corners[i]; var q: Vector2 = corners[(i + 1) % 4]
			var L := p.distance_to(q)
			# the front (i == 0, along local -z) gets the shop fronts; the other sides plain upstairs windows
			var kk := k if i == 0 or kind != 2 else Vector2(3.0, style)
			quad(Vector3(p.x, y0, p.y), Vector3(q.x, y0, q.y), Vector3(q.x, y1, q.y), Vector3(p.x, y1, p.y), col,
				Vector2(along, y0), Vector2(along + L, y1), kk)
			along += L
		var t := func(i: int) -> Vector3: return Vector3(corners[i].x, y1, corners[i].y)
		quad(t.call(0), t.call(1), t.call(2), t.call(3), col.darkened(0.08))

	func commit() -> ArrayMesh:
		var arr := []; arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n; arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_TEX_UV2] = uv2
		var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m
