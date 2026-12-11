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
## Collision also has every tree trunk, lamp post and signal pole, the landmarks (the gates' pillars, the
## petrol pump's canopy posts and pumps, Bhatti Hotel) and the roundabouts' islands; and the traffic
## (OfficeTraffic) is solid too.
##
## The landmarks are the real things round the office that OSM doesn't have as buildings (placed by
## tools/office_city.py): the chowk where the boulevards of Khayaban-e-Amin and Valencia meet Ali Akbar
## Road with its monument and traffic lights, the two societies' gates, the petrol pump and Bhatti Hotel.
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
var lamp_mesh: Mesh
var traffic: OfficeTraffic
var font: Font


func setup(m) -> void:
	main = m
	ox = float(OfficeFloors.X[0])
	var f := FileAccess.open("res://assets/office/city.json", FileAccess.READ)
	if f == null: push_warning("no city.json"); return
	data = JSON.parse_string(f.get_as_text())
	root = Node3D.new(); root.name = "City"; main.world.add_child(root)
	_materials()
	_index()
	font = m.font
	traffic = OfficeTraffic.new(); traffic.setup(m, self)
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
	# a lamp post: the pole, the arm reaching over the road (local -z), the lamp
	var lm := Mesher.new()
	var grey := Color(0.42, 0.43, 0.45)
	lm.box(Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), 0.09, 0.09, 0.0, 8.0, grey, 0)
	lm.box(Vector2(0, -1.0), Vector2(1, 0), Vector2(0, 1), 0.05, 1.0, 7.85, 7.97, grey, 0)
	lm.box(Vector2(0, -1.95), Vector2(1, 0), Vector2(0, 1), 0.18, 0.35, 7.72, 7.9, Color(0.95, 0.93, 0.85), 0)
	lamp_mesh = lm.commit()
	var lmat := StandardMaterial3D.new(); lmat.vertex_color_use_as_albedo = true; lmat.roughness = 0.6
	lamp_mesh.surface_set_material(0, lmat)


# ---------------------------------------------------------------- collision
func _key(x: float, z: float, size: float) -> Vector2i:
	return Vector2i(floori(x / size), floori(z / size))


## A collision box: centre, its axis u, half sizes along u and across it.
func _wall(cx: float, cz: float, ux: float, uz: float, a: float, b: float) -> void:
	var ex := absf(ux) * a + absf(uz) * b + 1.0; var ez := absf(uz) * a + absf(ux) * b + 1.0
	for i in range(floori((cx - ex) / CELL), floori((cx + ex) / CELL) + 1):
		for j in range(floori((cz - ez) / CELL), floori((cz + ez) / CELL) + 1):
			var k := Vector2i(i, j)
			if not grid.has(k): grid[k] = PackedFloat32Array()
			grid[k].append_array(PackedFloat32Array([cx, cz, ux, uz, a, b]))


## A box in a plot's frame (local x along, z back) as a collision box.
func _lwall(c: Vector2, ax: Vector2, fz: Vector2, x: float, z: float, hw: float, hd: float) -> void:
	var q := c + ax * x + fz * z
	_wall(q.x, q.y, ax.x, ax.y, hw, hd)


func _index() -> void:
	for w in data.walls: _wall(w[0], w[1], w[2], w[3], w[4], w[5])
	for t in data.trees:      # the trunks
		var s: float = [1.0, 1.25, 0.8][int(t[2]) % 3]
		_wall(t[0], t[1], 1.0, 0.0, 0.24 * s, 0.24 * s)
	for l in data.get("lights", []): _wall(l[0], l[1], 1.0, 0.0, 0.12, 0.12)
	for s in data.get("signals", []): _wall(s[0], s[1], 1.0, 0.0, 0.14, 0.14)
	for isl in data.get("islands", []):     # round: a square inside it and one turned 45 degrees
		var r: float = isl[2]
		_wall(isl[0], isl[1], 1.0, 0.0, r * 0.82, r * 0.82)
		_wall(isl[0], isl[1], 0.7071, 0.7071, r * 0.82, r * 0.82)
	for m in data.get("marks", []): _mark_walls(m)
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
	for l in data.get("lights", []): _chunk(float(l[0]), float(l[1])).lights.append(l)
	for x in data.get("signals", []): _chunk(float(x[0]), float(x[1])).signals.append(x)
	for x in data.get("islands", []): _chunk(float(x[0]), float(x[1])).islands.append(x)
	for x in data.get("marks", []): _chunk(float(x.x), float(x.z)).marks.append(x)


