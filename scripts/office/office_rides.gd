class_name OfficeRides
extends RefCounted
## Rides in the BNB Virtual Office: driving a parked car or bike round the parking, and the rooftop
## parachute jump down to the parking.
##
## Driving: stand at the back of a parked car (or bike) and press E. W / S (or up / down) drive and
## reverse, A / D steer; a click or tap drives towards that spot. You can drive round the parking and,
## through the gate at its east end, out onto the service road and anywhere in the city round the office
## (OfficeCity: the real roads of DHA Rahbar). E again
## parks it back in its bay and you get out. Your act is "drive:N" (N = OfficeFloors.vehicles() index),
## so everyone sees you driving it and the bay standing empty.
##
## The jump: on the rooftop's west edge, press E. "jump" (a run-up, over the railing, the chute opens
## and you drop out of sight), then you come down over the parking under the chute ("chute") and land.
## Both are played from the act's clock, so everyone on either level sees the same thing.
##
## The leap (no parachute, just for fun): from the second pad, "leap" (run-up, over the railing, falling
## out of sight), then "flop" (you land flat on the parking, cartoon stars round your head), then
## "getup" (you're back on the roof by the pad, getting up). Nobody gets hurt: it's a cartoon flop.

const CAR_MAX := 22.0       # ~80 km/h out on the boulevard
const BIKE_MAX := 17.0
const REVERSE_MAX := 3.5
const AREA := Rect2(OfficeFloors.PX - 30.0, -6.0, 60.0, 14.0)      # the parking
const LANE := Rect2(OfficeFloors.PX - 30.0, 8.35, 60.0, 3.85)       # the service road in front of it (to the median's kerb)
const GATE := Vector2(OfficeFloors.PX + 23.0, OfficeFloors.PX + 29.5)                 # the gap in the railing between them (x from, to)
const JUMP_T := 2.4
const CHUTE_T := 3.4
const CHUTE_FROM := 14.0                            # how high over the parking you come in
const LAND := Vector2(OfficeFloors.PX + 12.0, 2.0)                  # where you land: the open lane in the middle
const LEAP_T := 2.0
const FLOP_T := 4.2
const FLOP_AT := Vector2(OfficeFloors.PX + 7.0, 3.0)               # where the leap ends up, beside the parachute landing
const FALL_FROM := 12.0

var main
var floors: OfficeFloors
var mg
var rides := {}               # person key -> the vehicle node they're driving
var chutes := {}              # person key -> their parachute node
var stars := {}               # person key -> the dizzy stars round their head
var speed := 0.0              # yours, while driving
var backing := false          # driving to a tapped spot: backing up to turn round
var bumped := false
var back_t := 0.0            # back up at least this long (out of a bay) before turning to drive on
var helis := {}               # person key -> the helicopter they're flying
var heli_parked: Node3D       # the one on the rooftop pad, hidden while someone has it out
var alt := 0.0                # yours, while flying: height above the level's floor (m)
var heli_v := Vector2.ZERO    # yours: ground speed (m/s)
var left := {}                # vehicle index -> [pos, heading]: where you got off it (else it's in its bay)


func setup(m) -> void:
	main = m; floors = m.floors; mg = m.mg
	heli_parked = _heli()
	heli_parked.position = Vector3(OfficeFloors.HELI_PAD.x, OfficeFloors.DECK_H, OfficeFloors.HELI_PAD.y)
	heli_parked.rotation.y = PI / 2      # nose to the west, towards the stairs


# ---------------------------------------------------------------- the helicopter
const HELI_MAX := 34.0        # ~120 km/h
const HELI_TURN := 1.5        # rad/s
const CLIMB := 7.0            # m/s up or down
const ROOF_H := 19.0          # the plaza's roof over the parking (level 0), where the rooftop really is
const CEILING := 160.0
const ROOF_OUT := 12.0        # climbing this high over the rooftop takes you out over the city
const ROOF_IN := 8.0          # coming down to this over the plaza's roof brings you back onto it
const PLAZA := Rect2(OfficeFloors.PX - 31.0, -22.5, 62.0, 10.5)     # the plaza's footprint on level 0


