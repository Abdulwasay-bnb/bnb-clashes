class_name OfficeJail
extends RefCounted
## The District Jail, on the empty plot up the residential road east of the office (about 130 m off).
## A high cream wall with razor wire, the gate on the road with its sign, a police post inside it, a
## watchtower at each back corner, the flag, and the lockup along the back: four cells with barred
## fronts you can see into from the yard. OfficePolice brings the people it arrests here.
##
## Local frame: x along the road, z away from it (the front wall at z -16, the back at +16); the
## road's middle runs at z -23.25.

const MAP_C := Vector2(54.5, -109.3)          # the plot's middle, map coordinates
const YAW := 1.5668                           # local +z: (sin, cos) = away from the road, east
const HW := 21.0
const HD := 16.0
const ROAD_Z := -23.25
const WALL_H := 5.0
const CELL_X := [-12.75, -4.25, 4.25, 12.75]
const CREAM := Color(0.88, 0.83, 0.7)
const BRICK := Color(0.55, 0.3, 0.22)
const IRON := Color(0.13, 0.13, 0.14)

var main
var city: OfficeCity
var node: Node3D
var C := Vector2.ZERO
var ax := Vector2.ZERO
var fz := Vector2.ZERO
var gate_road := Vector2.ZERO      # on the road, in front of the gate
var gate_out := Vector2.ZERO       # just outside the gate
var gate_in := Vector2.ZERO        # just inside it
var park := Vector2.ZERO           # where the police car stops in the yard
var cells: Array = []              # {c: middle of the cell, door: just outside its bars, x: local x}
var gate_l: Node3D
var gate_r: Node3D
var gate_open := 0.0
var gate_want := 0.0
var clang: AudioStream


func setup(m, c: OfficeCity) -> void:
	main = m; city = c
	C = MAP_C + Vector2(c.ox, 0.0)
	ax = Vector2(cos(YAW), -sin(YAW)); fz = Vector2(sin(YAW), cos(YAW))
	gate_road = P(0.0, ROAD_Z); gate_out = P(0.0, -19.0); gate_in = P(0.0, -12.0); park = P(-6.5, -5.0)
	for x in CELL_X: cells.append({c = P(x, 7.4), door = P(x, 3.9), x = x})
	node = Node3D.new(); node.name = "Jail"
	(c.root if c.root != null else main.world).add_child(node)
	_build()
	_collide()
	clang = load("res://assets/audio/sfx/heavy_2.ogg") if ResourceLoader.exists("res://assets/audio/sfx/heavy_2.ogg") else null


## A local point as world (map + the office's offset) x/z.
func P(x: float, z: float) -> Vector2:
	return C + ax * x + fz * z


func V3(x: float, y: float, z: float) -> Vector3:
	var q := P(x, z)
	return Vector3(q.x, y, q.y)


func face(sz: float) -> Vector2:      # which way a sign on a wall faces: -1 the road, +1 the back
	return fz * sz


