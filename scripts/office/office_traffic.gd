class_name OfficeTraffic
extends RefCounted
## Traffic on the city's roads round you (level 0): cars, bikes and rickshaws driving the real streets
## (OfficeCity's roads from OpenStreetMap), on the left as in Pakistan, one-way where the road is,
## turning at junctions, slowing for bends.
##
## They're only round you: about COUNT of them within NEAR metres, and one that falls too far behind is
## put back on a road somewhere else round you. Nobody else sees the same cars (each player's own).
##
## They don't go through things. A car slows and stops for anyone in front of it (you walking or
## driving, the others, another car it's following or crossing), waits at the chowk's lights on red,
## and is solid itself (blocked()), so you can't walk or drive through one either.

const COUNT := 36
const NEAR := 220.0               # keep them within this of you
const RESPAWN_FROM := 120.0       # put back out of the way: at least this far from you
const CH := 80.0                  # the road index's squares
const TOP := {"primary": 13.0, "primary_link": 8.0, "secondary": 12.0, "secondary_link": 8.0, "tertiary": 10.0,
	"tertiary_link": 7.0, "residential": 7.5, "unclassified": 7.0}
const KINDS := ["car", "car", "bike", "car", "rickshaw", "car", "bike", "car", "car", "bike"]
const SIZE := {"car": Vector2(2.2, 0.95), "bike": Vector2(1.0, 0.4), "rickshaw": Vector2(1.3, 0.75)}   # half length, half width
const GREEN := 18.0               # the lights: each way's green, then amber
const AMBER := 3.0

var main
var floors
var ox := 0.0
var roads := []                   # [{p: PackedVector2Array (map coordinates), w, ow, top}]
var at := {}                      # a vertex (to 0.1 m) -> [[road, vertex], ...] (junctions: more than one)
var index := {}                   # Vector2i -> [[road, segment], ...]
var cars := []
var signals := []                 # [{p, u, right, span, group}]
var lamps := []                   # per group: [red, amber, green] materials
var phase := 0.0
var root: Node3D
var me := Vector2.ZERO            # where you are (jammed cars only squeeze through out of your sight)


func setup(m, city: OfficeCity) -> void:
	main = m; floors = m.floors; ox = city.ox
	if city.data.is_empty(): return
	for r in city.data.roads:
		if not TOP.has(String(r.k)): continue
		var p := PackedVector2Array()
		var src: Array = r.p
		for i in range(0, src.size(), 2): p.append(Vector2(float(src[i]) + ox, float(src[i + 1])))
		if p.size() < 2: continue
		var ri := roads.size()
		roads.append({p = p, w = float(r.w), ow = int(r.get("ow", 0)) == 1, top = float(TOP[String(r.k)])})
		for vi in p.size():
			var k := _vkey(p[vi])
			if not at.has(k): at[k] = []
			at[k].append([ri, vi])
		for i in p.size() - 1:
			var k := _ikey((p[i] + p[i + 1]) * 0.5)
			if not index.has(k): index[k] = []
			index[k].append([ri, i])
	for s in city.data.get("signals", []):
		var u := Vector2(float(s[2]), float(s[3]))
		signals.append({p = Vector2(float(s[0]) + ox, float(s[1])), u = u, right = Vector2(-u.y, u.x), span = float(s[4]),
			group = 0 if signals.size() < 2 else 1})
	root = Node3D.new(); root.name = "Traffic"; main.world.add_child(root)


static func _vkey(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x * 10.0), roundi(p.y * 10.0))


func _ikey(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CH), floori(p.y / CH))


## The lights' materials for OfficeCity to draw the signal heads with: [group][0 red, 1 amber, 2 green].
func lamp_materials() -> Array:
	if lamps.is_empty():
		for g in 2:
			var set := []
			for c in [Color(1.0, 0.12, 0.08), Color(1.0, 0.62, 0.05), Color(0.1, 1.0, 0.35)]:
				var m := StandardMaterial3D.new(); m.albedo_color = c * 0.35; m.emission_enabled = true; m.emission = c
				set.append(m)
			lamps.append(set)
	return lamps


## Which light is on for a group: 0 red, 1 amber, 2 green.
func light(group: int) -> int:
	var t := fmod(phase, 2.0 * (GREEN + AMBER))
	var mine := t < GREEN + AMBER if group == 0 else t >= GREEN + AMBER
	if not mine: return 0
	return 2 if fmod(t, GREEN + AMBER) < GREEN else 1