static func is_heli(act: String) -> bool:
	return act == "heli" or act.begins_with("heli:")


## A flier's height from their act: "heli:<decimetres>".
static func heli_alt(act: String) -> float:
	return float(act.substr(5)) / 10.0 if act.begins_with("heli:") else OfficeFloors.DECK_H


## The rooftop (level 5) and the plaza's roof over the parking (level 0) are the same place.
static func roof_to_city(p: Vector2) -> Vector2:
	return Vector2(p.x - float(OfficeFloors.X[5]) + OfficeFloors.PX, PLAZA.get_center().y + p.y * PLAZA.size.y / 44.0)


static func city_to_roof(p: Vector2) -> Vector2:
	return Vector2(p.x - OfficeFloors.PX + float(OfficeFloors.X[5]), clampf((p.y - PLAZA.get_center().y) * 44.0 / PLAZA.size.y, -19.0, 19.0))


## The ground under a flier: the helipad's deck or the roof up there, the street down here.
static func ground_at(p: Vector2) -> float:
	return OfficeFloors.stair_y(p) if OfficeFloors.level_of(p.x) == 5 else 0.0


## Flying, one frame: keys turn (A/D), fly forward and back (W/S), Space climbs, C or Shift comes down.
## Returns [position, heading, level change or -1]. Over the rooftop, climbing out moves you over the
## plaza in the city; coming down over the plaza puts you back on the rooftop.
func fly(dt: float, pos: Vector2, dir: Vector2, mv: Vector2, up: float) -> Array:
	var ground := ground_at(pos)
	var landed := alt <= ground + 0.05
	if not landed: dir = dir.rotated(mv.x * HELI_TURN * dt).normalized()
	var want := Vector2.ZERO if landed else dir * (-mv.y) * HELI_MAX
	heli_v = heli_v.move_toward(want, (9.0 if want != Vector2.ZERO else 6.0) * dt)
	alt = clampf(alt + up * CLIMB * dt, ground, CEILING)
	if alt <= ground + 0.05: heli_v = heli_v.move_toward(Vector2.ZERO, 30.0 * dt)
	pos += heli_v * dt
	var lv := OfficeFloors.level_of(pos.x)
	if lv == 5:
		var roof := Rect2(209.0, -21.0, 62.0, 42.0)
		if alt > ROOF_OUT or not roof.has_point(pos):      # out over the city
			var q := roof_to_city(pos)
			if alt <= ROOF_OUT and PLAZA.has_point(q):       # off the roof's long side: just past the plaza's
				q.y = PLAZA.end.y + 0.5 if pos.y > 0.0 else PLAZA.position.y - 0.5
			alt += ROOF_H
			return [q, dir, 0]
	elif lv == 0:
		if PLAZA.has_point(pos) and alt < ROOF_H + ROOF_IN and up < 0.0:      # back down onto the rooftop
			alt = maxf(alt - ROOF_H, 0.5)
			return [city_to_roof(pos), dir, 5]
		if PLAZA.has_point(pos) and alt < ROOF_H + 0.5: alt = ROOF_H + 0.5     # don't sink into the plaza
		pos = pos.clamp(Vector2(OfficeFloors.PX - 1400.0, -1600.0), Vector2(OfficeFloors.PX + 1400.0, 1600.0))
	return [pos, dir, -1]


func landed(pos: Vector2) -> bool:
	return alt <= ground_at(pos) + 0.05