func _chunk(x: float, z: float) -> Dictionary:
	var k := _key(x, z, CHUNK)
	if not chunks.has(k): chunks[k] = {roads = [], houses = [], shops = [], empty = [], trees = [], water = [], lights = [], signals = [], islands = [], marks = []}
	return chunks[k]


## Is p (map coordinates) inside a plot, a plaza, the canal, a tree, a landmark or a vehicle going by?
## r: your radius.
func blocked(p: Vector2, r: float) -> bool:
	if blocked_still(p, r): return true
	return traffic != null and traffic.blocked(p, r)


## The same, leaving out the traffic.
func blocked_still(p: Vector2, r: float) -> bool:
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
	for isl in ch.islands: _island(flat, bld, node, isl)
	for m in ch.marks: _mark(flat, bld, node, m)
	for sg in ch.signals: _signal(bld, node, sg)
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
	if not ch.lights.is_empty():
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = lamp_mesh; mm.instance_count = ch.lights.size()
		for i in ch.lights.size():
			var l: Array = ch.lights[i]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(l[2])), Vector3(float(l[0]), 0.0, float(l[1]))))
		var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm
		mmi.visibility_range_end = SHOW * 0.6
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


# ---------------------------------------------------------------- the landmarks
const CREAM := Color(0.9, 0.84, 0.7)
const WHITE := Color(0.95, 0.95, 0.93)
const STEEL := Color(0.6, 0.61, 0.63)


func _text(node: Node3D, text: String, pos: Vector3, face: Vector2, size: int, px: float, col: Color) -> Label3D:
	var l := Label3D.new(); l.text = text; l.font_size = size; l.pixel_size = px; l.modulate = col
	l.outline_size = 10; l.outline_modulate = Color(0, 0, 0, 0.55)
	if font != null: l.font = font
	l.position = pos; l.rotation.y = atan2(face.x, face.y)
	l.visibility_range_end = 260.0
	node.add_child(l)
	return l


func _ball(node: Node3D, pos: Vector3, r: float, mat: Material) -> void:
	var mi := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = r; sm.height = r * 2.0
	sm.radial_segments = 12; sm.rings = 6
	mi.mesh = sm; mi.material_override = mat; mi.position = pos
	node.add_child(mi)


func _disc(node: Node3D, c: Vector2, r: float, y0: float, y1: float, col: Color) -> void:
	var mi := MeshInstance3D.new(); var cm := CylinderMesh.new()
	cm.top_radius = r; cm.bottom_radius = r; cm.height = y1 - y0; cm.radial_segments = 40; cm.rings = 1
	mi.mesh = cm; mi.material_override = _flat(col, 0.9); mi.position = Vector3(c.x, (y0 + y1) * 0.5, c.y)
	node.add_child(mi)


## A landmark's frame: centre, local +x, local +z (gates: +x across the road; the plots: +x along the
## road, the front on -z towards it).
func _mframe(m: Dictionary) -> Array:
	var yaw: float = m.yaw
	return [Vector2(float(m.x), float(m.z)), Vector2(cos(yaw), -sin(yaw)), Vector2(sin(yaw), cos(yaw))]