# ---------------------------------------------------------------- building it
func _build() -> void:
	var b := OfficeCity.Mesher.new()
	var box := func(x: float, z: float, hw: float, hd: float, y0: float, y1: float, col: Color) -> void:
		b.box(P(x, z), ax, fz, hw, hd, y0, y1, col, 0)
	# the yard: concrete, and a path from the gate to the lockup
	b.quad_flat(C, ax, fz, HW - 0.3, HD - 0.3, 0.02, Color(0.6, 0.6, 0.58))
	b.quad_flat(P(0.0, -5.5), ax, fz, 2.4, 10.3, 0.03, Color(0.5, 0.5, 0.49))
	b.quad_flat(P(0.0, -17.8), ax, fz, 4.2, 1.6, 0.025, Color(0.42, 0.42, 0.43))     # the apron out to the pavement
	# the wall: cream over a red brick plinth, the gate gap in the front
	var walls := [[-12.6, -HD, 8.4, 0.25], [12.6, -HD, 8.4, 0.25], [0.0, HD, HW, 0.25], [-HW, 0.0, 0.25, HD], [HW, 0.0, 0.25, HD]]
	for w in walls:
		box.call(w[0], w[1], w[2], w[3], 0.0, 0.9, BRICK)
		box.call(w[0], w[1], w[2], w[3], 0.9, WALL_H, CREAM)
		box.call(w[0], w[1], float(w[2]) + 0.05, float(w[3]) + 0.08, WALL_H, WALL_H + 0.15, CREAM.darkened(0.2))
		_wire(b, w)
	# black and white stripes down the wall by the gate (the "don't park here" paint)
	for sx in [-1.0, 1.0]:
		for k in 6:
			box.call(sx * (4.8 + k * 0.5 + 0.25), -HD - 0.27, 0.25, 0.02, 0.0, 0.9, [Color(0.95, 0.95, 0.93), Color(0.08, 0.08, 0.08)][k % 2])
	# the gate: two big pillars and the beam with the sign
	for sx in [-1.0, 1.0]:
		box.call(sx * 4.6, -HD, 0.55, 0.6, 0.0, 6.6, CREAM)
		box.call(sx * 4.6, -HD, 0.65, 0.7, 6.6, 6.85, CREAM.darkened(0.2))
		box.call(sx * 4.6, -HD, 0.6, 0.65, 0.0, 0.5, BRICK)
	box.call(0.0, -HD, 4.05, 0.45, 5.4, 6.6, CREAM)
	box.call(0.0, -HD - 0.46, 3.6, 0.02, 5.55, 6.45, Color(0.1, 0.3, 0.16))        # the green board
	_text("DISTRICT JAIL", V3(0.0, 6.13, -HD - 0.5), face(-1.0), 92, 0.009, Color(0.98, 0.95, 0.8))
	_text("ZILA JAIL  ·  NO ENTRY WITHOUT PERMISSION", V3(0.0, 5.72, -HD - 0.5), face(-1.0), 36, 0.009, Color(0.95, 0.88, 0.5))
	_text("DISTRICT JAIL", V3(0.0, 6.0, -HD + 0.47), face(1.0), 70, 0.009, Color(0.2, 0.3, 0.22))
	# the police post by the gate, inside
	box.call(15.0, -11.0, 4.0, 3.2, 0.0, 3.5, Color(0.93, 0.92, 0.88))
	box.call(15.0, -11.0, 4.0, 3.2, 2.9, 3.25, Color(0.15, 0.25, 0.55))
	box.call(15.0, -11.0, 4.3, 3.5, 3.5, 3.7, Color(0.75, 0.74, 0.7))
	box.call(12.5, -14.22, 0.6, 0.03, 0.0, 2.2, Color(0.35, 0.22, 0.14))          # the door
	box.call(16.6, -14.22, 1.0, 0.03, 1.1, 2.2, Color(0.2, 0.25, 0.3))            # the window
	_text("POLICE POST", V3(15.0, 3.08, -14.25), face(-1.0), 54, 0.008, Color(0.95, 0.95, 0.97))
	_text("Dial 15", V3(17.8, 2.4, -14.25), face(-1.0), 32, 0.008, Color(0.15, 0.25, 0.55))
	# the lockup: offices behind, four cells along the front
	box.call(0.0, 12.6, 17.2, 3.0, 0.0, 4.3, CREAM)
	box.call(0.0, 12.6, 17.4, 3.2, 4.3, 4.55, CREAM.darkened(0.2))
	box.call(0.0, 12.6, 17.2, 3.0, 0.0, 0.8, BRICK)
	box.call(0.0, 7.3, 17.2, 2.3, 3.6, 3.95, CREAM.darkened(0.1))                  # the cells' roof
	box.call(0.0, 5.2, 17.2, 0.2, 3.3, 3.6, CREAM.darkened(0.05))                  # the lintel over the bars
	for x in [-17.0, -8.5, 0.0, 8.5, 17.0]:
		box.call(x, 7.3, 0.12, 2.3, 0.0, 3.6, CREAM.darkened(0.04))
	for k in CELL_X.size():
		var x: float = CELL_X[k]
		b.quad_flat(P(x, 7.3), ax, fz, 4.1, 2.2, 0.04, Color(0.45, 0.44, 0.42))     # the cell's floor
		box.call(x, 9.2, 3.6, 0.28, 0.0, 0.45, Color(0.5, 0.5, 0.5))                # the bench along the back
		box.call(x + 3.3, 8.9, 0.4, 0.4, 0.0, 0.5, Color(0.55, 0.57, 0.6))          # the steel loo
		_text("CELL %d" % (k + 1), V3(x, 3.45, 4.98), face(-1.0), 40, 0.008, Color(0.15, 0.15, 0.15))
	_text("HAWALAT  ·  LOCK-UP", V3(0.0, 4.1, 9.57), face(-1.0), 64, 0.009, Color(0.6, 0.1, 0.08))
	# the bars: one row along the front of all four cells, a heavier frame for each door
	var bars := OfficeCity.Mesher.new()
	var bar := func(x: float, z: float, hw: float, hd: float, y0: float, y1: float) -> void:
		bars.box(P(x, z), ax, fz, hw, hd, y0, y1, IRON, 0)
	var xx := -17.0
	while xx <= 17.0:
		bar.call(xx, 5.05, 0.018, 0.018, 0.0, 3.3); xx += 0.17
	for y in [0.1, 1.2, 2.3, 3.25]: bar.call(0.0, 5.05, 17.0, 0.04, y, y + 0.06)
	for x in CELL_X:
		for sx in [-0.65, 0.65]: bar.call(float(x) + sx, 5.05, 0.05, 0.06, 0.0, 3.3)
		bar.call(float(x) + 0.5, 5.12, 0.07, 0.07, 1.05, 1.3)                         # the lock
	# watchtowers at the back corners
	for sx in [-1.0, 1.0]:
		var tx: float = sx * 19.0; var tz := 14.0
		for lx in [-0.9, 0.9]:
			for lz in [-0.9, 0.9]: box.call(tx + lx, tz + lz, 0.1, 0.1, 0.0, 7.0, Color(0.35, 0.36, 0.38))
		box.call(tx, tz, 1.3, 1.3, 7.0, 7.15, Color(0.4, 0.4, 0.42))
		box.call(tx, tz, 1.3, 1.3, 7.15, 8.1, CREAM)                                    # the parapet
		box.call(tx, tz, 1.5, 1.5, 9.3, 9.45, Color(0.25, 0.3, 0.25))                   # the roof
		for lx in [-1.25, 1.25]:
			for lz in [-1.25, 1.25]: box.call(tx + lx, tz + lz, 0.06, 0.06, 8.1, 9.3, Color(0.35, 0.36, 0.38))
	# the flag by the post
	box.call(9.0, -11.5, 0.05, 0.05, 0.0, 9.0, Color(0.85, 0.85, 0.87))
	box.call(9.0, -11.5, 0.35, 0.35, 0.0, 0.4, Color(0.6, 0.6, 0.6))
	var mesh := b.commit()
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = city.flat_m
	mi.visibility_range_end = OfficeCity.SHOW; mi.visibility_range_end_margin = 20.0
	node.add_child(mi)
	var bm := StandardMaterial3D.new(); bm.vertex_color_use_as_albedo = true; bm.roughness = 0.35; bm.metallic = 0.6
	var bmi := MeshInstance3D.new(); bmi.mesh = bars.commit(); bmi.material_override = bm
	bmi.visibility_range_end = 220.0
	node.add_child(bmi)
	_flag()
	_gate()
	# a lamp in each tower and over the lockup, so it reads at night
	for at in [V3(-19.0, 8.9, 14.0), V3(19.0, 8.9, 14.0), V3(0.0, 4.0, 5.6)]:
		var lamp := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.16; sm.height = 0.3; lamp.mesh = sm
		var lm := StandardMaterial3D.new(); lm.albedo_color = Color(1.0, 0.95, 0.75); lm.emission_enabled = true
		lm.emission = Color(1.0, 0.9, 0.65); lm.emission_energy_multiplier = 2.5
		lamp.material_override = lm; lamp.position = at
		node.add_child(lamp)


