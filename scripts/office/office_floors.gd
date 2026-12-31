class_name OfficeFloors
extends RefCounted
## The building in the BNB Virtual Office: the company's two floors, the rooftop and the parking.
##
## The company has the 3rd floor (Sales and Management), the 4th floor (Development and every other
## department), rooftop access and the parking by the road. Each level is its own area of the map,
## side by side X apart (far enough that you never see or hear another level), and every level has
## the same lift lobby: lifts on its east wall and a stairwell in its south-east corner. Take the
## lift to any level, or walk the stairs one level up or down (the 1st and 2nd floors aren't ours,
## so the stairs skip them).
##
## Rooms are in map coordinates. The hub (employees/office.py FIXED_ROOMS, ROOM_CENTRES, FLOOR_X)
## must match them.

const LEVELS := [0, 3, 4, 5]                     # in building order: parking, 3rd, 4th, rooftop
## The parking (ground level) sits far out to the west, in the middle of the real neighbourhood round the
## office (OfficeCity: ~1.5 km of DHA Rahbar's roads in every direction), clear of the other levels.
const PX := -3200.0
const X := {0: PX, 3: 120.0, 4: 0.0, 5: 240.0}
const NAMES := {0: "Parking", 3: "3rd floor", 4: "4th floor", 5: "Rooftop"}
const SHORT := {0: "P", 3: "3", 4: "4", 5: "R"}
const OPEN := [0, 5]                             # outdoors: a railing round the edge, rooms without walls
## In every lobby (local to the level, before LOBBY_SHIFT): where you call the lift / take the stairs,
## and where you come out. The lobby is [-8, 12, 8, 20] with lifts and stairs on its east wall; on the
## ground floor it's at the back of the building on the right, next to the banks.
const LIFT := Vector2(6.8, 15.0)
const LIFT_OUT := Vector2(5.4, 15.0)
const STAIRS_OUT := Vector2(2.6, 17.85)      # where the lift picker's "stairs" leaves you: at the top of the flight down
## The stairwell (local lobby coordinates): a flight up along the south wall to a landing, and beside
## it a flight down through an opening in the floor to a landing below. Walking off the far (east)
## end of a landing takes you to the next level, onto the other flight's landing there. The ground
## floor only has the flight up and the rooftop only the flight down.
const STEP_N := 8
const RISE := 0.17                           # 8 x 0.17: the landings are 1.36 m up / down
const RUN := 0.3
const FLIGHT_X := 3.4                        # the first step (west end)
const LAND_X := 8.0                          # the landings run to the east wall
const UP_Z := Vector2(18.6, 19.8)            # the flight up (z from, to)
const DOWN_Z := Vector2(17.25, 18.45)        # the flight down
const UP_ARRIVE := Vector2(6.7, 19.2)        # coming down from above: on the landing of the flight up
const DOWN_ARRIVE := Vector2(6.7, 17.85)     # coming up from below: on the landing of the flight down
const LOBBY_SHIFT := {0: Vector2(16.0, -32.0)}
## The rooftop jump: by the railing on the sunset lounge's west edge (a shortcut down to the parking).
const JUMP := Vector2(210.2, 12.0)
const LEAP := Vector2(210.2, 8.2)          # the no-parachute jump, just north of the parachute pad
## The helipad: a deck on a plant room in the strip between the smoking area and the roof garden,
## with a flight of stairs up its west side. The helicopter stands on it (OfficeRides).
const HELI_DECK := Rect2(256.0, -3.5, 14.0, 7.0)
const HELI_STAIRS := Rect2(251.6, -0.8, 4.4, 1.6)    # up from west to east
const HELI_STEPS := 14
const DECK_H := 2.38                                 # 14 steps of 0.17
const HELI_PAD := Vector2(264.0, 0.0)               # where the helicopter stands (its middle)
const HELI_BOARD := Vector2(258.6, 0.0)             # where you stand to get in (in front of its nose)

const ROOMS := [
	# 4th floor: Development and every other department
	{id = "cafe", r = [-30, -20, -14, -8], doors = "es"},
	{id = "dev", r = [-30, -4, -14, 6], doors = "en"},
	{id = "lounge", r = [-30, 10, -14, 20], doors = "en"},
	{id = "wash4", r = [-7, -20, 7, -11], doors = "s", wash = true},
	{id = "pray4", r = [14, -20, 30, -8], doors = "s"},
	{id = "storage", r = [14, -4, 30, 6], doors = "wn"},
	{id = "print", r = [14, 10, 30, 20], doors = "wn"},
	{id = "board", r = [-8, -7, 8, 7], doors = "nsew"},
	{id = "reception", r = [-8, 12, 8, 20], doors = "n"},
	# 3rd floor: Sales (Business Development) and Management
	{id = "pantry", r = [90, -20, 106, -8], doors = "es"},
	{id = "booths", r = [90, -4, 106, 6], doors = "en"},
	{id = "hr", r = [90, 10, 106, 20], doors = "en"},
	{id = "ceo", r = [113, -20, 127, -11], doors = "s"},
	{id = "conf", r = [112, -7, 128, 7], doors = "nsew"},
	{id = "server", r = [134, -20, 150, -8], doors = "ws"},
	{id = "wash3", r = [134, -4, 150, 6], doors = "n", wash = true},
	{id = "pray3", r = [134, 10, 150, 20], doors = "n"},
	{id = "lobby3", r = [112, 12, 128, 20], doors = "n"},
	# rooftop
	{id = "bbq", r = [210, -20, 236, -2], open = true},
	{id = "smoke", r = [254, -20, 270, -4], open = true},
	{id = "sunset", r = [210, 4, 228, 20], open = true},
	{id = "garden", r = [254, 4, 270, 20], open = true},
	{id = "lobby5", r = [232, 12, 248, 20], doors = "n"},
	# parking, beside the road
	{id = "parking", r = [PX - 30, -6, PX + 30, 8], open = true},
	{id = "psmoke", r = [PX - 9, -12, PX + 5, -6], open = true},
	{id = "lobby0", r = [PX + 8, -20, PX + 24, -12], doors = "s"},
]
const ROOM_NAMES := {"cafe": "CAFETERIA", "dev": "DEVELOPMENT", "lounge": "FOCUS LOUNGE", "wash4": "WASHROOMS",
	"pray4": "PRAYER ROOM", "storage": "GAME ROOM", "print": "CREATIVE & QA", "board": "MEETING ROOM", "reception": "RECEPTION",
	"pantry": "PANTRY", "booths": "CALL BOOTHS", "hr": "MANAGEMENT", "ceo": "CEO OFFICE", "conf": "CONFERENCE ROOM",
	"server": "BUSINESS DEVELOPMENT", "wash3": "WASHROOMS", "pray3": "PRAYER ROOM", "lobby3": "LIFT LOBBY",
	"bbq": "BBQ TERRACE", "smoke": "SMOKING & VAPE AREA", "sunset": "SUNSET LOUNGE", "garden": "ROOF GARDEN", "lobby5": "ROOFTOP LIFTS",
	"parking": "PARKING", "psmoke": "SMOKING CORNER", "lobby0": "GROUND LOBBY"}
## Floor texture, tint and scale per room (textures in assets/textures).
const FLOOR := {
	"cafe": ["floor_tiles_06", Color(1.0, 0.93, 0.85), 0.35], "print": ["floor_tiles_06", Color(0.85, 0.88, 0.95), 0.35],
	"reception": ["floor_tiles_06", Color(0.95, 0.92, 1.0), 0.3], "storage": ["laminate_floor_02", Color(0.85, 0.8, 0.7), 0.3],
	"dev": ["laminate_floor_02", Color(0.95, 0.9, 0.85), 0.25], "board": ["laminate_floor_02", Color(0.8, 0.65, 0.6), 0.25],
	"conf": ["laminate_floor_02", Color(0.7, 0.62, 0.72), 0.25], "hr": ["dirty_carpet", Color(0.75, 0.6, 0.85), 0.4],
	"server": ["concrete_tiles_02", Color(0.6, 0.66, 0.74), 0.3], "lounge": ["dirty_carpet", Color(0.55, 0.7, 0.75), 0.4],
	"wash4": ["floor_tiles_06", Color(0.8, 0.9, 0.98), 0.5], "wash3": ["floor_tiles_06", Color(0.8, 0.9, 0.98), 0.5],
	"pray4": ["dirty_carpet", Color(0.45, 0.72, 0.55), 0.35], "pray3": ["dirty_carpet", Color(0.45, 0.72, 0.55), 0.35],
	"pantry": ["floor_tiles_06", Color(1.0, 0.9, 0.8), 0.35], "booths": ["dirty_carpet", Color(0.6, 0.6, 0.8), 0.4],
	"ceo": ["laminate_floor_02", Color(0.7, 0.55, 0.45), 0.25], "lobby3": ["floor_tiles_06", Color(0.95, 0.92, 1.0), 0.3],
	"lobby5": ["floor_tiles_06", Color(0.9, 0.9, 0.95), 0.3], "lobby0": ["floor_tiles_06", Color(0.9, 0.88, 0.85), 0.3],
	"bbq": ["laminate_floor_02", Color(0.62, 0.45, 0.32), 0.2], "sunset": ["laminate_floor_02", Color(0.7, 0.52, 0.38), 0.2],
	"smoke": ["concrete_tiles_02", Color(0.6, 0.6, 0.62), 0.3], "garden": ["dirty_carpet", Color(0.35, 0.6, 0.3), 0.5],
	"psmoke": ["concrete_tiles_02", Color(0.72, 0.68, 0.62), 0.3],
}
## The whole level's floor (under the rooms and halls).
const GROUND := {0: ["concrete_tiles_02", Color(0.3, 0.3, 0.33), 0.25], 3: ["concrete_tiles_02", Color(0.72, 0.7, 0.78), 0.35],
	4: ["concrete_tiles_02", Color(0.74, 0.7, 0.8), 0.35], 5: ["concrete_tiles_02", Color(0.55, 0.53, 0.55), 0.3]}

const INK := Color(0.082, 0.067, 0.114)
const BRAND := Color(0.404, 0.204, 0.576)
const CYAN := Color(0.149, 0.694, 0.808)
## Car body styles seen in a Pakistani office car park (plain shapes, no makes or badges):
## [length, width, wheel radius, cabin front z, cabin back z, cabin height, sedan boot]
const CAR_STYLES := {
	"mini": [3.3, 1.45, 0.26, -0.45, 1.45, 0.56, false],     # small and boxy (Mehran-like)
	"tall": [3.4, 1.5, 0.27, -0.4, 1.55, 0.64, false],       # tall small hatch (Alto-like)
	"hatch": [3.75, 1.6, 0.29, -0.55, 1.6, 0.56, false],     # hatchback (Cultus-like)
	"sedan": [4.3, 1.72, 0.31, -0.75, 1.0, 0.52, true],      # saloon (City / Corolla-like)
	"ev": [3.95, 1.72, 0.31, -0.7, 1.7, 0.55, false]}        # two-tone electric hatch
