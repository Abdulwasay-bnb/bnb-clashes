class_name OfficeNpcs
extends RefCounted
## People who live in the virtual office and round it (not hub users): three guest stars, the staff at
## Bhatti Hotel and the petrol pump, customers, and passers-by walking the pavements near the office.
## Their bodies are the realistic office bodies, made from a look like the character builder's. They are
## built when you first come near and only animated while you're close, so they cost little elsewhere.

var main
var city: OfficeCity
var ox := 0.0
var npcs: Array = []
var built := false
const SHOW := 95.0         # drawn and animated within this distance of you
const WALKERS := 14


func setup(m, c: OfficeCity) -> void:
	main = m; city = c; ox = float(OfficeFloors.X[0])
	if city == null or city.data.is_empty(): return
	_stars()
	_bhatti()
	_pump()
	_walkers()


# ---------------------------------------------------------------- who they are
## A person: look (as the character builder's), where, how they move. seq: [[clip, seconds (0 = once
## through)], ...] played in turn while standing; route: points walked in a loop (or back and forth),
## pausing `wait` seconds at each, playing seq there.
func _add(name: String, look: Dictionary, at: Vector2, face: Vector2, seq: Array, extra := {}) -> Dictionary:
	var n := {name = name, look = look, pos = at, dir = face.normalized(), seq = seq, si = 0, st = 0.0, t = randf() * 3.0,
		rig = null, tag = null, bubble = null, level = OfficeFloors.level_of(at.x), route = [], ri = 0, step = 1, wait = 0.0,
		pause = 0.0, speed = 1.3, hold = "", say = [], say_t = randf() * 4.0, y = 0.0, sit = false, tagged = true, acc = []}
	n.merge(extra, true)
	npcs.append(n)
	return n


## Building the body: a builder look, then their own extras (waistcoat, shades, scarf...) on its outfit.
func _make(n: Dictionary) -> void:
	var id := 9000 + npcs.find(n)
	for st in n.seq:      # their moves: the office only loads its own few clips up front
		if not ClipLib.has(String(st[0])) and ResourceLoader.exists(ClipLib.DIR + String(st[0]) + ".fbx"): ClipLib._load_one(String(st[0]) + ".fbx")
	var C: Dictionary = main._custom_character(id, n.look)
	if n.has("head"): C.person.head = n.head       # a rounder, fuller face
	if Models.LIST.has(String(C.id)):
		for cs in Models.LIST[String(C.id)].costumes:
			(cs.acc as Array).append_array((n.acc as Array).duplicate(true))
			if n.has("tops"): cs.tint["Tops"] = n.tops          # a uniform: this shirt whatever the outfit's own
			if n.has("bottoms"): cs.tint["Bottoms"] = n.bottoms
	var rig: Node3D = Main.make_rig(C, 0)
	main.world.add_child(rig)
	if n.has("shape"): rig.scale = n.shape
	if not (n.get("voice", []) as Array).is_empty():
		var sp := AudioStreamPlayer3D.new(); sp.unit_size = 5.0; sp.max_distance = 35.0; sp.volume_db = -2.0
		rig.add_child(sp); n.voice_player = sp
	if n.get("moves", false):      # the whoosh of each kick and strike, and the hit
		var fx := AudioStreamPlayer3D.new(); fx.unit_size = 5.0; fx.max_distance = 30.0
		rig.add_child(fx); n.fx_player = fx
	if n.has("music") and ResourceLoader.exists(String(n.music)):     # a song file of your own (see MUSIC)
		var mp := AudioStreamPlayer3D.new(); mp.stream = load(String(n.music)); mp.unit_size = 7.0; mp.max_distance = 45.0
		if mp.stream is AudioStreamOggVorbis: (mp.stream as AudioStreamOggVorbis).loop = true
		elif mp.stream is AudioStreamMP3: (mp.stream as AudioStreamMP3).loop = true
		rig.add_child(mp); mp.play(); n.music_player = mp
	if rig is VrmRig:
		if n.get("bald", false): _bald(rig)
		if n.get("white_hair", false): _whiten(rig)
		if n.has("beard"): _big_beard(rig, n.beard)
		if n.has("hat"): _hat(rig, n.hat)
		if n.get("lips", false): _lips(rig, n.look.skin)
		if n.has("vest"): _vest(rig, n.vest)
	n.C = C; n.rig = rig
	if n.tagged:
		var tag: Label3D = main._tag(String(n.name))
		tag.modulate = Color(1.0, 0.92, 0.6)
		n.tag = tag
	if not (n.say as Array).is_empty():
		var b := Label3D.new()
		b.font = main.font; b.font_size = 64; b.outline_size = 14; b.pixel_size = 0.006
		b.billboard = BaseMaterial3D.BILLBOARD_ENABLED; b.modulate = Color(1, 1, 1); b.outline_modulate = Color(0.1, 0.05, 0.15)
		b.visible = false
		main.world.add_child(b)
		n.bubble = b