## Razor wire along the top of a wall: posts leaning in, three strands, coils between.
func _wire(b, w: Array) -> void:
	var along_x: bool = float(w[2]) > float(w[3])
	var L: float = float(w[2]) if along_x else float(w[3])
	var t := -L
	while t <= L + 0.01:
		var x: float = float(w[0]) + (t if along_x else 0.0)
		var z: float = float(w[1]) + (0.0 if along_x else t)
		b.box(P(x, z), ax, fz, 0.03, 0.03, WALL_H, WALL_H + 0.8, IRON, 0)
		t += 2.5
	for y in [WALL_H + 0.3, WALL_H + 0.55, WALL_H + 0.78]:
		b.box(P(w[0], w[1]), ax, fz, (L if along_x else 0.012), (0.012 if along_x else L), y, y + 0.02, Color(0.45, 0.46, 0.48), 0)
	# the coils: little crossed loops
	t = -L + 0.4
	while t <= L:
		var x: float = float(w[0]) + (t if along_x else 0.0)
		var z: float = float(w[1]) + (0.0 if along_x else t)
		var q := P(x, z)
		var u := ax if along_x else fz
		var v := fz if along_x else ax
		b.box(q, u.rotated(0.6), v.rotated(0.6), 0.25, 0.01, WALL_H + 0.2, WALL_H + 0.45, Color(0.5, 0.51, 0.53), 0)
		b.box(q, u.rotated(-0.6), v.rotated(-0.6), 0.25, 0.01, WALL_H + 0.2, WALL_H + 0.45, Color(0.5, 0.51, 0.53), 0)
		t += 0.6


