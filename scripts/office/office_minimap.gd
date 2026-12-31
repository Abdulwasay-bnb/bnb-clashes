class_name OfficeMinimap
extends Control
## A small map in the bottom-right corner, like a game's: it keeps you in the middle and scrolls as you
## move. Indoors it shows your level's rooms with their names, the walls and doorways and everyone on
## it; outside, the city round you: its roads, buildings, the traffic (police and ambulances marked),
## people about, the office and the District Jail. The wheel over it zooms; click a spot to walk there.
## M shows or hides it (it starts hidden on narrow screens).

const SIZE := Vector2(340, 240)
const PAD := 14.0
var main: Node
var small: Font
var _t := 0.0
var scale_px := 5.5          # pixels a metre, now (eases towards what it wants)
var zoom_k := 1.0            # the wheel's zoom on top
var _meshes := {}            # city block -> its roads, water and buildings as one mesh (world metres)


func setup(m: Node, f: Font) -> void:
	main = m; small = f
	custom_minimum_size = SIZE; size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	position = get_viewport_rect().size - SIZE - Vector2(PAD, PAD)
	get_viewport().size_changed.connect(_place)
	_place()


func _place() -> void:
	var vs := get_viewport_rect().size
	position = vs - SIZE - Vector2(PAD, PAD)
	if vs.x < 700: visible = false


func _process(dt: float) -> void:
	_t += dt
	if main == null: return
	scale_px = lerpf(scale_px, _want_scale() * zoom_k, clampf(dt * 4.0, 0.0, 1.0))
	if _t > 0.06 and visible: _t = 0.0; queue_redraw()


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_M:
		visible = not visible


## Inside the office (or upstairs): close in, so the rooms read. Out in the city: wide.
func _indoors() -> bool:
	if main.level != 0: return true
	var o := float(OfficeFloors.X[0])
	var p: Vector2 = main.my_pos
	return absf(p.x - o) < 31.0 and absf(p.y) < 21.0


func _want_scale() -> float:
	return 5.5 if main.level != 0 else 2.2


func _to_map(p: Vector2) -> Vector2:
	return SIZE * 0.5 + (p - (main.my_pos as Vector2)) * scale_px


func _to_world(m: Vector2) -> Vector2:
	return (m - SIZE * 0.5) / scale_px + (main.my_pos as Vector2)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom_k = clampf(zoom_k * 1.2, 0.35, 4.0); accept_event(); return
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom_k = clampf(zoom_k / 1.2, 0.35, 4.0); accept_event(); return
		if e.button_index == MOUSE_BUTTON_LEFT:
			main.call("_walk_to_map", _to_world(e.position))
			accept_event()


func _draw() -> void:
	var t0 := Time.get_ticks_usec()
	_draw_all()
	main.prof("map_draw", Time.get_ticks_usec() - t0)


