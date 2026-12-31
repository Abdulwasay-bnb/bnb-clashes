class_name OfficePolice
extends RefCounted
## The police: two patrol cars on the streets round you. A crash or a fight and the nearer one comes,
## siren going. The officer gets out, stops it, and goes for whoever started it (the driver who wasn't
## looking, the one who threw the first punch). Some go quietly; some run and get tackled. Into the back
## of the car, off to the District Jail (OfficeJail) up the road, and into a cell, where they shout that
## they're innocent until their bail comes through. Run into something yourself and you get a talking-to
## and a challan instead.

const UNITS := [
	{unit = "MOBILE 7", look = {model = "male", skin = "#a8714e", hair_style = "hair_army", hair = "#141010", face = "mustache", outfit = "police", build = "heavy"}},
	{unit = "MOBILE 12", look = {model = "male", skin = "#b98563", hair_style = "hair_short", hair = "#1d1714", face = "both", outfit = "police"}}]
const SEAT := Vector3(0.36, 0.02, 0.1)      # the driver (a saloon)
const BACK := Vector3(-0.36, 0.02, 1.05)      # the back seat, behind the passenger
const STOP_SAY := ["Police! Ruk jao!", "Bas! Sab peechay hato!", "Kya tamasha laga rakha hai?!", "Haath upar!"]
const ARREST_SAY := ["Chalo thane!", "Hath peechay karo!", "Gaari mein baitho!", "Baaki baat thane mein"]
const PLEAD := ["Sahab maine kuch nahi kiya!", "Ghalti ho gayi sahab!", "Mujhe jaane do!", "Main bekasoor hoon!", "Woh pehle shuru hua tha!"]
const RUN_SAY := ["Pakar ke dikhao!", "Bhaago!", "Nahi jaana thane!"]
const CHASE_SAY := ["Ruk ja!", "Oye! Ruk!", "Bhaag kahan raha hai?!"]
const CELL_SAY := ["Main bekasoor hoon!", "Wakeel ko bulao!", "Aik phone karne do!", "Ammi ko mat batana!", "Chhor do sahab!",
	"Mera banda bahar hai!", "Khana kab milay ga?", "Yeh zulm hai!"]
const BAIL_SAY := ["Zamanat ho gayi!", "Azaad!", "Phir milein ge!"]
const CHALLAN_SAY := ["License dikhao!", "Challan katay ga!", "Itni tez kyun?", "Gaari side pe lagao!"]
const LOOK_SAY := ["Sab theek hai?", "Koi gawah hai?", "Chalo, apna apna kaam karo"]
const JAIL_TIME := 150.0
const MAX_INMATES := 4

var street      # OfficeStreet
var main
var traffic: OfficeTraffic
var jail: OfficeJail
var cars: Array = []
var inmates: Array = []          # {p, cell, t, out}
var guard: Dictionary = {}
var blink_t := 0.0
var log_on := false
# you: run a red light once and it's a challan; again, or cause a crash, or hit somebody, and it's the cells
var strikes := 0
var me_car: Dictionary = {}       # the car coming for you
var me_vi := -1                    # what you were driving when they stopped you (taken to the jail if you're locked up)
var me_kind := ""                 # "challan" or "jail"
var me_why := ""
var me_cell: Dictionary = {}
var me_cell_t := -1.0
var sig_prev := {}                # signal index -> how far past its stop line you were last frame
var knocked: Array = []           # people you ran into, on the ground for a bit
var banner: Label
var banner_t := 0.0
const ME_JAIL_TIME := 45.0
var test: Array = []        # testing: offences to commit, one after another ("signal", "crash", "hit")
var test_t := 4.0


func setup(s, j: OfficeJail) -> void:
	street = s; main = s.main; traffic = s.traffic; jail = j
	log_on = OS.get_cmdline_user_args().has("--street-log")


## One a frame till they're all made (called from OfficeStreet.tick). True while still making.
func make_next() -> bool:
	if cars.size() < UNITS.size(): _make(cars.size()); return true
	if guard.is_empty(): _make_guard(); return true
	return false


func _person(id: int, look: Dictionary) -> Dictionary:
	var C: Dictionary = main._custom_character(id, look)
	var rig: Node3D = Main.make_rig(C, 0)
	main.world.add_child(rig); rig.visible = false
	_cap(rig)
	var b := Label3D.new()
	b.font = main.font; b.font_size = 64; b.outline_size = 14; b.pixel_size = 0.006
	b.billboard = BaseMaterial3D.BILLBOARD_ENABLED; b.modulate = Color(0.85, 0.92, 1.0); b.outline_modulate = Color(0.03, 0.06, 0.2)
	b.visible = false; b.no_depth_test = true
	main.world.add_child(b)
	var fx := AudioStreamPlayer3D.new(); fx.unit_size = 6.0; fx.max_distance = 40.0; rig.add_child(fx)
	return {rig = rig, C = C, bubble = b, fx = fx, car = {}, busy = true, pos = Vector2.ZERO, dir = Vector2(0, 1),
		goal = Vector2.INF, clip = "idle_relaxed", t = 0.0, say = [], say_t = 0.0, seq = [], si = 0, st = 0.0, hit_at = -1.0}


