class_name OfficeStreet
extends RefCounted
## Life on the city's streets round you (level 0), on top of OfficeTraffic:
##
## - Real people drive: the vehicles nearest you get a driver with a realistic office body (seated in
##   the car behind see-through glass, astride the bike, at the rickshaw's handlebar) in place of the
##   low-poly rider. DRIVERS of them, handed to whichever vehicles are closest.
## - Crashes, with real physics: now and then a driver near you stops paying attention and runs into
##   the car ahead or across; ram one yourself and it's the same. Both become Jolt rigid bodies at the
##   moment they touch (their mass, speed and heading), spin and slide to a stop and stay as wrecks,
##   smoking, with the traffic queueing behind and honking.
## - After a crash the drivers get out, shout at each other (and at you, if it was you), and as often
##   as not it comes to blows; passers-by stop to film it on their phones. Then they get back in and
##   the wrecks are towed (gone once you're away or after a while).
## - Now and then two people on the pavement fall out and fight, and a rickshaw breaks down: the driver
##   gets out, kicks it, and it coughs back to life.

const DRIVERS := 5
const DRIVER_R := 42.0            # drivers only for vehicles this close
const CREW_R := 45.0              # the police and ambulance crews are drawn in their seats only this close to you
const CRASH_EVERY := Vector2(40.0, 90.0)
const FIGHT_EVERY := Vector2(70.0, 150.0)
const BREAK_EVERY := Vector2(80.0, 160.0)
const LAYER := 8                  # the crash bodies and the street under them
const SEAT := {"car": Vector3(0.36, 0.15, 0.12), "bike": Vector3(0.0, 0.28, 0.3), "rickshaw": Vector3(0.0, 0.28, -0.2)}
## The driver's seat in each car (right-hand drive), to match the cabins import_sketchfab.py puts in them.
const SEATS := {"mini": Vector3(0.36, 0.04, 0.25), "sedan": Vector3(0.36, 0.02, 0.1), "hatch": Vector3(0.36, 0.04, 0.35),
	"tall": Vector3(0.36, 0.36, -0.85), "ev": Vector3(0.36, 0.15, 0.12)}


static func car_seat(style: String) -> Vector3:
	return SEATS.get(style, SEATS.sedan)
const POSE := {"car": "m_drive", "bike": "m_ride", "rickshaw": "m_rick"}
const FULL_R := 20.0              # a driver's real body is drawn this close; further, the vehicle's own low-poly one
const MASS := {"car": 1250.0, "bike": 190.0, "rickshaw": 420.0}
const HEIGHT := {"car": 1.35, "bike": 1.1, "rickshaw": 1.7}
const CLIPS := ["taunt_angry", "in_point", "in_shrug", "idle_impatient", "atk_hook", "atk_jab_b", "atk_cross", "hit_head",
	"hit_body", "knockdown", "getup", "fall_fly", "in_phone", "in_thinking", "atk_low_kick", "win_cheer", "idle_fight"]
const ANGRY := ["Andha hai kya?!", "Gaari dekh ke chalao!", "Meri nayi gaari!", "Indicator kis liye hai?!",
	"Tumhari ghalti hai!", "Insurance hai tumhara?", "Pagal ho gaye ho?", "Licence kis ne diya tumhein?", "Paisay do abhi!",
	"Brake nahi hai kya?", "Aankhein kholo!", "Abhi police bulata hoon!"]
const AT_YOU := ["Oye! Bahar niklo!", "Yeh kya kiya tum ne?!", "Meri gaari tor di!", "Kahan bhaag rahe ho?!", "Number note kar liya!"]
const WATCH := ["Video bana lo!", "Larai! Larai!", "Chhoro yaar!", "Uff...", "Viral ho jaye ga", "Bas karo bhai!"]
const FIGHT_SAY := ["Kya dekh rahe ho?", "Zubaan sambhal ke!", "Aaja phir!", "Tu jaanta nahi main kaun hoon!", "Hath mat lagana!"]
const BREAK_SAY := ["Phir se band ho gaya!", "Chal ja meri jaan...", "CNG khatam?!", "Uff yeh rickshaw!", "Aik dhakka lagao bhai!"]
const LOOKS := [
	{model = "male", outfit = "pakistani", colour = "#e9e4d6"}, {model = "male", outfit = "kurta", colour = "#cfc7b4"},
	{model = "male", outfit = "casual", colour = "#2f4f7f"}, {model = "male", outfit = "smart", colour = "#7aa0c8"},
	{model = "male", outfit = "pakistani", colour = "#59606b"}, {model = "female", outfit = "hijab", colour = "#1f2a44"},
	{model = "male", outfit = "staff", colour = "#3a6a46"}, {model = "male", outfit = "casual", colour = "#8a2f2f"}]

var main
var traffic: OfficeTraffic
var pool: Array = []              # people: {rig, C, bubble, car (Dictionary or {}), busy, pos, dir, goal, clip, t, ...}
var events: Array = []
var ground: StaticBody3D
var glass_m: StandardMaterial3D
var hide_m: StandardMaterial3D
var horn: AudioStream
var crash_t := 25.0
var fight_t := 60.0
var break_t := 50.0
var clip_i := 0
var assign_t := 0.0
var honk_t := 0.0
var _me_last := Vector2.INF
var my_speed := 0.0
var follow := false
var seat_show := false
var off: Array = []               # testing (fps): parts switched off: "police", "amb", "street"
var jail: OfficeJail
var police: OfficePolice


func setup(m, t: OfficeTraffic) -> void:
	main = m; traffic = t
	glass_m = StandardMaterial3D.new()
	glass_m.albedo_color = Color(0.12, 0.16, 0.2, 0.35); glass_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_m.roughness = 0.05; glass_m.metallic = 0.4
	hide_m = StandardMaterial3D.new()
	hide_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; hide_m.albedo_color = Color(0, 0, 0, 0)
	hide_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if ResourceLoader.exists("res://assets/audio/office/horn.wav"): horn = load("res://assets/audio/office/horn.wav")
	ground = StaticBody3D.new(); ground.collision_layer = LAYER; ground.collision_mask = 0
	var cs := CollisionShape3D.new(); cs.shape = WorldBoundaryShape3D.new()
	ground.add_child(cs)
	ground.position = Vector3(float(OfficeFloors.X[0]), 0.0, 0.0)
	main.world.add_child(ground)
	# desktop checks: `-- --crash-now` / `--fight-now` / `--break-now` start one straight away
	var args := Array(OS.get_cmdline_user_args())
	if OS.has_feature("web"):      # the same from the page's address (?dbg=crash-now,...): for testing in a browser
		var q := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('dbg') || ''", true))
		for w in q.split(",", false): args.append("--" + w)
	if args.has("--crash-now"): crash_t = 0.0
	if args.has("--fight-now"): fight_t = 0.0
	if args.has("--break-now"): break_t = 0.0
	if args.has("--street-quiet"): crash_t = 9999.0; fight_t = 9999.0; break_t = 9999.0
	follow = args.has("--follow")     # testing: put you next to whatever happens
	seat_show = args.has("--seat-show")     # testing: a car, a bike and a rickshaw parked in a row in front of you, drivers in
	for w in ["police", "amb", "street"]:
		if args.has("--no-" + w): off.append(w)
	if main.city != null and main.city.root != null and not "police" in off:
		jail = OfficeJail.new(); jail.setup(main, main.city)
		police = OfficePolice.new(); police.setup(self, jail)
		if args.has("--arrest-me"): police.test = ["crash"]      # testing: the police come for you
		if args.has("--challan-me"): police.test = ["signal"]
		if args.has("--challan-twice"): police.test = ["signal", "signal"]     # a challan, then the lock-up
		if args.has("--hit-me"): police.test = ["hit"]           # drive (--drive=n --keys=w,..) and somebody steps out