# ---------------------------------------------------------------- the vehicles
func _make(k: int) -> Dictionary:
	var kind: String = KINDS[k % KINDS.size()]
	var n := Node3D.new(); root.add_child(n)
	if kind == "car":
		var tc: Array = OfficeFloors.PARKED_CARS[(k * 5 + 2) % OfficeFloors.PARKED_CARS.size()]
		floors._car(Vector2.ZERO, tc[1], false, n, tc[0], tc[2])
	elif kind == "bike": floors._bike(Vector2.ZERO, k % 4, n, true)
	else: floors._rickshaw(n, k)
	n.visible = false
	var jit := 0.85 + 0.3 * fmod(k * 0.618, 1.0)
	var style: String = OfficeFloors.PARKED_CARS[(k * 5 + 2) % OfficeFloors.PARKED_CARS.size()][0] if kind == "car" else ""
	return {node = n, kind = kind, style = style, size = SIZE[kind], jit = jit if kind != "rickshaw" else 0.6, on = false,
		road = 0, n = 0, d = 1, pos = Vector2.ZERO, h = Vector2(1, 0), speed = 0.0, wait = 0.0, ghost = 0.0}


func _lane(c: Dictionary, r: Dictionary) -> float:
	return float(r.w) * (0.32 if c.kind == "bike" else 0.25)


## Where c is heading: its next vertex, kept to the left of the road.
func _target(c: Dictionary) -> Vector2:
	var r: Dictionary = roads[c.road]
	var p: PackedVector2Array = r.p
	var b: Vector2 = p[c.n]
	var a: Vector2 = p[c.n - c.d]
	var d := (b - a).normalized()
	return b + Vector2(d.y, -d.x) * _lane(c, r)


## Put c on a road segment round `centre`, between lo and hi metres away, clear of the others.
func _place(c: Dictionary, centre: Vector2, lo: float, hi: float) -> bool:
	for _try in 14:
		var ang := randf() * TAU; var dist := lo + randf() * (hi - lo)
		var q := centre + Vector2(cos(ang), sin(ang)) * dist
		var list = index.get(_ikey(q))
		if list == null or list.is_empty(): continue
		var pick: Array = list[randi() % list.size()]
		var r: Dictionary = roads[pick[0]]
		var p: PackedVector2Array = r.p
		var i: int = pick[1]
		var d := 1 if (r.ow or randf() < 0.5) else -1
		var a: Vector2 = p[i] if d == 1 else p[i + 1]
		var b: Vector2 = p[i + 1] if d == 1 else p[i]
		var dir := (b - a).normalized()
		var pos := (a + b) * 0.5 + Vector2(dir.y, -dir.x) * _lane(c, r)
		if pos.distance_to(centre) < lo * 0.8: continue
		var clear := true
		for o in cars:
			if o != c and o.on and (o.pos as Vector2).distance_to(pos) < 12.0: clear = false; break
		if not clear or blocked_static(pos, 1.2): continue
		c.road = pick[0]; c.d = d; c.n = i + 1 if d == 1 else i
		c.pos = pos; c.h = dir; c.speed = float(r.top) * 0.5; c.wait = 0.0; c.on = true
		return true
	return false


func blocked_static(p: Vector2, r: float) -> bool:
	return main.city.blocked_still(p, r)


## At c's next vertex: carry on along the road, or turn onto another one that meets it there.
func _next(c: Dictionary) -> void:
	var r: Dictionary = roads[c.road]
	var p: PackedVector2Array = r.p
	var here: Vector2 = p[c.n]
	var opts := []           # [road, from vertex, direction, weight]
	var ahead: int = c.n + c.d
	if ahead >= 0 and ahead < p.size(): opts.append([c.road, c.n, c.d])
	for e in at.get(_vkey(here), []):
		var rj: int = e[0]; var vj: int = e[1]
		if rj == c.road: continue
		var q: PackedVector2Array = roads[rj].p
		if vj + 1 < q.size(): opts.append([rj, vj, 1])
		if vj > 0 and not roads[rj].ow: opts.append([rj, vj, -1])
	var best := []; var total := 0.0
	for o in opts:
		var q: PackedVector2Array = roads[o[0]].p
		var dir := (q[o[1] + o[2]] - q[o[1]]).normalized()
		var dot := dir.dot(c.h)
		if dot < -0.6: continue                  # no U-turns at a junction
		var wgt := 0.3 + maxf(dot, 0.0) * 2.0 + float(roads[o[0]].top) * 0.05
		best.append([o, wgt]); total += wgt
	if best.is_empty():
		if not r.ow and p.size() > 1:            # the end of a street: turn round
			c.d = -c.d; c.n = clampi(c.n + c.d, 0, p.size() - 1)
		else: c.on = false; c.node.visible = false
		return
	if c.has("dest"):      # on a call: the way that heads most towards it
		var to: Vector2 = ((c.dest as Vector2) - here).normalized()
		var pick: Array = best[0]; var bd := -9.0
		for b in best:
			var o: Array = b[0]
			var q: PackedVector2Array = roads[o[0]].p
			var dot := (q[o[1] + o[2]] - q[o[1]]).normalized().dot(to)
			if dot > bd: bd = dot; pick = b
		var po: Array = pick[0]
		c.road = po[0]; c.d = po[2]; c.n = int(po[1]) + int(po[2])
		return
	var roll := randf() * total
	for b in best:
		roll -= float(b[1])
		if roll <= 0.0 or b == best[-1]:
			var o: Array = b[0]
			c.road = o[0]; c.d = o[2]; c.n = int(o[1]) + int(o[2])
			return