func _mark_walls(m: Dictionary) -> void:
	var fr := _mframe(m)
	var c: Vector2 = fr[0]; var ax: Vector2 = fr[1]; var fz: Vector2 = fr[2]
	match String(m.k):
		"gate":
			var half: float = m.half; var pw: float = m.p
			for sx in [-1.0, 1.0]: _lwall(c, ax, fz, sx * half, 0.0, pw, pw + 0.3)
		"fuel":
			for x in [-10.0, 4.0]:
				for z in [-6.5, 0.5]: _lwall(c, ax, fz, x, z, 0.22, 0.22)        # the canopy's posts
			for x in [-6.5, 0.5]: _lwall(c, ax, fz, x, -3.0, 0.6, 2.7)          # the pump islands
			_lwall(c, ax, fz, 10.5, 7.0, 5.5, 4.5)                               # the tuck shop
			_lwall(c, ax, fz, 0.0, 12.9, 17.0, 0.12)                             # the boundary wall, open in front
			for sx in [-1.0, 1.0]: _lwall(c, ax, fz, sx * 16.9, 5.5, 0.12, 7.5)
			_lwall(c, ax, fz, -15.3, -11.3, 0.3, 1.1)                            # the price board
		"hotel":
			_lwall(c, ax, fz, 0.0, 3.5, 10.5, 5.0)
			_lwall(c, ax, fz, -9.5, -7.0, 0.5, 0.5)                              # the tandoor
			_lwall(c, ax, fz, -9.5, -3.6, 0.6, 1.6)                              # the counter


func _mark(f: Mesher, b: Mesher, node: Node3D, m: Dictionary) -> void:
	var fr := _mframe(m)
	var c: Vector2 = fr[0]; var ax: Vector2 = fr[1]; var fz: Vector2 = fr[2]
	var P := func(x: float, z: float) -> Vector2: return c + ax * x + fz * z
	var V3 := func(x: float, y: float, z: float) -> Vector3:
		var q: Vector2 = c + ax * x + fz * z
		return Vector3(q.x, y, q.y)
	match String(m.k):
		"gate": _gate(b, node, m, c, ax, fz, P, V3)
		"fuel": _fuel(f, b, node, m, c, ax, fz, P, V3)
		"hotel": _hotel(f, b, node, m, c, ax, fz, P, V3)


## A society's gate over its boulevard: a pillar either side and the name across the top, readable from
## both ways. Khayaban-e-Amin's in sandstone with domes, Valencia's tall and white with a stepped arch.
func _gate(b: Mesher, node: Node3D, m: Dictionary, c: Vector2, ax: Vector2, fz: Vector2, P: Callable, V3: Callable) -> void:
	var half: float = m.half; var pw: float = m.p
	var name: String = m.name
	if int(m.style) == 0:
		for sx in [-1.0, 1.0]:
			var q: Vector2 = P.call(sx * half, 0.0)
			b.box(q, ax, fz, pw, pw + 0.3, 0.0, 8.6, CREAM, 0)
			b.box(q, ax, fz, pw + 0.2, pw + 0.5, 8.6, 9.0, CREAM.darkened(0.15), 0)
			b.box(q, ax, fz, pw + 0.15, pw + 0.45, 0.0, 0.6, CREAM.darkened(0.2), 0)
			_ball(node, Vector3(q.x, 9.45, q.y), 0.75, _flat(Color(0.25, 0.5, 0.35), 0.5))
		b.box(c, ax, fz, half + pw, 0.75, 6.6, 8.3, CREAM, 0)
		b.box(c, ax, fz, half + pw + 0.05, 0.8, 6.45, 6.62, CREAM.darkened(0.25), 0)
		b.box(c, ax, fz, 5.5, 0.8, 8.3, 9.5, CREAM, 0)                                  # the crown in the middle
		b.box(c, ax, fz, 5.7, 0.9, 9.5, 9.7, CREAM.darkened(0.15), 0)
		_ball(node, Vector3(c.x, 10.4, c.y), 1.3, _flat(Color(0.25, 0.5, 0.35), 0.5))
		for sz in [-1.0, 1.0]:
			var face: Vector2 = fz * sz
			var at: Vector2 = c + face * 0.78
			_text(node, name, Vector3(at.x, 7.45, at.y), face, 96, 0.012, Color(0.2, 0.35, 0.25))
			var at2: Vector2 = c + face * 0.83
			_text(node, "WELCOME", Vector3(at2.x, 8.9, at2.y), face, 48, 0.012, Color(0.95, 0.85, 0.5))
	else:
		for sx in [-1.0, 1.0]:
			var q: Vector2 = P.call(sx * half, 0.0)
			b.box(q, ax, fz, pw, pw + 0.3, 0.0, 11.0, WHITE, 0)
			b.box(q, ax, fz, pw + 0.2, pw + 0.5, 11.0, 11.5, WHITE.darkened(0.1), 0)
			b.box(q, ax, fz, pw - 0.2, pw + 0.1, 11.5, 12.6, WHITE, 0)
			b.box(q, ax, fz, pw - 0.6, pw - 0.3, 12.6, 13.6, Color(0.8, 0.66, 0.35), 0)
			b.box(q, ax, fz, pw + 0.2, pw + 0.5, 0.0, 0.8, Color(0.55, 0.55, 0.56), 0)
			# the arch's haunches: stepping down off the pillar
			var h1: Vector2 = P.call(sx * (half - pw - 1.0), 0.0)
			b.box(h1, ax, fz, 1.0, 0.95, 6.9, 7.8, WHITE, 0)
			var h2: Vector2 = P.call(sx * (half - pw - 2.6), 0.0)
			b.box(h2, ax, fz, 0.6, 0.95, 7.35, 7.8, WHITE, 0)
		b.box(c, ax, fz, half, 1.0, 7.8, 10.2, WHITE, 0)
		b.box(c, ax, fz, half + 0.1, 1.05, 10.2, 10.45, Color(0.8, 0.66, 0.35), 0)
		for sz in [-1.0, 1.0]:
			var face: Vector2 = fz * sz
			var at: Vector2 = c + face * 1.03
			_text(node, name, Vector3(at.x, 9.35, at.y), face, 120, 0.013, Color(0.72, 0.55, 0.2))
			_text(node, "TOWN", Vector3(at.x, 8.15, at.y), face, 48, 0.013, Color(0.45, 0.45, 0.47))