# ---------------------------------------------------------------- people
func _person(i: int) -> Dictionary:
	var rng := RandomNumberGenerator.new(); rng.seed = 501 + i * 17
	var look: Dictionary = (LOOKS[i % LOOKS.size()] as Dictionary).duplicate()
	look.skin = OfficeNpcs.SKINS[rng.randi() % OfficeNpcs.SKINS.size()]
	look.hair = ["#141010", "#1d1714", "#2b2420"][rng.randi() % 3]
	if look.model == "male":
		look.hair_style = OfficeNpcs.MALE_HAIR[rng.randi() % OfficeNpcs.MALE_HAIR.size()]
		look.face = ["none", "beard", "mustache", "both"][rng.randi() % 4]
	else: look.hair_style = "hair_long"
	var C: Dictionary = main._custom_character(9600 + i, look)
	var rig: Node3D = Main.make_rig(C, 0)
	rig.visible = false
	main.world.add_child(rig)
	var b := Label3D.new()
	b.font = main.font; b.font_size = 64; b.outline_size = 14; b.pixel_size = 0.006
	b.billboard = BaseMaterial3D.BILLBOARD_ENABLED; b.modulate = Color(1, 0.95, 0.85); b.outline_modulate = Color(0.25, 0.02, 0.02)
	b.visible = false; b.no_depth_test = true
	main.world.add_child(b)
	var fx := AudioStreamPlayer3D.new(); fx.unit_size = 6.0; fx.max_distance = 40.0
	rig.add_child(fx)
	return {rig = rig, C = C, bubble = b, fx = fx, car = {}, busy = false, pos = Vector2.ZERO, dir = Vector2(0, 1),
		goal = Vector2.INF, clip = "idle_relaxed", t = 0.0, say = [], say_t = 0.0, seq = [], si = 0, st = 0.0, hit_at = -1.0}


func _free_person() -> Dictionary:
	for p in pool:
		if not p.busy and (p.car as Dictionary).is_empty(): return p
	# none idle: take the one driving furthest from you
	var best: Dictionary = {}; var far := -1.0
	for p in pool:
		if p.busy: continue
		var d := ((p.car as Dictionary).get("pos", Vector2.ZERO) as Vector2).distance_to(main.my_pos)
		if d > far: far = d; best = p
	if not best.is_empty(): _unseat(best)
	return best


## The sitting pose, set once while somebody stays seated (it doesn't change, and every body re-posed
## every frame was a good part of the street's cost). Any frame they're not in a seat starts it again.
## The rig blends into a clip over a few calls, so the one call goes straight to the full pose.
func sit_pose(p: Dictionary, clip := "m_sit") -> void:
	var f := Engine.get_process_frames()
	if int(p.get("_sat_f", -9)) < f - 1 or String(p.get("_sat_c", "")) != clip:
		OfficeSeatPoses.ensure()
		var rig = p.rig
		main._animate(rig, p.C, clip, 0.0)
		if rig is VrmRig:
			rig.clip_w = 1.0; rig.fade = 1.0
			main._animate(rig, p.C, clip, 0.0)
		p._sat_c = clip
	p._sat_f = f


## The vehicle's own low-poly driver (bike rider, rickshaw driver; a car's dark glass hides the cabin):
## shown while its real driver is hidden (none, or too far away to be worth drawing).
func _own_driver(c: Dictionary, on: bool) -> void:
	if bool(c.get("_own", true)) == on: return
	c._own = on
	var kind := String(c.kind)
	var n: Node3D = c.node
	if kind == "bike":
		if n.get_child_count() > 0 and n.get_child(0).get_child_count() > 1:
			(n.get_child(0).get_child(1) as Node3D).visible = on
		return
	var own := n.find_child("own_driver", true, false) as Node3D
	if own != null: own.visible = on
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for s in m3.mesh.get_surface_count():
			var mat := m3.mesh.surface_get_material(s)
			if mat == null: continue
			if kind == "rickshaw" and mat.resource_name in ["kameez", "shoe", "skin", "hair"]: m3.set_surface_override_material(s, null if on else hide_m)
			if mat.resource_name == "glass": m3.set_surface_override_material(s, null if on else glass_m)


func _seat(p: Dictionary, c: Dictionary) -> void:
	p.car = c; c.driver = p
	p._full = false       # _drivers decides, by distance, whether the real body or the vehicle's own is drawn
	_own_driver(c, true)


func _unseat(p: Dictionary) -> void:
	var c: Dictionary = p.car
	if c.is_empty(): return
	c.erase("driver")
	_own_driver(c, true)
	p.car = {}
	if not p.busy: (p.rig as Node3D).visible = false


## Give the nearest vehicles a driver; keep the drivers in their seats.
func _drivers(dt: float) -> void:
	assign_t -= dt
	if assign_t <= 0.0:
		assign_t = 0.4
		var near: Array = []
		for c in traffic.cars:
			if not c.on or not (c.node as Node3D).visible or c.get("crashed", false) or c.get("ambulance", false): continue
			var d := (c.pos as Vector2).distance_to(main.my_pos)
			if d < DRIVER_R: near.append([d, c])
		near.sort_custom(func(a, b): return a[0] < b[0])
		var want: Array = []
		for e in near.slice(0, DRIVERS): want.append(e[1])
		for p in pool:
			if p.busy or (p.car as Dictionary).is_empty(): continue
			if p.car.get("keep", false): continue          # about to crash or break down: stays with it
			if not (p.car in want) or not p.car.on: _unseat(p)
		for c in want:
			if c.has("driver"): continue
			var p := {}
			for q in pool:
				if not q.busy and (q.car as Dictionary).is_empty(): p = q; break
			if p.is_empty(): break
			_seat(p, c)
	for p in pool:
		if p.busy or (p.car as Dictionary).is_empty(): continue
		var c: Dictionary = p.car
		var n: Node3D = c.node
		var rig: Node3D = p.rig
		# the real body only up close; further out the vehicle's own low-poly driver stands in
		var d := (c.pos as Vector2).distance_to(main.my_pos)
		var full: bool = d < (FULL_R + 3.0 if p.get("_full", false) else FULL_R) and n.visible
		if full != bool(p.get("_full", false)) or rig.visible != full:
			p._full = full
			rig.visible = full
			_own_driver(c, not full)
			if not full: p._sat_f = -9
		if not full: continue
		var kind := String(c.kind)
		rig.global_position = n.global_transform * (car_seat(String(c.get("style", ""))) if kind == "car" else SEAT[kind] as Vector3)
		rig.rotation = Vector3(0, n.global_rotation.y + PI, 0)
		p.t = float(p.t) + dt
		sit_pose(p, POSE[kind])