## The peaked police cap: a dark crown, a black band and peak, a brass badge.
func _cap(rig: Node3D) -> void:
	if not (rig is VrmRig) or main.npcs == null: return
	var f: Node3D = main.npcs._on_head(rig)
	if f == null: return
	for h in rig.find_children("Hair_*", "MeshInstance3D", true, false): (h as Node3D).visible = false
	var crown_m := StandardMaterial3D.new(); crown_m.albedo_color = Color(0.17, 0.19, 0.12); crown_m.roughness = 0.9
	var black := StandardMaterial3D.new(); black.albedo_color = Color(0.03, 0.03, 0.03); black.roughness = 0.3
	var brass := StandardMaterial3D.new(); brass.albedo_color = Color(0.85, 0.68, 0.25); brass.metallic = 0.8; brass.roughness = 0.3
	var y := 0.13
	var band := MeshInstance3D.new(); var bc := CylinderMesh.new(); bc.top_radius = 0.106; bc.bottom_radius = 0.104; bc.height = 0.05; bc.radial_segments = 24
	band.mesh = bc; band.material_override = black; band.position = Vector3(0, y, -0.01); band.scale = Vector3(1, 1, 1.12)
	f.add_child(band)
	var crown := MeshInstance3D.new(); var cc := CylinderMesh.new(); cc.top_radius = 0.13; cc.bottom_radius = 0.108; cc.height = 0.05; cc.radial_segments = 24
	crown.mesh = cc; crown.material_override = crown_m; crown.position = Vector3(0, y + 0.048, -0.015); crown.scale = Vector3(1, 1, 1.12)
	f.add_child(crown)
	var peak := MeshInstance3D.new(); var pc := CylinderMesh.new(); pc.top_radius = 0.1; pc.bottom_radius = 0.1; pc.height = 0.008; pc.radial_segments = 20
	peak.mesh = pc; peak.material_override = black; peak.position = Vector3(0, y - 0.022, 0.075); peak.scale = Vector3(1, 1, 0.65)
	peak.rotation.x = 0.28
	f.add_child(peak)
	var badge := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.018; sm.height = 0.036
	badge.mesh = sm; badge.material_override = brass; badge.position = Vector3(0, y + 0.03, 0.128); badge.scale = Vector3(1, 1.2, 0.35)
	f.add_child(badge)


func _make(i: int) -> void:
	var u: Dictionary = UNITS[i]
	var n := Node3D.new(); traffic.root.add_child(n)
	var white := Color(0.95, 0.95, 0.96)
	main.floors._car(Vector2.ZERO, white, false, n, "sedan", white)
	var top := 0.0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		var bb: AABB = m3.global_transform * m3.get_aabb()
		top = maxf(top, bb.end.y - n.global_position.y)
		for s in m3.mesh.get_surface_count():
			var mat := m3.mesh.surface_get_material(s)
			if mat != null and mat.resource_name == "glass": m3.set_surface_override_material(s, street.glass_m)
	if top < 0.8: top = 1.42
	var blue := StandardMaterial3D.new(); blue.albedo_color = Color(0.08, 0.2, 0.6)
	var red := StandardMaterial3D.new(); red.albedo_color = Color(0.75, 0.08, 0.08)
	for sx in [-1.0, 1.0]:
		for part in [[blue, 0.58, 0.14], [red, 0.5, 0.05]]:
			var st := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.02, part[2], 4.0); st.mesh = bm
			st.material_override = part[0]; st.position = Vector3(sx * 0.87, part[1], 0.0); n.add_child(st)
		var l := Label3D.new(); l.text = "POLICE"; l.font = main.font; l.font_size = 64; l.pixel_size = 0.006
		l.modulate = Color(0.08, 0.2, 0.6); l.outline_size = 0; l.double_sided = false
		l.position = Vector3(sx * 0.88, 0.86, 0.1); l.rotation.y = sx * PI / 2.0
		n.add_child(l)
		var l2 := Label3D.new(); l2.text = "15  ·  %s" % u.unit; l2.font = main.font; l2.font_size = 30; l2.pixel_size = 0.006
		l2.modulate = Color(0.1, 0.1, 0.12); l2.outline_size = 0; l2.double_sided = false
		l2.position = Vector3(sx * 0.88, 0.38, 0.1); l2.rotation.y = sx * PI / 2.0
		n.add_child(l2)
	var roof := Label3D.new(); roof.text = "15"; roof.font = main.font; roof.font_size = 96; roof.pixel_size = 0.008
	roof.modulate = Color(0.08, 0.2, 0.6); roof.outline_size = 0; roof.rotation.x = -PI / 2.0; roof.position = Vector3(0, top + 0.01, 0.55)
	n.add_child(roof)
	# the light bar
	var lights: Array = []
	var base := MeshInstance3D.new(); var bbm := BoxMesh.new(); bbm.size = Vector3(1.2, 0.06, 0.26); base.mesh = bbm
	var bmat := StandardMaterial3D.new(); bmat.albedo_color = Color(0.1, 0.1, 0.1); base.material_override = bmat
	base.position = Vector3(0, top + 0.03, -0.15); n.add_child(base)
	for k in 2:
		var lm := StandardMaterial3D.new(); lm.albedo_color = [Color(0.9, 0.1, 0.1), Color(0.15, 0.3, 1.0)][k]
		lm.emission_enabled = true; lm.emission = lm.albedo_color; lm.emission_energy_multiplier = 0.0
		var lb := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.52, 0.13, 0.22); lb.mesh = bm
		lb.material_override = lm; lb.position = Vector3(-0.29 + 0.58 * k, top + 0.12, -0.15); n.add_child(lb)
		lights.append(lm)
	var glow := OmniLight3D.new(); glow.omni_range = 9.0; glow.light_energy = 0.0; glow.position = Vector3(0, top + 0.4, -0.15)
	n.add_child(glow)
	var sp := AudioStreamPlayer3D.new(); sp.stream = street.siren; sp.unit_size = 14.0; sp.max_distance = 160.0; sp.volume_db = -5.0
	sp.pitch_scale = 1.18
	n.add_child(sp)
	n.visible = false
	var cop := _person(9800 + i, u.look)
	var c := {node = n, kind = "car", size = Vector2(2.2, 0.95), jit = 1.05, on = false, road = 0, n = 0, d = 1, pos = Vector2.ZERO,
		h = Vector2(1, 0), speed = 0.0, wait = 0.0, ghost = 0.0, ambulance = true, police = true, unit = u, lights = lights, glow = glow,
		siren_player = sp, cop = cop, pphase = "", pt = 0.0}
	traffic.cars.append(c)
	cars.append(c)


## The sentry at the jail gate.
func _make_guard() -> void:
	guard = _person(9810, {model = "male", skin = "#9c6a48", hair_style = "hair_army", hair = "#141010", face = "mustache", outfit = "police", build = "muscular"})
	guard.pos = jail.P(6.4, -17.0); guard.dir = -jail.fz
	guard.seq = [["idle_boss", 6.0], ["idle_impatient", 0.0], ["idle_boss", 5.0], ["in_stretch", 0.0]]