## The parked cars, in bay order: [style, paint, roof (or null = same as paint)]
const PARKED_CARS := [["mini", Color(0.62, 0.72, 0.63), null], ["sedan", Color(0.95, 0.95, 0.96), null], ["sedan", Color(0.25, 0.26, 0.28), null],
	["tall", Color(0.95, 0.95, 0.96), null], ["mini", Color(0.72, 0.88, 0.16), null], ["hatch", Color(0.74, 0.75, 0.77), null],
	["sedan", Color(0.95, 0.95, 0.96), null], ["mini", Color(0.85, 0.83, 0.78), null], ["sedan", Color(0.12, 0.13, 0.15), null],
	["hatch", Color(0.6, 0.12, 0.14), null], ["tall", Color(0.2, 0.35, 0.6), null]]
const CAR_COLS := [Color(0.92, 0.92, 0.94), Color(0.1, 0.1, 0.12), Color(0.6, 0.62, 0.66), Color(0.65, 0.1, 0.12),
	Color(0.15, 0.25, 0.55), Color(0.85, 0.85, 0.82), Color(0.3, 0.32, 0.3), Color(0.75, 0.6, 0.2)]

var main: OfficeMain            # OfficeMain
var mg: MafiaGame               # MafiaGame (box, material and furniture helpers)
var font: Font
var lights := {}               # level -> [lights]; only your level's are on (the web renderer draws a limited number)
var puffs := {}                # station index -> CPUParticles3D (smoke from whoever is smoking or vaping there)
var parked: Array = []         # the parked cars and bikes (vehicles() order), hidden while someone drives one
var flames: Array = []         # [{light, base}] grill fires
var _t := 0.0
var always_puff := false       # desktop demo: keep the smoke coming (for pictures)


static func level_of(x: float) -> int:
	var best := 4; var bd := INF
	for l in LEVELS:
		var d := absf(float(X[l]) - x)
		if d < bd: bd = d; best = l
	return best


static func at(level: int, local: Vector2) -> Vector2:
	return local + Vector2(float(X[level]), 0.0)


## A point in a level's lobby (local lobby coordinates) on the map.
static func lobby(level: int, local: Vector2) -> Vector2:
	return at(level, local + LOBBY_SHIFT.get(level, Vector2.ZERO))


static func room(id: String) -> Dictionary:
	for rm in ROOMS:
		if rm.id == id: return rm
	return {}


## Where the stairs go from a level: one level down and one up.
static func stairs_to(level: int) -> Array:
	var i := LEVELS.find(level)
	var out := []
	if i > 0: out.append(LEVELS[i - 1])
	if i < LEVELS.size() - 1: out.append(LEVELS[i + 1])
	return out


static func has_up(level: int) -> bool:
	return LEVELS.find(level) < LEVELS.size() - 1


static func has_down(level: int) -> bool:
	return LEVELS.find(level) > 0


## How high the floor is at p: up the flight up, down the flight down, else 0.
static func stair_y(p: Vector2) -> float:
	if p.x > 250.0 and p.x < 272.0:
		var hy := heli_y(p)
		if hy > 0.0: return hy
	var l := level_of(p.x)
	var q := p - lobby(l, Vector2.ZERO)
	if q.x < FLIGHT_X or q.x > LAND_X: return 0.0
	var h := clampf((q.x - FLIGHT_X) / (STEP_N * RUN), 0.0, 1.0) * STEP_N * RISE
	if has_up(l) and q.y >= UP_Z.x and q.y <= UP_Z.y: return h
	if has_down(l) and q.y >= DOWN_Z.x and q.y <= DOWN_Z.y: return -h
	return 0.0


## How high the helipad's deck and stairs are at p (0 elsewhere).
static func heli_y(p: Vector2) -> float:
	if HELI_DECK.has_point(p): return DECK_H
	if HELI_STAIRS.has_point(p):
		var k := floorf((p.x - HELI_STAIRS.position.x) / (HELI_STAIRS.size.x / HELI_STEPS))
		return minf(k + 1.0, HELI_STEPS) * (DECK_H / HELI_STEPS)
	return 0.0


## The helipad's railings (open at the top of the stairs), the stairs' sides, the parked helicopter.
static func heli_walls() -> Array:
	var d := HELI_DECK; var st := HELI_STAIRS
	return [Rect2(d.position.x, d.position.y - 0.1, d.size.x, 0.2), Rect2(d.position.x, d.end.y - 0.1, d.size.x, 0.2),
		Rect2(d.end.x - 0.1, d.position.y, 0.2, d.size.y),
		Rect2(d.position.x - 0.1, d.position.y, 0.2, st.position.y - d.position.y), Rect2(d.position.x - 0.1, st.end.y, 0.2, d.end.y - st.end.y),
		Rect2(st.position.x, st.position.y - 0.15, st.size.x, 0.15), Rect2(st.position.x, st.end.y, st.size.x, 0.15)]


static func heli_body() -> Rect2:     # the parked helicopter's cabin and boom
	return Rect2(HELI_PAD.x - 1.6, -0.8, 7.4, 1.6)


## Walking on (east) off the end of a landing: [the level you get to, where you arrive] or [].
static func stairs_exit(p: Vector2, step: Vector2) -> Array:
	if step.x <= 0.0: return []
	var l := level_of(p.x)
	var q := p - lobby(l, Vector2.ZERO)
	if q.x < LAND_X - 0.75: return []
	var i := LEVELS.find(l)
	if has_up(l) and q.y >= UP_Z.x and q.y <= UP_Z.y: return [LEVELS[i + 1], lobby(LEVELS[i + 1], DOWN_ARRIVE)]
	if has_down(l) and q.y >= DOWN_Z.x and q.y <= DOWN_Z.y: return [LEVELS[i - 1], lobby(LEVELS[i - 1], UP_ARRIVE)]
	return []


## The floor opening over the flight down (map coordinates), or an empty rect.
static func stair_hole(level: int) -> Rect2:
	if not has_down(level): return Rect2()
	var a := lobby(level, Vector2(FLIGHT_X, DOWN_Z.x))
	return Rect2(a, Vector2(LAND_X - FLIGHT_X, DOWN_Z.y - DOWN_Z.x))


## The stairwell's walls: between the two flights, and a balustrade round the opening.
static func stair_walls(level: int) -> Array:
	var out := []
	var a := lobby(level, Vector2(FLIGHT_X, DOWN_Z.y))
	out.append(Rect2(a, Vector2(LAND_X - FLIGHT_X, UP_Z.x - DOWN_Z.y)))
	if has_down(level):
		var b := lobby(level, Vector2(FLIGHT_X, DOWN_Z.x - 0.15))
		out.append(Rect2(b, Vector2(LAND_X - FLIGHT_X, 0.15)))
	return out