# ---------------------------------------------------------------- crashes
## a hits b (b may be {}: you, or nothing). Both become rigid bodies for Jolt to sort out.
func crash(a: Dictionary, b: Dictionary, by_me := false) -> void:
	var cars: Array = [a] if b.is_empty() else [a, b]
	var bodies: Array = []
	for c in cars:
		c.crashed = true; c.reckless = false
		var n: Node3D = c.node
		var kind := String(c.kind)
		var body := RigidBody3D.new()
		body.collision_layer = LAYER; body.collision_mask = LAYER
		body.mass = MASS[kind]
		body.linear_damp = 0.9; body.angular_damp = 1.6
		var pm := PhysicsMaterial.new(); pm.friction = 0.8; pm.bounce = 0.12
		body.physics_material_override = pm
		var sz: Vector2 = c.size
		var box := BoxShape3D.new(); box.size = Vector3(sz.y * 2.0, HEIGHT[kind], sz.x * 2.0)
		var cs := CollisionShape3D.new(); cs.shape = box; cs.position = Vector3(0, float(HEIGHT[kind]) * 0.5 + 0.02, 0)
		body.add_child(cs)
		body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		body.center_of_mass = Vector3(0, 0.45 if kind == "car" else 0.6, 0)
		var xf := n.global_transform
		traffic.root.add_child(body)
		body.global_transform = xf
		n.get_parent().remove_child(n); body.add_child(n); n.transform = Transform3D.IDENTITY
		var h: Vector2 = c.h
		body.linear_velocity = Vector3(h.x, 0, h.y) * float(c.speed)
		c.body = body
		bodies.append(body)
	if by_me:      # you rammed it: your car's weight behind your speed
		var md: Vector2 = main.my_dir
		var v := Vector3(md.x, 0.0, md.y) * maxf(my_speed, 6.0) * 1.1
		(bodies[0] as RigidBody3D).apply_central_impulse(v * 900.0)
		(bodies[0] as RigidBody3D).apply_torque_impulse(Vector3(0, randf_range(-1, 1) * 2500.0, 0))
	# the bang, and smoke from the bonnets
	var at: Vector3 = (bodies[0] as Node3D).global_position
	if bodies.size() > 1: at = at.lerp((bodies[1] as Node3D).global_position, 0.5)
	var bang := AudioStreamPlayer3D.new(); bang.unit_size = 10.0; bang.max_distance = 90.0
	bang.stream = load("res://assets/audio/sfx/heavy_%d.ogg" % (randi() % 5))
	main.world.add_child(bang); bang.global_position = at; bang.play()
	bang.finished.connect(bang.queue_free)
	for body in bodies:
		var smoke: CPUParticles3D = main.floors._particles(Color(0.32, 0.32, 0.34, 0.55), 0.22, 26, 3.5, Vector3(0, 1.1, 0), 18.0)
		smoke.get_parent().remove_child(smoke); (body as Node3D).add_child(smoke)
		smoke.position = Vector3(0, 0.9, -1.4); smoke.emitting = true
	var ev := {kind = "crash", cars = cars, t = 0.0, people = [], by_me = by_me, at = Vector2(at.x, at.z), phase = "impact"}
	print("STREET crash: %s at %s (by you: %s)" % [cars.map(func(c): return c.kind), ev.at, by_me])
	if follow and not by_me: main.my_pos = (ev.at as Vector2) + Vector2(0.0, 9.0)
	_dispatch(ev)
	for c in cars:
		if c.has("driver"):
			var p: Dictionary = c.driver
			p.busy = true; p.car = {}; c.erase("driver")
			p.from_car = c
			(ev.people as Array).append(p)
			if String(c.kind) == "bike":      # thrown off
				p.pos = Vector2((c.node as Node3D).global_position.x, (c.node as Node3D).global_position.z)
				p.seq = [["fall_fly", 0.0], ["knockdown", 1.6]]; p.si = 0; p.st = 0.0; p.thrown = true
	events.append(ev)


func _ensure_driver(c: Dictionary) -> void:
	if c.has("driver"): return
	var p := _free_person()
	if not p.is_empty(): _seat(p, c)


## Somebody stops looking: a car near you (that has a driver) floors it into the one ahead or across.
func _stage_crash() -> bool:
	var me: Vector2 = main.my_pos
	var best: Array = []
	for a in traffic.cars:
		if not a.on or a.get("crashed", false) or a.get("ambulance", false) or float(a.speed) < 3.0 or String(a.kind) == "bike" and randf() < 0.5: continue
		var da := (a.pos as Vector2).distance_to(me)
		if da < 12.0 or da > 35.0: continue
		for b in traffic.cars:
			if b == a or not b.on or b.get("crashed", false) or b.get("ambulance", false): continue
			var rel: Vector2 = (b.pos as Vector2) - (a.pos as Vector2)
			var d := rel.length()
			if d < 5.0 or d > 26.0: continue
			if rel.normalized().dot(a.h as Vector2) < 0.8: continue        # it must be ahead of a
			best.append([d, a, b])
	if best.is_empty(): return false
	best.sort_custom(func(x, y): return x[0] < y[0])
	var pick: Array = best[0]
	var a: Dictionary = pick[1]; var b: Dictionary = pick[2]
	a.reckless = true; a.target = b
	a.keep = true; b.keep = true
	print("STREET crash staged: %s -> %s, %.0f m from you" % [a.kind, b.kind, (a.pos as Vector2).distance_to(me)])
	_ensure_driver(a); _ensure_driver(b)
	return true


## Overlapping vehicles: a reckless one meeting anything, or you driving into one, is a crash.
func _collisions() -> void:
	var cars: Array = traffic.cars
	for a in cars:
		if not a.on or a.get("crashed", false): continue
		if a.get("reckless", false):
			for b in cars:
				if b == a or not b.on: continue
				if b.get("ambulance", false): continue
				if _overlap(a, b, 0.15):
					if b.get("crashed", false): crash(a, {})
					else: crash(a, b)
					return
			if float(a.get("reckless_t", 0.0)) > 9.0:     # got lucky
				a.reckless = false; a.keep = false
				if a.has("target"): (a.target as Dictionary).keep = false
			a.reckless_t = float(a.get("reckless_t", 0.0)) + main.get_process_delta_time()
	# you, driving
	if String(main.my_act).begins_with("drive:") and my_speed > 4.0 and not OfficeRides.is_heli(main.my_act):
		var me := {pos = main.my_pos, h = main.my_dir, size = Vector2(2.1, 0.95)}
		for c in cars:
			if not c.on or c.get("crashed", false) or c.get("ambulance", false): continue
			if _overlap(me, c, 0.1):
				_ensure_driver(c)
				crash(c, {}, true)
				if police != null: police.offence("crash", "causing an accident")
				return


static func _overlap(a: Dictionary, b: Dictionary, pad: float) -> bool:
	var pa: Vector2 = a.pos; var pb: Vector2 = b.pos
	if pa.distance_to(pb) > 6.0: return false
	var ha: Vector2 = (a.h as Vector2).normalized(); var hb: Vector2 = (b.h as Vector2).normalized()
	var sa: Vector2 = a.size; var sb: Vector2 = b.size
	var axes := [ha, Vector2(-ha.y, ha.x), hb, Vector2(-hb.y, hb.x)]
	var d := pb - pa
	for ax in axes:
		var ra := sa.x * absf(ha.dot(ax)) + sa.y * absf(Vector2(-ha.y, ha.x).dot(ax))
		var rb := sb.x * absf(hb.dot(ax)) + sb.y * absf(Vector2(-hb.y, hb.x).dot(ax))
		if absf(d.dot(ax)) > ra + rb + pad: return false
	return true