## Each frame: keep COUNT round you, drive them.
func tick(dt: float, me: Vector2, on_ground: bool) -> void:
	if root == null: return
	phase += dt
	for g in lamps.size():
		var on := light(g)
		for i in 3:
			(lamps[g][i] as StandardMaterial3D).emission_energy_multiplier = 3.0 if i == on else 0.0
	root.visible = on_ground
	if not on_ground or me.x > OfficeFloors.X[0] + 1600.0: return
	dt = minf(dt, 0.1)
	self.me = me
	while cars.size() < COUNT: cars.append(_make(cars.size()))
	# who's on the road: you, the others (walking or driving), and the traffic itself
	var obs := []          # [pos, radius, heading or ZERO, car index or -1]
	var driving: bool = String(main.my_act).begins_with("drive:")
	if not (OfficeRides.is_heli(main.my_act) and main.rides.alt > 3.0):     # flying over: they carry on under you
		obs.append([me, 2.2 if driving else 0.45, main.my_dir if driving else Vector2.ZERO, -1])
	for v in main.people.values():
		var vp: Vector2 = v.pos
		if vp.distance_to(me) > NEAR + 40.0: continue
		if OfficeRides.is_heli(String(v.act)) and OfficeRides.heli_alt(String(v.act)) > 3.0: continue
		obs.append([vp, 2.2 if String(v.act).begins_with("drive:") else 0.45, Vector2.ZERO, -1])
	if main.npcs != null:
		for q in main.npcs.near(me, NEAR + 40.0): obs.append([q, 0.45, Vector2.ZERO, -1])
	for i in cars.size():
		var c: Dictionary = cars[i]
		if c.on: obs.append([c.pos, float(c.size.x) * 0.9, c.h, i])
	if main.rides != null:      # the cars and bikes you've left out on the road
		for j in main.rides.left:
			if driving and main.my_act == "drive:%d" % int(j): continue
			var s: Array = main.rides.spot(int(j))
			obs.append([s[0], 2.1 if OfficeRides.is_car(int(j)) else 0.9, s[1], -2])
	var fresh := 0
	for i in cars.size():
		var c: Dictionary = cars[i]
		if c.get("crashed", false): continue      # a wreck or a breakdown: OfficeStreet has it
		if not c.on or (c.pos as Vector2).distance_to(me) > NEAR + 60.0:
			if fresh < 2:      # a couple a frame
				fresh += 1
				c.on = false
				var first: bool = c.node.get_meta("placed", false) == false
				if _place(c, me, 18.0 if first else RESPAWN_FROM, NEAR): c.node.set_meta("placed", true)
			c.node.visible = c.on
			if not c.on: continue
		_drive(c, i, dt, obs)