# ---------------------------------------------------------------- the guest stars
func _stars() -> void:
	# Chippa Sahab: kung fu in the parking in front of the office, in his green suit, white hair and a full white beard
	_add("Chippa Sahab", {model = "male", skin = "#b07c5a", hair_style = "hair_short", hair = "#ffffff", face = "none", glasses = true, outfit = "pakistani",
		colour = "#2f6e3e", build = "heavy"}, _free(Vector2(ox - 14.0, 5.5)), Vector2(0, 1),
		[["intro_warmup", 0], ["idle_martial", 2.5], ["atk_palm_combo", 0], ["atk_round_high", 0], ["idle_martial", 1.5], ["atk_side_kick", 0],
			["f_flip_kick", 0], ["atk_crescent", 0], ["idle_martial", 2.0], ["in_bow_informal", 0]],
		{beard = Color(0.97, 0.97, 0.95), white_hair = true, head = [1.14, 1.0, 1.08], hat = Color(0.07, 0.065, 0.06), say = ["HAAA-YAA!", "Hoo! Haa!", "Kung fu time!"],
			voice = _voices("attack", 8) + _voices("power", 3), moves = true})
	# Chahat Fateh Ali Khan: singing on the rooftop, on a little stage between the BBQ terrace and the smoking area
	_stage(Vector2(245.0, -12.0))
	# (short and round: bald on top, long silky hair falling at the back)
	_add("Chahat Fateh Ali Khan", {model = "male", skin = "#c08a66", hair_style = "hair_silky", hair = "#1c1715", face = "none",
		outfit = "pakistani", colour = "#d6a21e", build = "heavy"}, Vector2(245.0, -12.6), Vector2(0, 1),
		[["in_drinking", 0], ["idle_cheerful", 2.0], ["in_drinking", 0], ["in_point", 0], ["in_drinking", 0], ["in_dance", 0]],
		{y = 0.18, hold = "mic", shape = Vector3(1.12, 0.8, 1.12), head = [1.16, 1.02, 1.1], lips = true, bald = true, music = MUSIC, acc = [["scarf", Color(0.1, 0.55, 0.25)]], say = ["Bado Badi ♪", "Bado Badi... ♪♪", "Aaaa-aa-aaa ♪", "Tu jo mila ♪"]})
	# Sparrow: by a pillar of the Khayaban-e-Amin gate, saying ouch
	var sp_at := Vector2(ox - 20.0, 5.5); var sp_face := Vector2(0, 1)
	for g in city.data.marks:
		if String(g.k) == "gate" and String(g.name).begins_with("KHAYABAN"):
			var gax := Vector2(cos(float(g.yaw)), -sin(float(g.yaw)))
			sp_at = Vector2(ox + float(g.x), float(g.z)) + gax * (float(g.half) + 7.0); sp_face = -gax     # on the pavement past the pillar
	_add("Sparrow", {model = "male", skin = "#c99673", hair_style = "hair_short", hair = "#1d1714", face = "none", outfit = "casual",
		colour = "#e2457e", build = "average"}, _free(sp_at), sp_face,
		[["hit_body", 0], ["idle_shy", 1.2], ["hit_head_side", 0], ["hit_body_b", 0], ["idle_goofy", 2.0], ["stun_daze", 0]],
		{acc = [["chain", Color(1.0, 0.8, 0.3)]], voice = ["res://assets/audio/office/sparrow_ouch.ogg"], say = ["Ouch!", "Ouch! Ouch!", "OUCH!", "Ouch ouch ouch!"]})


## Chahat's stage: a carpet, two speakers and a banner.
func _stage(c: Vector2) -> void:
	var red := _mat(Color(0.55, 0.08, 0.12))
	_box(Vector3(5.0, 0.18, 3.2), red, Vector3(c.x, 0.09, c.y))
	for sx in [-2.1, 2.1]:
		_box(Vector3(0.6, 1.3, 0.5), _mat(Color(0.08, 0.08, 0.09)), Vector3(c.x + sx, 0.83, c.y - 1.0))
		_box(Vector3(0.36, 0.36, 0.02), _mat(Color(0.25, 0.25, 0.28)), Vector3(c.x + sx, 1.05, c.y - 0.74))
	var l := Label3D.new()
	l.text = "LIVE TONIGHT\nUSTAD CHAHAT FATEH ALI KHAN"; l.font = main.font; l.font_size = 64; l.outline_size = 12; l.pixel_size = 0.008
	l.modulate = Color(1.0, 0.85, 0.35); l.position = Vector3(c.x, 3.1, c.y - 1.6)
	main.world.add_child(l)
	_box(Vector3(5.2, 1.0, 0.05), _mat(Color(0.12, 0.05, 0.2)), Vector3(c.x, 3.1, c.y - 1.65))