func hide_all() -> void:
	for c in cars:
		((c.cop as Dictionary).rig as Node3D).visible = false; ((c.cop as Dictionary).bubble as Label3D).visible = false
	for m in inmates:
		((m.p as Dictionary).rig as Node3D).visible = false; ((m.p as Dictionary).bubble as Label3D).visible = false
	if not guard.is_empty(): (guard.rig as Node3D).visible = false


# ---------------------------------------------------------------- a call
## Something's happened (OfficeStreet: a crash, a fight). The nearer free car goes, siren on.
func dispatch(ev: Dictionary) -> void:
	if ev.get("by_me", false): return       # that's you: offence() deals with it
	var best: Dictionary = {}; var bd := INF
	for c in cars:
		if String(c.pphase) != "": continue
		var d := (c.pos as Vector2).distance_to(ev.at) if c.on else 9999.0
		if d < bd: bd = d; best = c
	if best.is_empty(): return
	# somebody rings 15; it takes the control room a few seconds to send it
	best.call = ev; best.pphase = "called"; best.pt = 0.0; best.delay = randf_range(8.0, 14.0)
	ev.cop_car = best


func _go(c: Dictionary) -> void:
	var ev: Dictionary = c.call
	if not street._upstream(c, ev.at, 75.0) and not c.on: _patrol(c); return
	c.dest = ev.at; _phase(c, "go")
	(c.siren_player as AudioStreamPlayer3D).play()
	_log("%s on its way to the %s, %.0f m off" % [c.unit.unit, ev.kind, (c.pos as Vector2).distance_to(ev.at)])


func _log(s: String) -> void:
	print("STREET police " + s)


func _seat(p: Dictionary, c: Dictionary, seat: Vector3) -> void:
	var n: Node3D = c.node
	var rig: Node3D = p.rig
	(p.bubble as Label3D).visible = false
	rig.visible = n.visible and (c.pos as Vector2).distance_to(main.my_pos) < street.CREW_R      # far off: not drawn
	if not rig.visible: p._sat_f = -9; return
	rig.global_position = n.global_transform * seat
	rig.rotation = Vector3(0, n.global_rotation.y + PI, 0)
	street.sit_pose(p, "m_drive" if seat == SEAT else "m_sit")


func _rear_door(c: Dictionary) -> Vector2:
	var q: Vector3 = (c.node as Node3D).global_transform * Vector3(-1.4, 0, 0.9)
	return Vector2(q.x, q.z)


func _walkers(list: Array, dt: float) -> void:
	street._event_people_tick({people = list, police = true}, dt)


## Move the car (off the road: into the jail yard and out again) along a path of points.
func _drive_path(c: Dictionary, dt: float) -> bool:
	var path: Array = c.path
	if path.is_empty(): return true
	var pos: Vector2 = c.pos
	var tgt: Vector2 = path[0]
	var to := tgt - pos
	var step := 4.0 * dt
	if to.length() <= step:
		c.pos = tgt; path.pop_front()
	else:
		var h: Vector2 = c.h
		h = h.slerp(to.normalized(), clampf(dt * 3.0, 0.0, 1.0)).normalized()
		c.h = h
		c.pos = pos + to.normalized() * step
	var n: Node3D = c.node
	var h2: Vector2 = c.h
	n.position = Vector3((c.pos as Vector2).x, 0.0, (c.pos as Vector2).y)
	n.rotation.y = atan2(-h2.x, -h2.y)
	return path.is_empty()


func tick(dt: float) -> void:
	blink_t += dt
	var flash := int(blink_t * 6.0) % 2
	var me: Vector2 = main.my_pos
	jail.gate_want = 0.0
	for c in cars:
		var cop: Dictionary = c.cop
		var ph := String(c.pphase)
		var lit := not ph in ["", "called"] and not ph in ["park_in", "unload", "lockup", "walk_back", "park_out"]
		var lights: Array = c.lights
		for k in 2: (lights[k] as StandardMaterial3D).emission_energy_multiplier = (4.0 if k == flash else 0.3) if lit else 0.0
		(c.glow as OmniLight3D).light_energy = 1.6 if lit else 0.0
		(c.glow as OmniLight3D).light_color = [Color(1, 0.15, 0.1), Color(0.2, 0.35, 1.0)][flash]
		if ph in ["to_jail", "park_in", "park_out"] and (c.pos as Vector2).distance_to(jail.gate_out) < 22.0: jail.gate_want = 1.0
		c.pt = float(c.pt) + dt
		var old := ph
		_car_tick(c, cop, dt, me)
		if log_on and String(c.pphase) != old: _log("%s: %s -> %s" % [c.unit.unit, old, c.pphase])
	_inmates_tick(dt, me)
	_guard_tick(dt, me)
	if not test.is_empty() and cars.size() == UNITS.size() and me_car.is_empty() and me_cell_t < 0.0 and not main.arrested:
		test_t -= dt
		if test_t <= 0.0:
			test_t = 4.0
			if String(test[0]) != "hit": offence(String(test.pop_front()), "a test")
			elif _test_hit(): test.pop_front()
	_watch_me(dt)
	_cell_tick(dt)
	_banner_tick(dt)
	jail.tick(dt)