# ---------------------------------------------------------------- furniture (office decor format)
## The new rooms' furniture, in map coordinates (OfficeMain.OFFICE_DECOR format).
static func decor() -> Array:
	var out: Array = []
	# --- 4th floor focus lounge: sofas, bean bags, books, lamps
	out += [
		{m = "bookcaseOpen", p = [-29.4, 13.6], r = 90, s = [2.0, 0.6, 1.9], block = true},
		{m = "bookcaseOpen", p = [-29.4, 16.6], r = 90, s = [2.0, 0.6, 1.9], block = true},
		{m = "loungeDesignSofa", p = [-24.0, 19.3], r = 180, s = [2.6, 1.0, 0.9], block = true, seat = "sofa", seats = 2},
		{m = "tableCoffeeGlass", p = [-24.0, 17.2], s = [1.4, 0.8, 0.4], block = true},
		{m = "loungeChairRelax", p = [-26.6, 16.2], r = 90, s = [1.0, 1.1, 0.9], block = true, seat = "sofa"},
		{m = "loungeChairRelax", p = [-21.4, 16.2], r = 270, s = [1.0, 1.1, 0.9], block = true, seat = "sofa"},
		{m = "loungeSofa", p = [-15.0, 11.85], r = 270, s = [2.4, 0.9, 0.9], block = true, seat = "sofa", seats = 2},   # by the east wall, clear of its door
		{m = "rugRound", p = [-24.0, 16.8], s = [4.2, 4.2, 0.02]},
		{m = "lampRoundFloor", p = [-28.6, 19.2], s = [0.5, 0.5, 1.7]}, {m = "lampRoundFloor", p = [-19.4, 19.2], s = [0.5, 0.5, 1.7]},
		{m = "pottedPlant", p = [-29.2, 10.8], s = [0.7, 0.7, 1.6]}, {m = "plantSmall2", p = [-15.0, 19.3], s = [0.5, 0.5, 0.7]},
	]
	# --- prayer rooms: a shoe rack by the door (the prayer mats are drawn by _prayer_signs)
	for rid in ["pray4", "pray3"]:
		var r: Array = room(rid).r
		var z1 := float(r[3])
		var door_z := z1 if String(room(rid).doors).contains("s") else float(r[1])
		var side := -1.0 if door_z == z1 else 1.0
		out.append({m = "bookcaseOpenLow", p = [float(r[2]) - 1.2, door_z + side * 0.45], s = [1.8, 0.5, 0.6], block = true})   # shoes
		out.append({m = "pottedPlant", p = [float(r[2]) - 0.6, float(r[1]) + (float(r[3]) - float(r[1])) / 2.0], s = [0.7, 0.7, 1.6]})
	# --- washrooms: two stalls a side with a toilet each, sinks and mirrors along the outer walls
	for rid in ["wash4", "wash3"]:
		var rm := room(rid)
		var r: Array = rm.r
		var door_south := String(rm.doors).contains("s")
		var far_z := float(r[1]) if door_south else float(r[3])      # the wall away from the doors
		var inward := 1.0 if door_south else -1.0
		var mid := (float(r[0]) + float(r[2])) / 2.0
		for half in [-1.0, 1.0]:
			var outer := float(r[0]) if half < 0 else float(r[2])
			for k in 2:
				var cx: float = mid + half * (1.0 + k * 1.6)
				out.append({m = "toilet", p = [cx, far_z + inward * 0.55], r = 0 if door_south else 180, s = [0.5, 0.7, 0.8], block = true})
			out.append({m = "bathroomSink", p = [outer - half * 0.4, far_z + inward * 4.0], r = 90 if half < 0 else 270, s = [0.6, 0.5, 0.9], block = true})
			out.append({m = "bathroomSink", p = [outer - half * 0.4, far_z + inward * 5.4], r = 90 if half < 0 else 270, s = [0.6, 0.5, 0.9], block = true})
			out.append({m = "bathroomMirror", p = [outer - half * 0.22, far_z + inward * 4.7], r = 90 if half < 0 else 270, s = [0.05, 1.6, 0.7], y = 1.0})
			out.append({m = "trashcan", p = [outer - half * 0.4, far_z + inward * 6.6], s = [0.4, 0.4, 0.6]})
	# --- 3rd floor pantry: tea bar, two tables, a sofa
	out += [
		{m = "kitchenFridgeLarge", p = [91.0, -19.1], s = [1.2, 0.8, 2.0], block = true},
		{m = "kitchenBar", p = [95.0, -19.3], s = [3.6, 0.9, 1.0], block = true},
		{m = "kitchenCoffeeMachine", p = [93.8, -19.3], s = [0.5, 0.45, 0.55], y = 1.0},
		{m = "kitchenCoffeeMachine", p = [96.2, -19.3], s = [0.5, 0.45, 0.55], y = 1.0},
		{m = "kitchenCabinet", p = [98.4, -19.3], s = [1.2, 0.8, 1.0], block = true},
		{m = "kitchenMicrowave", p = [98.4, -19.3], s = [0.6, 0.45, 0.4], y = 1.0},
		{m = "tableRound", p = [96.0, -13.6], s = [2.4, 1.6, 0.8], block = true},
		{m = "chair", p = [94.35, -13.6], r = 90, s = [0.5, 0.5, 0.95], seat = "cafe"}, {m = "chair", p = [97.65, -13.6], r = 270, s = [0.5, 0.5, 0.95], seat = "cafe"},
		{m = "tableRound", p = [100.5, -15.8], s = [2.4, 1.6, 0.8], block = true},
		{m = "chair", p = [98.85, -15.8], r = 90, s = [0.5, 0.5, 0.95], seat = "cafe"}, {m = "chair", p = [102.15, -15.8], r = 270, s = [0.5, 0.5, 0.95], seat = "cafe"},
		{m = "loungeSofa", p = [91.1, -12.5], r = 90, s = [2.4, 0.9, 0.9], block = true, seat = "sofa", seats = 2},
		{m = "tableCoffee", p = [92.5, -12.5], s = [0.8, 1.4, 0.4], block = true},
		{m = "pottedPlant", p = [105.2, -19.2], s = [0.7, 0.7, 1.6]},
	]
	# --- 3rd floor call booths: four booths along the west wall, a sofa to wait on
	for k in 4:
		var z := -2.8 + k * 2.4
		out.append({m = "desk", p = [91.0, z], r = 90, s = [1.1, 1.6, 0.76], block = true})
		out.append({m = "laptop", p = [91.1, z], r = 90, s = [0.55, 0.42, 0.33], y = 0.76})
		out.append({m = "chairDesk", p = [92.3, z], r = 270, s = [0.8, 0.8, 1.0], seat = "booth"})
	out += [
		{m = "loungeSofa", p = [100.0, 5.4], r = 180, s = [2.4, 0.9, 0.9], block = true, seat = "sofa", seats = 2},
		{m = "pottedPlant", p = [105.2, -3.3], s = [0.7, 0.7, 1.6]}, {m = "plantSmall1", p = [97.0, 5.5], s = [0.5, 0.5, 0.7]},
	]
	# --- 3rd floor: management, business development and the CEO office (moved down from the 4th)
	out += [
		{m = "bookcaseClosedWide", p = [92.5, 10.6], s = [1.8, 0.6, 1.8], block = true},
		{m = "coatRack", p = [90.7, 19.4], s = [0.6, 0.3, 1.8]},
		{m = "pottedPlant", p = [105.2, 19.2], s = [0.7, 0.7, 1.6]},
		{m = "bookcaseOpen", p = [149.4, -11.0], r = 270, s = [1.6, 0.6, 1.8], block = true},
		{m = "pottedPlant", p = [135.0, -19.2], s = [0.7, 0.7, 1.6]},
		{m = "desk", p = [120.0, -16.6], r = 180, s = [3.0, 1.3, 0.78], block = true},     # drawers on the chair side
		{m = "computerScreen", p = [119.4, -16.75], s = [0.9, 0.2, 0.62], y = 0.78}, {m = "laptop", p = [120.8, -16.5], s = [0.6, 0.45, 0.35], y = 0.78},
		{m = "chairDesk", p = [120.0, -17.9], s = [0.9, 0.9, 1.15], seat = "desk"},
		{m = "chair", p = [119.2, -15.2], r = 180, s = [0.55, 0.55, 0.95], seat = "visit"}, {m = "chair", p = [120.8, -15.2], r = 180, s = [0.55, 0.55, 0.95], seat = "visit"},
		{m = "loungeSofa", p = [114.1, -15.8], r = 90, s = [2.4, 0.9, 0.9], block = true, seat = "sofa", seats = 2},
		{m = "tableCoffee", p = [115.4, -15.8], s = [0.8, 1.4, 0.4], block = true},
		{m = "bookcaseClosedWide", p = [124.6, -19.4], s = [2.4, 0.6, 2.0], block = true},
		{m = "pottedPlant", p = [113.7, -19.3], s = [0.8, 0.8, 1.8]}, {m = "pottedPlant", p = [126.3, -12.0], s = [0.7, 0.7, 1.6]},
		# conference room: the long table (chairs are added round it), plants
		{m = "table", p = [120.0, 0.0], s = [9.0, 4.0, 0.8], block = true},
		{m = "pottedPlant", p = [112.7, 6.3], s = [0.7, 0.7, 1.6]}, {m = "pottedPlant", p = [127.3, 6.3], s = [0.7, 0.7, 1.6]},
		{m = "pottedPlant", p = [127.3, -6.3], s = [0.7, 0.7, 1.6]},
	]
	# --- lobbies (3rd floor, rooftop, ground): a sofa and plants; the lifts and stairs are drawn by build()
	for l in [3, 5]:
		var ox := float(X[l])
		out += [
			{m = "loungeSofa", p = [ox - 3.0, 19.5], r = 180, s = [2.4, 0.9, 0.9], block = true, seat = "sofa", seats = 2},
			{m = "pottedPlant", p = [ox - 7.4, 12.6], s = [0.7, 0.7, 1.6]}, {m = "pottedPlant", p = [ox - 7.4, 19.4], s = [0.7, 0.7, 1.6]},
		]
	# the ground floor lobby (door on the south, to the parking): the guard's desk, a bench, plants
	out += [
		{m = "kitchenBar", p = [PX + 11.0, -17.0], r = 90, s = [2.6, 0.9, 1.05], block = true},
		{m = "chairDesk", p = [PX + 9.8, -17.0], r = 90, s = [0.8, 0.8, 1.0], seat = "visit"},
		{m = "bench", p = [PX + 16.0, -19.5], s = [2.4, 0.6, 0.5], block = true, seat = "sofa", seats = 2},
		{m = "pottedPlant", p = [PX + 8.6, -12.6], s = [0.7, 0.7, 1.6]},
	]
	# --- rooftop: BBQ terrace (long tables with benches), sunset lounge, garden benches, smoking benches
	for tz in [-11.5, -6.0]:
		out.append({m = "table", p = [222.0, tz], s = [7.0, 1.4, 0.76], block = true})
		out.append({m = "benchCushion", p = [222.0, tz - 1.15], s = [6.0, 0.5, 0.48], block = true, seat = "cafe", seats = 6})
		out.append({m = "benchCushion", p = [222.0, tz + 1.15], r = 180, s = [6.0, 0.5, 0.48], block = true, seat = "cafe", seats = 6})
	out += [
		{m = "kitchenFridgeSmall", p = [231.0, -19.3], s = [0.8, 0.7, 0.9], block = true},
		{m = "pottedPlant", p = [211.0, -3.0], s = [0.9, 0.9, 1.8]}, {m = "pottedPlant", p = [235.0, -3.0], s = [0.9, 0.9, 1.8]},
		{m = "loungeSofaLong", p = [219.0, 19.0], r = 180, s = [4.0, 1.0, 0.9], block = true, seat = "sofa", seats = 4, draw = false},   # outdoor sofas: _lounge_set()
		{m = "loungeSofaCorner", p = [211.2, 15.0], r = 90, s = [2.4, 2.4, 0.9], block = true, seat = "sofa", seats = 2, draw = false},
		{m = "tableCoffeeSquare", p = [219.0, 15.6], s = [2.0, 1.2, 0.4], block = true, draw = false},
		{m = "loungeChairRelax", p = [223.6, 13.6], r = 270, s = [1.0, 1.1, 0.9], block = true, seat = "sofa"},
		{m = "loungeChairRelax", p = [214.6, 11.0], r = 0, s = [1.0, 1.1, 0.9], block = true, seat = "sofa"},
		{m = "rugRectangle", p = [218.0, 15.4], s = [8.0, 6.0, 0.02]},
		{m = "lampSquareFloor", p = [226.8, 19.2], s = [0.5, 0.5, 1.6]}, {m = "lampSquareFloor", p = [211.0, 19.4], s = [0.5, 0.5, 1.6]},
		{m = "bench", p = [262.0, 8.0], s = [2.2, 0.6, 0.5], block = true, seat = "sofa", seats = 2},
		{m = "bench", p = [262.0, 16.0], r = 180, s = [2.2, 0.6, 0.5], block = true, seat = "sofa", seats = 2},
		# the smoking area: two sofas facing the ash stands
		{m = "loungeSofa", p = [258.0, -6.0], r = 180, s = [2.4, 0.9, 0.9], block = true, seat = "sofa", seats = 2, draw = false},
		{m = "loungeSofa", p = [265.0, -6.0], r = 180, s = [2.4, 0.9, 0.9], block = true, seat = "sofa", seats = 2, draw = false},
		{m = "trashcan", p = [269.2, -19.0], s = [0.5, 0.5, 0.8]},
	]
	for p in [[255.0, 5.0], [255.0, 19.0], [269.0, 5.0], [269.0, 19.0], [255.0, 12.0], [269.0, 12.0], [258.5, 12.0], [265.5, 12.0]]:
		out.append({m = "pottedPlant", p = p, s = [1.0, 1.0, 2.0], block = true})
	# --- parking: a bench by the banks where everyone has a smoke
	out += [
		{m = "bench", p = [PX - 2.0, -11.3], s = [2.6, 0.6, 0.5], block = true, seat = "sofa", seats = 2},
		{m = "pottedPlant", p = [PX - 8.4, -11.4], s = [0.8, 0.8, 1.6]}, {m = "pottedPlant", p = [PX + 4.4, -11.4], s = [0.8, 0.8, 1.6]},
	]
	return out


## Parked cars and bikes: [{p, r, kind}] (map coordinates). Cars block the way; stand at the back of
## one and press E to drive it round the parking (OfficeRides).
static func vehicles() -> Array:
	var out: Array = []
	# one row nose-in to the footpath in front of the building, like the real one; bikes along the front
	var k := 0
	for xo in range(-27, -10, 3) + range(22, 30, 3):
		var x := PX + float(xo)
		if k % 5 != 3:
			var pc: Array = PARKED_CARS[out.size() % PARKED_CARS.size()]
			out.append({p = Vector2(float(x) + 0.5, -3.6), kind = "car", col = k % CAR_COLS.size(), style = pc[0], paint = pc[1], roof = pc[2]})
		k += 1
	for b in 9:
		out.append({p = Vector2(PX - 9.0 + b * 1.1, 5.6), kind = "bike", col = b % 4})
	return out