# ---------------------------------------------------------------- Bhatti Hotel
## Its building is a shop on Ali Akbar Road (OfficeCity's buildings, from the real footprint). Out front on
## the pavement: the karahi stove with the cook, the tandoor, the lassi counter, tables with plastic
## chairs, a charpai; the waiter goes between the kitchen and the tables, a few customers eat.
func _bhatti() -> void:
	var h: Array = []
	for s in city.data.signs:
		if String(s[1]).begins_with("BHATTI"): h = city.data.blds[int(s[0])]
	if h.is_empty(): return
	var yaw: float = h[2]
	var c := Vector2(float(h[0]), float(h[1]))          # relative to the city
	var ax := Vector2(cos(yaw), -sin(yaw)); var fz := Vector2(sin(yaw), cos(yaw))
	var D: float = float(h[4]) * 0.5
	var P := func(x: float, z: float) -> Vector2: return Vector2(ox, 0) + c + ax * x + fz * (-D - z)    # z: metres out from the front
	var put := func(size: Vector3, m: Material, x: float, z: float, y: float, solid := true) -> void:
		var q: Vector2 = P.call(x, z)
		var mi := _box(size, m, Vector3(q.x, y, q.y)); mi.rotation.y = yaw
		if solid: city._lwall(c, ax, fz, x, -D - z, size.x * 0.5, size.z * 0.5)
	var steel := _mat(Color(0.78, 0.8, 0.82), 0.3, 0.6)
	var black := _mat(Color(0.07, 0.07, 0.08))
	# the karahi stove: a steel counter, a black wok on a ring of fire
	put.call(Vector3(2.6, 0.95, 1.0), steel, -2.6, 1.3, 0.475)
	for kx in [-3.3, -1.9]:
		var q: Vector2 = P.call(kx, 1.3)
		var wok := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.36; sm.height = 0.3; sm.is_hemisphere = true
		wok.mesh = sm; wok.material_override = black; wok.rotation.x = PI; wok.position = Vector3(q.x, 1.2, q.y)
		main.world.add_child(wok)
		var fire := _box(Vector3(0.5, 0.05, 0.5), _mat(Color(1.0, 0.4, 0.08), 0.6, 0.0, 3.0), Vector3(q.x, 0.98, q.y))
		fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the tandoor: a clay drum with a glowing mouth
	var tq: Vector2 = P.call(0.6, 1.4)
	var drum := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.38; cy.bottom_radius = 0.5; cy.height = 0.95
	drum.mesh = cy; drum.material_override = _mat(Color(0.62, 0.38, 0.24)); drum.position = Vector3(tq.x, 0.475, tq.y)
	main.world.add_child(drum)
	_box(Vector3(0.5, 0.02, 0.5), _mat(Color(1.0, 0.45, 0.1), 0.6, 0.0, 2.5), Vector3(tq.x, 0.96, tq.y))
	city._lwall(c, ax, fz, 0.6, -D - 1.4, 0.5, 0.5)
	# the lassi counter: white with a steel pot, glasses and its board
	put.call(Vector3(2.0, 1.0, 0.9), _mat(Color(0.95, 0.95, 0.93)), 3.4, 1.3, 0.5)
	var lq: Vector2 = P.call(3.0, 1.3)
	var pot := MeshInstance3D.new(); var pc := CylinderMesh.new(); pc.top_radius = 0.32; pc.bottom_radius = 0.28; pc.height = 0.5
	pot.mesh = pc; pot.material_override = steel; pot.position = Vector3(lq.x, 1.25, lq.y)
	main.world.add_child(pot)
	for k in 4:
		var gq: Vector2 = P.call(3.6 + k * 0.17, 1.1)
		_box(Vector3(0.07, 0.14, 0.07), _mat(Color(0.98, 0.96, 0.88)), Vector3(gq.x, 1.07, gq.y))
	var bq: Vector2 = P.call(3.4, 0.85)
	var board := Label3D.new()
	board.text = "LASSI · DOODH PATTI\nCASH COUNTER"; board.font = main.font; board.font_size = 40; board.outline_size = 8; board.pixel_size = 0.006
	board.modulate = Color(0.15, 0.35, 0.8); board.outline_modulate = Color.WHITE; board.position = Vector3(bq.x, 1.55, bq.y)
	board.rotation.y = atan2(-fz.x, -fz.y)
	main.world.add_child(board)
	# tables with plastic chairs, and a charpai
	var table := _mat(Color(0.85, 0.85, 0.82)); var chair := _mat(Color(0.15, 0.4, 0.75))
	var tables := [Vector2(-2.8, 4.6), Vector2(0.9, 4.6), Vector2(-2.8, 7.6), Vector2(0.9, 7.6)]
	for t in tables:      # a top on four legs; plastic chairs with a back either side
		put.call(Vector3(1.2, 0.04, 0.9), table, t.x, t.y, 0.74, false)
		for lx in [-0.55, 0.55]:
			for lz in [-0.4, 0.4]: put.call(Vector3(0.05, 0.72, 0.05), steel, t.x + lx, t.y + lz, 0.36, false)
		city._lwall(c, ax, fz, t.x, -D - t.y, 0.6, 0.45)
		for cx in [-0.95, 0.95]:
			put.call(Vector3(0.44, 0.05, 0.44), chair, t.x + cx, t.y, 0.45, false)
			put.call(Vector3(0.05, 0.5, 0.42), chair, t.x + cx * 1.24, t.y, 0.72, false)
			for lx in [-0.18, 0.18]:
				for lz in [-0.18, 0.18]: put.call(Vector3(0.035, 0.45, 0.035), chair, t.x + cx + lx, t.y + lz, 0.225, false)
	var wood := _mat(Color(0.45, 0.28, 0.15))      # the charpai: a wooden frame on four legs, woven rope
	put.call(Vector3(1.0, 0.04, 2.0), _mat(Color(0.86, 0.75, 0.52), 0.95), 4.6, 6.0, 0.42)
	for sx in [-0.48, 0.48]: put.call(Vector3(0.07, 0.08, 2.0), wood, 4.6 + sx, 6.0, 0.42, false)
	for sz in [-0.97, 0.97]: put.call(Vector3(1.0, 0.08, 0.07), wood, 4.6, 6.0 + sz, 0.42, false)
	for sx in [-0.45, 0.45]:
		for sz in [-0.94, 0.94]: put.call(Vector3(0.09, 0.42, 0.09), wood, 4.6 + sx, 6.0 + sz, 0.21, false)
	city._lwall(c, ax, fz, 4.6, -D - 6.0, 0.5, 1.0)
	# who works there
	var out := Vector2(-fz.x, -fz.y)      # facing the road
	_add("Bhatti (cook)", {model = "male", skin = "#a8714e", hair_style = "hair_short", hair = "#151110", face = "both", outfit = "pakistani",
		colour = "#8a9bb0", build = "heavy"}, P.call(-2.6, 0.45), out, [["in_tablet", 4.0], ["in_point", 0], ["in_tablet", 5.0], ["in_wave", 0]],
		{say = ["Karahi tayyar!", "Garma garam!", "Aao ji, baitho!"]})
	_add("Lassi counter", {model = "male", skin = "#b98563", hair_style = "hair_side", hair = "#1b1512", face = "mustache", outfit = "kurta",
		colour = "#e8e4da", build = "slim"}, P.call(3.4, 0.45), out, [["idle_relaxed", 4.0], ["in_tablet", 3.0], ["in_wave", 0], ["in_phone", 4.0]])
	# the waiter: big, long white hair in a ponytail, a big white beard; a steel jug in hand, kitchen to the tables
	var w := _add("Waiter", {model = "male", skin = "#b47c58", hair_style = "hair_ponytail", hair = "#ffffff", face = "mustache", outfit = "pakistani",
		colour = "#f4f1e8", build = "heavy"}, P.call(-0.8, 2.4), out, [["in_tablet", 2.5], ["in_point", 0]],
		{hold = "jug", beard = Color(0.97, 0.97, 0.95), white_hair = true, vest = Color(0.5, 0.07, 0.1), speed = 1.1, say = ["Ji sahab!", "Aya ji!", "Chai ya lassi?"]})
	w.route = [P.call(-0.8, 2.4), P.call(-1.0, 6.1), P.call(2.7, 6.1), P.call(2.7, 3.2)]     # down the aisle between the rows, clear of the customers
	w.loop = true
	# customers at the tables
	var sit_looks := [{model = "male", skin = "#b58060", hair_style = "hair_short", hair = "#141010", face = "beard", outfit = "kurta", colour = "#cfd6dd"},
		{model = "male", skin = "#c28d6a", hair_style = "hair_messy", hair = "#1a1411", face = "none", outfit = "casual", colour = "#3b6e4f"},
		{model = "female", skin = "#d4a283", hair_style = "", hair = "#120e0c", face = "none", outfit = "hijab", colour = "#6b3a7a"}]
	var spots := [[tables[0], -0.95], [tables[1], 0.95], [tables[3], -0.95]]
	for i in 3:
		var t: Vector2 = spots[i][0]; var sx: float = spots[i][1]
		var face := (Vector2(P.call(t.x, t.y)) - Vector2(P.call(t.x + sx, t.y))).normalized()
		_add("", sit_looks[i], P.call(t.x + sx * 1.05, t.y), face, [["m_sit_talk", 6.0], ["m_sit", 5.0]], {tagged = false, sit = true})