func _car_tick(c: Dictionary, cop: Dictionary, dt: float, me: Vector2) -> void:
	var n: Node3D = c.node
	var ph := String(c.pphase)
	var sus: Dictionary = c.get("suspect", {})
	if ph.begins_with("me_"): _me_tick(c, cop, dt); return
	match ph:
		"", "go", "called":
			if ph == "called" and float(c.pt) > float(c.delay): _go(c); return
			if not c.on or not n.visible:
				(cop.rig as Node3D).visible = false; (cop.bubble as Label3D).visible = false; return
			_seat(cop, c, SEAT)
			if ph == "go":
				var ev: Dictionary = c.call
				if (c.pos as Vector2).distance_to(c.dest) < 22.0 or float(c.pt) > 30.0 or (float(c.speed) < 0.3 and (c.pos as Vector2).distance_to(c.dest) < 40.0 and float(c.pt) > 6.0): _arrive(c, cop, ev)
		"look":      # the trouble's over: a look round, then back on patrol
			_walkers([cop], dt)
			if float(c.pt) > 9.0 and (cop.goal as Vector2) == Vector2.INF and cop.get("back", false) == false:
				cop.back = true; cop.goal = street._door(c); cop.seq = []; cop.say = []; cop.erase("face_to")
			if cop.get("back", false) and ((cop.goal as Vector2) == Vector2.INF or float(c.pt) > 20.0):
				cop.erase("back"); _patrol(c)
		"approach":
			_walkers([cop, sus], dt)
			sus.face_to = cop.pos
			if (cop.goal as Vector2) == Vector2.INF or float(c.pt) > 12.0:
				cop.speed = 1.6
				if randf() < 0.45:        # he legs it
					var away: Vector2 = ((sus.pos as Vector2) - (cop.pos as Vector2)).normalized()
					if away == Vector2.ZERO: away = Vector2.RIGHT
					sus.erase("face_to"); sus.seq = []; sus.speed = 3.4
					sus.goal = (sus.pos as Vector2) + away.rotated(randf_range(-0.5, 0.5)) * randf_range(18.0, 28.0)
					street._say(sus, RUN_SAY)
					cop.speed = 4.0; cop.erase("face_to"); street._say(cop, CHASE_SAY)
					_phase(c, "chase")
				else:
					cop.face_to = sus.pos; cop.seq = [["gun_pistol_idle", 2.5], ["in_point", 0.0]]; cop.si = 0; cop.st = 0.0
					sus.seq = [["in_shrug", 0.0], ["idle_nervous", 0.0]]; sus.si = 0; sus.st = 0.0
					street._say(sus, PLEAD); street._say(cop, ARREST_SAY)
					_phase(c, "cuff")
		"chase":
			cop.goal = sus.pos
			if (sus.goal as Vector2) == Vector2.INF:          # out of breath
				sus.seq = [["idle_nervous", 0.0]]; sus.si = 0
			_walkers([cop, sus], dt)
			var gap := (cop.pos as Vector2).distance_to(sus.pos)
			if gap < 1.3 or float(c.pt) > 16.0:     # the tackle
				var d: Vector2 = sus.dir
				cop.goal = Vector2.INF; sus.goal = Vector2.INF; cop.speed = 1.6; sus.speed = 1.6
				cop.pos = (sus.pos as Vector2) - d * 0.9; cop.dir = d; cop.erase("face_to"); sus.erase("face_to")
				cop.seq = [["throw_takedown_a", 0.0], ["idle_relaxed", 4.0]]; cop.si = 0; cop.st = 0.0; cop.once = true
				sus.seq = [["thrown_takedown_b", 0.0], ["getup", 0.0], ["idle_nervous", 2.0]]; sus.si = 0; sus.st = 0.0; sus.once = true
				street._say(cop, ["Pakar liya!", "Ab bhaag ke dikha!"]); street._say(sus, ["Aah! Chhoro!", "Theek hai theek hai!"])
				var fx: AudioStreamPlayer3D = sus.fx
				fx.stream = load(String(OfficeNpcs.HITS[randi() % OfficeNpcs.HITS.size()])); fx.play()
				_phase(c, "tackle")
		"tackle":
			_walkers([cop, sus], dt)
			if float(c.pt) > 5.5:
				cop.once = false; sus.once = false
				cop.face_to = sus.pos; cop.seq = [["in_point", 0.0], ["idle_impatient", 1.0]]; cop.si = 0; cop.st = 0.0
				sus.seq = [["idle_nervous", 0.0]]; sus.si = 0; sus.st = 0.0
				street._say(cop, ARREST_SAY); street._say(sus, PLEAD)
				_phase(c, "cuff")
		"cuff":
			_walkers([cop, sus], dt)
			if float(c.pt) > 3.0:
				cop.seq = []; cop.erase("face_to"); sus.seq = []; sus.erase("face_to")
				sus.goal = _rear_door(c); sus.speed = 1.3
				_phase(c, "escort")
		"escort":
			var behind: Vector2 = (sus.pos as Vector2) - (sus.dir as Vector2) * 1.0
			cop.goal = behind if (cop.pos as Vector2).distance_to(behind) > 0.4 else Vector2.INF
			_walkers([cop, sus], dt)
			if (sus.goal as Vector2) == Vector2.INF or float(c.pt) > 30.0:
				sus.seated = true; sus.say = []
				cop.goal = street._door(c); cop.say = []
				_phase(c, "board")
		"board":
			_seat(sus, c, BACK)
			_walkers([cop], dt)
			if (cop.goal as Vector2) == Vector2.INF or float(c.pt) > 12.0:
				c.crashed = false; c.dest = jail.gate_road; c.erase("call"); c.jumped = false
				(c.siren_player as AudioStreamPlayer3D).play()
				_phase(c, "to_jail")
		"to_jail":
			_seat(cop, c, SEAT); _seat(sus, c, BACK)
			var dj := jail.gate_road.distance_to(me)
			var dc := (c.pos as Vector2).distance_to(me)
			if (c.pos as Vector2).distance_to(jail.gate_road) < 12.0:
				c.crashed = true; c.speed = 0.0
				c.path = [jail.gate_out, jail.gate_in, jail.park]
				(c.siren_player as AudioStreamPlayer3D).stop()
				_phase(c, "park_in")
			elif not c.jumped and (dc > 90.0 or float(c.pt) > 45.0):
				if dj < 150.0:      # you're by the jail: it comes down the road to it
					c.jumped = true
					street._upstream(c, jail.gate_road, 60.0); c.dest = jail.gate_road; c.pt = 0.0
				else:               # nobody's watching: straight to the cells
					_lock_up(sus)
					_patrol(c)
			elif c.jumped and float(c.pt) > 60.0:
				_lock_up(sus); _patrol(c)
		"park_in":
			_seat(cop, c, SEAT); _seat(sus, c, BACK)
			if _drive_path(c, dt):
				var cell: Dictionary = _cell()
				sus.cell = cell
				cop.pos = street._door(c); sus.pos = _rear_door(c)
				sus.seated = false; sus.goal = cell.door; sus.speed = 1.3
				street._say(cop, ["Chalo andar!", "Seedha chalo"])
				_phase(c, "unload")
		"unload":
			var behind: Vector2 = (sus.pos as Vector2) - (sus.dir as Vector2) * 1.0
			cop.goal = behind if (cop.pos as Vector2).distance_to(behind) > 0.4 else Vector2.INF
			_walkers([cop, sus], dt)
			if (sus.goal as Vector2) == Vector2.INF or float(c.pt) > 30.0:
				var cell: Dictionary = sus.cell
				jail.clank(cell.door)
				sus.pos = jail.spot(cell)
				_lock_up(sus)
				cop.goal = Vector2.INF; cop.face_to = cell.c; cop.seq = [["in_point", 0.0], ["idle_relaxed", 1.5]]; cop.si = 0; cop.st = 0.0
				street._say(cop, ["Andar raho!", "Kal subah magistrate ke saamne"])
				_phase(c, "lockup")
		"lockup":
			_walkers([cop], dt)
			if float(c.pt) > 4.0 and not cop.get("back", false):
				cop.back = true; cop.seq = []; cop.say = []; cop.erase("face_to"); cop.goal = street._door(c)
			if cop.get("back", false) and ((cop.goal as Vector2) == Vector2.INF or float(c.pt) > 25.0):
				cop.erase("back")
				c.path = [jail.gate_in, jail.gate_out, jail.gate_road]
				_phase(c, "park_out")
		"park_out":
			_seat(cop, c, SEAT)
			if _drive_path(c, dt):
				_patrol(c)
				if not street._upstream(c, jail.gate_road, 2.0): c.on = false; n.visible = false