## A helicopter: the model (tools/make_vehicles.py) with a main and a tail rotor that spin.
func _heli() -> Node3D:
	var n := Node3D.new()
	n.add_child(floors._vehicle_model("heli"))
	var blade: StandardMaterial3D = mg._mat(Color(0.12, 0.12, 0.13), 0.5)
	var rotor := Node3D.new(); rotor.name = "rotor"; rotor.position = Vector3(0, 2.56, 0.25)
	for k in 2:
		var b: MeshInstance3D = mg._box(Vector3(5.0, 0.04, 0.28), blade, Vector3(2.55 if k == 0 else -2.55, 0, 0), rotor)
		b.rotation.x = 0.06 if k == 0 else -0.06
	var disc := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 5.1; cm.bottom_radius = 5.1; cm.height = 0.01; cm.radial_segments = 32
	var dm := StandardMaterial3D.new(); dm.albedo_color = Color(0.2, 0.2, 0.22, 0.08); dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	disc.mesh = cm; disc.material_override = dm; disc.name = "blur"; disc.visible = false
	rotor.add_child(disc)
	n.add_child(rotor)
	var tail := Node3D.new(); tail.name = "tail"; tail.position = Vector3(0.18, 1.95, 5.6)
	for k in 2:
		mg._box(Vector3(0.03, 0.62, 0.1), blade, Vector3(0, 0.31 if k == 0 else -0.31, 0), tail)
	n.add_child(tail)
	main.world.add_child(n)
	return n


## Spin the rotors: s 0 (still) .. 1 (flying).
static func spin(n: Node3D, t: float, s: float) -> void:
	var rotor := n.get_node("rotor") as Node3D
	rotor.rotation.y = fmod(t * 26.0 * s, TAU)
	(rotor.get_node("blur") as Node3D).visible = s > 0.6
	(n.get_node("tail") as Node3D).rotation.x = fmod(t * 60.0 * s, TAU)


## Someone flying: the helicopter at their place and height, them in the pilot's seat.
func _pose_heli(key: int, act: String, rig: Node3D, t: float) -> Array:
	if not helis.has(key): helis[key] = _heli()
	var n: Node3D = helis[key]
	var a := alt if key == -1 else heli_alt(act)
	var ground := ground_at(Vector2(rig.position.x, rig.position.z))
	n.position = Vector3(rig.position.x, a, rig.position.z)
	n.rotation.y = rig.rotation.y + PI
	var flying := a > ground + 0.05
	var lean := clampf(heli_v.length() / HELI_MAX, 0.0, 1.0) * 0.18 if key == -1 else (0.12 if flying else 0.0)
	n.rotation.x = -lean
	spin(n, t, clampf(t / 2.0, 0.0, 1.0))
	rig.visible = true
	rig.position = n.position + n.basis * Vector3(-0.3, 0.42, -0.55)
	return ["m_sit", a - ground]


static func vehicle_of(act: String) -> int:
	return int(act.substr(6)) if act.begins_with("drive:") else -1


static func is_car(i: int) -> bool:
	var vs := OfficeFloors.vehicles()
	return i >= 0 and i < vs.size() and String(vs[i].kind) == "car"


static func busy_act(act: String) -> bool:
	return act.begins_with("drive:") or airborne(act) or is_heli(act)


## Jumping off the roof, either way, or getting back up after the leap.
static func airborne(act: String) -> bool:
	return act in ["jump", "chute", "leap", "flop", "getup"]


# ---------------------------------------------------------------- driving
## Can a vehicle stand at p heading h? In the parking clear of the other parked ones, or out past its
## railing anywhere the city has no house, plaza or canal.
func ok(p: Vector2, h: Vector2, i: int, driven: Dictionary) -> bool:
	var car := is_car(i)
	var half := 1.25 if car else 0.55
	var r := 0.85 if car else 0.32
	var vs := OfficeFloors.vehicles()
	var gate := Rect2(GATE.x, AREA.position.y, GATE.y - GATE.x, LANE.end.y - AREA.position.y)
	for q in [p + h * half, p - h * half, p]:
		var plot: bool = q.y < AREA.end.y + r and q.x > AREA.position.x - 1.5 - r and q.x < AREA.end.x + 1.5 + r     # the parking, the footpath, the building
		if not plot:
			if main.sim.blocked(q, r): return false
			continue
		if not (_inside(q, r, AREA) or _inside(q, r, LANE) or _inside(q, r, gate)): return false
		for j in vs.size():
			if j == i or driven.has(j): continue
			if not car and String(vs[j].kind) == "bike": continue     # a bike squeezes past the parked bikes
			if _hits(q, r, j): return false
	if not car: return true
	for j in left:      # the ones left out on the road
		if j != i and not driven.has(j) and _hits(p, r, j): return false
	return true