# ---------------------------------------------------------------- the petrol pump
const RED := Color(0.78, 0.08, 0.1)       # the pump's uniform: red shirt, grey trousers
const GREY := Color(0.3, 0.3, 0.33)
func _pump() -> void:
	var m: Dictionary = {}
	for k in city.data.marks:
		if String(k.k) == "fuel": m = k
	if m.is_empty(): return
	var yaw: float = m.yaw
	var c := Vector2(ox + float(m.x), float(m.z))
	var ax := Vector2(cos(yaw), -sin(yaw)); var fz := Vector2(sin(yaw), cos(yaw))
	var P := func(x: float, z: float) -> Vector2: return c + ax * x + fz * z
	var look := func(skin: String, hair: String, face: String) -> Dictionary:
		return {model = "male", skin = skin, hair_style = hair, hair = "#161210", face = face, outfit = "staff", colour = "#c8161f"}
	_add("Pump attendant", look.call("#a8714e", "hair_short", "mustache"), P.call(5.2, -2.0), ax, [["idle_relaxed", 5.0], ["in_point", 0], ["in_wave", 0], ["in_phone", 6.0]], {tagged = false, tops = RED, bottoms = GREY})
	var walker := _add("Pump attendant", look.call("#b98563", "hair_army", "beard"), P.call(9.0, -14.0), -ax, [["in_tablet", 3.0], ["idle_relaxed", 2.0]], {tagged = false, speed = 1.0, tops = RED, bottoms = GREY})
	walker.route = [P.call(9.0, -14.0), P.call(9.0, -2.0), P.call(9.0, 10.0), P.call(9.0, 22.0)]
	_add("Pump attendant", look.call("#c08a66", "hair_side", "none"), P.call(5.2, 22.0), ax, [["in_tablet", 4.0], ["idle_impatient", 3.0]], {tagged = false, tops = RED, bottoms = GREY})
	_add("Tuck shop", look.call("#9c6848", "hair_short", "both"), P.call(-6.8, -6.0), ax, [["idle_relaxed", 6.0], ["in_phone", 5.0]], {tagged = false, tops = RED, bottoms = GREY})