func _phase(c: Dictionary, ph: String) -> void:
	c.pphase = ph; c.pt = 0.0


## There: lights still going, the siren off; out he gets.
func _arrive(c: Dictionary, cop: Dictionary, ev: Dictionary) -> void:
	c.crashed = true; c.speed = 0.0
	(c.siren_player as AudioStreamPlayer3D).stop()
	cop.pos = street._door(c); cop.speed = 1.6
	c.erase("dest")
	_log("%s arrived (%s, %s)" % [c.unit.unit, ev.kind, ev.get("phase", "")])
	if ev.get("by_me", false):           # you did it: a word with you
		cop.goal = me_spot(cop.pos); cop.face_to = main.my_pos
		cop.seq = [["in_point", 0.0], ["idle_impatient", 2.0], ["in_shrug", 0.0]]; cop.si = 0; cop.st = 0.0
		street._say(cop, CHALLAN_SAY)
		_phase(c, "look"); return
	var sus := _culprit(ev)
	if sus.is_empty():
		cop.goal = (ev.at as Vector2) + Vector2(randf_range(-2, 2), randf_range(-2, 2))
		cop.seq = [["in_thinking", 3.0], ["idle_relaxed", 2.0]]; cop.si = 0; cop.st = 0.0
		street._say(cop, LOOK_SAY)
		_phase(c, "look"); return
	street.hold(ev, sus)
	c.suspect = sus
	sus.goal = Vector2.INF; sus.seq = [["idle_nervous", 0.0]]; sus.si = 0; sus.st = 0.0; sus.once = false
	street._say(sus, PLEAD)
	var from: Vector2 = cop.pos
	cop.speed = 3.0
	cop.goal = (sus.pos as Vector2) + (from - (sus.pos as Vector2)).normalized() * 3.0
	street._say(cop, STOP_SAY)
	_log("%s going for a %s from the %s" % [c.unit.unit, "driver" if sus.has("from_car") else "brawler", ev.kind])
	_phase(c, "approach")


func me_spot(from: Vector2) -> Vector2:
	return (main.my_pos as Vector2) + (from - (main.my_pos as Vector2)).normalized() * 1.6


## Who started it: the driver who wasn't looking (his car's the first), or the one who threw the first punch.
func _culprit(ev: Dictionary) -> Dictionary:
	var people: Array = ev.get("people", [])
	var free := people.filter(func(p): return (p.rig as Node3D).visible and not p.get("held", false) and p.busy)
	if free.is_empty(): return {}
	if String(ev.kind) == "crash" and not (ev.cars as Array).is_empty():
		for p in free:
			if is_same(p.get("from_car", {}), ev.cars[0]): return p
	return free[0]


func _patrol(c: Dictionary) -> void:
	c.crashed = false; c.erase("dest"); c.erase("call"); c.erase("path"); c.erase("suspect")
	(c.siren_player as AudioStreamPlayer3D).stop()
	var cop: Dictionary = c.cop
	cop.seq = []; cop.say = []; cop.erase("face_to"); cop.goal = Vector2.INF; cop.speed = 1.6
	(cop.bubble as Label3D).visible = false
	_phase(c, "")


# ---------------------------------------------------------------- the cells
func _cell() -> Dictionary:
	var best: Dictionary = jail.cells[0]; var bn := 99
	for cell in jail.cells:
		var k := inmates.filter(func(m): return is_same(m.cell, cell)).size()
		if k < bn: bn = k; best = cell
	return best


func _lock_up(p: Dictionary) -> void:
	if not p.has("cell"): p.cell = _cell()
	if (p.pos as Vector2).distance_to((p.cell as Dictionary).c) > 4.0: p.pos = jail.spot(p.cell)
	p.seated = false; p.goal = Vector2.INF; p.speed = 1.0; p.erase("face_to")
	p.seq = [["idle_impatient", 0.0], ["in_shrug", 0.0], ["in_thinking", 3.0], ["taunt_angry", 0.0], ["idle_nervous", 3.0]]
	p.si = randi() % 5; p.st = 0.0
	p.say = []
	inmates.append({p = p, cell = p.cell, t = 0.0, out = false, pace = randf_range(4.0, 9.0)})
	_log("locked up in cell %d (%d inside)" % [jail.cells.find(p.cell) + 1, inmates.size()])
	if inmates.size() > MAX_INMATES:
		(inmates[0] as Dictionary).t = JAIL_TIME      # the longest in gets bail