## Is q (radius r) on parked vehicle j, wherever it stands?
func _hits(q: Vector2, r: float, j: int) -> bool:
	var s := spot(j)
	var bike := String(OfficeFloors.vehicles()[j].kind) == "bike"
	var h: Vector2 = s[1]
	var d: Vector2 = q - (s[0] as Vector2)
	return absf(d.dot(h)) < (0.95 if bike else 2.15) + r and absf(d.dot(Vector2(-h.y, h.x))) < (0.2 if bike else 0.95) + r


## Where parked vehicle i is now, and which way it faces: [pos, heading].
func spot(i: int) -> Array:
	return left.get(i, [OfficeFloors.vehicles()[i].p, Vector2(0, -1)])


## You've got off vehicle i at p facing h (or it's been taken somewhere): it stays there.
func leave(i: int, p: Vector2, h: Vector2) -> void:
	if h == Vector2.ZERO: h = Vector2(0, -1)
	left[i] = [p, h.normalized()]
	var v: Dictionary = OfficeFloors.vehicles()[i]
	var bay: Vector2 = v.p
	var yaw := atan2(h.x, h.y) + PI
	(floors.parked[i] as Node3D).transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, 0.0, p.y)) * Transform3D(Basis(), Vector3(-bay.x, 0.0, -bay.y))
	main._vehicle_moved(i)


static func _inside(q: Vector2, r: float, a: Rect2) -> bool:
	return q.x - r >= a.position.x and q.x + r <= a.end.x and q.y - r >= a.position.y and q.y + r <= a.end.y


## One frame of your driving. keys: like OfficeMain._keys() (x right, y down). Returns [pos, heading].
func drive(dt: float, i: int, pos: Vector2, h: Vector2, keys: Vector2, target: Vector2, driven: Dictionary) -> Array:
	dt = minf(dt, 0.05)
	var top := CAR_MAX if is_car(i) else BIKE_MAX
	var thr := -keys.y; var steer := keys.x
	if keys == Vector2.ZERO and target != Vector2.INF:      # clicked / tapped somewhere: drive there
		# between the parking and the service road, head for the gate first
		var goal := target; var gx := (GATE.x + GATE.y) / 2.0
		if (pos.y > AREA.end.y) != (target.y > AREA.end.y) and absf(pos.x - gx) > 1.0:
			goal = Vector2(gx, AREA.end.y - 2.2 if pos.y <= AREA.end.y else LANE.get_center().y)
		var to := goal - pos
		if to.length() > 1.2 or goal != target:
			var a := h.angle_to(to)
			# facing away (or nosed into a bay): back up, turning towards it, then drive on
			back_t -= dt
			if not backing and ((absf(a) > 1.6 and speed < 2.5) or bumped): backing = true; back_t = 1.5
			elif backing and ((back_t <= 0.0 and absf(a) < 1.0) or (bumped and back_t < 1.3)): backing = false
			if backing: thr = -1.0; steer = -signf(a) if back_t < 0.6 else 0.0     # straight out of the bay first, then turn
			else: thr = 1.0 if absf(a) < 1.4 or speed > 2.0 else 0.5; steer = clampf(a * 2.0, -1.0, 1.0)
			if goal == target and not backing and speed > 0.5 and to.length() < speed * speed / 24.0 + 1.0: thr = -1.0     # brake to stop there
			elif goal != target and speed > 4.0: thr = 0.0     # ease off for the gate
		else:
			backing = false
			thr = -1.0 if speed > 0.3 else (1.0 if speed < -0.3 else 0.0)
	else: backing = false
	if thr > 0.0: speed = minf(speed + (6.0 if speed >= 0.0 else 12.0) * dt * thr, top)
	elif thr < 0.0: speed = maxf(speed + (12.0 if speed > 0.0 else 5.0) * dt * thr, -REVERSE_MAX)
	else: speed = move_toward(speed, 0.0, 4.0 * dt)
	var turn := steer * 2.2 * clampf(absf(speed) / 3.0, 0.0, 1.0) * signf(speed) * dt
	var nh := h.rotated(turn)
	if turn != 0.0 and ok(pos, nh, i, driven): h = nh
	var np := pos + h * speed * dt
	if speed != 0.0:
		bumped = not ok(np, h, i, driven)
		if not bumped: pos = np
		else: speed = 0.0          # bumped into something
	return [pos, h]