# ---------------------------------------------------------------- events
func _say(p: Dictionary, lines: Array) -> void:
	p.say = lines; p.say_t = randf_range(0.2, 1.2)


func _walk_to(p: Dictionary, goal: Vector2) -> void:
	p.goal = goal


func _event_people_tick(ev: Dictionary, dt: float) -> void:
	var cops: bool = ev.get("police", false)
	for p in ev.people:
		if p.get("held", false) and not cops: continue      # the police have him now
		var rig: Node3D = p.rig
		rig.visible = true
		p.t = float(p.t) + dt
		var moving := false
		var goal: Vector2 = p.goal
		if goal != Vector2.INF:
			var to: Vector2 = goal - (p.pos as Vector2)
			if to.length() < 0.25: p.goal = Vector2.INF
			else:
				p.pos = (p.pos as Vector2) + to.normalized() * minf(float(p.get("speed", 1.6)) * dt, to.length())
				p.dir = to.normalized(); moving = true
		var clip := "m_run" if float(p.get("speed", 1.6)) > 2.6 else "m_walk"
		var ct := float(p.t)
		if not moving:
			var seq: Array = p.seq
			if seq.is_empty(): clip = "idle_relaxed"
			else:
				var cur: Array = seq[int(p.si) % seq.size()]
				clip = String(cur[0])
				var dur := float(cur[1]) if float(cur[1]) > 0.0 else (Fighter._len(clip) if ClipLib.has(clip) else 2.0)
				p.st = float(p.st) + dt
				if float(p.hit_at) >= 0.0 and float(p.st) >= float(p.hit_at):
					p.hit_at = -1.0
					(p.fx as AudioStreamPlayer3D).stream = load(String(OfficeNpcs.HITS[randi() % OfficeNpcs.HITS.size()])); (p.fx as AudioStreamPlayer3D).play()
				if float(p.st) >= dur:
					if p.get("once", false) and int(p.si) == seq.size() - 1: p.st = dur - 0.02
					else:
						p.st = 0.0; p.si = (int(p.si) + 1) % seq.size()
						var nxt := String((seq[int(p.si)] as Array)[0])
						if nxt.begins_with("atk_"):
							(p.fx as AudioStreamPlayer3D).stream = load(String(OfficeNpcs.WHOOSH[randi() % 2])); (p.fx as AudioStreamPlayer3D).play()
							p.hit_at = (Fighter._len(nxt) if ClipLib.has(nxt) else 1.0) * 0.4
				ct = float(p.st)
			if p.has("face_to"):
				var ft: Vector2 = (p.face_to as Vector2) - (p.pos as Vector2)
				if ft.length() > 0.1: p.dir = ft.normalized()
		if not ClipLib.has(clip): clip = "idle_relaxed"
		rig.position = Vector3((p.pos as Vector2).x, 0.0, (p.pos as Vector2).y)
		var dir: Vector2 = p.dir
		rig.rotation = Vector3(0, lerp_angle(rig.rotation.y, atan2(dir.x, dir.y), clampf(dt * 8.0, 0.0, 1.0)), 0)
		main._animate(rig, p.C, clip, ct)
		_bubble(p, dt, rig.position + Vector3(0, 2.5, 0))


func _bubble(p: Dictionary, dt: float, at: Vector3) -> void:
	var b: Label3D = p.bubble
	var lines: Array = p.say
	if lines.is_empty(): b.visible = false; return
	p.say_t = float(p.say_t) - dt
	if float(p.say_t) <= 0.0:
		if b.visible: b.visible = false; p.say_t = randf_range(0.8, 2.2)
		else:
			b.text = String(lines[randi() % lines.size()]); b.visible = true; p.say_t = randf_range(1.8, 2.8)
	b.position = at
	b.scale = Vector3.ONE * (0.45 if main.fpp else 1.0)


func _door(c: Dictionary) -> Vector2:
	var n: Node3D = c.node
	var q: Vector3 = n.global_transform * Vector3(1.4 if String(c.kind) == "car" else 1.0, 0, 0)
	return Vector2(q.x, q.z)


func _crash_tick(ev: Dictionary, dt: float) -> bool:
	ev.t = float(ev.t) + dt
	var t: float = ev.t
	var cars: Array = ev.cars
	# keep the traffic's idea of where the wrecks are (so it queues behind them)
	for c in cars:
		if c.has("body") and is_instance_valid(c.body):
			var bn: Node3D = c.body
			c.pos = Vector2(bn.global_position.x, bn.global_position.z)
			var fwd := -bn.global_transform.basis.z
			c.h = Vector2(fwd.x, fwd.z).normalized()
			c.speed = 0.0
	var people: Array = ev.people
	var mid: Vector2 = ev.at
	if ev.phase == "impact" and t > 2.2:
		ev.phase = "out"
		for p in people:
			var c: Dictionary = p.from_car
			if not p.get("thrown", false): p.pos = _door(c)
			p.seq = [["getup", 0.0]] if p.get("thrown", false) else []
			p.si = 0; p.st = 0.0; p.once = p.get("thrown", false)
			var meet: Vector2 = mid + ((p.pos as Vector2) - mid).normalized() * 1.0
			if ev.by_me or people.size() == 1: meet = (main.my_pos as Vector2) + ((p.pos as Vector2) - main.my_pos).normalized() * 1.6
			p.meet = meet
	if ev.phase == "out" and t > (4.2 if people.any(func(q): return q.get("thrown", false)) else 2.8):
		ev.phase = "walk"
		for p in people:
			p.once = false
			_walk_to(p, p.meet)
			_say(p, AT_YOU if ev.by_me else ANGRY)
	if people.any(func(q): return q.get("held", false)): people = people.filter(func(q): return not q.get("held", false))
	if ev.phase == "walk" and people.all(func(q): return (q.goal as Vector2) == Vector2.INF) or ev.phase == "walk" and t > 12.0:
		ev.phase = "argue"; ev.argue_t = t
		for i in people.size():
			var p: Dictionary = people[i]
			p.goal = Vector2.INF
			p.face_to = (people[1 - i].pos if people.size() > 1 else main.my_pos)
			p.seq = [["taunt_angry", 0.0], ["in_point", 0.0], ["in_shrug", 0.0], ["idle_impatient", 2.0]]
			p.si = i; p.st = 0.0
		_onlookers(ev, true)
	if ev.phase == "argue":
		if people.size() < 2 and ev.by_me and not people.is_empty(): (people[0] as Dictionary).face_to = main.my_pos
		if t - float(ev.argue_t) > 9.0:
			if people.size() == 2 and randf() < 0.65 and not ev.has("police_here"):
				ev.phase = "fight"; ev.fight_t = t
				var a: Dictionary = people[0]; var b: Dictionary = people[1]
				a.seq = [["idle_fight", 0.8], ["atk_hook", 0.0], ["atk_jab_b", 0.0], ["idle_fight", 0.6], ["hit_head", 0.0], ["atk_cross", 0.0]]
				b.seq = [["idle_fight", 0.6], ["hit_head", 0.0], ["hit_body", 0.0], ["atk_cross", 0.0], ["idle_fight", 0.7], ["atk_hook", 0.0]]
				a.si = 0; b.si = 0; a.st = 0.0; b.st = 0.0
				_say(a, FIGHT_SAY); _say(b, FIGHT_SAY)
				var mp: Vector2 = ((a.pos as Vector2) + (b.pos as Vector2)) * 0.5
				var ax: Vector2 = ((a.pos as Vector2) - (b.pos as Vector2)).normalized()
				a.goal = mp + ax * 0.55; b.goal = mp - ax * 0.55
			else:
				ev.phase = "calm"; ev.calm_t = t
				for p in people:
					p.seq = [["in_phone", 4.0], ["in_shrug", 0.0], ["idle_impatient", 2.0]]; p.si = 0; p.st = 0.0
					_say(p, ["Theek hai, insurance wale ko phone karo", "Chalo, mechanic bulata hoon", "Allah ka shukar hai koi zakhmi nahi hua"])
	if ev.phase == "fight" and people.size() < 2: ev.phase = "calm"; ev.calm_t = t - 8.0
	if ev.phase == "fight" and t - float(ev.fight_t) > 11.0:
		ev.phase = "knock"; ev.knock_t = t
		var loser: Dictionary = people[randi() % 2]
		var winner: Dictionary = people[1 - people.find(loser)]
		loser.seq = [["knockdown", 0.0], ["getup", 0.0], ["in_shrug", 0.0]]; loser.si = 0; loser.st = 0.0; loser.once = true
		winner.seq = [["win_cheer", 0.0], ["taunt_angry", 0.0]]; winner.si = 0; winner.st = 0.0
		_say(loser, ["Aah!", "Theek hai theek hai!"]); _say(winner, ["Aur karo gaye?!", "Sabaq mil gaya?"])
	if ev.phase == "knock" and t - float(ev.knock_t) > 6.0 or ev.phase == "calm" and t - float(ev.calm_t) > 10.0:
		ev.phase = "back"; ev.back_t = t
		_onlookers(ev, false)
		for p in people:
			p.once = false; p.seq = []; p.say = []; p.erase("face_to")
			_walk_to(p, _door(p.from_car))
	if ev.phase == "back" and (people.all(func(q): return (q.goal as Vector2) == Vector2.INF) or t - float(ev.back_t) > 8.0):
		for p in people: (p.rig as Node3D).visible = false; (p.bubble as Label3D).visible = false
		ev.phase = "wreck"; ev.wreck_t = t
	_event_people_tick(ev, dt)
	# the wrecks go once you're away from them, or after a minute
	if ev.phase == "wreck":
		var far := mid.distance_to(main.my_pos) > 70.0
		if far or t - float(ev.wreck_t) > 60.0:
			_clear_crash(ev)
			return false
	return true