## The petrol pump on Ali Akbar Road: a canopy over two pump islands, the tuck shop at the back, the price
## board by the road. Its forecourt is open, so you can drive in.
func _fuel(f: Mesher, b: Mesher, node: Node3D, m: Dictionary, c: Vector2, ax: Vector2, fz: Vector2, P: Callable, V3: Callable) -> void:
	f.quad_flat(c, ax, fz, 17.0, 13.0, 0.012, Color(0.66, 0.65, 0.62))
	var red := Color(0.78, 0.1, 0.1)
	var cc: Vector2 = P.call(-3.0, -3.0)
	b.box(cc, ax, fz, 10.0, 6.0, 5.3, 5.5, WHITE, 0)
	b.box(cc, ax, fz, 10.1, 6.1, 5.5, 6.1, red, 0)
	for x in [-10.0, 4.0]:
		for z in [-6.5, 0.5]: b.box(P.call(x, z), ax, fz, 0.22, 0.22, 0.0, 5.3, STEEL.lightened(0.2), 0)
	for x in [-6.5, 0.5]:
		b.box(P.call(x, -3.0), ax, fz, 0.6, 2.7, 0.0, 0.22, Color(0.85, 0.75, 0.2), 0)
		for z in [-4.4, -1.6]:
			b.box(P.call(x, z), ax, fz, 0.42, 0.3, 0.22, 1.95, WHITE, 0)
			b.box(P.call(x, z), ax, fz, 0.44, 0.32, 1.95, 2.2, red, 0)
	for sz in [-1.0, 1.0]:
		var face: Vector2 = fz * sz
		var at: Vector2 = cc + face * 6.12
		_text(node, String(m.name), Vector3(at.x, 5.8, at.y), face, 72, 0.012, WHITE)
	# the tuck shop and the wall round the back
	b.box(P.call(10.5, 7.0), ax, fz, 5.5, 4.5, 0.0, 4.2, Color(0.92, 0.9, 0.86), 2, 3.0)
	b.box(P.call(10.5, 7.0), ax, fz, 5.6, 4.6, 4.2, 4.7, red, 0)
	var ts: Vector2 = P.call(10.5, 2.38)
	_text(node, "TUCK SHOP", Vector3(ts.x, 4.45, ts.y), -fz, 40, 0.012, WHITE)
	var wallc := Color(0.82, 0.8, 0.76)
	b.box(P.call(0.0, 12.9), ax, fz, 17.0, 0.12, 0.0, 2.0, wallc, 0)
	for sx in [-1.0, 1.0]: b.box(P.call(sx * 16.9, 5.5), ax, fz, 0.12, 7.5, 0.0, 2.0, wallc, 0)
	# the price board, turned to face the traffic both ways
	var pb: Vector2 = P.call(-15.3, -11.3)
	b.box(pb, ax, fz, 0.25, 0.25, 0.0, 4.2, STEEL, 0)
	b.box(pb, ax, fz, 0.18, 1.1, 4.2, 8.4, red, 0)
	for sx in [-1.0, 1.0]:
		var face: Vector2 = ax * sx
		var at: Vector2 = pb + face * 0.2
		_text(node, "PETROL\nHI-OCTANE\nDIESEL\n24 HRS", Vector3(at.x, 6.3, at.y), face, 44, 0.012, WHITE)