## Where to step out of a vehicle at p (heading h): beside it, else behind or in front.
func get_out_spot(p: Vector2, h: Vector2, car: bool) -> Vector2:
	var side := Vector2(-h.y, h.x)
	var off := 1.5 if car else 0.9
	for q in [p - side * off, p + side * off, p - h * (off + 1.4), p + h * (off + 1.4), p - side * (off + 1.2), p + side * (off + 1.2)]:
		if not main._blocked(q): return q
	return p - side * off


var _see_glass: StandardMaterial3D


func _vehicle(i: int) -> Node3D:
	var v: Dictionary = OfficeFloors.vehicles()[i]
	var n := Node3D.new()
	main.world.add_child(n)
	if String(v.kind) == "car":
		floors._car(Vector2.ZERO, v.paint, false, n, v.style, v.roof)
		if _see_glass == null:
			_see_glass = StandardMaterial3D.new()
			_see_glass.albedo_color = Color(0.12, 0.16, 0.2, 0.35); _see_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_see_glass.roughness = 0.05; _see_glass.metallic = 0.4
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			for k in (mi as MeshInstance3D).mesh.get_surface_count():
				var m := (mi as MeshInstance3D).mesh.surface_get_material(k)
				if m != null and m.resource_name == "glass": (mi as MeshInstance3D).set_surface_override_material(k, _see_glass)
	else: floors._bike(Vector2.ZERO, int(v.col), n)
	return n


# ---------------------------------------------------------------- the jump
func _chute() -> Node3D:
	# a ram-air canopy like a skydiver's: a curved row of cells across the person's shoulders, the
	# lines fanning down to the hands
	var n := Node3D.new()
	var cols := [Color(0.149, 0.694, 0.808), Color(1.0, 0.82, 0.3), Color(1.0, 0.45, 0.6)]
	var cells := 9
	var span := 2.9
	var line: StandardMaterial3D = mg._mat(Color(0.92, 0.92, 0.92), 0.9)
	for k in cells:
		var u := (k + 0.5) / float(cells) - 0.5          # -0.5 .. 0.5 across the span
		var ang := u * 1.25                               # the canopy's arc
		var top := Vector3(sin(ang) * span * 0.62, 3.2 + cos(ang) * 0.75, 0.0)
		var cell := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(span / cells * 1.02, 0.2, 1.05)
		cell.mesh = bm
		var m: StandardMaterial3D = mg._mat(cols[[0, 1, 0, 2, 0, 2, 0, 1, 0][k]], 0.7, 0.1)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		cell.material_override = m
		cell.position = top; cell.rotation.z = -ang
		n.add_child(cell)
		if k % 2 == 0:      # lines from the cell's front and back edges down to the hand on that side
			var hand := Vector3(0.22 if u > 0.0 else -0.22, 1.5, 0.0)
			for dz in [-0.4, 0.4]:
				var from := top + Vector3(0, -0.1, dz)
				var lm := MeshInstance3D.new()
				var c := CylinderMesh.new(); c.top_radius = 0.006; c.bottom_radius = 0.006; c.height = from.distance_to(hand); c.radial_segments = 4
				lm.mesh = c; lm.material_override = line; lm.position = (from + hand) / 2.0
				var up := (from - hand).normalized()
				var ax := up.cross(Vector3.UP)
				if ax.length() > 0.001: lm.basis = Basis(ax.normalized(), -acos(clampf(up.dot(Vector3.UP), -1.0, 1.0)))
				n.add_child(lm)
	main.world.add_child(n)
	return n