func _draw_all() -> void:
	if main == null or main.sim == null: return
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.06, 0.05, 0.09, 0.92))
	var lvl: int = main.level
	if lvl == 0: _draw_city()
	_draw_floor(lvl)
	# everyone else on this level
	for id in main.people:
		var v: Dictionary = main.people[id]
		var p: Vector2 = v.pos
		if OfficeFloors.level_of(p.x) != lvl: continue
		var q := _to_map(p)
		if not Rect2(Vector2.ZERO, SIZE).grow(6.0).has_point(q): continue
		var col: Color = main.STATUS_COL.get(String(v.get("status", "working")), Color(0.8, 0.8, 0.8))
		draw_circle(q, 4.0, Color(0, 0, 0, 0.6)); draw_circle(q, 3.2, col)
	# where to go, like a game's mission markers: the office, and your car or bike if you left it out;
	# off the map they sit on its edge, pointing the way, with how far
	if lvl == 0:
		var o := float(OfficeFloors.X[0])
		if not _indoors(): _waypoint(Vector2(o, -15.0), "OFFICE", Color(1.0, 0.82, 0.2))
		var act := String(main.my_act)
		for i in main.rides.left:
			if act == "drive:%d" % int(i): continue
			var s: Array = main.rides.spot(int(i))
			if (s[0] as Vector2).distance_to(OfficeFloors.vehicles()[int(i)].p) < 3.0: continue      # back in its bay
			_waypoint(s[0], "YOUR CAR" if OfficeRides.is_car(int(i)) else "YOUR BIKE", Color(0.35, 0.75, 1.0))
	# you: an arrow the way you face, in the middle
	var me := SIZE * 0.5
	var d: Vector2 = main.my_dir if main.my_dir != Vector2.ZERO else Vector2(0, -1)
	d = d.normalized()
	var side := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([me + d * 10.0, me - d * 5.0 + side * 6.5, me - d * 2.0, me - d * 5.0 - side * 6.5]), Color(0.3, 0.9, 1.0))
	draw_arc(me, 9.0, 0, TAU, 24, Color(0.3, 0.9, 1.0, 0.5), 1.5)
	# the place's name, a north mark, the frame
	var title: String = {0: "PARKING", 3: "3RD FLOOR", 4: "4TH FLOOR", 5: "ROOFTOP"}.get(lvl, "")
	if lvl == 0 and not _indoors(): title = "STREETS"
	if lvl == 0 and main.street != null and main.street.jail != null and main.street.jail.C.distance_to(main.my_pos) < 24.0: title = "DISTRICT JAIL"
	draw_rect(Rect2(0, 0, SIZE.x, 21), Color(0.06, 0.05, 0.09, 0.75))
	draw_string(small, Vector2(6, 15), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.149, 0.694, 0.808))
	draw_string(small, Vector2(SIZE.x - 168, 15), "click to walk · wheel zooms · M", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.5))
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.149, 0.694, 0.808, 0.6), false, 1.5)