## Collision for the parked vehicles.
static func vehicle_walls() -> Array:
	var out: Array = []
	for v in vehicles():
		var p: Vector2 = v.p
		if v.kind == "car": out.append(Rect2(p.x - 0.95, p.y - 2.15, 1.9, 4.3))
		else: out.append(Rect2(p.x - 0.2, p.y - 0.95, 0.4, 1.9))
	# the banks on the ground floor (you can't go in), and the railing between the parking and the road
	out.append(Rect2(PX - 30.6, -21.0, 38.4, 9.0))
	out.append(Rect2(PX + 24.2, -21.0, 5.6, 9.0))
	out.append(Rect2(PX - 31.0, -22.5, 62.0, 1.7))       # the back of the plaza (the real back street runs behind it)
	# the railing has a gate at its east end (OfficeRides.GATE) onto the service road; on foot you can
	# use the service road too, but the median's kerb keeps you off the main road
	out.append(Rect2(PX - 31.0, 8.0, 54.0, 0.3))
	out.append(Rect2(PX + 29.5, 8.0, 1.5, 0.3))
	return out


## Places to stand and do something (OfficeMain stations format).
static func stations() -> Array:
	var out: Array = []
	for l in LEVELS:
		# hit: clicking anywhere on the lift doors / the flight of stairs uses them, not only the spot in front
		out.append({p = lobby(l, LIFT), face = Vector2(1, 0), kind = "lift", name = "Take the lift", solo = false, game = "", level = l,
			hit = lobby(l, Vector2(7.4, 15.0)), hit_r = 1.6})
	for x in [93.8, 96.2]:
		out.append({p = Vector2(x, -18.15), face = Vector2(0, -1), kind = "tea", name = "Have some tea", solo = true, game = ""})
	out.append({p = Vector2(115.5, -5.6), face = Vector2(0, 1), kind = "present", name = "Present", solo = true, game = ""})
	for x in [213.0, 218.0]:
		out.append({p = Vector2(x, -17.6), face = Vector2(0, -1), kind = "grill", name = "Grill some tikka", solo = true, game = ""})
	for s in [[256.6, "smoke"], [259.4, "smoke"], [264.6, "vape"], [267.4, "vape"]]:
		out.append({p = Vector2(s[0], -16.6), face = Vector2(0, -1), kind = s[1], name = "Have a smoke" if s[1] == "smoke" else "Vape", solo = true, game = ""})
	for s2 in [[PX - 7.0, "smoke"], [PX - 5.0, "smoke"], [PX + 1.0, "smoke"], [PX + 3.0, "vape"]]:
		out.append({p = Vector2(s2[0], -8.2), face = Vector2(0, 1), kind = s2[1], name = "Have a smoke" if s2[1] == "smoke" else "Vape", solo = true, game = ""})
	# the parked cars and bikes: stand at the back and drive it (OfficeRides)
	var vs := vehicles()
	for i in vs.size():
		var vp: Vector2 = vs[i].p
		var car: bool = vs[i].kind == "car"
		out.append({p = vp + (Vector2(0, 2.75) if car else Vector2(0, -1.45)), face = Vector2(0, -1) if car else Vector2(0, 1),
			kind = "drive", name = "Drive this car" if car else "Ride this bike", solo = true, game = "", vehicle = i, hit = vp, hit_r = 1.8 if car else 0.8,
			box = Rect2(vp.x - 0.95, vp.y - 2.15, 1.9, 4.3) if car else Rect2(vp.x - 0.2, vp.y - 0.95, 0.4, 1.9)})   # get in from any side
	# the parachute jump off the rooftop's west edge, down to the parking
	out.append({p = JUMP, face = Vector2(-1, 0), kind = "jump", name = "Parachute down to the parking", solo = true, game = "", hit = JUMP, hit_r = 1.4})
	# the helicopter on its pad over the smoking area: fly it round the city
	out.append({p = HELI_BOARD, face = Vector2(1, 0), kind = "heli", name = "Fly the helicopter", solo = true, game = "", hit = HELI_PAD, hit_r = 3.5,
		box = heli_body().grow(0.6)})     # get in from any side
	# and the one without a parachute: a cartoon flop on the parking, then you're back up here
	out.append({p = LEAP, face = Vector2(-1, 0), kind = "leap", name = "Jump (no parachute)", solo = true, game = "", hit = LEAP, hit_r = 1.2})
	return out


# ---------------------------------------------------------------- walls
## Walls for the levels: indoor floors have their outer walls, outdoor ones a railing (rails).
static func outer_walls(level: int) -> Array:
	var ox := float(X[level]); var T := 0.4
	if level == 0:     # the parking: a railing down each side; the footpath and the road go on into the city
		return [Rect2(ox - 31.0, -6.0, 0.3, 14.2), Rect2(ox + 30.7, -6.0, 0.3, 14.2)]
	return [Rect2(ox - 31, -21, 62, T), Rect2(ox - 31, 20.6, 62, T), Rect2(ox - 31, -21, T, 42), Rect2(ox + 30.6, -21, T, 42)]


## A washroom's walls: men on the west, women on the east, each with its own door.
static func wash_walls(rm: Dictionary) -> Array:
	var r: Array = rm.r; var T := 0.4; var gap := 1.6
	var x0 := float(r[0]); var z0 := float(r[1]); var x1 := float(r[2]); var z1 := float(r[3])
	var mid := (x0 + x1) / 2.0
	var door_z := z1 if String(rm.doors).contains("s") else z0
	var far_z := z0 if door_z == z1 else z1
	var out := [Rect2(x0 - T / 2, z0, T, z1 - z0), Rect2(x1 - T / 2, z0, T, z1 - z0), Rect2(x0, far_z - T / 2, x1 - x0, T),
		Rect2(mid - 0.1, z0, 0.2, z1 - z0)]                         # the divider
	var d1 := (x0 + mid) / 2.0; var d2 := (mid + x1) / 2.0
	out.append(Rect2(x0, door_z - T / 2, d1 - gap / 2 - x0, T))
	out.append(Rect2(d1 + gap / 2, door_z - T / 2, d2 - gap / 2 - d1 - gap / 2, T))
	out.append(Rect2(d2 + gap / 2, door_z - T / 2, x1 - d2 - gap / 2, T))
	return out


# ---------------------------------------------------------------- drawing
func light(pos: Vector3, rng: float, energy: float, col := Color(1.0, 0.96, 0.92)) -> OmniLight3D:
	var om := OmniLight3D.new(); om.position = pos; om.omni_range = rng; om.light_energy = energy; om.light_color = col
	main.world.add_child(om)
	var l := level_of(pos.x)
	if not lights.has(l): lights[l] = []
	lights[l].append(om)
	return om


## Only your level's lights are on.
func show_level(level: int) -> void:
	for l in lights:
		for om in lights[l]: (om as Light3D).visible = l == level


func build() -> void:
	for l in LEVELS: _lobby(l)
	_prayer_signs()
	_wash_signs()
	_booth_walls()
	_rooftop()
	_parking()


func _label(text: String, size: int, pos: Vector3, col: Color, px := 0.006, outline := 10) -> Label3D:
	var l := Label3D.new()
	l.text = text; l.font = font; l.font_size = size; l.modulate = col; l.pixel_size = px
	l.outline_size = outline; l.outline_modulate = INK; l.position = pos
	main.world.add_child(l)
	return l


func _lobby(level: int) -> void:
	var L := func(x: float, z: float, y: float) -> Vector3:
		var q := lobby(level, Vector2(x, z))
		return Vector3(q.x, y, q.y)
	var steel := mg._mat(Color(0.72, 0.74, 0.78), 0.25)
	steel.metallic = 0.8
	var frame := mg._mat(Color(0.2, 0.2, 0.24), 0.4)
	# two lift doors on the east wall, a call panel between them, the floor shown above
	for z in [13.9, 16.1]:
		mg._box(Vector3(0.12, 2.3, 1.8), frame, L.call(7.74, z, 1.15))
		mg._box(Vector3(0.06, 2.1, 0.74), steel, L.call(7.66, z - 0.38, 1.05))
		mg._box(Vector3(0.06, 2.1, 0.74), steel, L.call(7.66, z + 0.38, 1.05))
		mg._box(Vector3(0.05, 0.3, 0.6), mg._mat(Color(0.05, 0.05, 0.06), 0.3), L.call(7.65, z, 2.45))
		var disp := _label(String(SHORT[level]), 48, L.call(7.62, z, 2.45), Color(1.0, 0.45, 0.25), 0.005, 0)
		disp.rotation.y = -PI / 2
	mg._box(Vector3(0.05, 0.36, 0.16), mg._mat(Color(0.15, 0.15, 0.18), 0.4), L.call(7.66, 15.0, 1.2))
	mg._box(Vector3(0.05, 0.07, 0.07), mg._mat(CYAN, 0.3, 2.5), L.call(7.62, 15.0, 1.28))
	mg._box(Vector3(0.05, 0.07, 0.07), mg._mat(CYAN, 0.3, 2.5), L.call(7.62, 15.0, 1.12))
	var lift_sign := _label("LIFTS", 44, L.call(7.6, 15.0, 2.85), CYAN.lightened(0.3), 0.007, 8)
	lift_sign.rotation.y = -PI / 2
	_stairwell(level, L)
	# which level this is, big on the floor by the lifts
	var big := _label(String(NAMES[level]).to_upper(), 110, L.call(1.5, 15.0, 0.05), Color(1, 1, 1, 0.16), 0.01, 0)
	big.rotation.x = -PI / 2
	if level != 4:     # the BNB mark in every lobby (the 4th floor's reception has its own)
		main._sprite("res://assets/brand/bnb_mark_trim.png", 1.6, L.call(-4.0, 15.5, 0.06), true, 0.6)
	light(L.call(0.0, 16.0, 3.0), 10.0, 0.8)