func _text(text: String, pos: Vector3, f: Vector2, size: int, px: float, col: Color) -> Label3D:
	var l := Label3D.new(); l.text = text; l.font_size = size; l.pixel_size = px; l.modulate = col
	l.outline_size = 0; l.double_sided = false
	if main.font != null: l.font = main.font
	l.position = pos; l.rotation.y = atan2(f.x, f.y)
	l.visibility_range_end = 200.0
	node.add_child(l)
	return l


func _flag() -> void:
	var top := V3(9.0, 8.9, -11.5)
	var green := StandardMaterial3D.new(); green.albedo_color = Color(0.0, 0.33, 0.2); green.cull_mode = BaseMaterial3D.CULL_DISABLED
	var white := StandardMaterial3D.new(); white.albedo_color = Color(0.97, 0.97, 0.95); white.cull_mode = BaseMaterial3D.CULL_DISABLED
	var f := Node3D.new(); f.position = top; f.rotation.y = atan2(ax.x, ax.y) - PI / 2.0
	node.add_child(f)
	for part in [[white, 0.0, 0.45], [green, 0.45, 1.8]]:
		var mi := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(float(part[2]) - float(part[1]), 1.2)
		mi.mesh = qm; mi.material_override = part[0]
		mi.position = Vector3((float(part[1]) + float(part[2])) * 0.5, -0.6, 0.0)
		f.add_child(mi)
	# the crescent and star, roughly: a white disc with a green bite, and a dot
	var moon := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.32; cm.bottom_radius = 0.32; cm.height = 0.01
	moon.mesh = cm; moon.material_override = white; moon.rotation.x = PI / 2.0; moon.position = Vector3(1.1, -0.62, 0.006)
	f.add_child(moon)
	var bite := MeshInstance3D.new(); var cm2 := CylinderMesh.new(); cm2.top_radius = 0.27; cm2.bottom_radius = 0.27; cm2.height = 0.012
	bite.mesh = cm2; bite.material_override = green; bite.rotation.x = PI / 2.0; bite.position = Vector3(1.2, -0.55, 0.008)
	f.add_child(bite)
	f.set_meta("flag", true)