## A marker for a place: on the map, a dot in a ring with its name; off it, on the edge towards it
## with an arrow and the distance.
func _waypoint(p: Vector2, label: String, col: Color) -> void:
	var q := _to_map(p)
	var inner := Rect2(Vector2(12, 30), SIZE - Vector2(24, 42))
	var fs := 11
	if inner.has_point(q):
		draw_circle(q, 6.5, Color(0, 0, 0, 0.6)); draw_circle(q, 5.0, col)
		draw_arc(q, 9.0 + 1.5 * sin(Time.get_ticks_msec() * 0.004), 0, TAU, 20, Color(col, 0.7), 1.5)
		var w := small.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(small, q + Vector2(-w / 2.0, -12.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		return
	var c := SIZE * 0.5
	var d := (q - c).normalized()
	# where the line from the middle towards it leaves the inner frame
	var k := INF
	if d.x != 0.0: k = minf(k, ((inner.end.x if d.x > 0.0 else inner.position.x) - c.x) / d.x)
	if d.y != 0.0: k = minf(k, ((inner.end.y if d.y > 0.0 else inner.position.y) - c.y) / d.y)
	var e := c + d * k
	var sd := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([e + d * 9.0, e - d * 2.0 + sd * 7.0, e - d * 2.0 - sd * 7.0]), col)
	draw_circle(e - d * 6.0, 6.0, Color(0, 0, 0, 0.65)); draw_circle(e - d * 6.0, 4.5, col)
	var m := (p - (main.my_pos as Vector2)).length()
	var txt := "%s  %s" % [label, ("%d m" % int(m)) if m < 1000.0 else ("%.1f km" % (m / 1000.0))]
	var tw := small.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var tp := e - d * (absf(d.x) * (tw / 2.0 + 6.0) + absf(d.y) * 10.0 + 14.0) + Vector2(-tw / 2.0, 4.0)
	tp.x = clampf(tp.x, 4.0, SIZE.x - tw - 4.0); tp.y = clampf(tp.y, 34.0, SIZE.y - 6.0)
	draw_rect(Rect2(tp + Vector2(-3, -11), Vector2(tw + 6, 15)), Color(0, 0, 0, 0.55))
	draw_string(small, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_floor(lvl: int) -> void:
	var ox := float(OfficeFloors.X[lvl])
	var fs := 12 if scale_px > 3.5 else 0
	for rm in main.all_rooms():
		var r: Array = rm.r
		if OfficeFloors.level_of((float(r[0]) + float(r[2])) / 2.0) != lvl: continue
		var a := _to_map(Vector2(float(r[0]), float(r[1]))); var b := _to_map(Vector2(float(r[2]), float(r[3])))
		var here := String(main.room_at(main.my_pos)) == String(rm.id)
		draw_rect(Rect2(a, b - a), Color(0.4, 0.3, 0.6, 0.35 if here else 0.16 if lvl != 0 or _indoors() else 0.5))
		if fs == 0: continue
		var name := String(main.ROOM_NAMES.get(rm.id, String(rm.id).to_upper()))
		var w := small.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if w > (b.x - a.x) - 2.0: name = name.split(" ")[0]; w = small.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(small, Vector2((a.x + b.x - w) / 2.0, (a.y + b.y) / 2.0 + 3.0), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(1, 1, 1, 0.95 if here else 0.75))
	if scale_px < 3.0:      # far out: the office as a block with its name
		var c := _to_map(Vector2(ox, 0.0))
		var w2 := small.get_string_size("OFFICE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(small, c + Vector2(-w2 / 2.0, 4.0), "OFFICE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.9))
		return
	for w in main.sim.walls:
		var r: Rect2 = w
		if absf(r.get_center().x - ox) > 32.0 or absf(r.get_center().y) > 22.0: continue
		if r.size.x > 0.6 and r.size.y > 0.6: continue          # furniture, not a wall
		var a := _to_map(r.position); var b := _to_map(r.end)
		draw_rect(Rect2(a, (b - a).max(Vector2(1.2, 1.2))), Color(0.85, 0.85, 0.92, 0.55))


## The city round you (map coordinates are the world's less the office's x).
func _draw_city() -> void:
	var city = main.city
	if city == null or city.data.is_empty(): return
	var ox: float = city.ox
	var half: Vector2 = SIZE * 0.5 / scale_px + Vector2(20, 20)
	var me: Vector2 = main.my_pos
	var lo := Vector2(me.x - ox, me.y) - half; var hi := Vector2(me.x - ox, me.y) + half
	var k0: Vector2i = city._key(lo.x, lo.y, OfficeCity.CHUNK); var k1: Vector2i = city._key(hi.x, hi.y, OfficeCity.CHUNK)
	var chs: Array = []
	for i in range(k0.x, k1.x + 1):
		for j in range(k0.y, k1.y + 1):
			if city.chunks.has(Vector2i(i, j)): chs.append(city.chunks[Vector2i(i, j)])
	var M := func(x: float, z: float) -> Vector2: return _to_map(Vector2(x + ox, z))
	# the ground: each block of the city drawn once into a mesh, then just moved and scaled
	var built := false
	draw_set_transform_matrix(Transform2D(0.0, Vector2(scale_px, scale_px), 0.0, SIZE * 0.5 - me * scale_px))
	for i in range(k0.x, k1.x + 1):
		for j in range(k0.y, k1.y + 1):
			var k := Vector2i(i, j)
			if not city.chunks.has(k): continue
			if not _meshes.has(k):
				if built: continue          # one new block a redraw
				_meshes[k] = _chunk_mesh(city.chunks[k], ox); built = true
			if _meshes[k] != null: draw_mesh(_meshes[k], null)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# the jail
	var st = main.street
	if st != null and st.jail != null:
		var j: OfficeJail = st.jail
		var pts := PackedVector2Array()
		for q in [[-21.0, -16.0], [21.0, -16.0], [21.0, 16.0], [-21.0, 16.0]]: pts.append(_to_map(j.P(q[0], q[1])))
		draw_colored_polygon(pts, Color(0.55, 0.42, 0.3))
		pts.append(pts[0]); draw_polyline(pts, Color(0.9, 0.85, 0.7), 1.5)
		var jc := _to_map(j.C)
		var jw := small.get_string_size("JAIL", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(small, jc + Vector2(-jw / 2.0, 4.0), "JAIL", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.92, 0.75))
	# the landmarks' names
	for ch in chs:
		for m in ch.marks:
			if not m.has("name"): continue
			var q: Vector2 = M.call(m.x, m.z)
			draw_string(small, q + Vector2(-30, -4), String(m.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.85, 0.5, 0.9))
	# people out walking
	if main.npcs != null:
		for n in main.npcs.npcs:
			var q := _to_map(n.pos)
			if Rect2(Vector2.ZERO, SIZE).has_point(q): draw_circle(q, 1.8, Color(0.85, 0.85, 0.8, 0.8))
	# the traffic; police and ambulances flashing
	var tr = city.traffic
	if tr != null:
		var blink := int(Time.get_ticks_msec() / 250) % 2 == 0
		for c in tr.cars:
			if not c.on or not (c.node as Node3D).visible: continue
			var q := _to_map(c.pos)
			if not Rect2(Vector2.ZERO, SIZE).grow(4.0).has_point(q): continue
			var col := Color(0.95, 0.75, 0.3)
			if c.get("police", false): col = (Color(0.2, 0.4, 1.0) if blink else Color(1, 0.2, 0.2)) if c.has("pphase") and String(c.pphase) != "" else Color(0.3, 0.5, 1.0)
			elif c.get("ambulance", false): col = (Color(1, 1, 1) if blink or not c.has("dest") else Color(1, 0.2, 0.2))
			elif c.get("crashed", false): col = Color(1, 0.25, 0.2)
			var h: Vector2 = (c.h as Vector2).normalized()
			var L := maxf(float(c.size.x) * scale_px, 3.0); var W := maxf(float(c.size.y) * scale_px, 2.0)
			var sd := Vector2(-h.y, h.x)
			draw_colored_polygon(PackedVector2Array([q + h * L + sd * W, q + h * L - sd * W, q - h * L - sd * W, q - h * L + sd * W]), col)
	# trouble: a red ring where something's going on
	if st != null:
		for ev in st.events:
			var q := _to_map(ev.at)
			draw_arc(q, 7.0 + 2.0 * sin(Time.get_ticks_msec() * 0.008), 0, TAU, 20, Color(1, 0.25, 0.2, 0.9), 2.0)


## A city block's water, roads and buildings as coloured triangles, in world metres.
func _chunk_mesh(ch: Dictionary, ox: float) -> ArrayMesh:
	var v := PackedVector2Array(); var c := PackedColorArray()
	var quad := func(a: Vector2, b: Vector2, cc: Vector2, d: Vector2, col: Color) -> void:
		v.append_array(PackedVector2Array([a, b, cc, a, cc, d]))
		for _i in 6: c.append(col)
	var seg := func(p0: Vector2, p1: Vector2, w: float, col: Color) -> void:
		var d := (p1 - p0).normalized(); var sd := Vector2(-d.y, d.x) * w * 0.5
		var e := d * w * 0.5         # a little past each end, so the bends join up
		quad.call(p0 - e + sd, p1 + e + sd, p1 + e - sd, p0 - e - sd, col)
	for ws in ch.water:
		var p: Array = (ws[0] as Dictionary).p; var i: int = ws[1]
		seg.call(Vector2(float(p[i]) + ox, p[i + 1]), Vector2(float(p[i + 2]) + ox, p[i + 3]), maxf(float(ws[0].w), 2.0), Color(0.2, 0.36, 0.45))
	for rs in ch.roads:
		var r: Dictionary = rs[0]; var p: Array = r.p; var i: int = rs[1]
		seg.call(Vector2(float(p[i]) + ox, p[i + 1]), Vector2(float(p[i + 2]) + ox, p[i + 3]), maxf(float(r.w), 1.5), Color(0.42, 0.42, 0.46))
	for h in ch.blds:
		var cen := Vector2(float(h[0]) + ox, float(h[1]))
		var yaw: float = h[2]
		var ax := Vector2(cos(yaw), -sin(yaw)) * float(h[3]) * 0.5
		var fz := Vector2(sin(yaw), cos(yaw)) * float(h[4]) * 0.5
		var col := Color(0.55, 0.5, 0.44) if int(h[7]) == 0 else Color(0.5, 0.52, 0.6) if int(h[7]) == 1 else Color(0.45, 0.45, 0.45)
		quad.call(cen - ax - fz, cen + ax - fz, cen + ax + fz, cen - ax + fz, col)
	if v.is_empty(): return null
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