## The stairwell: stone steps with dark nosings, a wall between the flights topped with a steel rail,
## a glass balustrade round the opening, and the next flight up rising into the ceiling over it.
func _stairwell(level: int, L: Callable) -> void:
	var stone := mg._mat(Color(0.8, 0.79, 0.77), 0.7)
	var nose := mg._mat(Color(0.18, 0.18, 0.2), 0.5)
	var wallm := mg._mat(Color(0.9, 0.89, 0.87), 0.9)
	var steel := mg._mat(Color(0.7, 0.72, 0.75), 0.25); steel.metallic = 0.8
	var i := LEVELS.find(level)
	var deep := -STEP_N * RISE - 0.15
	if has_up(level):
		var wz := UP_Z.y - UP_Z.x; var cz := (UP_Z.x + UP_Z.y) / 2.0
		for k in STEP_N:
			var top := (k + 1) * RISE
			mg._box(Vector3(RUN, top, wz), stone, L.call(FLIGHT_X + RUN * (k + 0.5), cz, top / 2.0))
			mg._box(Vector3(0.04, 0.02, wz), nose, L.call(FLIGHT_X + RUN * k + 0.02, cz, top + 0.005))
		var land_x0 := FLIGHT_X + STEP_N * RUN
		mg._box(Vector3(LAND_X - land_x0, STEP_N * RISE, wz), stone, L.call((land_x0 + LAND_X) / 2.0, cz, STEP_N * RISE / 2.0))
		var up := _label("UP TO " + String(NAMES[LEVELS[i + 1]]).to_upper(), 22, L.call(FLIGHT_X - 0.05, cz, 2.0), Color(1, 1, 1, 0.92), 0.005, 8)
		up.rotation.y = -PI / 2
	if has_down(level):
		var wz2 := DOWN_Z.y - DOWN_Z.x; var cz2 := (DOWN_Z.x + DOWN_Z.y) / 2.0
		for k in STEP_N:
			var top2 := -(k + 1) * RISE
			mg._box(Vector3(RUN, top2 - deep, wz2), stone, L.call(FLIGHT_X + RUN * (k + 0.5), cz2, (top2 + deep) / 2.0))
			mg._box(Vector3(0.04, 0.02, wz2), nose, L.call(FLIGHT_X + RUN * k + 0.02, cz2, top2 + 0.005))
		var lx0 := FLIGHT_X + STEP_N * RUN
		mg._box(Vector3(LAND_X - lx0, 0.15, wz2), stone, L.call((lx0 + LAND_X) / 2.0, cz2, -STEP_N * RISE - 0.075))
		# the pit's sides (the opening is cut out of the floor: OfficeMain._build_world)
		mg._box(Vector3(LAND_X - FLIGHT_X, -deep, 0.12), wallm, L.call((FLIGHT_X + LAND_X) / 2.0, DOWN_Z.x - 0.06, deep / 2.0))
		mg._box(Vector3(0.12, -deep, wz2), wallm, L.call(LAND_X - 0.06, cz2, deep / 2.0))
		# a glass balustrade round the opening, steel top rail
		var glass := mg._mat(Color(0.8, 0.9, 0.95), 0.05)
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; glass.albedo_color.a = 0.22
		var gl := mg._box(Vector3(LAND_X - FLIGHT_X, 1.0, 0.03), glass, L.call((FLIGHT_X + LAND_X) / 2.0, DOWN_Z.x - 0.1, 0.5))
		gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mg._box(Vector3(LAND_X - FLIGHT_X, 0.05, 0.06), steel, L.call((FLIGHT_X + LAND_X) / 2.0, DOWN_Z.x - 0.1, 1.02))
		var dn := _label("DOWN TO " + String(NAMES[LEVELS[i - 1]]).to_upper(), 22, L.call(FLIGHT_X - 0.05, cz2, 1.35), Color(1, 1, 1, 0.92), 0.005, 8)
		dn.rotation.y = -PI / 2
		light(L.call(6.8, cz2, -0.4), 4.0, 0.7)
	# the wall between the flights, stepping up with the flight up (down to the pit's floor on the
	# other side), a steel handrail along its top
	var mz := (DOWN_Z.y + UP_Z.x) / 2.0; var tz := UP_Z.x - DOWN_Z.y
	var bottom := deep if has_down(level) else 0.0
	for k in STEP_N + 1:
		var x0 := FLIGHT_X + RUN * k
		var x1 := LAND_X if k == STEP_N else x0 + RUN
		var surf := minf(k + 1, STEP_N) * RISE if has_up(level) else 0.0
		var top := surf + 0.95
		mg._box(Vector3(x1 - x0, top - bottom, tz), wallm, L.call((x0 + x1) / 2.0, mz, (top + bottom) / 2.0))
	if has_up(level):
		var rail := mg._box(Vector3(STEP_N * RUN * 1.18, 0.05, 0.06), steel, L.call(FLIGHT_X + STEP_N * RUN / 2.0, UP_Z.x + 0.08, STEP_N * RISE / 2.0 + 0.95))
		rail.rotation.z = atan2(RISE, RUN)
		# the next flight up, rising into the ceiling over the opening (first person only: it would hide
		# the stairwell from the camera above)
		if not (level in OPEN):
			var shell: Node3D = main.fpp_shell
			var wz3 := DOWN_Z.y - DOWN_Z.x; var cz3 := (DOWN_Z.x + DOWN_Z.y) / 2.0
			var lx := FLIGHT_X + STEP_N * RUN
			mg._box(Vector3(LAND_X - lx, 0.18, wz3), stone, L.call((lx + LAND_X) / 2.0, cz3, STEP_N * RISE - 0.09), shell)
			for k in STEP_N + 2:
				var top3 := STEP_N * RISE + (k + 1) * RISE
				var xs := lx - RUN * (k + 1)
				mg._box(Vector3(RUN, 0.3, wz3), stone, L.call(xs + RUN / 2.0, cz3, top3 - 0.15), shell)
	_label("STAIRS", 40, L.call(FLIGHT_X + 1.2, (DOWN_Z.x + UP_Z.y) / 2.0, 2.75), Color(1, 1, 1, 0.9), 0.006, 8).billboard = BaseMaterial3D.BILLBOARD_ENABLED


func _stairs_text(level: int) -> String:
	var parts := []
	for to in stairs_to(level):
		parts.append(("up to " if LEVELS.find(to) > LEVELS.find(level) else "down to ") + String(NAMES[to]).to_lower())
	return " · ".join(parts).to_upper()


func _prayer_signs() -> void:
	for rid in ["pray4", "pray3"]:
		var r: Array = room(rid).r
		var cz := (float(r[1]) + float(r[3])) / 2.0
		var q := _label("◄  QIBLA", 44, Vector3(float(r[0]) + 0.3, 1.6, cz), Color(0.75, 1.0, 0.8), 0.007, 8)
		q.rotation.y = PI / 2
		var shoes := _label("PLEASE LEAVE YOUR SHOES HERE", 28, Vector3(float(r[2]) - 1.2, 1.0, float(r[3]) - 0.6 if String(room(rid).doors).contains("s") else float(r[1]) + 0.9), Color(1, 1, 1, 0.85), 0.005, 6)
		shoes.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		light(Vector3((float(r[0]) + float(r[2])) / 2.0, 2.6, cz), 10.0, 0.5, Color(0.8, 1.0, 0.85))
		# prayer mats facing the qibla (west): the imam's mat alone at the front, then rows side by side
		# behind it (tools/make_prayer_mats.py draws them, the mihrab arch at the qibla end)
		var x0 := float(r[0]); var x1 := float(r[2]); var z0 := float(r[1]); var z1 := float(r[3])
		_prayer_mat(Vector3(x0 + 1.4, 0.0, cz), 0)
		var across := 0.82
		var n := int((z1 - z0 - 1.2) / across)
		var row := 0
		var x := x0 + 3.1
		while x < x1 - 2.2 and row < 4:
			for k in n:
				_prayer_mat(Vector3(x, 0.0, cz + (k - (n - 1) / 2.0) * across), row + k + 1)
			x += 1.5; row += 1


var _mat_cache := {}
func _prayer_mat(p: Vector3, i: int) -> void:
	var names := ["red", "green", "blue"]
	var key: String = names[i % names.size()]
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/textures/prayer/mat_%s.png" % key)
		m.roughness = 0.95
		_mat_cache[key] = m
	mg._box(Vector3(1.22, 0.012, 0.72), mg._mat(Color(0.18, 0.12, 0.08), 1.0), p + Vector3(0, 0.034, 0))   # its thickness (on the carpet, which is a little above 0)
	var top := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(1.2, 0.7)     # u runs west -> east: the arch end is towards the qibla
	top.mesh = pm; top.material_override = _mat_cache[key]
	top.position = p + Vector3(0, 0.0405, 0)
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	main.world.add_child(top)


func _wash_signs() -> void:
	for rid in ["wash4", "wash3"]:
		var rm := room(rid); var r: Array = rm.r
		var mid := (float(r[0]) + float(r[2])) / 2.0
		var door_z := float(r[3]) if String(rm.doors).contains("s") else float(r[1])
		var off := 0.6 if door_z == float(r[3]) else 0.9
		for half in [[-1.0, "MEN", Color(0.45, 0.7, 1.0)], [1.0, "WOMEN", Color(1.0, 0.55, 0.75)]]:
			var dx: float = (mid - float(r[0])) / 2.0 * half[0]
			var lab := _label(half[1], 46, Vector3(mid + dx, 1.9, door_z + (0.0 if door_z == float(r[3]) else 0.0) - 0.1), half[2], 0.007, 10)
			lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		# stall partitions (between and beside the toilets)
		var far_z := float(r[1]) if String(rm.doors).contains("s") else float(r[3])
		var inward := 1.0 if far_z == float(r[1]) else -1.0
		var part := mg._mat(Color(0.55, 0.62, 0.72), 0.5)
		for half in [-1.0, 1.0]:
			for k in 3:
				var px: float = mid + half * (0.2 + k * 1.6)
				mg._box(Vector3(0.06, 1.7, 1.6), part, Vector3(px, 0.95, far_z + inward * 0.85))
		light(Vector3(mid, 2.6, (float(r[1]) + float(r[3])) / 2.0), 9.0, 0.55, Color(0.92, 0.97, 1.0))


func _booth_walls() -> void:
	var glass := mg._mat(Color(0.55, 0.8, 0.95, 0.35), 0.1)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for k in 5:
		var z := -4.0 + k * 2.4
		mg._box(Vector3(2.6, 1.9, 0.06), glass, Vector3(91.4, 0.95, z))
	var s := _label("QUIET PLEASE · CLIENT CALLS", 30, Vector3(98.0, 1.4, -3.7), Color(1, 1, 1, 0.8), 0.006, 6)
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED


# ---------------------------------------------------------------- rooftop
func _rooftop() -> void:
	var ox := float(X[5])
	# grills: a dark body with glowing coals, flames and smoke
	for x in [213.0, 218.0]:
		var body := mg._mat(Color(0.12, 0.12, 0.13), 0.4)
		mg._box(Vector3(1.8, 0.8, 0.9), body, Vector3(x, 0.55, -18.9))
		for lx in [-0.8, 0.8]:
			mg._box(Vector3(0.08, 0.5, 0.08), body, Vector3(x + lx, 0.15, -18.9))
		mg._box(Vector3(1.6, 0.04, 0.7), mg._mat(Color(1.0, 0.35, 0.08), 0.6, 3.5), Vector3(x, 0.97, -18.9))
		for k in 6:
			mg._box(Vector3(0.22, 0.05, 0.07), mg._mat(Color(0.55, 0.25, 0.12), 0.7), Vector3(x - 0.55 + k * 0.22, 1.01, -18.9 + (k % 2) * 0.12))
		var fire := _particles(Color(1.0, 0.55, 0.15, 0.9), 0.05, 24, 0.6, Vector3(0, 0.9, 0), 2.2)
		fire.position = Vector3(x, 1.0, -18.9); fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; fire.emission_box_extents = Vector3(0.7, 0.02, 0.25)
		fire.emitting = true
		var smoke := _particles(Color(0.75, 0.75, 0.78, 0.35), 0.18, 18, 3.0, Vector3(0, 0.6, 0), 0.0)
		smoke.position = Vector3(x, 1.2, -18.9); smoke.emitting = true
		var fl := light(Vector3(x, 1.6, -18.4), 5.0, 1.2, Color(1.0, 0.6, 0.3))
		flames.append({light = fl, base = 1.2})
	_label("BBQ", 120, Vector3(215.5, 2.4, -19.6), Color(1.0, 0.7, 0.3), 0.007, 16)
	# the parachute jump: a striped pad by the west railing, a sign, a windsock
	var pad := mg._mat(Color(1.0, 0.82, 0.3), 0.6, 0.3)
	for k in 5: mg._box(Vector3(0.3, 0.02, 2.4), pad if k % 2 == 0 else mg._mat(INK, 0.6), Vector3(JUMP.x + 0.2 + k * 0.3, 0.02, JUMP.y))
	var jump_sign := _label("PARACHUTE JUMP\nPress E · shortcut to the parking", 40, Vector3(JUMP.x + 1.3, 2.3, JUMP.y), Color(1.0, 0.85, 0.4), 0.006, 10)
	jump_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED; jump_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mg._box(Vector3(0.06, 2.6, 0.06), mg._mat(Color(0.8, 0.8, 0.82), 0.4), Vector3(JUMP.x - 0.3, 1.3, JUMP.y - 1.6))
	# the no-parachute pad: red and white stripes, its own sign
	for k in 5: mg._box(Vector3(0.3, 0.02, 1.8), mg._mat(Color(0.9, 0.25, 0.25), 0.6, 0.3) if k % 2 == 0 else mg._mat(Color(0.95, 0.95, 0.95), 0.6), Vector3(LEAP.x + 0.2 + k * 0.3, 0.02, LEAP.y))
	var leap_sign := _label("JUMP (NO PARACHUTE)\nPress E · just for fun, you'll be right back", 40, Vector3(LEAP.x + 1.3, 2.3, LEAP.y), Color(1.0, 0.55, 0.5), 0.006, 10)
	leap_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED; leap_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sock := MeshInstance3D.new(); var sc := CylinderMesh.new(); sc.top_radius = 0.06; sc.bottom_radius = 0.16; sc.height = 0.8
	sock.mesh = sc; sock.material_override = mg._mat(Color(1.0, 0.4, 0.15), 0.6, 0.3)
	sock.position = Vector3(JUMP.x - 0.7, 2.5, JUMP.y - 1.6); sock.rotation.z = PI / 2 - 0.25
	main.world.add_child(sock)
	# string lights over the terrace and the lounge
	for line in [[Vector3(210.5, 3.0, -19.5), Vector3(235.5, 3.0, -19.5)], [Vector3(210.5, 3.0, -2.5), Vector3(235.5, 3.0, -2.5)],
			[Vector3(210.5, 3.0, -19.5), Vector3(235.5, 3.0, -2.5)], [Vector3(210.5, 3.0, 4.5), Vector3(227.5, 3.0, 19.5)]]:
		_string_lights(line[0], line[1])
	for p in [Vector2(210.5, -19.5), Vector2(235.5, -19.5), Vector2(210.5, -2.5), Vector2(235.5, -2.5), Vector2(210.5, 4.5), Vector2(227.5, 19.5)]:
		mg._box(Vector3(0.1, 3.0, 0.1), mg._mat(Color(0.2, 0.2, 0.22), 0.5), Vector3(p.x, 1.5, p.y))
	light(Vector3(222.0, 3.2, -10.0), 16.0, 0.9, Color(1.0, 0.85, 0.6))
	light(Vector3(219.0, 3.2, 13.0), 13.0, 0.8, Color(1.0, 0.75, 0.55))
	light(Vector3(262.0, 3.2, -12.0), 13.0, 0.7)
	light(Vector3(262.0, 3.2, 12.0), 13.0, 0.6, Color(0.85, 1.0, 0.85))
	light(Vector3(240.0, 3.2, 16.0), 10.0, 0.8)
	# a parasol in the lounge's far corner (over the middle it hid the lounge from the camera),
	# solar panels and water tanks on the roof
	mg._box(Vector3(0.08, 2.0, 0.08), mg._mat(Color(0.9, 0.9, 0.9), 0.5), Vector3(225.8, 1.0, 6.4))
	var shade := MeshInstance3D.new(); var cone := CylinderMesh.new(); cone.top_radius = 0.05; cone.bottom_radius = 1.3; cone.height = 0.4
	shade.mesh = cone; shade.material_override = mg._mat(Color(0.95, 0.5, 0.25), 0.8); shade.position = Vector3(225.8, 2.1, 6.4)
	main.world.add_child(shade)
	var panel := mg._mat(Color(0.1, 0.16, 0.35), 0.2)
	panel.metallic = 0.5
	for row in 3:
		for k in 4:
			var pnl := mg._box(Vector3(2.2, 0.06, 1.3), panel, Vector3(ox + 1.5 + k * 2.5, 0.75, -19.0 + row * 2.4))
			pnl.rotation.x = -0.35
			mg._box(Vector3(0.08, 0.7, 0.08), mg._mat(Color(0.5, 0.5, 0.52), 0.5), Vector3(ox + 1.5 + k * 2.5, 0.35, -18.6 + row * 2.4))
	for k in 2:
		var tank := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.9; cm.bottom_radius = 0.9; cm.height = 1.8
		tank.mesh = cm; tank.material_override = mg._mat(Color(0.15, 0.15, 0.17), 0.6); tank.position = Vector3(ox + 11.0, 1.1, 14.0 + k * 3.0)
		main.world.add_child(tank)
		mg._box(Vector3(1.8, 0.2, 1.8), mg._mat(Color(0.5, 0.5, 0.5), 0.8), Vector3(ox + 11.0, 0.1, 14.0 + k * 3.0))
	_lounge_set()
	_helipad()
	# the smoking area: ashtray stands by each spot, a sign
	for x in [256.6, 259.4, 264.6, 267.4]:
		_ashtray(Vector2(x + 0.7, -17.5))
	# grass in the garden
	mg._box(Vector3(15.0, 0.05, 15.0), mg._mat(Color(0.25, 0.5, 0.22), 0.95), Vector3(262.0, 0.035, 12.0))


## The helipad: a plant room with a deck on top (an H in a circle, edge lights, a railing),
## stairs up from the west, a windsock and the sign.
func _helipad() -> void:
	var d := HELI_DECK; var st := HELI_STAIRS
	var c := d.get_center()
	var concrete := mg._tex_mat("concrete_tiles_02", Color(0.62, 0.62, 0.6), 0.4)
	var plaster := mg._tex_mat("grey_plaster", Color(0.78, 0.76, 0.72), 0.4)
	var steel := mg._mat(Color(0.75, 0.76, 0.78), 0.35); steel.metallic = 0.6
	var yellow := mg._mat(Color(0.98, 0.78, 0.1), 0.5)
	var white := mg._mat(Color(0.95, 0.95, 0.93), 0.6)
	# the plant room under it: a door and louvres on its west face
	mg._box(Vector3(d.size.x, DECK_H - 0.16, d.size.y), plaster, Vector3(c.x, (DECK_H - 0.16) / 2.0, c.y))
	for z in [-2.2, 2.2]:
		mg._box(Vector3(0.05, 1.9, 0.95), mg._mat(Color(0.35, 0.37, 0.4), 0.5, 0.4), Vector3(d.position.x - 0.02, 0.95, z))
	for k in 4:
		mg._box(Vector3(0.05, 0.06, 2.2), mg._mat(Color(0.3, 0.3, 0.32), 0.5), Vector3(d.end.x + 0.02, 0.6 + k * 0.22, -1.5))
	# the deck: a slab with a yellow edge, the circle and the H
	mg._box(Vector3(d.size.x + 0.3, 0.16, d.size.y + 0.3), concrete, Vector3(c.x, DECK_H - 0.08, c.y))
	for z in [d.position.y + 0.08, d.end.y - 0.08]:
		mg._box(Vector3(d.size.x, 0.012, 0.12), yellow, Vector3(c.x, DECK_H + 0.006, z))
	mg._box(Vector3(0.12, 0.012, d.size.y), yellow, Vector3(d.end.x - 0.08, DECK_H + 0.006, c.y))
	var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 2.75; tm.outer_radius = 3.0; tm.rings = 48
	ring.mesh = tm; ring.material_override = white; ring.position = Vector3(HELI_PAD.x, DECK_H + 0.002, 0.0); ring.scale = Vector3(1, 0.02, 1)
	main.world.add_child(ring)
	for z in [-1.0, 1.0]: mg._box(Vector3(2.6, 0.014, 0.35), white, Vector3(HELI_PAD.x, DECK_H + 0.007, z))
	mg._box(Vector3(0.35, 0.014, 2.0), white, Vector3(HELI_PAD.x, DECK_H + 0.007, 0.0))
	var lamp := mg._mat(Color(0.3, 1.0, 0.4), 0.3); lamp.emission_enabled = true; lamp.emission = Color(0.3, 1.0, 0.4); lamp.emission_energy_multiplier = 2.0
	for x in [d.position.x + 0.3, c.x, d.end.x - 0.3]:
		for z in [d.position.y + 0.3, d.end.y - 0.3]:
			var l := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.07; sm.height = 0.1
			l.mesh = sm; l.material_override = lamp; l.position = Vector3(x, DECK_H + 0.04, z)
			main.world.add_child(l)
	# the railing: posts and two rails, open where the stairs come up
	for w in heli_walls().slice(0, 5):
		var r: Rect2 = w
		var long := r.size.x > r.size.y
		var n := int((r.size.x if long else r.size.y) / 1.4) + 1
		var len := r.size.x if long else r.size.y
		for k in n + 1:
			var t := r.position + (Vector2(len * k / n, r.size.y / 2.0) if long else Vector2(r.size.x / 2.0, len * k / n))
			mg._box(Vector3(0.05, 1.05, 0.05), steel, Vector3(t.x, DECK_H + 0.52, t.y))
		for y in [0.55, 1.05]:
			var cc := r.get_center()
			mg._box(Vector3(len if long else 0.045, 0.045, 0.045 if long else len), steel, Vector3(cc.x, DECK_H + y, cc.y))
	# the stairs: solid concrete steps, a handrail each side
	var run := st.size.x / HELI_STEPS
	for k in HELI_STEPS:
		var h := (k + 1) * (DECK_H / HELI_STEPS)
		mg._box(Vector3(run, h, st.size.y), concrete, Vector3(st.position.x + run * (k + 0.5), h / 2.0, st.get_center().y))
		mg._box(Vector3(0.04, 0.01, st.size.y), yellow, Vector3(st.position.x + run * k + 0.03, h + 0.005, st.get_center().y))
	for z in [st.position.y - 0.08, st.end.y + 0.08]:
		var a := Vector3(st.position.x, 1.0, z); var b2 := Vector3(st.end.x, DECK_H + 1.0, z)
		var rail := mg._box(Vector3(a.distance_to(b2), 0.045, 0.045), steel, (a + b2) / 2.0)
		rail.rotation.z = atan2(b2.y - a.y, b2.x - a.x)
		for k in 3:
			var q := a.lerp(b2, k / 2.0)
			mg._box(Vector3(0.045, 1.0, 0.045), steel, Vector3(q.x, q.y - 0.5, z))
	# a windsock on the deck's far corner, the sign at the foot of the stairs
	mg._box(Vector3(0.06, 2.4, 0.06), steel, Vector3(d.end.x - 0.4, DECK_H + 1.2, d.position.y + 0.4))
	var sock := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.07; cm.bottom_radius = 0.2; cm.height = 1.1
	sock.mesh = cm; sock.material_override = mg._mat(Color(1.0, 0.45, 0.1), 0.7)
	sock.position = Vector3(d.end.x - 0.95, DECK_H + 2.2, d.position.y + 0.4); sock.rotation.z = PI / 2 - 0.25
	main.world.add_child(sock)
	_label("HELIPAD\nUp the stairs · press E by the helicopter to fly", 40, Vector3(st.position.x - 0.4, 2.3, st.position.y - 0.9), Color(1.0, 0.85, 0.4), 0.006, 10)