## Bhatti Hotel: a roadside restaurant on Ali Akbar Road, the big red board over the front, tables and
## a charpai out under the tarp, the tandoor and the counter at the side.
func _hotel(f: Mesher, b: Mesher, node: Node3D, m: Dictionary, c: Vector2, ax: Vector2, fz: Vector2, P: Callable, V3: Callable) -> void:
	f.quad_flat(c, ax, fz, 11.0, 8.5, 0.012, Color(0.56, 0.5, 0.44))
	var wallc := Color(0.86, 0.78, 0.62)
	b.box(P.call(0.0, 3.5), ax, fz, 10.5, 5.0, 0.0, 7.2, wallc, 2, 4.0)
	b.box(P.call(0.0, 3.5), ax, fz, 10.5, 5.0, 7.2, 8.0, wallc.darkened(0.1), 0)
	var red := Color(0.8, 0.1, 0.08)
	b.box(P.call(0.0, -1.75), ax, fz, 9.0, 0.2, 4.5, 6.0, red, 0)
	var at: Vector2 = P.call(0.0, -1.97)
	_text(node, String(m.name), Vector3(at.x, 5.35, at.y), -fz, 110, 0.012, Color(1.0, 0.88, 0.2))
	_text(node, "TIKKA · KARAHI · DAAL · CHAI", Vector3(at.x, 4.75, at.y), -fz, 36, 0.012, WHITE)
	# the tarp over the seating, on poles
	b.box(P.call(0.0, -4.9), ax, fz, 10.5, 3.3, 3.3, 3.4, Color(0.2, 0.36, 0.62), 0)
	for x in [-10.2, 0.0, 10.2]: b.box(P.call(x, -8.0), ax, fz, 0.06, 0.06, 0.0, 3.3, STEEL, 0)
	var chairs := [Color(0.75, 0.12, 0.1), Color(0.15, 0.5, 0.25), Color(0.9, 0.9, 0.88)]
	var k := 0
	for x in [-6.0, -1.5, 3.0]:
		for z in [-6.6, -3.6]:
			b.box(P.call(x, z), ax, fz, 0.6, 0.45, 0.72, 0.78, WHITE, 0)
			b.box(P.call(x, z), ax, fz, 0.08, 0.08, 0.0, 0.72, STEEL, 0)
			for sx in [-1.0, 1.0]:
				var cp: Vector2 = P.call(x + sx * 0.95, z)
				var col: Color = chairs[k % 3]
				b.box(cp, ax, fz, 0.22, 0.22, 0.0, 0.45, col, 0)
				b.box(P.call(x + sx * 1.15, z), ax, fz, 0.03, 0.22, 0.45, 0.9, col, 0)
			k += 1
	# a charpai, the tandoor, the counter with the karahi on it
	b.box(P.call(7.8, -5.5), ax, fz, 0.55, 1.0, 0.38, 0.48, Color(0.78, 0.65, 0.42), 0)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]: b.box(P.call(7.8 + sx * 0.5, -5.5 + sz * 0.95), ax, fz, 0.05, 0.05, 0.0, 0.38, Color(0.4, 0.26, 0.15), 0)
	b.box(P.call(-9.5, -7.0), ax, fz, 0.5, 0.5, 0.0, 0.9, Color(0.62, 0.36, 0.22), 0)
	b.box(P.call(-9.5, -7.0), ax, fz, 0.3, 0.3, 0.9, 0.92, Color(0.1, 0.08, 0.07), 0)
	b.box(P.call(-9.5, -3.6), ax, fz, 0.6, 1.6, 0.0, 0.95, STEEL.lightened(0.15), 0)
	b.box(P.call(-9.5, -3.2), ax, fz, 0.4, 0.4, 0.95, 1.15, Color(0.15, 0.15, 0.16), 0)


