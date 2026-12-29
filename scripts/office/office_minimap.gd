class_name OfficeMinimap
extends Control
## A small map of the level you're on, in the bottom-right corner: the rooms with their names, the
## walls and doorways, the lift and stairs, you (an arrow) and everyone else (dots in their status
## colour). Click a spot on it to walk there. M shows or hides it (it starts hidden on narrow screens).

const SIZE := Vector2(372, 252)      # the 62 x 42 m floor
const PAD := 14.0
var main: Node
var small: Font
var _t := 0.0


func setup(m: Node, f: Font) -> void:
	main = m; small = f
	custom_minimum_size = SIZE; size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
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
	if _t > 0.08 and visible: _t = 0.0; queue_redraw()


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_M:
		visible = not visible


## The level's floor on the map: x from its centre -31..31, z -21..21.
func _origin() -> Vector2:
	return Vector2(float(OfficeFloors.X[main.level]) - 31.0, -21.0)


func _to_map(p: Vector2) -> Vector2:
	return (p - _origin()) * (SIZE.x / 62.0)


func _to_world(m: Vector2) -> Vector2:
	return m / (SIZE.x / 62.0) + _origin()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var want := _to_world(e.position)
		main.call("_walk_to_map", want)
		accept_event()


func _draw() -> void:
	if main == null or main.sim == null: return
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.06, 0.05, 0.09, 0.92))
	var lvl: int = main.level
	var ox := float(OfficeFloors.X[lvl])
	# rooms: a soft fill and the name
	for rm in main.all_rooms():
		var r: Array = rm.r
		if OfficeFloors.level_of((float(r[0]) + float(r[2])) / 2.0) != lvl: continue
		var a := _to_map(Vector2(float(r[0]), float(r[1]))); var b := _to_map(Vector2(float(r[2]), float(r[3])))
		var here := String(main.room_at(main.my_pos)) == String(rm.id)
		draw_rect(Rect2(a, b - a), Color(0.4, 0.3, 0.6, 0.35 if here else 0.16))
		var name := String(main.ROOM_NAMES.get(rm.id, String(rm.id).to_upper()))
		var fs := 12
		var w := small.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if w > (b.x - a.x) - 2.0: name = name.split(" ")[0]; w = small.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(small, Vector2((a.x + b.x - w) / 2.0, (a.y + b.y) / 2.0 + 3.0), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(1, 1, 1, 0.95 if here else 0.75))
	# walls (the doorways are the gaps in them)
	for w in main.sim.walls:
		var r: Rect2 = w
		if absf(r.get_center().x - ox) > 32.0 or absf(r.get_center().y) > 22.0: continue
		if r.size.x > 0.6 and r.size.y > 0.6: continue          # furniture, not a wall
		var a := _to_map(r.position); var b := _to_map(r.end)
		draw_rect(Rect2(a, (b - a).max(Vector2(1.2, 1.2))), Color(0.85, 0.85, 0.92, 0.55))
	# everyone else on this level
	for id in main.people:
		var v: Dictionary = main.people[id]
		var p: Vector2 = v.pos
		if OfficeFloors.level_of(p.x) != lvl: continue
		var col: Color = main.STATUS_COL.get(String(v.get("status", "working")), Color(0.8, 0.8, 0.8))
		draw_circle(_to_map(p), 4.0, Color(0, 0, 0, 0.6)); draw_circle(_to_map(p), 3.2, col)
	# you: an arrow the way you face
	var me := _to_map(main.my_pos)
	var d: Vector2 = main.my_dir if main.my_dir != Vector2.ZERO else Vector2(0, -1)
	d = d.normalized()
	var side := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([me + d * 10.0, me - d * 5.0 + side * 6.5, me - d * 2.0, me - d * 5.0 - side * 6.5]), Color(0.3, 0.9, 1.0))
	draw_arc(me, 9.0, 0, TAU, 24, Color(0.3, 0.9, 1.0, 0.5), 1.5)
	# the level's name
	var title := {0: "PARKING", 3: "3RD FLOOR", 4: "4TH FLOOR", 5: "ROOFTOP"}.get(lvl, "")
	draw_string(small, Vector2(6, 15), String(title), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.149, 0.694, 0.808))
	draw_string(small, Vector2(SIZE.x - 150, 15), "click to walk  ·  M hides", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.5))