## The gate: two leaves of iron bars that slide behind the wall when a police car comes.
func _gate() -> void:
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.roughness = 0.4; m.metallic = 0.5
	for sx in [-1.0, 1.0]:
		var g := Node3D.new()
		var b := OfficeCity.Mesher.new()
		var o := Vector2.ZERO
		var lax := Vector2(1, 0); var lfz := Vector2(0, 1)
		b.box(o, lax, lfz, 2.0, 0.05, 0.05, 0.2, IRON, 0)
		b.box(o, lax, lfz, 2.0, 0.05, 4.2, 4.35, IRON, 0)
		b.box(o, lax, lfz, 2.0, 0.04, 2.1, 2.2, IRON, 0)
		var x := -1.95
		while x <= 1.96:
			b.box(o + Vector2(x, 0), lax, lfz, 0.025, 0.025, 0.05, 4.6 if int(round(x / 0.2)) % 2 == 0 else 4.35, IRON, 0)
			x += 0.2
		var mi := MeshInstance3D.new(); mi.mesh = b.commit(); mi.material_override = m
		g.add_child(mi)
		node.add_child(g)
		g.rotation.y = atan2(ax.y, ax.x) * -1.0
		g.set_meta("sx", sx)
		if sx < 0.0: gate_l = g
		else: gate_r = g
	_place_gate()


func _place_gate() -> void:
	for g in [gate_l, gate_r]:
		var sx: float = g.get_meta("sx")
		var x := sx * (2.0 + gate_open * 4.2)
		var q := P(x, -HD + 0.45)
		g.position = Vector3(q.x, 0.0, q.y)


func _collide() -> void:
	var lw := func(x: float, z: float, hw: float, hd: float) -> void:
		var q := P(x, z) - Vector2(city.ox, 0.0)
		city._wall(q.x, q.y, ax.x, ax.y, hw, hd)
	for w in [[-12.6, -HD, 8.4, 0.3], [12.6, -HD, 8.4, 0.3], [0.0, HD, HW, 0.3], [-HW, 0.0, 0.3, HD], [HW, 0.0, 0.3, HD]]:
		lw.call(w[0], w[1], w[2], w[3])
	for sx in [-1.0, 1.0]: lw.call(sx * 4.6, -HD, 0.6, 0.65)
	lw.call(15.0, -11.0, 4.0, 3.2)
	lw.call(0.0, 10.0, 17.2, 5.6)          # the lockup, the cells and their bars: you look in, you don't go in
	for sx in [-1.0, 1.0]: lw.call(sx * 19.0, 14.0, 1.0, 1.0)
	lw.call(9.0, -11.5, 0.3, 0.3)


# ---------------------------------------------------------------- each frame
func tick(dt: float) -> void:
	if absf(gate_open - gate_want) > 0.001:
		gate_open = move_toward(gate_open, gate_want, dt * 0.35)
		_place_gate()


## Somebody in or out: the cell door's clank.
func clank(at: Vector2) -> void:
	if clang == null: return
	var p := AudioStreamPlayer3D.new(); p.stream = clang; p.unit_size = 6.0; p.max_distance = 50.0; p.pitch_scale = 1.4
	node.add_child(p); p.global_position = Vector3(at.x, 1.2, at.y); p.play(); p.finished.connect(p.queue_free)


## Where a cell's prisoner might stand or sit: a spot inside it.
func spot(cell: Dictionary) -> Vector2:
	var x: float = float(cell.x) + randf_range(-2.8, 2.8)
	return P(x, randf_range(6.3, 8.3))