# ---------------------------------------------------------------- passers-by on the pavements
const WALK_LOOKS := [
	{model = "male", outfit = "pakistani", colour = "#e9e4d6"}, {model = "male", outfit = "kurta", colour = "#cfc7b4"},
	{model = "male", outfit = "casual", colour = "#2f4f7f"}, {model = "male", outfit = "smart", colour = "#7aa0c8"},
	{model = "female", outfit = "hijab", colour = "#1f2a44"}, {model = "female", outfit = "pakistani", colour = "#b8325a"},
	{model = "female", outfit = "hijab", colour = "#6a4b2e"}, {model = "male", outfit = "pakistani", colour = "#59606b"},
	{model = "male", outfit = "staff", colour = "#3a6a46"}, {model = "female", outfit = "pakistani", colour = "#2f7f7a"}]
const SKINS := ["#a8714e", "#b98563", "#c99673", "#9c6848", "#d4a283", "#b07c5a"]
const MALE_HAIR := ["hair_short", "hair_side", "hair_army", "hair_messy", "hair_spiky"]


func _walkers() -> void:
	# the pavements: each road near the office, 1.7 m out from its kerb on both sides
	var routes: Array = []
	for r in city.data.roads:
		if String(r.k) in ["motorway", "trunk", "service", "track", "path", "footway"]: continue
		var p: Array = r.p
		var pts: Array = []
		for i in range(0, p.size(), 2): pts.append(Vector2(float(p[i]), float(p[i + 1])))
		if not pts.any(func(q): return (q as Vector2).length() < 170.0): continue
		var off := float(r.w) * 0.5 + 1.7
		for side in [-1.0, 1.0]:
			var line: Array = []
			for i in pts.size():
				var a: Vector2 = pts[maxi(i - 1, 0)]; var b: Vector2 = pts[mini(i + 1, pts.size() - 1)]
				var u := (b - a).normalized()
				line.append(Vector2(ox, 0) + pts[i] + Vector2(-u.y, u.x) * off * side)
			routes.append(line)
	if routes.is_empty(): return
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var made := 0
	var tries := 0
	while made < WALKERS and tries < 200:
		tries += 1
		var line: Array = routes[rng.randi() % routes.size()]
		var i := rng.randi() % maxi(line.size() - 1, 1)
		var a: Vector2 = line[i]; var b: Vector2 = line[mini(i + 1, line.size() - 1)]
		var at := a.lerp(b, rng.randf())
		if at.distance_to(Vector2(ox, 0)) > 180.0 or city.blocked_still(at, 0.4): continue
		var look: Dictionary = (WALK_LOOKS[made % WALK_LOOKS.size()] as Dictionary).duplicate()
		look.skin = SKINS[rng.randi() % SKINS.size()]
		look.hair = ["#141010", "#1d1714", "#2b2420", "#6b6560"][rng.randi() % 4]
		if look.model == "male":
			look.hair_style = MALE_HAIR[rng.randi() % MALE_HAIR.size()]
			look.face = ["none", "beard", "mustache", "both"][rng.randi() % 4]
		else:
			look.hair_style = "hair_long"
		var n := _add("", look, at, b - a, [["idle_relaxed", 0.0]], {tagged = false, speed = rng.randf_range(1.05, 1.45), loop = false})
		n.route = line; n.ri = i + 1 if i + 1 < line.size() else i; n.step = 1; n.walker = true
		made += 1


# ---------------------------------------------------------------- each frame
## Where the ones on the ground near p are (the traffic stops for them).
func near(p: Vector2, r: float) -> Array:
	var out := []
	for n in npcs:
		if int(n.level) == 0 and (n.pos as Vector2).distance_to(p) < r: out.append(n.pos)
	return out