func _inmates_tick(dt: float, me: Vector2) -> void:
	var near := jail.C.distance_to(me) < 100.0
	var i := 0
	while i < inmates.size():
		var m: Dictionary = inmates[i]
		var p: Dictionary = m.p
		m.t = float(m.t) + dt
		if not m.out and float(m.t) >= JAIL_TIME:
			if not near: _free(p); inmates.remove_at(i); continue
			m.out = true
			jail.clank((m.cell as Dictionary).door)
			p.pos = (m.cell as Dictionary).door; p.seq = []; p.speed = 1.5
			p.goal = jail.gate_out
			street._say(p, BAIL_SAY)
			m.leg = 0
		if not near:
			(p.rig as Node3D).visible = false; (p.bubble as Label3D).visible = false
			i += 1; continue
		if m.out:
			if (p.goal as Vector2) == Vector2.INF:
				if int(m.leg) == 0: m.leg = 1; p.goal = jail.gate_road + jail.ax * 30.0
				else: _free(p); inmates.remove_at(i); continue
		else:
			p.say = CELL_SAY if (p.pos as Vector2).distance_to(me) < 28.0 else []
			m.pace = float(m.pace) - dt
			if float(m.pace) <= 0.0 and (p.goal as Vector2) == Vector2.INF:
				m.pace = randf_range(5.0, 11.0)
				p.goal = jail.spot(m.cell)
		_walkers([p], dt)
		i += 1


func _free(p: Dictionary) -> void:
	p.erase("held"); p.erase("cell"); p.erase("seated"); p.erase("speed"); p.erase("from_car"); p.erase("thrown")
	p.busy = false; p.say = []; p.seq = []; p.goal = Vector2.INF; p.erase("face_to")
	(p.rig as Node3D).visible = false; (p.bubble as Label3D).visible = false


func _guard_tick(dt: float, me: Vector2) -> void:
	if guard.is_empty(): return
	if jail.C.distance_to(me) > 90.0:
		(guard.rig as Node3D).visible = false; (guard.bubble as Label3D).visible = false; return
	if jail.gate_want > 0.5 and not guard.get("saluting", false):      # a car of his own coming in: a salute
		guard.saluting = true; guard.seq = [["intro_salute", 0.0], ["idle_boss", 3.0]]; guard.si = 0; guard.st = 0.0
	elif jail.gate_want < 0.5 and guard.get("saluting", false) and int(guard.si) == 1:
		guard.saluting = false; guard.seq = [["idle_boss", 6.0], ["idle_impatient", 0.0], ["idle_boss", 5.0], ["in_stretch", 0.0]]; guard.si = 0
	guard.say = ["Kahan ja rahe ho?", "Mulaqat ka waqt khatam", "Peechay raho!"] if (guard.pos as Vector2).distance_to(me) < 8.0 else []
	_walkers([guard], dt)


# ---------------------------------------------------------------- you
## Watching how you drive: red lights, and anybody in front of your bumper.
func _watch_me(dt: float) -> void:
	for k in range(knocked.size() - 1, -1, -1):        # the ones you knocked over get up and go on
		var n: Dictionary = knocked[k]
		n._knock_t = float(n._knock_t) - dt
		if float(n._knock_t) <= 0.0:
			n.seq = n._knock_seq; n.si = 0; n.st = 0.0; n.erase("_knock_seq"); n.erase("_knock_t")
			knocked.remove_at(k)
	var act := String(main.my_act)
	if main.arrested or not act.begins_with("drive:") or OfficeRides.is_heli(act): sig_prev.clear(); return
	var me: Vector2 = main.my_pos
	var dir: Vector2 = main.my_dir
	var speed := absf(float(main.rides.speed))
	# a red light: over the stop line while it's red your way
	for i in traffic.signals.size():
		var sg: Dictionary = traffic.signals[i]
		var rel: Vector2 = me - (sg.p as Vector2)
		if rel.length() > 40.0: sig_prev.erase(i); continue
		var along := rel.dot(sg.u as Vector2); var lat := rel.dot(sg.right as Vector2)
		var was := float(sig_prev.get(i, 99.0))
		sig_prev[i] = along
		if dir.dot(sg.u as Vector2) < 0.7 or lat < -1.5 or lat > float(sg.span) + 2.0: continue
		if was < -0.5 and along >= -0.5 and traffic.light(int(sg.group)) == 0 and speed > 2.0:
			offence("signal", "jumping a red light"); return
	if speed < 3.5: return
	var front: Vector2 = me + dir * 1.3
	if main.npcs != null:
		for n in main.npcs.npcs:
			if n.rig == null or not (n.rig as Node3D).visible or n.has("_knock_t") or int(n.get("level", 0)) != 0: continue
			if (n.pos as Vector2).distance_to(front) > 1.3: continue
			n._knock_seq = n.seq; n._knock_t = 6.0
			n.seq = [["knockdown", 0.0], ["getup", 0.0], ["idle_impatient", 0.0]]; n.si = 0; n.st = 0.0; n.pause = 6.0
			n.pos = (n.pos as Vector2) + dir * 1.2
			knocked.append(n)
			var fx := AudioStreamPlayer3D.new(); fx.stream = load(String(OfficeNpcs.HITS[3])); main.world.add_child(fx)
			fx.global_position = Vector3(front.x, 1.0, front.y); fx.play(); fx.finished.connect(fx.queue_free)
			offence("person", "running somebody over"); return
	for p in street.pool:          # people out on the street at a crash or a fight: drivers, fighters, onlookers
		if p.busy == false or not (p.car as Dictionary).is_empty() or p.get("held", false) or not (p.rig as Node3D).visible: continue
		if (p.pos as Vector2).distance_to(front) > 1.3: continue
		p.goal = Vector2.INF; p.erase("face_to")
		p.seq = [["knockdown", 0.0], ["getup", 0.0], ["idle_impatient", 3.0]]; p.si = 0; p.st = 0.0
		p.pos = (p.pos as Vector2) + dir * 1.2
		var fx2 := AudioStreamPlayer3D.new(); fx2.stream = load(String(OfficeNpcs.HITS[3])); main.world.add_child(fx2)
		fx2.global_position = Vector3(front.x, 1.0, front.y); fx2.play(); fx2.finished.connect(fx2.queue_free)
		offence("person", "running somebody over"); return
	for v in main.people.values():
		var vp: Vector2 = v.pos
		if OfficeFloors.level_of(vp.x) != 0 or vp.distance_to(front) > 1.3: continue
		offence("person", "running into %s" % String(v.get("name", "somebody"))); return