func _string_lights(a: Vector3, b: Vector3) -> void:
	var n := int(a.distance_to(b) / 0.9)
	var cols := [Color(1.0, 0.85, 0.45), Color(1.0, 0.6, 0.35), Color(0.95, 0.95, 0.8)]
	var mats := []
	for c in cols: mats.append(mg._mat(c, 0.3, 3.0))
	for i in n + 1:
		var f := float(i) / n
		var p := a.lerp(b, f) + Vector3(0, -sin(f * PI) * 0.5, 0)
		var bulb := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = 0.06; s.height = 0.12; s.radial_segments = 8; s.rings = 4
		bulb.mesh = s; bulb.material_override = mats[i % mats.size()]; bulb.position = p
		main.world.add_child(bulb)


## An outdoor ash bin: a brushed steel cylinder with a sand tray on top.
func _ashtray(p: Vector2) -> void:
	var steel := mg._mat(Color(0.55, 0.56, 0.58), 0.35)
	steel.metallic = 0.8
	var body := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.17; cm.bottom_radius = 0.17; cm.height = 0.82
	cm.radial_segments = 20
	body.mesh = cm; body.material_override = steel; body.position = Vector3(p.x, 0.41, p.y)
	main.world.add_child(body)
	var rim := MeshInstance3D.new(); var rm := CylinderMesh.new(); rm.top_radius = 0.19; rm.bottom_radius = 0.18; rm.height = 0.05
	rm.radial_segments = 20
	rim.mesh = rm; rim.material_override = steel; rim.position = Vector3(p.x, 0.845, p.y)
	main.world.add_child(rim)
	var sand := MeshInstance3D.new(); var sm := CylinderMesh.new(); sm.top_radius = 0.16; sm.bottom_radius = 0.16; sm.height = 0.02
	sand.mesh = sm; sand.material_override = mg._mat(Color(0.78, 0.72, 0.6), 1.0); sand.position = Vector3(p.x, 0.865, p.y)
	main.world.add_child(sand)


## The rooftop's outdoor furniture in place of indoor sofas: teak frames with thick cream cushions
## (the sunset lounge's long sofa and corner sofa, its coffee table, the smoking area's two sofas).
func _lounge_set() -> void:
	_teak_sofa(Vector2(219.0, 19.0), PI, 4.0, true)
	_teak_sofa(Vector2(211.2, 15.0), PI / 2.0, 2.4, true)       # along the west railing, facing the table
	_teak_table(Vector2(219.0, 15.6), Vector2(2.0, 1.2))
	for x in [258.0, 265.0]: _teak_sofa(Vector2(x, -6.0), PI, 2.4, true)


var _teak: Material
var _cushion: Material
func _teak_mats() -> void:
	if _teak != null: return
	_teak = mg._tex_mat("laminate_floor_02", Color(0.72, 0.5, 0.32), 0.5)
	_cushion = mg._mat(Color(0.86, 0.82, 0.74), 0.95)


## A sofa `length` long at c, its seat facing yaw (0 = +z); arms at both ends unless open_left/right.
func _teak_sofa(c: Vector2, yaw: float, length: float, arms := true, open_end := false) -> void:
	_teak_mats()
	var n := Node3D.new(); n.position = Vector3(c.x, 0, c.y); n.rotation.y = yaw
	main.world.add_child(n)
	var D := 0.9
	mg._box(Vector3(length, 0.1, D), _teak, Vector3(0, 0.28, 0), n)                       # the seat frame
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			mg._box(Vector3(0.07, 0.24, 0.07), _teak, Vector3(sx * (length / 2.0 - 0.08), 0.12, sz * (D / 2.0 - 0.08)), n)   # legs
	mg._box(Vector3(length, 0.5, 0.08), _teak, Vector3(0, 0.55, -D / 2.0 + 0.04), n)       # the back
	var k := maxi(1, int(round(length / 0.8)))
	var w := (length - (0.24 if arms else 0.0)) / k
	for i in k:     # seat cushions and back cushions, a little gap between each
		var x := -length / 2.0 + (0.12 if arms else 0.0) + w * (i + 0.5)
		mg._box(Vector3(w - 0.03, 0.15, D - 0.16), _cushion, Vector3(x, 0.405, 0.04), n)
		var back := mg._box(Vector3(w - 0.03, 0.42, 0.14), _cushion, Vector3(x, 0.68, -D / 2.0 + 0.16), n)
		back.rotation.x = -0.18
	if arms:
		for sx in [-1.0, 1.0]:
			if open_end and sx < 0.0: continue
			mg._box(Vector3(0.1, 0.36, D), _teak, Vector3(sx * (length / 2.0 - 0.05), 0.5, 0), n)


func _teak_table(c: Vector2, size: Vector2) -> void:
	_teak_mats()
	var n := Node3D.new(); n.position = Vector3(c.x, 0, c.y)
	main.world.add_child(n)
	for i in 7:     # slats
		mg._box(Vector3(size.x, 0.035, size.y / 7.0 - 0.02), _teak, Vector3(0, 0.38, -size.y / 2.0 + size.y / 7.0 * (i + 0.5)), n)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			mg._box(Vector3(0.07, 0.36, 0.07), _teak, Vector3(sx * (size.x / 2.0 - 0.08), 0.18, sz * (size.y / 2.0 - 0.08)), n)
	mg._box(Vector3(size.x - 0.2, 0.025, size.y - 0.2), _teak, Vector3(0, 0.12, 0), n)    # the low shelf
	var pot := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.12; pm.bottom_radius = 0.09; pm.height = 0.16
	pot.mesh = pm; pot.material_override = mg._mat(Color(0.85, 0.83, 0.8), 0.6); pot.position = Vector3(0.4, 0.48, 0)
	n.add_child(pot)


# ---------------------------------------------------------------- parking
func _parking() -> void:
	var ox := float(X[0])
	# the building's ground floor across the back: Askari Bank and Meezan Bank, our entrance on the right
	var wallm := mg._tex_mat("grey_plaster", Color(0.85, 0.8, 0.68), 0.4)
	var glass := mg._mat(Color(0.2, 0.28, 0.34), 0.1); glass.metallic = 0.3
	mg._box(Vector3(38.4, 3.4, 9.0), wallm, Vector3(ox - 11.4, 1.7, -16.5))
	mg._box(Vector3(5.6, 3.4, 9.0), wallm, Vector3(ox + 27.0, 1.7, -16.5))
	for b in [[-21.0, "ASKARI BANK", Color(0.05, 0.45, 0.7), Color(0.15, 0.65, 0.45)], [-3.0, "MEEZAN BANK", Color(0.42, 0.16, 0.5), Color(0.9, 0.75, 0.3)]]:
		var bx: float = ox + b[0]
		mg._box(Vector3(14.0, 2.4, 0.08), glass, Vector3(bx, 1.2, -11.98))                 # the glass shop front
		for k in 5: mg._box(Vector3(0.12, 2.4, 0.12), mg._mat(Color(0.75, 0.75, 0.78), 0.3), Vector3(bx - 7.0 + k * 3.5, 1.2, -11.95))
		mg._box(Vector3(15.0, 0.9, 0.2), mg._mat(b[2], 0.4, 0.5), Vector3(bx, 2.95, -11.9))   # the sign board
		mg._box(Vector3(15.0, 0.08, 0.22), mg._mat(b[3], 0.3, 1.5), Vector3(bx, 2.48, -11.89))
		var name := _label(b[1], 70, Vector3(bx, 2.95, -11.78), Color(1, 1, 1), 0.007, 0)
		name.outline_size = 0
		var atm := mg._box(Vector3(0.8, 1.6, 0.5), mg._mat(Color(0.25, 0.25, 0.28), 0.4), Vector3(bx + 5.6, 0.8, -11.6))
		atm.set_meta("atm", true)
		_label("ATM", 30, Vector3(bx + 5.6, 1.45, -11.33), CYAN.lightened(0.3), 0.005, 0)
		light(Vector3(bx, 3.0, -10.5), 9.0, 0.6, Color(1.0, 0.95, 0.85))
	_label("BIT & BYTES  ·  3RD, 4TH & ROOFTOP", 44, Vector3(ox + 16.0, 3.0, -11.78), Color(1, 1, 1, 0.95), 0.006, 10)
	# the footpath in front of the building, a kerb, the parking
	mg._box(Vector3(62.0, 0.1, 6.0), mg._tex_mat("concrete_tiles_02", Color(0.5, 0.48, 0.45), 0.5), Vector3(ox, 0.05, -9.0))
	var line := mg._mat(Color(0.92, 0.92, 0.9), 0.6)
	for v in vehicles():
		var holder := Node3D.new(); main.world.add_child(holder); parked.append(holder)
		if v.kind == "car":
			_car(v.p, v.paint, false, holder, v.style, v.roof)
			mg._box(Vector3(0.1, 0.012, 4.6), line, Vector3(v.p.x - 1.5, 0.012, v.p.y))
			mg._box(Vector3(0.1, 0.012, 4.6), line, Vector3(v.p.x + 1.5, 0.012, v.p.y))
		else: _bike(v.p, v.col, holder)
	# the railing at the edge of the parking, then the road: a service lane, a green median with palms
	# and yellow-and-black kerbs, and the main road (just to look at)
	var rail := mg._mat(Color(0.3, 0.3, 0.32), 0.4)
	# a gate at the east end (x +23 .. +29.5 from the middle) lets cars and bikes out onto the service road (OfficeRides.GATE)
	mg._box(Vector3(54.0, 0.08, 0.08), rail, Vector3(ox - 4.0, 0.9, 8.15))
	mg._box(Vector3(1.5, 0.08, 0.08), rail, Vector3(ox + 30.25, 0.9, 8.15))
	for k in 32:
		var px := ox - 31.0 + k * 2.0
		if px > ox + 23.0 and px < ox + 29.5: continue
		mg._box(Vector3(0.08, 0.9, 0.08), rail, Vector3(px, 0.45, 8.15))
	mg._box(Vector3(0.3, 1.1, 0.3), mg._mat(Color(0.85, 0.75, 0.1), 0.5), Vector3(ox + 22.9, 0.55, 8.15))
	for k in 6:     # the barrier arm, raised
		var arm := mg._box(Vector3(0.5, 0.1, 0.1), mg._mat([Color(0.85, 0.1, 0.1), Color(0.95, 0.95, 0.95)][k % 2], 0.5), Vector3(ox + 23.05 + k * 0.12, 1.25 + k * 0.42, 8.15))
		arm.rotation.z = 1.29
	var gate_sign := _label("SERVICE ROAD", 36, Vector3(ox + 26.2, 1.6, 8.15), Color(1.0, 0.85, 0.4), 0.006, 8)
	gate_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# the railings down the parking's sides (OfficeFloors.outer_walls)
	for sx in [-30.85, 30.85]:
		mg._box(Vector3(0.08, 0.08, 14.2), rail, Vector3(ox + sx, 0.9, 1.1))
		for k in 8: mg._box(Vector3(0.08, 0.9, 0.08), rail, Vector3(ox + sx, 0.45, -6.0 + k * 2.0))
	# the roads, houses and plazas round it are the city (OfficeCity); the plaza itself above the banks:
	_plaza_upstairs(ox)
	for k in 4:
		var lx := ox - 24.0 + k * 16.0
		mg._box(Vector3(0.14, 5.5, 0.14), rail, Vector3(lx, 2.75, 12.9))
		mg._box(Vector3(0.12, 0.12, 1.4), rail, Vector3(lx, 5.5, 12.3))
		mg._box(Vector3(0.4, 0.1, 0.6), mg._mat(Color(1.0, 0.9, 0.6), 0.3, 4.0), Vector3(lx, 5.42, 11.7))
	light(Vector3(ox - 10.0, 5.0, 2.0), 22.0, 0.7, Color(1.0, 0.9, 0.75))
	light(Vector3(ox + 14.0, 5.0, 2.0), 18.0, 0.6, Color(1.0, 0.9, 0.75))
	# where we smoke: beside the banks
	for x in [PX - 6.0, PX - 4.0, PX + 2.0]: _ashtray(Vector2(x, -7.0))
	var ps := _label("SMOKING CORNER", 40, Vector3(PX - 2.0, 2.0, -6.4), Color(0.95, 0.9, 0.8), 0.007, 10)
	ps.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# the traffic going by is the city's (OfficeTraffic), on all its roads