func _clear_crash(ev: Dictionary) -> void:
	for p in ev.people:
		if p.get("held", false): continue
		p.busy = false; p.say = []; p.erase("from_car"); p.erase("thrown"); p.erase("face_to")
		(p.rig as Node3D).visible = false; (p.bubble as Label3D).visible = false
	for c in ev.cars:
		var n: Node3D = c.node
		if c.has("body") and is_instance_valid(c.body):
			var body: Node3D = c.body
			for ch in body.get_children():
				if ch is CPUParticles3D: ch.queue_free()
			body.remove_child(n); traffic.root.add_child(n)
			n.transform = Transform3D.IDENTITY
			body.queue_free()
		c.erase("body"); c.crashed = false; c.reckless = false; c.reckless_t = 0.0; c.keep = false
		c.on = false; n.visible = false          # the traffic puts it back on a road somewhere else


## Passers-by near the scene stop to watch and film (and go back to their walk afterwards).
func _onlookers(ev: Dictionary, on: bool) -> void:
	if main.npcs == null: return
	var mid: Vector2 = ev.at
	if on:
		var n_ := 0
		for n in main.npcs.npcs:
			if n_ >= 4: break
			if not n.get("walker", false) or (n.pos as Vector2).distance_to(mid) > 45.0 or n.has("_watch"): continue
			n._watch = {route = n.route, ri = n.ri, seq = n.seq, walker = true, say = n.say}
			var spot: Vector2 = mid + ((n.pos as Vector2) - mid).normalized() * randf_range(4.5, 7.0)
			n.route = [spot]; n.ri = 0; n.walker = false; n.wait = 999.0
			n.seq = [["in_phone", 0.0], ["in_point", 0.0], ["in_phone", 4.0], ["in_clap", 0.0]]
			n.si = 0; n.st = 0.0
			if n.bubble == null:
				var b := Label3D.new()
				b.font = main.font; b.font_size = 64; b.outline_size = 14; b.pixel_size = 0.006
				b.billboard = BaseMaterial3D.BILLBOARD_ENABLED; b.visible = false
				main.world.add_child(b); n.bubble = b
			n.say = WATCH
			n_ += 1
			(ev as Dictionary).get_or_add("watchers", []).append(n)
	else:
		for n in ev.get("watchers", []):
			if not n.has("_watch"): continue
			var w: Dictionary = n._watch
			n.route = w.route; n.ri = w.ri; n.seq = w.seq; n.walker = true; n.say = w.say; n.pause = 0.0; n.wait = 0.0
			if (n.say as Array).is_empty() and n.bubble != null:      # the bubble was only for this
				(n.bubble as Node).queue_free(); n.bubble = null
			n.erase("_watch")


## Two people on the pavement fall out: words, then fists, then they go their ways.
func _stage_fight() -> bool:
	var a := _free_person(); if a.is_empty(): return false
	a.busy = true
	var b := _free_person()
	if b.is_empty(): a.busy = false; return false
	b.busy = true
	# a spot on a pavement 15-40 m from you: next to a walker's route
	var spot := Vector2.INF
	if main.npcs != null:
		for n in main.npcs.npcs:
			if n.get("walker", false) and (n.pos as Vector2).distance_to(main.my_pos) > 12.0 and (n.pos as Vector2).distance_to(main.my_pos) < 45.0:
				spot = n.pos; break
	if spot == Vector2.INF: a.busy = false; b.busy = false; return false
	var ax := Vector2.RIGHT.rotated(randf() * TAU)
	a.pos = spot + ax * 6.0; b.pos = spot - ax * 6.0
	a.goal = spot + ax * 0.6; b.goal = spot - ax * 0.6
	a.face_to = b.pos; b.face_to = a.pos
	for p in [a, b]:
		p.seq = [["taunt_angry", 0.0], ["in_point", 0.0], ["idle_impatient", 1.5]]; p.si = 0; p.st = 0.0
		_say(p, FIGHT_SAY + ANGRY.slice(5, 9))
	events.append({kind = "fight", people = [a, b], t = 0.0, at = spot, phase = "argue", cars = []})
	if follow: main.my_pos = spot + Vector2(0.0, 8.0)
	_dispatch(events[-1])
	return true


