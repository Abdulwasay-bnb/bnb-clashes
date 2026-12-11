class_name OfficeEvents
extends RefCounted
## Friday tournaments in the BNB Virtual Office.
##
## The hub's init carries trophies:[{name, title, game, date}] (the latest winners) and
## event:{title, game, when} (the next tournament, or null). Winners get a gold cup with their name
## on the trophy cabinet in reception; the next tournament is on a notice board in the game room.
## shoutouts:[{to, from, text}] (this week's, from the hub's Shout-outs page) are pinned on the
## corkboard in the cafeteria; {t:"shoutouts", list} replaces them when someone gives a new one.

const GOLD := Color(1.0, 0.8, 0.3)
const INK := Color(0.082, 0.067, 0.114)
## The trophy cabinet against reception's west wall (x = -8), glass front facing the room (+x).
const CAB_X := -7.52                # its centre (0.56 deep: back at -7.8, glass at -7.24)
const CAB_Z := [14.8, 17.4]         # its ends
const CAB_H := 2.0
const SHELVES := [0.95, 1.45]       # the two glass shelves the cups stand on (three cups each)

var world: Node3D
var mg
var font: Font
var root: Node3D
var cork: Node3D


static func sign_text(ev) -> String:
	if typeof(ev) != TYPE_DICTIONARY or String(ev.get("title", "")) == "": return ""
	return "%s\n%s" % [String(ev.title).to_upper(), String(ev.get("when", ""))]


func build(trophies: Array, ev) -> void:
	if root != null: root.queue_free()
	root = Node3D.new()
	world.add_child(root)
	_cabinet()
	var n := mini(trophies.size(), 6)
	if n == 0:
		var e := _plate("WIN A FRIDAY TOURNAMENT\nTO PUT YOUR NAME HERE", 22, Color(1, 1, 1, 0.9), Vector3(CAB_X + 0.3, 1.25, 16.1), 2.2)
		e.outline_size = 8
	for i in n:
		var shelf: float = SHELVES[1] if i < 3 else SHELVES[0]
		var z: float = lerpf(CAB_Z[0] + 0.45, CAB_Z[1] - 0.45, float(i % 3) / 2.0)
		_cup(Vector3(CAB_X, shelf + 0.012, z), 1.0 if i == 0 else 0.8)
		var t: Dictionary = trophies[i]
		var first := String(t.get("name", "")).split(" ", false)
		# a small brass plate on the glass under each cup: who won, and when
		_plate("%s\n%s" % [(first[0] if first.size() > 0 else "").to_upper(), String(t.get("date", "")).to_upper()], 15, INK,
			Vector3(CAB_X + 0.29, shelf - 0.07, z), 0.7, Color(0.85, 0.68, 0.32))
	var txt := sign_text(ev)
	if txt != "":    # a notice board inside the game room, by the door
		var board := Node3D.new(); board.position = Vector3(25.6, 0, -3.45)
		root.add_child(board)
		for x in [-0.95, 0.95]:
			var leg := MeshInstance3D.new(); var lm := BoxMesh.new(); lm.size = Vector3(0.06, 1.2, 0.06)
			leg.mesh = lm; leg.material_override = mg._mat(INK.lightened(0.15), 0.6); leg.position = Vector3(x, 0.6, 0)
			board.add_child(leg)
		var panel := MeshInstance3D.new(); var pm := BoxMesh.new(); pm.size = Vector3(2.2, 0.9, 0.05)
		panel.mesh = pm; panel.material_override = mg._mat(INK.lightened(0.08), 0.5); panel.position = Vector3(0, 1.55, 0)
		board.add_child(panel)
		var trim := MeshInstance3D.new(); var tm := BoxMesh.new(); tm.size = Vector3(2.3, 1.0, 0.03)
		trim.mesh = tm; trim.material_override = mg._mat(GOLD, 0.4, 0.8); trim.position = Vector3(0, 1.55, -0.03)
		board.add_child(trim)
		var s := Label3D.new()
		s.text = "TOURNAMENT\n" + txt; s.font = font; s.font_size = 30; s.pixel_size = 0.0055; s.modulate = Color(1.0, 0.92, 0.6)
		s.outline_size = 8; s.outline_modulate = INK; s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.width = 2.0 / 0.0055; s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		s.position = Vector3(0, 1.55, 0.03)
		board.add_child(s)