## Testing: somebody steps out in front of you while you're driving (so the real check catches it).
func _test_hit() -> bool:
	if not String(main.my_act).begins_with("drive:") or absf(float(main.rides.speed)) < 3.5 or main.npcs == null: return false
	var best: Dictionary = {}; var bd := INF
	for n in main.npcs.npcs:
		if n.rig == null or not (n.rig as Node3D).visible or int(n.get("level", 0)) != 0: continue
		var d := (n.pos as Vector2).distance_to(main.my_pos)
		if d < bd: bd = d; best = n
	if best.is_empty(): return false
	best.pos = (main.my_pos as Vector2) + (main.my_dir as Vector2) * 1.6
	_log("test: %s steps out in front of you" % String(best.get("name", "somebody")))
	return true


## You did something (signal / crash / person). A car comes for you.
func offence(kind: String, why: String) -> void:
	if main.arrested or not me_car.is_empty() or me_cell_t >= 0.0: return
	me_kind = "challan" if kind == "signal" and strikes == 0 else "jail"
	if kind == "signal": strikes += 1
	me_why = why
	_log("you: %s -> %s" % [why, me_kind])
	var best: Dictionary = {}; var bd := INF
	for c in cars:
		if not String(c.pphase) in ["", "called", "go", "look"]: continue
		var d := (c.pos as Vector2).distance_to(main.my_pos) if c.on else 9999.0
		if d < bd: bd = d; best = c
	if best.is_empty():      # they're all busy: a challan in the post
		if me_kind == "challan": _banner("CHALLAN  ·  Rs 1,000  ·  %s (caught on camera)" % why, 6.0, Color(1, 0.85, 0.3))
		return
	if best.has("call"): ((best.call as Dictionary)).erase("cop_car")
	_patrol(best)
	me_car = best
	main.arrested = true
	main.target = Vector2.INF
	if not street._upstream(best, main.my_pos, 55.0):       # no road near: it pulls up beside you
		var q: Vector2 = (main.my_pos as Vector2) + Vector2(5.0, 3.0)
		best.pos = q; best.on = true; (best.node as Node3D).visible = true
		(best.node as Node3D).position = Vector3(q.x, 0, q.y)
	best.dest = main.my_pos
	(best.siren_player as AudioStreamPlayer3D).play()
	_phase(best, "me_go")
	if me_kind == "challan": _banner("POLICE!  Pull over  ·  %s" % why, 5.0, Color(1, 0.85, 0.3))
	else: _banner("POLICE!  You're under arrest for %s" % why, 5.0, Color(1, 0.35, 0.3))


func _back_seat(c: Dictionary) -> Vector2:
	var q: Vector3 = (c.node as Node3D).global_transform * BACK
	return Vector2(q.x, q.z)