func _fight_tick(ev: Dictionary, dt: float) -> bool:
	ev.t = float(ev.t) + dt
	var t: float = ev.t
	var people: Array = ev.people
	var a: Dictionary = people[0]; var b: Dictionary = people[1]
	if not a.get("held", false) and not b.get("held", false): a.face_to = b.pos; b.face_to = a.pos
	if ev.phase == "argue" and t > 9.0:
		ev.phase = "fight"
		a.seq = [["idle_fight", 0.7], ["atk_jab_b", 0.0], ["atk_hook", 0.0], ["hit_body", 0.0], ["idle_fight", 0.5], ["atk_cross", 0.0]]
		b.seq = [["idle_fight", 0.5], ["hit_head", 0.0], ["atk_hook", 0.0], ["idle_fight", 0.6], ["atk_jab_b", 0.0], ["hit_head", 0.0]]
		for p in people: p.si = 0; p.st = 0.0
		_onlookers(ev, true)
	if ev.phase == "fight" and t > 20.0:
		ev.phase = "knock"
		b.seq = [["knockdown", 0.0], ["getup", 0.0], ["in_shrug", 0.0]]; b.si = 0; b.st = 0.0; b.once = true
		a.seq = [["win_cheer", 0.0], ["taunt_angry", 0.0]]; a.si = 0; a.st = 0.0
		_say(a, ["Dobara mat aana!", "Samjhe?"]); _say(b, ["Dekh lunga tujhe!", "Aah..."])
	if ev.phase == "knock" and t > 27.0:
		ev.phase = "leave"
		_onlookers(ev, false)
		var at: Vector2 = ev.at
		for p in people:
			p.erase("face_to"); p.seq = []; p.once = false; p.say = []
			p.goal = (p.pos as Vector2) + ((p.pos as Vector2) - at).normalized() * 25.0
	_event_people_tick(ev, dt)
	if ev.phase == "leave" and (t > 45.0 or people.all(func(q): return q.get("held", false) or (q.goal as Vector2) == Vector2.INF)):
		for p in people:
			if p.get("held", false): continue
			p.busy = false; (p.rig as Node3D).visible = false; (p.bubble as Label3D).visible = false
		return false
	return true


## A rickshaw near you coughs and stops: its driver gets out, kicks it, and off it goes again.
func _stage_breakdown() -> bool:
	for c in traffic.cars:
		if not c.on or String(c.kind) != "rickshaw" or c.get("crashed", false): continue
		var d := (c.pos as Vector2).distance_to(main.my_pos)
		if d < 10.0 or d > 45.0: continue
		_ensure_driver(c)
		if not c.has("driver"): return false
		var p: Dictionary = c.driver
		c.crashed = true; c.speed = 0.0
		p.busy = true; p.car = {}; c.erase("driver"); p.from_car = c
		var smoke: CPUParticles3D = main.floors._particles(Color(0.2, 0.2, 0.22, 0.6), 0.18, 20, 2.5, Vector3(0, 0.8, 0), 25.0)
		smoke.get_parent().remove_child(smoke); (c.node as Node3D).add_child(smoke)
		smoke.position = Vector3(0, 0.5, 1.3); smoke.emitting = true
		var n: Node3D = c.node
		var back: Vector3 = n.global_transform * Vector3(0.3, 0, 1.9)
		p.pos = _door(c); p.goal = Vector2(back.x, back.z)
		p.face_to = Vector2(n.global_position.x, n.global_position.z)
		p.seq = [["in_thinking", 2.5], ["atk_low_kick", 0.0], ["in_shrug", 0.0], ["idle_impatient", 2.0], ["atk_low_kick", 0.0]]
		p.si = 0; p.st = 0.0
		_say(p, BREAK_SAY)
		events.append({kind = "break", people = [p], cars = [c], t = 0.0, at = c.pos, smoke = smoke, phase = "fix"})
		return true
	return false


func _break_tick(ev: Dictionary, dt: float) -> bool:
	ev.t = float(ev.t) + dt
	var p: Dictionary = (ev.people as Array)[0]
	var c: Dictionary = (ev.cars as Array)[0]
	if ev.phase == "fix" and float(ev.t) > 18.0:
		ev.phase = "in"; p.seq = []; p.say = []; p.erase("face_to")
		p.goal = _door(c)
	_event_people_tick(ev, dt)
	if ev.phase == "in" and ((p.goal as Vector2) == Vector2.INF or float(ev.t) > 26.0):
		if is_instance_valid(ev.smoke): (ev.smoke as Node).queue_free()
		p.busy = false; (p.bubble as Label3D).visible = false
		c.crashed = false
		_seat(p, c)
		return false
	return true


# ---------------------------------------------------------------- each frame
func tick(dt: float, on_ground: bool) -> void:
	if traffic == null or traffic.root == null or "street" in off: return
	dt = minf(dt, 0.1)
	var me: Vector2 = main.my_pos
	if _me_last != Vector2.INF: my_speed = lerpf(my_speed, me.distance_to(_me_last) / maxf(dt, 0.001), 0.3)
	_me_last = me
	if not on_ground:
		for p in pool:
			(p.rig as Node3D).visible = false; (p.bubble as Label3D).visible = false
		for c in ambulances:
			((c.medic as Dictionary).rig as Node3D).visible = false
		if police != null: police.hide_all()
		return
	# their moves load a few a frame the first time you're down here (the office loads only its own up front)
	if clip_i < CLIPS.size():
		var cn: String = CLIPS[clip_i]; clip_i += 1
		if not ClipLib.has(cn) and ResourceLoader.exists(ClipLib.DIR + cn + ".fbx"): ClipLib._load_one(cn + ".fbx")
		return
	if pool.filter(func(q): return not q.get("held", false)).size() < DRIVERS and pool.size() < DRIVERS + 8:      # the drivers' bodies: one every few frames (more as the jail fills)
		pool.append(_person(pool.size()))
		return
	if ambulances.is_empty() and not "amb" in off: _make_ambulances(); return
	if police != null and police.make_next(): return
	if seat_show: _seat_show()
	var t0 := Time.get_ticks_usec()
	_drivers(dt)
	_collisions()
	var t1 := Time.get_ticks_usec()
	_ambulance_tick(dt)
	var t2 := Time.get_ticks_usec()
	if police != null: police.tick(dt)
	var t3 := Time.get_ticks_usec()
	main.prof("st_drivers", t1 - t0); main.prof("st_amb", t2 - t1); main.prof("st_police", t3 - t2)
	var i := 0
	while i < events.size():
		var ev: Dictionary = events[i]
		var keep := true
		var ph := String(ev.get("phase", ""))
		match String(ev.kind):
			"crash": keep = _crash_tick(ev, dt)
			"fight": keep = _fight_tick(ev, dt)
			"break": keep = _break_tick(ev, dt)
		if String(ev.get("phase", "")) != ph or not keep: print("STREET %s: %s -> %s (%d people)" % [ev.kind, ph, ev.get("phase", "") if keep else "over", (ev.people as Array).size()])
		if keep: i += 1
		else: events.remove_at(i)
	# the next thing to happen
	crash_t -= dt; fight_t -= dt; break_t -= dt
	var crashes := events.filter(func(e): return e.kind == "crash").size()
	if crash_t <= 0.0:
		crash_t = randf_range(CRASH_EVERY.x, CRASH_EVERY.y) if (crashes < 2 and _stage_crash()) else 4.0
	if fight_t <= 0.0 and events.filter(func(e): return e.kind == "fight").is_empty():
		fight_t = randf_range(FIGHT_EVERY.x, FIGHT_EVERY.y) if _stage_fight() else 6.0
	if break_t <= 0.0:
		break_t = randf_range(BREAK_EVERY.x, BREAK_EVERY.y) if _stage_breakdown() else 6.0
	_honk(dt)