## The plaza over the banks: four floors of offices (ours are the 3rd and 4th) and a parapet. It uses
## the city's building shader, so in the high camera it's cut away when you're in the lobby under it.
func _plaza_upstairs(ox: float) -> void:
	var D := 5.25                                    # half its depth: z -12 .. -22.5
	var c := Vector2(ox, -12.0 - D)
	var ms := OfficeCity.Mesher.new()
	var ax := Vector2(1, 0); var fz := Vector2(0, 1)
	var col := Color(0.86, 0.84, 0.8)
	ms.box(c, ax, fz, 31.0, D, 3.4, 18.0, col, 3, 0.0)
	ms.box(c, ax, fz, 31.0, D, 18.0, 19.0, col.darkened(0.12), 0)
	ms.box(c - fz * (D + 0.05), ax, fz, 31.2, 0.2, 3.3, 3.6, Color(0.3, 0.3, 0.32), 0)      # the band over the shop signs
	ms.box(Vector2(ox - 11.4, -21.75), ax, fz, 19.2, 0.75, 0.0, 3.4, col, 3, 0.0)      # the ground floor's back, behind the banks
	ms.box(Vector2(ox + 16.0, -21.25), ax, fz, 15.0, 1.25, 0.0, 3.4, col, 3, 0.0)
	for x in [-31.0, -15.5, 0.0, 15.5, 31.0]:       # the concrete frame down the front
		ms.box(c + ax * x - fz * (D + 0.1), ax, fz, 0.35, 0.25, 3.4, 18.6, col.darkened(0.05), 0)
	ms.quad(Vector3(ox - 31.0, 3.4, c.y + D), Vector3(ox + 31.0, 3.4, c.y + D),
		Vector3(ox + 31.0, 3.4, c.y - D), Vector3(ox - 31.0, 3.4, c.y - D), Color(0.9, 0.9, 0.9))   # the lobby's ceiling, from below
	var mi := MeshInstance3D.new(); mi.mesh = ms.commit(); mi.material_override = main.city.bld_m
	main.world.add_child(mi)
	var nm := _label("MEEZAN BANK PLAZA", 160, Vector3(ox, 18.5, -12.0), Color(1, 1, 1), 0.012, 0)
	nm.outline_size = 0
	var bb := _label("BIT & BYTES", 110, Vector3(ox + 16.0, 13.0, -11.9), Color(0.55, 0.9, 1.0), 0.012, 12)
	bb.double_sided = false
	light(Vector3(ox, 6.0, -8.0), 30.0, 0.4, Color(1.0, 0.92, 0.8))


func _palm(base: Vector3) -> void:
	var trunk_m := mg._mat(Color(0.45, 0.33, 0.2), 0.9)
	var top := base
	for k in 6:     # a slightly bent trunk, in segments
		var seg := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.16 - k * 0.01; cm.bottom_radius = 0.2 - k * 0.01; cm.height = 0.8
		seg.mesh = cm; seg.material_override = trunk_m; seg.position = top + Vector3(0.05 * k, 0.4, 0)
		main.world.add_child(seg)
		top += Vector3(0.05 * k, 0.78, 0)
	var leaf := mg._mat(Color(0.2, 0.48, 0.2), 0.8)
	for k in 9:
		var a := TAU * k / 9.0
		var f := mg._box(Vector3(0.35, 0.04, 2.2), leaf, top + Vector3(cos(a) * 0.9, -0.3, sin(a) * 0.9))
		f.rotation.y = -a + PI / 2; f.rotation.x = 0.45


## A car (front towards -z) in one of CAR_STYLES: a model from tools/make_vehicles.py, its body and
## roof painted per car.
func _car(p: Vector2, col: Color, flip: bool, parent: Node3D = null, style := "sedan", roof = null) -> void:
	var root := Node3D.new(); root.position = Vector3(p.x, 0, p.y)
	if flip: root.rotation.y = PI
	(parent if parent != null else main.world).add_child(root)
	var car := _vehicle_model("car_" + (style if CAR_STYLES.has(style) else "sedan"))
	_repaint(car, {"paint": col, "roof": col if roof == null else roof})
	root.add_child(car)


## A motorbike (front towards -z), its tank and side covers in one of four colours.
func _bike(p: Vector2, col: int, parent: Node3D = null, riding := false) -> void:
	var root := Node3D.new(); root.position = Vector3(p.x, 0, p.y)
	(parent if parent != null else main.world).add_child(root)
	var cols := [Color(0.75, 0.08, 0.08), Color(0.08, 0.08, 0.09), Color(0.12, 0.28, 0.65), Color(0.85, 0.85, 0.86)]
	var b := _vehicle_model("bike")
	_repaint(b, {"paint": cols[col % cols.size()]})
	root.add_child(b)
	if riding:     # someone riding it on the road, in a helmet
		var shirts := [Color(0.3, 0.35, 0.45), Color(0.75, 0.72, 0.66), Color(0.12, 0.3, 0.2), Color(0.55, 0.15, 0.12), Color(0.85, 0.85, 0.82)]
		var helmets := [Color(0.9, 0.85, 0.2), Color(0.05, 0.05, 0.06), Color(0.8, 0.1, 0.1), Color(0.92, 0.92, 0.9)]
		var r := _vehicle_model("rider")
		_repaint(r, {"shirt": shirts[col % shirts.size()], "helmet": helmets[(col / 2 + col) % helmets.size()]})
		root.add_child(r)


static var _vehicle_scenes := {}
static var _paints := {}


func _vehicle_model(name: String) -> Node3D:
	if not _vehicle_scenes.has(name):
		_vehicle_scenes[name] = load("res://assets/vehicles/%s.glb" % name)
	return (_vehicle_scenes[name] as PackedScene).instantiate()


## Recolour the named materials ("paint", "roof") on every mesh under n; one material per colour.
func _repaint(n: Node, cols: Dictionary) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m == null or not cols.has(m.resource_name): continue
			var c: Color = cols[m.resource_name]
			var key := "%s:%s" % [m.resource_name, c.to_html()]
			if not _paints.has(key):
				var pm := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				pm.albedo_color = c
				_paints[key] = pm
			mi.set_surface_override_material(i, _paints[key])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for c in n.get_children(): _repaint(c, cols)


## A CNG auto-rickshaw with its driver (front towards -z), in one of a few liveries.
func _rickshaw(root: Node3D, col := 0) -> void:
	var liveries := [[Color(0.12, 0.5, 0.22), Color(0.95, 0.8, 0.12)], [Color(0.1, 0.42, 0.2), Color(0.92, 0.92, 0.9)],
		[Color(0.85, 0.65, 0.08), Color(0.1, 0.4, 0.2)], [Color(0.12, 0.32, 0.6), Color(0.95, 0.8, 0.12)]]
	var lv: Array = liveries[col % liveries.size()]
	var m := _vehicle_model("rickshaw")
	_repaint(m, {"paint": lv[0], "trim": lv[1]})
	root.add_child(m)
	var d := _vehicle_model("rick_driver")      # its own low-poly driver (OfficeStreet swaps in a real one up close)
	d.name = "own_driver"
	root.add_child(d)


# ---------------------------------------------------------------- smoke
func _particles(col: Color, size: float, amount: int, life: float, vel: Vector3, spread := 25.0) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount; p.lifetime = life; p.emitting = false
	var m := SphereMesh.new(); m.radius = size; m.height = size * 2.0; m.radial_segments = 8; m.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1, 1, 1, 1)
	m.material = mat
	p.mesh = m
	p.direction = vel.normalized() if vel.length() > 0.0 else Vector3.UP
	p.spread = spread
	p.initial_velocity_min = vel.length() * 0.6; p.initial_velocity_max = vel.length()
	p.gravity = Vector3(0, 0.25, 0)
	p.damping_min = 0.2; p.damping_max = 0.6
	var curve := Curve.new(); curve.add_point(Vector2(0, 0.4)); curve.add_point(Vector2(1, 1.8))
	p.scale_amount_curve = curve
	var g := Gradient.new()
	g.set_color(0, col); g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = g
	main.world.add_child(p)
	return p


## Each frame: smoke from whoever is smoking or vaping, the grill fires flicker.
func tick(dt: float, occupied: Dictionary) -> void:
	_t += dt
	for i in main.stations.size():
		var st: Dictionary = main.stations[i]
		if not (st.kind in ["smoke", "vape"]): continue
		var on: bool = occupied.has(i)
		if on and not puffs.has(i):
			var vape: bool = st.kind == "vape"
			var pf := _particles(Color(0.92, 0.92, 0.95, 0.8 if vape else 0.65), 0.17 if vape else 0.09, 40 if vape else 18, 2.6 if vape else 2.0,
				Vector3(st.face.x, 0.5, st.face.y) * (1.0 if vape else 0.6), 22.0)
			pf.position = Vector3(st.p.x + st.face.x * 0.28, 1.55, st.p.y + st.face.y * 0.28)
			pf.set_meta("phase", randf() * 3.0)
			puffs[i] = pf
		if puffs.has(i):
			var pf: CPUParticles3D = puffs[i]
			var cycle := fmod(_t + float(pf.get_meta("phase")), 3.4)
			pf.emitting = on and (always_puff or (cycle > 2.3 and cycle < 3.1))      # breathe in (hand to mouth), then breathe out a cloud
	for f in flames:
		(f.light as OmniLight3D).light_energy = float(f.base) * (0.85 + 0.15 * sin(_t * 13.0) + 0.1 * sin(_t * 7.3))