func _me_tick(c: Dictionary, cop: Dictionary, dt: float) -> void:
	var ph := String(c.pphase)
	var me: Vector2 = main.my_pos
	var rig: Node3D = main.my_rig
	match ph:
		"me_go":
			c.dest = me
			main.rides.speed = move_toward(float(main.rides.speed), 0.0, 12.0 * dt)
			_seat(cop, c, SEAT)
			var d := (c.pos as Vector2).distance_to(me)
			if d < 14.0 or float(c.pt) > 25.0 or (float(c.speed) < 0.3 and d < 40.0 and float(c.pt) > 6.0) or not c.on:
				c.crashed = true; c.speed = 0.0; c.erase("dest")
				(c.siren_player as AudioStreamPlayer3D).stop()
				if not c.on:
					var q: Vector2 = me + Vector2(5.0, 3.0)
					for tryq in [me + Vector2(6.0, 3.5), me + Vector2(-6.0, 3.5), me + Vector2(6.0, -3.5), me + Vector2(-6.0, -3.5)]:
						if not main.city.blocked(tryq, 1.2) and (OfficeRides.vehicle_of(String(main.my_act)) < 0 or not main.rides._hits(tryq, 1.5, OfficeRides.vehicle_of(String(main.my_act)))): q = tryq; break
					c.pos = q; c.on = true; (c.node as Node3D).visible = true; (c.node as Node3D).position = Vector3(q.x, 0, q.y)
				me_vi = OfficeRides.vehicle_of(String(main.my_act))
				if String(main.my_act).begins_with("drive:"): main._stand_up()       # it stays where you stopped
				cop.pos = street._door(c); cop.speed = 2.6
				street._say(cop, CHALLAN_SAY if me_kind == "challan" else ["Gaari se bahar!", "Haath upar!", "Tum giraftar ho!"])
				_phase(c, "me_talk")
		"me_talk":
			var spot: Vector2 = me_spot(cop.pos)
			cop.goal = spot if (cop.pos as Vector2).distance_to(me) > 1.9 else Vector2.INF
			if float(c.pt) > 10.0 and (cop.pos as Vector2).distance_to(me) > 1.9 and not cop.has("face_to"):
				cop.pos = spot; cop.goal = Vector2.INF      # can't get round to you (a railing, parked cars): he's there anyway
			if (cop.goal as Vector2) == Vector2.INF and not cop.has("face_to"):
				cop.face_to = me; c.pt = 0.0; cop.speed = 1.6
				main.my_dir = ((cop.pos as Vector2) - me).normalized()
				if me_kind == "challan":
					cop.seq = [["in_tablet", 3.0], ["in_point", 0.0], ["idle_impatient", 2.0]]; cop.si = 0; cop.st = 0.0
					_banner("CHALLAN  ·  Rs 2,000  ·  %s.  Do it again and it's the lock-up." % me_why, 7.0, Color(1, 0.85, 0.3))
				else:
					cop.seq = [["gun_pistol_idle", 2.5], ["in_point", 0.0]]; cop.si = 0; cop.st = 0.0
					street._say(cop, ARREST_SAY)
			if cop.has("face_to"): cop.face_to = me
			_walkers([cop], dt)
			if cop.has("face_to") and float(c.pt) > (6.0 if me_kind == "challan" else 3.0):
				cop.erase("face_to"); cop.seq = []
				if me_kind == "challan":
					main.arrested = false; me_car = {}; me_vi = -1
					c.pt = 9.5; c.pphase = "look"      # back to his car and on his way
				else:
					main.target = _rear_door(c); main.route_t = 0.0
					_phase(c, "me_escort")
		"me_escort":
			var behind: Vector2 = me - (main.my_dir as Vector2) * 1.1
			cop.goal = behind if (cop.pos as Vector2).distance_to(behind) > 0.5 else Vector2.INF
			_walkers([cop], dt)
			if me.distance_to(_rear_door(c)) < 1.4 or float(c.pt) > 20.0:
				main.target = Vector2.INF
				cop.goal = street._door(c); cop.say = []
				_phase(c, "me_board")
		"me_board", "me_to_jail", "me_park_in":
			main.my_pos = _back_seat(c)
			if rig != null: rig.visible = false
			if ph == "me_board":
				_walkers([cop], dt)
				if (cop.goal as Vector2) == Vector2.INF or float(c.pt) > 12.0:
					c.crashed = false; c.dest = jail.gate_road
					(c.siren_player as AudioStreamPlayer3D).play()
					if (c.pos as Vector2).distance_to(jail.gate_road) > 200.0:     # a long way: the drive, cut short
						street._upstream(c, jail.gate_road, 60.0); c.dest = jail.gate_road
						_banner("Taken to the District Jail...", 3.0, Color(0.85, 0.9, 1.0))
					_phase(c, "me_to_jail")
				return
			_seat(cop, c, SEAT)
			if ph == "me_to_jail":
				if (c.pos as Vector2).distance_to(jail.gate_road) < 12.0:
					c.crashed = true; c.speed = 0.0
					c.path = [jail.gate_out, jail.gate_in, jail.park]
					(c.siren_player as AudioStreamPlayer3D).stop()
					_phase(c, "me_park_in")
				elif float(c.pt) > 50.0:
					street._upstream(c, jail.gate_road, 40.0); c.dest = jail.gate_road; c.pt = 0.0
				return
			jail.gate_want = 1.0
			if _drive_path(c, dt):
				me_cell = _cell()
				main.my_pos = _rear_door(c)
				if rig != null: rig.visible = true
				cop.pos = street._door(c)
				main.target = me_cell.door; main.route_t = 0.0
				street._say(cop, ["Chalo andar!", "Seedha chalo"])
				_phase(c, "me_unload")
		"me_unload":
			var behind: Vector2 = me - (main.my_dir as Vector2) * 1.1
			cop.goal = behind if (cop.pos as Vector2).distance_to(behind) > 0.5 else Vector2.INF
			_walkers([cop], dt)
			if me.distance_to(me_cell.door) < 1.2 or float(c.pt) > 25.0:
				jail.clank(me_cell.door)
				main.target = Vector2.INF
				main.my_pos = jail.spot(me_cell); main.my_dir = -jail.fz
				me_cell_t = ME_JAIL_TIME
				cop.goal = Vector2.INF; cop.face_to = me_cell.c; cop.seq = [["in_point", 0.0], ["idle_relaxed", 1.5]]; cop.si = 0; cop.st = 0.0
				street._say(cop, ["Andar raho!", "Kal subah magistrate ke saamne"])
				if me_vi >= 0:      # your car / bike is brought round and left outside the gate, for when you're out
					main.rides.leave(me_vi, jail.P(7.5, -19.6), jail.ax)
					if log_on: print("STREET police: your vehicle %d left outside the jail at %s" % [me_vi, main.rides.spot(me_vi)[0]])
				me_car = {}
				_phase(c, "lockup")


## Your time in the cell, then bail and out through the gate.
func _cell_tick(dt: float) -> void:
	if me_cell_t < 0.0: return
	me_cell_t -= dt
	main.target = Vector2.INF
	if main.my_pos.distance_to(me_cell.c) > 4.5: main.my_pos = jail.spot(me_cell)
	_banner("LOCK-UP  ·  %s  ·  out on bail in 0:%02d" % [me_why, maxi(int(ceil(me_cell_t)), 0)], 1.0, Color(1, 0.45, 0.35))
	if me_cell_t <= 0.0:
		me_cell_t = -1.0
		jail.clank(me_cell.door)
		main.my_pos = me_cell.door
		main.arrested = false; strikes = 0
		var ride := ""
		if me_vi >= 0: ride = "  ·  your %s is outside the gate" % ("car" if OfficeRides.is_car(me_vi) else "bike")
		me_vi = -1
		_banner("Bail paid. You're free to go%s  ·  drive carefully!" % ride, 6.0, Color(0.6, 1.0, 0.6))


func _banner(text: String, secs: float, col: Color) -> void:
	if banner == null:
		banner = Label.new()
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.add_theme_font_override("font", main.font)
		banner.add_theme_font_size_override("font_size", 26)
		banner.add_theme_constant_override("outline_size", 10)
		banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.05, 0.05, 0.1, 0.78); sb.set_content_margin_all(12); sb.set_corner_radius_all(6)
		banner.add_theme_stylebox_override("normal", sb)
		banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
		banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		main.layer.add_child(banner)
	banner.text = text
	banner.add_theme_color_override("font_color", col)
	banner.visible = true
	banner.reset_size()
	banner.position = Vector2((main.get_viewport().get_visible_rect().size.x - banner.size.x) * 0.5, 70.0)
	banner_t = secs


func _banner_tick(dt: float) -> void:
	if banner == null or not banner.visible: return
	banner_t -= dt
	if banner_t <= 0.0: banner.visible = false