func _drive(c: Dictionary, i: int, dt: float, obs: Array) -> void:
	var r: Dictionary = roads[c.road]
	var tgt := _target(c)
	var pos: Vector2 = c.pos
	if pos.distance_to(tgt) < maxf(2.5, float(c.speed) * 0.35):
		_next(c)
		if not c.on: return
		r = roads[c.road]; tgt = _target(c)
	var want := (tgt - pos).normalized()
	if c.get("reckless", false) and c.has("target") and (c.target as Dictionary).get("on", false):     # eyes off the road: straight into it
		want = (((c.target as Dictionary).pos as Vector2) - pos).normalized()
	var h: Vector2 = c.h
	var ang := h.angle_to(want)
	var top: float = float(r.top) * float(c.jit)
	if c.kind == "rickshaw": top = minf(top, 8.0)
	var reckless: bool = c.get("reckless", false) and not c.has("dest")      # not looking (OfficeStreet): on into whatever's ahead
	var siren: bool = c.has("dest")
	if siren: top *= 1.35          # on a call: faster, and through the lights
	if reckless and not c.has("dest"): top = maxf(top * 1.4, float((c.target as Dictionary).get("speed", 0.0)) + 7.0) if c.has("target") else top * 1.4
	var desired := top * (1.0 - clampf(absf(ang) - 0.15, 0.0, 1.1) / 1.5)       # ease off for bends
	# anything in front: slow down, stop short of it
	var half: Vector2 = c.size
	var side := Vector2(-h.y, h.x)
	var look: float = half.x + 2.0 + float(c.speed) * 0.9
	var held_by_car := false
	var held_by_foot := false
	var dodge := 0.0          # steer round people (and parked cars) in the way: + to the left side
	if c.ghost > 0.0: c.ghost -= dt
	for o in obs:
		if int(o[3]) == i: continue
		var rel: Vector2 = o[0] - pos
		var a := rel.dot(h)
		if a <= 0.0 or a > look + float(o[1]): continue
		var lat := rel.dot(side)
		if absf(lat) > half.y + float(o[1]) + 0.25: continue
		if int(o[3]) < 0 and (siren or float(c.get("foot_wait", 0.0)) > 2.5):
			# on a call, or held up a while: go round them, slowly, keeping clear
			dodge += (-1.0 if lat > 0.0 else 1.0) * clampf(1.0 - a / (look + float(o[1])), 0.3, 1.0)
			var gap0 := a - half.x - float(o[1])
			desired = minf(desired, 3.0 if gap0 > 1.0 else 1.2)
			continue
		if int(o[3]) < 0: held_by_foot = true
		if int(o[3]) >= 0:
			if c.ghost > 0.0 or reckless: continue
			var oh: Vector2 = o[2]
			if oh.dot(h) < -0.3: continue                     # coming the other way, in its own lane
			if oh.dot(h) < 0.5 and int(o[3]) > i: continue    # crossing: the lower-numbered one goes first
			held_by_car = true
		var gap := a - half.x - float(o[1])
		desired = minf(desired, maxf(gap - 1.2, 0.0) * 1.6)
	# the chowk's lights
	for s in (signals if not (reckless or siren) else []):
		var u: Vector2 = s.u
		if h.dot(u) < 0.8 or light(int(s.group)) == 2: continue
		var rel: Vector2 = pos - (s.p as Vector2)
		var along := rel.dot(u); var lat := rel.dot(s.right as Vector2)
		if along < -28.0 or along > -1.0 or lat < -1.0 or lat > float(s.span) + 1.5: continue
		if light(int(s.group)) == 1 and along > -6.0: continue     # amber, too close to stop: go on
		desired = minf(desired, maxf(-along - 2.0, 0.0) * 1.2)
	c.foot_wait = float(c.get("foot_wait", 0.0)) + dt if held_by_foot and float(c.speed) < 0.5 else 0.0
	if dodge != 0.0:
		want = (want + side * clampf(dodge, -1.2, 1.2)).normalized()
		ang = h.angle_to(want)
	# stuck behind another car for long (a jam at a junction): squeeze on through it
	if held_by_car and float(c.speed) < 0.3: c.wait += dt
	else: c.wait = 0.0
	if c.wait > 7.0 and pos.distance_to(me) > 70.0: c.ghost = 2.5; c.wait = 0.0   # near you they wait (and honk)
	if siren and c.wait > 1.5: c.ghost = 2.5; c.wait = 0.0      # on a call: the others make way
	c.speed = move_toward(float(c.speed), desired, (10.0 if desired < float(c.speed) else 3.0) * dt)
	var turn := clampf(ang, -1.0, 1.0) * clampf(float(c.speed) / 2.5, 0.25, 1.0) * 2.4 * dt
	if absf(turn) > absf(ang): turn = ang
	h = h.rotated(turn).normalized()
	c.h = h
	c.pos = pos + h * float(c.speed) * dt
	var n: Node3D = c.node
	n.position = Vector3((c.pos as Vector2).x, 0.0, (c.pos as Vector2).y)
	n.rotation.y = atan2(-h.x, -h.y)


## Is p (map coordinates) inside one of the vehicles? r: your radius.
func blocked(p: Vector2, r: float) -> bool:
	for c in cars:
		if not c.on: continue
		var rel: Vector2 = p - (c.pos as Vector2)
		var h: Vector2 = c.h
		var sz: Vector2 = c.size
		if absf(rel.dot(h)) < sz.x + r and absf(rel.x * -h.y + rel.y * h.x) < sz.y + r: return true
	return false