## The jump off the roof at time t: [forward, up, chute open 0..1, clip].
static func jump_at(t: float) -> Array:
	if t < 0.5: return [t / 0.5 * 0.7, 0.0, 0.0, "m_run"]
	if t < 1.1:
		var u := (t - 0.5) / 0.6
		return [0.7 + u * 1.8, sin(u * PI * 0.85) * 1.3, 0.0, "win_jump"]
	var u2 := (t - 1.1) / (JUMP_T - 1.1)
	return [2.5 + u2 * 1.2, 1.3 * (1.0 - u2) - 14.0 * u2 * u2, clampf((t - 1.4) / 0.4, 0.0, 1.0), "win_cheer"]


## Coming down over the parking at time t: [sideways sway, up, chute open 0..1, clip].
static func chute_at(t: float) -> Array:
	var fall := 2.8
	if t < fall:
		var u := t / fall
		return [sin(t * 2.2) * 0.4 * (1.0 - u), CHUTE_FROM * pow(1.0 - u, 1.6), 1.0, "win_cheer"]
	return [0.0, 0.0, clampf(1.0 - (t - fall) / 0.35, 0.0, 1.0), "intro_hard_landing"]


## The leap at time t: [forward, up, clip, clip time (-1: the act's clock)].
static func leap_at(t: float) -> Array:
	if t < 0.5: return [t / 0.5 * 0.7, 0.0, "m_run", -1.0]
	if t < 1.1:
		var u := (t - 0.5) / 0.6
		return [0.7 + u * 1.8, sin(u * PI * 0.85) * 1.3, "win_jump", -1.0]
	var u2 := (t - 1.1) / (LEAP_T - 1.1)
	return [2.5 + u2 * 1.0, 1.3 * (1.0 - u2) - 16.0 * u2 * u2, "fall_fly", t - 1.1]


## Landing flat on the parking at time t: [up, clip, clip time, stars 0..1].
static func flop_at(t: float) -> Array:
	var drop := 0.45
	if t < drop:
		var u := t / drop
		return [FALL_FROM * (1.0 - u * u), "fall_fly", 0.3 + t, 0.0]
	var lie := t - drop
	var clen := Fighter._len("fall_forward")
	return [0.0, "fall_forward", minf(lie * 1.3, clen - 0.02), clampf((lie - 0.6) / 0.3, 0.0, 1.0)]


static func getup_t() -> float:      # the getting-up clip, played at double speed
	return Fighter._len("getup") / 2.0


func _stars() -> Node3D:
	var n := Node3D.new()
	var m: StandardMaterial3D = mg._mat(Color(1.0, 0.85, 0.2), 0.4, 0.2)
	m.emission_enabled = true; m.emission = Color(1.0, 0.8, 0.2); m.emission_energy_multiplier = 1.5
	for k in 5:
		var st := MeshInstance3D.new()
		var pm := PrismMesh.new(); pm.size = Vector3(0.14, 0.14, 0.04)
		st.mesh = pm; st.material_override = m
		var a := TAU * k / 5.0
		st.position = Vector3(cos(a) * 0.38, sin(a * 2.0) * 0.04, sin(a) * 0.38)
		var st2 := MeshInstance3D.new()      # a second, upside-down prism makes a little star
		st2.mesh = pm; st2.material_override = m; st2.rotation.z = PI; st2.position.y = -0.035
		st.add_child(st2)
		n.add_child(st)
	main.world.add_child(n)
	return n