## Testing (--seat-show): one of each kind stopped side by side 4 m in front of you, facing +x.
func _seat_show() -> void:
	var k := 0
	for kind in ["car", "bike", "rickshaw"]:
		for c in traffic.cars:
			if String(c.kind) != kind or c.get("crashed", false): continue
			c.on = true; c.speed = 0.0; c.wait = 9.0
			c.pos = main.my_pos + Vector2(-4.0 + k * 4.0, 4.0); c.h = Vector2(1, 0)
			var n: Node3D = c.node
			n.visible = true
			n.position = Vector3(c.pos.x, 0.0, c.pos.y); n.rotation.y = atan2(-c.h.x, -c.h.y)
			break
		k += 1


## Cars stuck behind something near you lean on the horn.
func _honk(dt: float) -> void:
	honk_t -= dt
	if honk_t > 0.0 or horn == null: return
	honk_t = randf_range(0.8, 2.5)
	for c in traffic.cars:
		if not c.on or c.get("crashed", false) or float(c.wait) < 2.0: continue
		if (c.pos as Vector2).distance_to(main.my_pos) > 60.0 or randf() < 0.5: continue
		var hp := AudioStreamPlayer3D.new(); hp.stream = horn; hp.unit_size = 8.0; hp.max_distance = 70.0
		hp.pitch_scale = randf_range(0.85, 1.2)
		(c.node as Node3D).add_child(hp); hp.play(); hp.finished.connect(hp.queue_free)
		return


# ---------------------------------------------------------------- ambulances
## Two ambulances drive the streets round you: CHHIPA, driven by Chippa Sahab himself, and EDHI. When
## something happens they turn their sirens and lights on and race to it; the driver gets out, sees to
## the hurt, calms everyone down and goes back to his rounds.
const AMBULANCES := [
	{name = "CHHIPA", stripe = Color(0.85, 0.06, 0.08), driver = "Chippa Sahab",
		look = {model = "male", skin = "#b07c5a", hair_style = "hair_short", hair = "#ffffff", face = "none", glasses = true,
			outfit = "pakistani", colour = "#2f6e3e", build = "heavy"},
		say = ["Chhipa aa gaya!", "Koi zakhmi to nahi?", "Larai band karo, Hoo! Haa!", "Sabar karo bhaiyo", "Hospital chalein?"]},
	{name = "EDHI", stripe = Color(0.1, 0.25, 0.7), driver = "Edhi paramedic",
		look = {model = "male", skin = "#b98563", hair_style = "hair_army", hair = "#141010", face = "beard", outfit = "staff", colour = "#e8e6df"},
		say = ["Edhi ambulance, rasta do!", "Saans le rahe ho?", "Dard kahan hai?", "Chalo, sab theek ho jaye ga", "Patti kar deta hoon"]}]
const AMB_SEAT := Vector3(0.38, -0.08, 0.2)
var ambulances: Array = []
var siren: AudioStream
var blink_t := 0.0