## A roundabout's island (kerb, grass, an obelisk on the big ones), or the chowk's monument (style 1).
func _island(f: Mesher, b: Mesher, node: Node3D, isl: Array) -> void:
	var c := Vector2(float(isl[0]), float(isl[1])); var r: float = isl[2]
	_disc(node, c, r, 0.0, 0.3, Color(0.85, 0.85, 0.8))
	_disc(node, c, r - 0.3, 0.0, 0.32, Color(0.3, 0.46, 0.2))
	var ax := Vector2(1, 0); var fz := Vector2(0, 1)
	if int(isl[3]) == 1:
		_disc(node, c, r - 0.9, 0.0, 0.36, Color(0.75, 0.25, 0.35))      # flowers round it
		b.box(c, ax, fz, 1.3, 1.3, 0.0, 1.2, Color(0.88, 0.87, 0.84), 0)
		b.box(c, ax, fz, 1.45, 1.45, 1.2, 1.4, Color(0.7, 0.7, 0.68), 0)
		b.box(c, ax, fz, 0.55, 0.55, 1.4, 6.8, WHITE, 0)
		b.box(c, ax, fz, 0.85, 0.85, 6.8, 7.1, Color(0.2, 0.45, 0.3), 0)
		_ball(node, Vector3(c.x, 7.7, c.y), 0.6, _flat(Color(0.15, 0.45, 0.28), 0.4))
	elif r >= 6.0:
		b.box(c, ax, fz, 1.0, 1.0, 0.0, 1.0, Color(0.8, 0.78, 0.74), 0)
		b.box(c, ax, fz, 0.55, 0.55, 1.0, 6.0, WHITE, 0)
		b.box(c, ax, fz, 0.3, 0.3, 6.0, 7.0, WHITE, 0)


## A traffic light at the chowk: the pole at the kerb, the arm over the carriageway, the lights facing
## the traffic coming in. They change with OfficeTraffic's phases (the boulevards, then Ali Akbar Road).
func _signal(b: Mesher, node: Node3D, sg: Array) -> void:
	var p := Vector2(float(sg[0]), float(sg[1])); var u := Vector2(float(sg[2]), float(sg[3]))
	var right := Vector2(-u.y, u.x)
	var reach: float = float(sg[4]) * 0.55
	var dark := Color(0.16, 0.17, 0.18)
	b.box(p, right, u, 0.1, 0.1, 0.0, 6.1, Color(0.85, 0.75, 0.2), 0)
	b.box(p + right * reach * 0.5, right, u, reach * 0.5, 0.06, 5.95, 6.1, Color(0.85, 0.75, 0.2), 0)
	var group := 0 if data.signals.find(sg) < 2 else 1
	var mats: Array = traffic.lamp_materials()[group]
	for head in [[p + right * reach, 5.0], [p, 2.3]]:
		var hp: Vector2 = head[0]; var y0: float = head[1]
		b.box(hp, right, u, 0.2, 0.15, y0, y0 + 1.1, dark, 0)
		for i in 3:
			var lp: Vector2 = hp - u * 0.17
			_ball(node, Vector3(lp.x, y0 + 0.85 - i * 0.3, lp.y), 0.11, mats[i])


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