# ---------------------------------------------------------------- each frame
## Place a person who's driving / jumping. key: their id (-1 for you). Returns the clip to play
## ("" = not riding, leave them as they are), and how high they are (for the camera).
func pose(key: int, act: String, rig: Node3D, dir: Vector2, t: float) -> Array:
	if is_heli(act):
		_drop_ride(key); _drop_chute(key)
		return _pose_heli(key, act, rig, t)
	_drop_heli(key)
	var vi := vehicle_of(act)
	if vi >= 0:
		if not rides.has(key) or int(rides[key].get_meta("i")) != vi:
			_drop_ride(key)
			rides[key] = _vehicle(vi); rides[key].set_meta("i", vi)
		var n: Node3D = rides[key]
		n.position = rig.position; n.rotation.y = rig.rotation.y + PI
		_drop_chute(key)
		if is_car(vi):         # in the driver's seat (right-hand drive), seen through the glass
			rig.visible = true
			rig.position = n.position + n.basis * OfficeStreet.car_seat(String(OfficeFloors.vehicles()[vi].style))
			rig.rotation.y = n.rotation.y + PI
			OfficeSeatPoses.ensure()
			return ["m_drive", 0.0]
		rig.visible = true
		rig.position.y = 0.32
		OfficeSeatPoses.ensure()
		return ["m_ride", 0.0]
	_drop_ride(key)
	rig.visible = true
	if act != "flop": _drop_stars(key)
	if act == "leap":
		_drop_chute(key)
		var l := leap_at(t)
		rig.position += Vector3(dir.x, 0, dir.y) * float(l[0]) + Vector3(0, float(l[1]), 0)
		return [String(l[2]), float(l[1]), float(l[3])]
	if act == "flop":
		_drop_chute(key)
		var f := flop_at(t)
		rig.position.y += float(f[0])
		if float(f[3]) > 0.0:
			if not stars.has(key): stars[key] = _stars()
			var sn: Node3D = stars[key]
			# round the head, which lies about a body-length ahead of the feet once flat
			sn.position = rig.position + Vector3(dir.x, 0, dir.y) * 0.6 + Vector3(0, 0.4, 0)
			sn.rotation.y = t * 4.0
			sn.scale = Vector3.ONE * float(f[3])
		return [String(f[1]), float(f[0]), float(f[2])]
	if act == "getup":
		_drop_chute(key)
		return ["getup", 0.0, minf(t * 2.0, Fighter._len("getup") - 0.02)]
	if act == "jump" or act == "chute":
		var s: Array = jump_at(t) if act == "jump" else chute_at(t)
		var fwd := Vector3(dir.x, 0, dir.y)
		var side := Vector3(-dir.y, 0, dir.x)
		rig.position += (fwd * float(s[0]) if act == "jump" else side * float(s[0])) + Vector3(0, float(s[1]), 0)
		if float(s[2]) > 0.0:
			if not chutes.has(key): chutes[key] = _chute()
			var c: Node3D = chutes[key]
			var o := float(s[2])
			# open: just behind the shoulders; opening or folding: trailing lower behind them
			c.position = rig.position - fwd * (0.2 + (1.0 - o) * 1.0) - Vector3(0, (1.0 - o) * 1.5, 0)
			c.rotation.y = rig.rotation.y      # the span runs across the shoulders
			c.scale = Vector3(0.25 + 0.75 * o, maxf(o, 0.05), 0.25 + 0.75 * o)
			c.scale = Vector3(0.25 + 0.75 * o, maxf(o, 0.05), 0.25 + 0.75 * o)
			c.visible = true
		else: _drop_chute(key)
		return [String(s[3]), float(s[1])]
	_drop_chute(key)
	return ["", 0.0]


func _drop_heli(key: int) -> void:
	if helis.has(key):
		(helis[key] as Node3D).queue_free(); helis.erase(key)


func _drop_ride(key: int) -> void:
	if rides.has(key):
		(rides[key] as Node3D).queue_free(); rides.erase(key)


func _drop_stars(key: int) -> void:
	if stars.has(key):
		(stars[key] as Node3D).queue_free(); stars.erase(key)


func _drop_chute(key: int) -> void:
	if chutes.has(key):
		(chutes[key] as Node3D).queue_free(); chutes.erase(key)


## Someone left: take away their car / chute.
func forget(key: int) -> void:
	_drop_ride(key); _drop_chute(key); _drop_stars(key); _drop_heli(key)


## The bays stand empty while their car or bike is out.
func show_parked(driven: Dictionary) -> void:
	heli_parked.visible = not driven.has("heli")
	for i in floors.parked.size():
		(floors.parked[i] as Node3D).visible = not driven.has(i)