func tick(dt: float, me: Vector2, level: int) -> void:
	dt = minf(dt, 0.1)
	var made := false
	for n in npcs:
		var here: bool = int(n.level) == level and (n.pos as Vector2).distance_to(me) < SHOW
		if n.rig == null:
			if not here or made: continue
			_make(n); made = true        # one new body a frame
		var rig: Node3D = n.rig
		rig.visible = here
		if n.tag != null: (n.tag as Label3D).visible = here
		if not here:
			if n.bubble != null: (n.bubble as Label3D).visible = false
			continue
		n.t += dt
		var moving := false
		var route: Array = n.route
		if not route.is_empty() and float(n.pause) <= 0.0:
			var goal: Vector2 = route[n.ri]
			var pos: Vector2 = n.pos
			var to := goal - pos
			if to.length() < 0.15:
				_next_point(n)
			else:
				var stepv := to.normalized() * float(n.speed) * dt
				var nxt := pos + (stepv if stepv.length() < to.length() else to)
				if int(n.level) == 0 and (city.blocked(nxt, 0.3) or nxt.distance_to(me) < 0.7):
					if n.get("walker", false) and city.blocked_still(nxt, 0.3): _turn(n)     # a wall: back the way they came
					else: n.pause = 0.4                                                     # someone (or a car) in the way: wait
				else:
					n.pos = nxt; n.dir = to.normalized(); moving = true
		elif float(n.pause) > 0.0:
			n.pause = float(n.pause) - dt
		var clip := "m_walk" if moving else _seq_clip(n, dt)
		rig.position = Vector3((n.pos as Vector2).x, float(n.y), (n.pos as Vector2).y)
		var dir: Vector2 = n.dir
		rig.rotation.y = lerp_angle(rig.rotation.y, atan2(dir.x, dir.y), clampf(dt * 8.0, 0.0, 1.0))
		main._animate(rig, n.C, clip, float(n.st) if not moving else float(n.t))
		if rig is VrmRig: main._hold(rig, String(n.hold))
		var head := 2.35 * float(n.C.get("scale", 1.0)) * (float((n.shape as Vector3).y) if n.has("shape") else 1.0)
		if n.tag != null:
			var tag: Label3D = n.tag
			tag.position = rig.position + Vector3(0, head, 0); tag.no_depth_test = not main.fpp
			tag.scale = Vector3.ONE * (0.32 if main.fpp else 1.0)
		if n.bubble != null: _speak(n, dt, rig.position + Vector3(0, head + 0.45, 0))


## Standing (or at a stop on their round): their moves in turn.
func _seq_clip(n: Dictionary, dt: float) -> String:
	var seq: Array = n.seq
	var cur: Array = seq[int(n.si) % seq.size()]
	var clip := String(cur[0])
	var dur := float(cur[1]) if float(cur[1]) > 0.0 else (Fighter._len(clip) if ClipLib.has(clip) else 2.0)
	n.st = float(n.st) + dt
	if n.has("fx_player") and float(n.get("hit_at", -1.0)) >= 0.0 and float(n.st) >= float(n.hit_at):
		n.hit_at = -1.0
		_fx(n, HITS)
	if float(n.st) >= dur:
		n.st = 0.0; n.si = (int(n.si) + 1) % seq.size()
		clip = String((seq[int(n.si)] as Array)[0])
		if n.has("fx_player") and (clip.begins_with("atk_") or clip.begins_with("f_")):
			_fx(n, WHOOSH)
			n.hit_at = (Fighter._len(clip) if ClipLib.has(clip) else 1.0) * 0.4
	return clip


const WHOOSH := ["res://assets/audio/sfx/knife_0.ogg", "res://assets/audio/sfx/knife_1.ogg"]
const HITS := ["res://assets/audio/sfx/hit_0.ogg", "res://assets/audio/sfx/hit_1.ogg", "res://assets/audio/sfx/hit_2.ogg",
	"res://assets/audio/sfx/heavy_0.ogg", "res://assets/audio/sfx/thud_1.ogg"]


func _fx(n: Dictionary, from: Array) -> void:
	var fx: AudioStreamPlayer3D = n.fx_player
	fx.stream = load(String(from[randi() % from.size()])); fx.play()


func _next_point(n: Dictionary) -> void:
	var route: Array = n.route
	if n.get("walker", false):
		if int(n.ri) + int(n.step) < 0 or int(n.ri) + int(n.step) >= route.size(): _turn(n)
		else: n.ri = int(n.ri) + int(n.step)
		return
	n.pause = float(n.get("wait", 3.5)) if float(n.get("wait", 0.0)) > 0.0 else 3.5
	n.st = 0.0
	if n.get("loop", false): n.ri = (int(n.ri) + 1) % route.size()
	else:
		if int(n.ri) + int(n.step) < 0 or int(n.ri) + int(n.step) >= route.size(): n.step = -int(n.step)
		n.ri = int(n.ri) + int(n.step)


func _turn(n: Dictionary) -> void:
	n.step = -int(n.step)
	var route: Array = n.route
	n.ri = clampi(int(n.ri) + int(n.step), 0, route.size() - 1)


## What they say, now and then, in a bubble over their head.
func _speak(n: Dictionary, dt: float, at: Vector3) -> void:
	var b: Label3D = n.bubble
	n.say_t = float(n.say_t) - dt
	if float(n.say_t) <= 0.0:
		if b.visible:
			b.visible = false
			n.say_t = randf_range(2.0, 5.0)
		else:
			var says: Array = n.say
			b.text = String(says[randi() % says.size()])
			b.visible = true
			n.say_t = randf_range(1.6, 2.6)
			if n.has("voice_player"):
				var sp: AudioStreamPlayer3D = n.voice_player
				var vs: Array = n.voice
				sp.stream = load(String(vs[randi() % vs.size()])); sp.play()
	b.position = at
	b.scale = Vector3.ONE * (0.4 if main.fpp else 1.0)