func _make_ambulances() -> void:
	if ResourceLoader.exists("res://assets/audio/office/siren.wav"): siren = load("res://assets/audio/office/siren.wav")
	for a in AMBULANCES:
		var n := Node3D.new(); traffic.root.add_child(n)
		main.floors._car(Vector2.ZERO, Color(0.96, 0.96, 0.95), false, n, "ev", Color(0.96, 0.96, 0.95))
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var m3 := mi as MeshInstance3D
			for s in m3.mesh.get_surface_count():
				var mat := m3.mesh.surface_get_material(s)
				if mat != null and mat.resource_name == "glass": m3.set_surface_override_material(s, glass_m)
		var stripe := StandardMaterial3D.new(); stripe.albedo_color = a.stripe
		for sx in [-1.0, 1.0]:
			var st := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.02, 0.16, 3.6); st.mesh = bm
			st.material_override = stripe; st.position = Vector3(sx * 0.875, 0.72, 0.0); n.add_child(st)
			var l := Label3D.new(); l.text = "%s\nAMBULANCE" % a.name; l.font = main.font; l.font_size = 56; l.pixel_size = 0.006
			l.modulate = a.stripe; l.outline_size = 0; l.double_sided = false
			l.position = Vector3(sx * 0.885, 1.05, 0.15); l.rotation.y = sx * PI / 2.0
			n.add_child(l)
		var top := Label3D.new(); top.text = a.name; top.font = main.font; top.font_size = 80; top.pixel_size = 0.008
		top.modulate = a.stripe; top.outline_size = 0; top.rotation.x = -PI / 2.0; top.position = Vector3(0, 1.72, 0.6)
		n.add_child(top)
		# the light bar: red and blue, flashing when it's on a call
		var lights: Array = []
		for k in 2:
			var lm := StandardMaterial3D.new(); lm.albedo_color = [Color(0.9, 0.1, 0.1), Color(0.15, 0.3, 1.0)][k]
			lm.emission_enabled = true; lm.emission = lm.albedo_color; lm.emission_energy_multiplier = 0.0
			var lb := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.5, 0.12, 0.22); lb.mesh = bm
			lb.material_override = lm; lb.position = Vector3(-0.28 + 0.56 * k, 1.75, -0.35); n.add_child(lb)
			lights.append(lm)
		var glow := OmniLight3D.new(); glow.omni_range = 9.0; glow.light_energy = 0.0; glow.position = Vector3(0, 2.0, -0.35)
		n.add_child(glow)
		var sp := AudioStreamPlayer3D.new(); sp.stream = siren; sp.unit_size = 14.0; sp.max_distance = 160.0; sp.volume_db = -4.0
		n.add_child(sp)
		if siren is AudioStreamWAV:
			(siren as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD; (siren as AudioStreamWAV).loop_end = (siren as AudioStreamWAV).data.size() / 2
		n.visible = false
		var C: Dictionary = main._custom_character(9700 + ambulances.size(), a.look)
		if a.driver == "Chippa Sahab" and Models.LIST.has(String(C.id)):
			pass
		var rig: Node3D = Main.make_rig(C, 0)
		main.world.add_child(rig); rig.visible = false
		if rig is VrmRig and a.driver == "Chippa Sahab" and main.npcs != null:
			main.npcs._big_beard(rig, Color(0.97, 0.97, 0.95)); main.npcs._whiten(rig)
		var b := Label3D.new()
		b.font = main.font; b.font_size = 64; b.outline_size = 14; b.pixel_size = 0.006
		b.billboard = BaseMaterial3D.BILLBOARD_ENABLED; b.modulate = Color(0.85, 1.0, 0.85); b.outline_modulate = Color(0.02, 0.15, 0.05)
		b.visible = false; b.no_depth_test = true
		main.world.add_child(b)
		var fx := AudioStreamPlayer3D.new(); rig.add_child(fx)
		var person := {rig = rig, C = C, bubble = b, fx = fx, car = {}, busy = true, pos = Vector2.ZERO, dir = Vector2(0, 1),
			goal = Vector2.INF, clip = "idle_relaxed", t = 0.0, say = [], say_t = 0.0, seq = [], si = 0, st = 0.0, hit_at = -1.0}
		var c := {node = n, kind = "car", size = Vector2(2.0, 0.9), jit = 1.0, on = false, road = 0, n = 0, d = 1, pos = Vector2.ZERO,
			h = Vector2(1, 0), speed = 0.0, wait = 0.0, ghost = 0.0, ambulance = true, amb = a, lights = lights, glow = glow,
			siren_player = sp, medic = person}
		traffic.cars.append(c)
		ambulances.append(c)


## Put c on the road nearest `at`, BACK metres back along it, heading for `at`.
func _upstream(c: Dictionary, at: Vector2, back := 55.0) -> bool:
	var best: Array = []; var bd := 25.0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k: Vector2i = traffic._ikey(at) + Vector2i(dx, dz)
			for e in traffic.index.get(k, []):
				var r: Dictionary = traffic.roads[e[0]]
				var p: PackedVector2Array = r.p
				var i: int = e[1]
				var d := Geometry2D.get_closest_point_to_segment(at, p[i], p[i + 1]).distance_to(at)
				if d < bd: bd = d; best = [e[0], i]
	if best.is_empty(): return false
	var r: Dictionary = traffic.roads[best[0]]
	var p: PackedVector2Array = r.p
	var i: int = best[1]
	var dirn := 1 if (r.ow or randf() < 0.5) else -1
	# walk back from `at` along the road, against the way it'll drive, `back` metres
	var k: int = i if dirn == 1 else i + 1            # the vertex just behind `at`
	var here := at
	var acc := 0.0
	var start := Vector2.INF
	while true:
		var seg := here.distance_to(p[k])
		if acc + seg >= back:
			start = here.lerp(p[k], (back - acc) / maxf(seg, 0.001)); break
		acc += seg; here = p[k]
		var kk := k - dirn
		if kk < 0 or kk >= p.size(): start = p[k]; break
		k = kk
	var nxt := k + dirn          # the vertex it drives to first: just past the start, towards `at`
	if nxt < 0 or nxt >= p.size(): return false
	var h := (p[nxt] - start).normalized()
	if h == Vector2.ZERO: return false
	var spot := start
	c.road = best[0]; c.d = dirn; c.n = nxt
	c.pos = spot + Vector2(h.y, -h.x) * traffic._lane(c, r); c.h = h; c.speed = 6.0; c.wait = 0.0; c.on = true
	(c.node as Node3D).visible = true; (c.node as Node3D).set_meta("placed", true)
	(c.node as Node3D).position = Vector3((c.pos as Vector2).x, 0, (c.pos as Vector2).y)
	return true


## Something's happened at `at`: the nearer ambulance goes, siren on.
func _dispatch(ev: Dictionary) -> void:
	if police != null: police.dispatch(ev)
	var best: Dictionary = {}; var bd := INF
	for c in ambulances:
		if c.has("dest") or c.get("crashed", false): continue
		var d := (c.pos as Vector2).distance_to(ev.at) if c.on else 9999.0
		if d < bd: bd = d; best = c
	if best.is_empty(): return
	if not _upstream(best, ev.at):      # down the same road, a little way back, coming this way
		if not best.on: return
	if not best.on: return
	best.dest = ev.at; best.call = ev
	(best.siren_player as AudioStreamPlayer3D).play()
	ev.ambulance = best
	print("STREET ambulance %s on its way, %.0f m off" % [best.amb.name, (best.pos as Vector2).distance_to(ev.at)])


func _ambulance_tick(dt: float) -> void:
	blink_t += dt
	var flash := int(blink_t * 5.0) % 2
	for c in ambulances:
		var n: Node3D = c.node
		var med: Dictionary = c.medic
		var rig: Node3D = med.rig
		var on_call: bool = c.has("dest")
		var lights: Array = c.lights
		for k in 2: (lights[k] as StandardMaterial3D).emission_energy_multiplier = (4.0 if k == flash else 0.3) if on_call else 0.0
		(c.glow as OmniLight3D).light_energy = (1.6 if on_call else 0.0)
		(c.glow as OmniLight3D).light_color = [Color(1, 0.15, 0.1), Color(0.2, 0.35, 1.0)][flash]
		if not c.on or not n.visible:
			rig.visible = false; (med.bubble as Label3D).visible = false
			continue
		var phase := String(c.get("amb_phase", ""))
		if on_call and police != null and police.log_on and int(blink_t * 5.0) % 15 == 0 and flash == 0:
			print("STREET amb %s: %.1f m to go, speed %.1f, wait %.1f, road %d" % [c.amb.name, (c.pos as Vector2).distance_to(c.dest), c.speed, c.wait, c.road])
		if on_call and phase == "" and (c.pos as Vector2).distance_to(c.dest) < 13.0:
			c.amb_phase = "out"; c.crashed = true; c.speed = 0.0; c.amb_t = 0.0
			print("STREET ambulance %s arrived" % c.amb.name)
			(c.siren_player as AudioStreamPlayer3D).stop()
			med.pos = _door(c)
			var ev: Dictionary = c.call
			var hurt: Vector2 = ev.at
			for p in ev.get("people", []):
				if p.get("thrown", false) or String((p.seq as Array)[0][0] if not (p.seq as Array).is_empty() else "") == "knockdown": hurt = p.pos
			med.goal = hurt + Vector2(1.2, 0.6); med.face_to = hurt
			med.seq = [["in_thinking", 3.0], ["in_point", 0.0], ["in_phone", 3.0], ["in_shrug", 0.0]]; med.si = 0; med.st = 0.0
			_say(med, c.amb.say)
			phase = "out"
		if phase == "out":
			c.amb_t = float(c.amb_t) + dt
			var ev2: Dictionary = c.call
			var done := float(c.amb_t) > 26.0 or String(ev2.get("phase", "")) in ["back", "wreck", "leave", ""] and float(c.amb_t) > 12.0
			if done:
				c.amb_phase = "in"; med.goal = _door(c); med.seq = []; med.say = []; med.erase("face_to")
			_event_people_tick({people = [med]}, dt)
			continue
		if phase == "in":
			_event_people_tick({people = [med]}, dt)
			if (med.goal as Vector2) == Vector2.INF or float(c.amb_t) > 40.0:
				c.amb_phase = ""; c.crashed = false; c.erase("dest"); c.erase("call")
				(med.bubble as Label3D).visible = false
			else:
				c.amb_t = float(c.amb_t) + dt
				continue
		# driving: him at the wheel (drawn only near you)
		(med.bubble as Label3D).visible = false
		rig.visible = (c.pos as Vector2).distance_to(main.my_pos) < CREW_R
		if not rig.visible: med._sat_f = -9; continue
		rig.global_position = n.global_transform * AMB_SEAT
		rig.rotation = Vector3(0, n.global_rotation.y + PI, 0)
		sit_pose(med)


## The police have taken p: the rest of them calm down and go their ways (OfficePolice does the rest).
func hold(ev: Dictionary, p: Dictionary) -> void:
	p.held = true
	ev.police_here = true
	var rest: Array = (ev.people as Array).filter(func(q): return not q.get("held", false))
	match String(ev.kind):
		"crash":
			if not String(ev.phase) in ["back", "wreck"]:
				ev.phase = "back"; ev.back_t = ev.t
				_onlookers(ev, false)
				for q in rest:
					q.once = false; q.seq = []; q.erase("face_to")
					_say(q, ["Theek hai sahab", "Main to gawah hoon", "Jee sahab"])
					_walk_to(q, _door(q.from_car))
		"fight":
			if String(ev.phase) != "leave":
				ev.phase = "leave"
				_onlookers(ev, false)
				var at: Vector2 = ev.at
				for q in rest:
					q.erase("face_to"); q.seq = []; q.once = false
					_say(q, ["Maine kuch nahi kiya!", "Shukriya sahab"])
					q.goal = (q.pos as Vector2) + ((q.pos as Vector2) - at).normalized() * 25.0
	print("STREET %s: police took one (%d left)" % [ev.kind, rest.size()])