## Dark walnut cabinet, two lit glass shelves above a closed cupboard, a glass front and a gold
## sign along the top.
func _cabinet() -> void:
	var wood: Material = mg._tex_mat("laminate_floor_02", Color(0.42, 0.26, 0.16), 0.6)
	var dark: Material = mg._mat(Color(0.16, 0.1, 0.07), 0.5)
	var L: float = CAB_Z[1] - CAB_Z[0]; var D := 0.56; var zc: float = (CAB_Z[0] + CAB_Z[1]) / 2.0
	var x0 := CAB_X
	mg._box(Vector3(0.04, CAB_H, L), dark, Vector3(x0 - D / 2.0 + 0.02, CAB_H / 2.0, zc), root)         # back
	for zz in [CAB_Z[0] + 0.03, CAB_Z[1] - 0.03]:
		mg._box(Vector3(D, CAB_H, 0.06), wood, Vector3(x0, CAB_H / 2.0, zz), root)                          # sides
	mg._box(Vector3(D + 0.04, 0.08, L + 0.04), wood, Vector3(x0, CAB_H - 0.04, zc), root)                     # top
	mg._box(Vector3(D, 0.62, L - 0.12), wood, Vector3(x0, 0.31, zc), root)                                    # the cupboard
	mg._box(Vector3(0.01, 0.5, 0.02), dark, Vector3(x0 + D / 2.0 + 0.005, 0.34, zc), root)                    # its doors' seam
	for zz in [zc - 0.25, zc + 0.25]:
		mg._box(Vector3(0.03, 0.12, 0.02), mg._mat(Color(0.85, 0.7, 0.35), 0.25, 0.4), Vector3(x0 + D / 2.0 + 0.02, 0.45, zz), root)   # handles
	var glass: StandardMaterial3D = mg._mat(Color(0.85, 0.92, 0.95), 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; glass.albedo_color.a = 0.14; glass.metallic_specular = 1.0
	for y in SHELVES:
		mg._box(Vector3(D - 0.06, 0.012, L - 0.14), glass, Vector3(x0, y, zc), root)
	var front: MeshInstance3D = mg._box(Vector3(0.008, CAB_H - 0.72, L - 0.12), glass, Vector3(x0 + D / 2.0 - 0.01, 0.62 + (CAB_H - 0.72) / 2.0, zc), root)
	front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mg._box(Vector3(0.02, CAB_H - 0.72, 0.03), wood, Vector3(x0 + D / 2.0 - 0.005, 0.62 + (CAB_H - 0.72) / 2.0, zc), root)   # the doors' middle frame
	var lamp := OmniLight3D.new(); lamp.light_color = Color(1.0, 0.9, 0.7); lamp.light_energy = 0.6; lamp.omni_range = 1.8
	lamp.position = Vector3(x0, CAB_H - 0.15, zc); lamp.shadow_enabled = false
	root.add_child(lamp)
	var sign := _plate("TROPHY CABINET", 30, GOLD, Vector3(x0 + D / 2.0 + 0.03, CAB_H + 0.2, zc), 2.6)
	sign.outline_size = 10


## Text on the cabinet's glass, facing the room (not turning to the camera), with an optional brass plate behind it.
func _plate(text: String, size: int, col: Color, at: Vector3, width: float, plate := Color(0, 0, 0, 0)) -> Label3D:
	if plate.a > 0.0:
		mg._box(Vector3(0.005, 0.11, width * 0.42), mg._mat(plate, 0.3, 0.6), at - Vector3(0.006, 0, 0), root)
	var l := Label3D.new()
	l.text = text; l.font = font; l.font_size = size; l.pixel_size = 0.004; l.modulate = col
	l.outline_size = 0; l.outline_modulate = INK; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.width = width / 0.004; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = at; l.rotation.y = PI / 2.0
	root.add_child(l)
	return l


func _cup(at: Vector3, scale: float) -> Node3D:
	var n := Node3D.new()
	n.position = at; n.scale = Vector3.ONE * scale
	var gold: Material = mg._mat(GOLD, 0.25, 0.25)
	var base := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(0.22, 0.08, 0.22)
	base.mesh = b; base.material_override = mg._mat(INK.lightened(0.2), 0.5); base.position.y = 0.04
	n.add_child(base)
	var stem := MeshInstance3D.new(); var s := CylinderMesh.new(); s.top_radius = 0.025; s.bottom_radius = 0.05; s.height = 0.14
	stem.mesh = s; stem.material_override = gold; stem.position.y = 0.15
	n.add_child(stem)
	var bowl := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = 0.12; c.bottom_radius = 0.05; c.height = 0.18
	bowl.mesh = c; bowl.material_override = gold; bowl.position.y = 0.31
	n.add_child(bowl)
	for side in [-1, 1]:    # handles
		var h := MeshInstance3D.new(); var t := TorusMesh.new(); t.inner_radius = 0.035; t.outer_radius = 0.055
		h.mesh = t; h.material_override = gold; h.position = Vector3(0, 0.33, side * 0.12); h.rotation.y = PI / 2; h.rotation.z = PI / 2
		n.add_child(h)
	root.add_child(n)
	return n


func _label(text: String, size: int, col: Color, at: Vector3) -> Label3D:
	var l := Label3D.new()
	l.text = text; l.font = font; l.font_size = size; l.pixel_size = 0.006; l.modulate = col
	l.outline_size = 8; l.outline_modulate = INK; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = at; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = false
	root.add_child(l)
	return l


const NOTE_COLS := [Color(1.0, 0.93, 0.6), Color(0.9, 0.85, 0.98), Color(0.82, 0.94, 0.97), Color(0.99, 0.85, 0.85), Color(0.85, 0.96, 0.87), Color(1.0, 0.9, 0.78)]


## The cafeteria corkboard: up to six notes, hung flat on the north wall beside the kitchen.
func build_shoutouts(list: Array) -> void:
	if cork != null: cork.queue_free()
	cork = Node3D.new()
	cork.position = Vector3(-17.4, 0.78, -19.74)
	world.add_child(cork)
	var W := 4.6; var H := 2.3
	mg._box(Vector3(W + 0.12, H + 0.12, 0.05), mg._mat(Color(0.42, 0.27, 0.15), 0.7), Vector3(0, H / 2.0, 0), cork)
	mg._box(Vector3(W, H, 0.02), mg._mat(Color(0.76, 0.6, 0.42), 0.95), Vector3(0, H / 2.0, 0.03), cork)
	var head := Label3D.new()
	head.text = "SHOUT-OUTS THIS WEEK"; head.font = font; head.font_size = 40; head.pixel_size = 0.006
	head.modulate = Color(1, 1, 1); head.outline_size = 10; head.outline_modulate = INK
	head.position = Vector3(0, H - 0.18, 0.05)
	cork.add_child(head)
	var n := mini(list.size(), 6)
	if n == 0:
		var e := _note_label("No shout-outs yet this week.\nGive one from Shout-outs in the hub!", 26, INK, Vector3(0, H / 2.0 - 0.15, 0.05), W - 0.6)
		cork.add_child(e)
		return
	for i in n:
		var it: Dictionary = list[i]
		var col := i % 3; var row := i / 3
		var c := Vector3(-W / 3.0 + col * W / 3.0, H - 0.78 - row * 0.98, 0.05)
		var note := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(1.38, 0.86, 0.01)
		note.mesh = b; note.material_override = mg._mat(NOTE_COLS[i % NOTE_COLS.size()], 0.9); note.position = c
		note.rotation.z = [0.04, -0.03, 0.02, -0.04, 0.03, -0.02][i]
		cork.add_child(note)
		var pin := MeshInstance3D.new(); var sp := SphereMesh.new(); sp.radius = 0.04; sp.height = 0.08
		pin.mesh = sp; pin.material_override = mg._mat(Color(0.85, 0.15, 0.2), 0.3); pin.position = c + Vector3(0, 0.36, 0.015)
		cork.add_child(pin)
		var txt := String(it.get("text", ""))
		if txt.length() > 70: txt = txt.substr(0, 67) + "..."
		var first := String(it.get("to", "")).split(" ", false)
		var l := _note_label("%s\n%s\n- %s" % [(first[0] if first.size() > 0 else "").to_upper(), txt, String(it.get("from", ""))], 20, INK, c + Vector3(0, 0, 0.012), 1.26)
		cork.add_child(l)


func _note_label(text: String, size: int, col: Color, at: Vector3, width: float) -> Label3D:
	var l := Label3D.new()
	l.text = text; l.font = font; l.font_size = size; l.pixel_size = 0.0045; l.modulate = col
	l.outline_size = 0; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.width = width / 0.0045; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = at
	return l