# ---------------------------------------------------------------- bits
## Chahat's song: put an audio file you have the rights to here (ogg or mp3) and rebuild; it plays in a
## loop from the rooftop stage. Without it the stage is quiet.
const MUSIC := "res://assets/audio/office/bado_badi.ogg"


static func _voices(kind: String, count: int) -> Array:
	var out := []
	for i in count:
		var f := "res://assets/audio/voices/male/%s_%d.ogg" % [kind, i]
		if ResourceLoader.exists(f): out.append(f)
	return out


## Bald on top, the hair kept round the back and sides: the haircut's own material (strands, colour) with
## the crown and the front cut away.
func _bald(rig: VrmRig) -> void:
	for mi in rig.find_children("Hair_*", "MeshInstance3D", true, false):
		var h := mi as MeshInstance3D
		if not h.visible or h.is_queued_for_deletion(): continue
		var box := h.mesh.get_aabb()
		for si in h.get_surface_override_material_count():
			var src = h.get_surface_override_material(si)
			if not src is ShaderMaterial: continue
			var m := ShaderMaterial.new(); m.shader = BALD_SHADER
			m.set_shader_parameter("tex", src.get_shader_parameter("tex"))
			m.set_shader_parameter("albedo", src.get_shader_parameter("albedo"))
			m.set_shader_parameter("brightness", src.get_shader_parameter("brightness"))
			m.set_shader_parameter("top", box.end.y)
			m.set_shader_parameter("mid_z", box.get_center().z)
			h.set_surface_override_material(si, m)


static var BALD_SHADER := _bald_shader()
static func _bald_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float brightness = 1.0;
uniform float top = 1.8;
uniform float mid_z = 0.0;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	// the crown and everything in front of the ears above the brow is gone: a bald top, the fringe off
	if (p.y > top - 0.085 || (p.z > mid_z - 0.015 && p.y > top - 0.2)) discard;
	vec4 c = texture(tex, UV);
	float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	ALBEDO = vec3(lum) * albedo.rgb * brightness;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.45;
}
"""
	return sh


## A full beard (the realistic bodies' own is short): soft lumps round the jaw and chin, on the head bone.
func _big_beard(rig: VrmRig, col: Color) -> void:
	if not rig.bones.has("head"): return
	var bi: int = rig.bones["head"]
	var at := BoneAttachment3D.new(); at.bone_name = rig.skel.get_bone_name(bi)
	rig.skel.add_child(at)
	var frame := Node3D.new()      # model axes (+Y up, +Z the face) in the head bone
	frame.basis = rig.skel.get_bone_global_rest(bi).basis.orthonormalized().inverse()
	at.add_child(frame)
	# tufts round the jaw from ear to ear, hanging longest at the chin; a few shades so it reads as hair
	var mats: Array = []
	var light := col.get_luminance() > 0.6
	for k in 3:
		var m := StandardMaterial3D.new(); m.albedo_color = col.darkened(0.06 * k); m.roughness = 1.0
		if light:      # white hair stays white in shade (not tinted by the sky or the grass)
			m.emission_enabled = true; m.emission = Color(0.9, 0.9, 0.88); m.emission_energy_multiplier = 0.25
		mats.append(m)
	var sm := SphereMesh.new(); sm.radius = 1.0; sm.height = 2.0; sm.radial_segments = 10; sm.rings = 6
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	for i in 70:
		var th := rng.randf_range(-1.35, 1.35)
		var reach := 0.025 + 0.1 * pow(cos(th), 2.0)           # how far it hangs below the jaw line here
		var drop := rng.randf() * reach
		var out := 1.0 + 0.25 * drop / 0.125                     # it fans out a little as it hangs
		var p := Vector3(JAW.x * sin(th) * out, BEARD_Y - drop, JAW.y * cos(th) * out - 0.012 - drop * 0.25)
		var mi := MeshInstance3D.new(); mi.mesh = sm; mi.material_override = mats[i % 3]
		var r := rng.randf_range(0.02, 0.03)
		mi.position = p; mi.scale = Vector3(r, r * 1.5, r * 0.9)
		mi.rotation = Vector3(rng.randf_range(-0.3, 0.3), th, rng.randf_range(-0.3, 0.3))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		frame.add_child(mi)


## White hair, moustache and beard: the realistic hair shader greys and blues a light colour, so set it outright.
func _whiten(rig: VrmRig) -> void:
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		if not (nm.begins_with("Hair_") or nm in ["Beard", "Mustache", "FaceBrow"]): continue
		for si in (mi as MeshInstance3D).get_surface_override_material_count():
			var m = (mi as MeshInstance3D).get_surface_override_material(si)
			if not m is ShaderMaterial: continue
			m.set_shader_parameter("albedo", Color(1.0, 1.0, 0.98))
			m.set_shader_parameter("saturation", 0.0)
			m.set_shader_parameter("brightness", 3.4)     # the strand texture is dark: lift it to white
			m.set_shader_parameter("shade", Color(0.82, 0.82, 0.84))
			m.set_shader_parameter("sheen_color", Color(1, 1, 1))


## A waistcoat over the kameez: a copy of the kameez itself, a little further out, drawn only over the
## chest and back (not the sleeves or the skirt) and open down the front in a V. So it fits whatever
## the body and moves with it.
func _vest(rig: VrmRig, col: Color) -> void:
	for mi in rig.find_children("Wear_kurta_Tops", "MeshInstance3D", true, false):
		var v := (mi as MeshInstance3D).duplicate() as MeshInstance3D
		var m := ShaderMaterial.new(); m.shader = VEST_SHADER
		m.set_shader_parameter("col", col)
		v.material_override = m
		mi.get_parent().add_child(v)
		v.owner = null


static var VEST_SHADER := _vest_shader()
static func _vest_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 col : source_color;
uniform float lo = 0.98;       // the hem, at the waist (metres up the body)
uniform float hi = 1.47;       // the shoulders
uniform float half_w = 0.19;   // the armholes: no sleeves
uniform float gap = 0.045;     // half the opening down the front, wider up to the neck
varying vec3 p;
void vertex() { p = VERTEX; VERTEX.xz += normalize(VERTEX.xz + vec2(0.0, 0.0001)) * 0.014; }   // out from the body's middle (the skirt's normals face in)
void fragment() {
	float open_w = gap + max(p.y - 1.25, 0.0) * 0.45;
	bool keep = p.y > lo && p.y < hi && abs(p.x) < half_w && !(p.z > 0.0 && abs(p.x) < open_w);
	if (!keep) discard;
	ALBEDO = col;
	ROUGHNESS = 0.8;
}
"""
	return sh


## Something fixed to the head, in the model's frame (+Y up, +Z the face) from the head bone.
func _on_head(rig: VrmRig) -> Node3D:
	if not rig.bones.has("head"): return null
	var bi: int = rig.bones["head"]
	var at := BoneAttachment3D.new(); at.bone_name = rig.skel.get_bone_name(bi)
	rig.skel.add_child(at)
	var frame := Node3D.new()
	frame.basis = rig.skel.get_bone_global_rest(bi).basis.orthonormalized().inverse()
	at.add_child(frame)
	return frame


## A fat round cap (karakul style): a soft drum a little wider at the top, sitting down over the crown.
func _hat(rig: VrmRig, col: Color) -> void:
	var f := _on_head(rig)
	if f == null: return
	for h in rig.find_children("Hair_*", "MeshInstance3D", true, false): (h as Node3D).visible = false     # all under the cap
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = 1.0
	var drum := MeshInstance3D.new(); var cy := CylinderMesh.new()
	cy.top_radius = 0.108; cy.bottom_radius = 0.104; cy.height = 0.1; cy.radial_segments = 24
	drum.mesh = cy; drum.material_override = m; drum.position = Vector3(0, HAT_Y, -0.01); drum.scale = Vector3(1.0, 1.0, 1.12)
	f.add_child(drum)
	var puff := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.108; sm.height = 0.04
	puff.mesh = sm; puff.material_override = m; puff.position = Vector3(0, HAT_Y + 0.05, -0.01); puff.scale = Vector3(1.0, 1.0, 1.12)
	f.add_child(puff)
	var band := MeshInstance3D.new(); var bc := CylinderMesh.new(); bc.top_radius = 0.107; bc.bottom_radius = 0.107; bc.height = 0.025
	band.mesh = bc; band.material_override = _mat(col.darkened(0.35)); band.position = Vector3(0, HAT_Y - 0.045, -0.01); band.scale = Vector3(1.0, 1.0, 1.12)
	f.add_child(band)


## Full lips: two soft rolls over the mouth, a little darker than the skin.
func _lips(rig: VrmRig, skin: String) -> void:
	var f := _on_head(rig)
	if f == null: return
	var m := StandardMaterial3D.new(); m.albedo_color = Color.html(skin).darkened(0.08).lerp(Color(0.72, 0.4, 0.38), 0.35); m.roughness = 0.5
	for k in 2:
		var mi := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 1.0; sm.height = 2.0
		mi.mesh = sm; mi.material_override = m
		mi.position = Vector3(0, LIPS.x - 0.011 * k, LIPS.y - 0.002 * k)
		mi.scale = Vector3(0.026, 0.0075 + 0.002 * k, 0.012)
		f.add_child(mi)


const HAT_Y := 0.145                 # the cap's middle above the head bone
const LIPS := Vector2(0.032, 0.131)  # the mouth: height above the head bone, how far forward


## The jaw line from the head bone, in the model's frame: half its width (x) and how far forward (z).
const JAW := Vector2(0.064, 0.088)
const BEARD_Y := 0.045


## A free spot near p (on the ground): p itself if nothing's there, else the nearest clear one round it.
func _free(p: Vector2) -> Vector2:
	if not city.blocked_still(p, 0.6): return p
	for r in range(1, 12):
		for k in 12:
			var q := p + Vector2.from_angle(k * TAU / 12.0) * float(r)
			if not city.blocked_still(q, 0.6): return q
	return p


func _mat(c: Color, rough := 0.7, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.roughness = rough; m.metallic = metal
	if glow > 0.0: m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = glow
	return m


func _box(size: Vector3, m: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.material_override = m; mi.position = pos
	main.world.add_child(mi)
	return mi
