class_name OfficeDoors
extends RefCounted
## Real doors in every closed room's doorway (the 3.2 m gaps MafiaSim._wall_side leaves): a pair of
## leaves on hinges (Jolt physics), pushed open by whoever walks into them and swung shut again by a
## door closer. The room's name is on them, in place of the sign floating over its wall.
##
## The office's walking still uses its own 2D map (MafiaSim): doorways stay open there, so a door
## never traps anyone; people's bodies (kinematic capsules) push the leaves out of the way as they go.
## Doors are local to each browser: everyone sees their own doors swing.

const GAP := 3.2           # the doorway (MafiaSim._wall_side)
const H := 2.1             # door height in first person
const LOW := 1.3           # from above the walls stop at 1.35 m: the doors too
const THICK := 0.045
const OPEN_DEG := 95.0
const CLOSER := 14.0       # the door closer's spring (N m per radian)
const DAMP := 9.0          # and its damping
const GLASS_ROOMS := ["board", "conf", "booths"]
const SKIP := ["lobby3", "lobby5", "lobby0"]     # lift lobbies stay open to the hall

var main: Node
var mg: Node
var font: Font
var leaves: Array = []      # DoorLeaf
var visuals: Array = []     # [Node3D, Label3D...] per leaf, squashed in the high view
var rooms_with_doors := {}
var pushers := {}           # person id (-1: you) -> AnimatableBody3D
var _wood: StandardMaterial3D
var _glass: StandardMaterial3D
var _steel: StandardMaterial3D
var _frame: StandardMaterial3D


## A door leaf: a rigid body whose origin is its hinge, locked so it can only turn round the vertical
## there, with a closer that pulls it back shut and stops at OPEN_DEG either way.
class DoorLeaf extends RigidBody3D:
	var closed_basis: Basis
	var locked := false
	var level := 0
	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		if locked:
			state.angular_velocity = Vector3.ZERO
			state.transform.basis = closed_basis
			return
		var now := state.transform.basis.x
		var was := closed_basis.x
		var angle := atan2(was.cross(now).y, was.dot(now))
		var w := state.angular_velocity.y
		var lim := deg_to_rad(OPEN_DEG)
		if absf(angle) > lim and signf(w) == signf(angle):     # the stop: it won't swing past it
			state.angular_velocity = Vector3(0, -w * 0.2, 0)
		state.apply_torque(Vector3(0, -CLOSER * angle - DAMP * w, 0))


func _materials() -> void:
	_wood = StandardMaterial3D.new()
	_wood.albedo_texture = load("res://assets/textures/laminate_floor_02_diff_1k.jpg")
	_wood.albedo_color = Color(0.62, 0.42, 0.28); _wood.roughness = 0.45
	_wood.uv1_triplanar = true; _wood.uv1_scale = Vector3(0.22, 0.06, 0.22)     # one plank's grain over the leaf, no seams
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = Color(0.75, 0.85, 0.9, 0.28); _glass.roughness = 0.05; _glass.metallic = 0.2
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_steel = StandardMaterial3D.new()
	_steel.albedo_color = Color(0.78, 0.79, 0.8); _steel.metallic = 0.85; _steel.roughness = 0.28
	_frame = StandardMaterial3D.new()
	_frame.albedo_color = Color(0.93, 0.92, 0.9); _frame.roughness = 0.6


## Doors for every closed room (not the washrooms, which have their own walls, or the lift lobbies).
func build(rooms: Array, names: Dictionary, fpp_shell: Node3D) -> void:
	_materials()
	var done := {}
	for rm in rooms:
		if rm.get("open", false) or rm.get("wash", false) or String(rm.id) in SKIP: continue
		var r: Array = rm.r
		var d := String(rm.get("doors", ""))
		var x0 := float(r[0]); var z0 := float(r[1]); var x1 := float(r[2]); var z1 := float(r[3])
		var sides := {"n": [Vector2((x0 + x1) / 2.0, z0), true], "s": [Vector2((x0 + x1) / 2.0, z1), true],
			"w": [Vector2(x0, (z0 + z1) / 2.0), false], "e": [Vector2(x1, (z0 + z1) / 2.0), false]}
		for k in sides:
			if not (k in d): continue
			var c: Vector2 = sides[k][0]
			var key := Vector2i(roundi(c.x * 10.0), roundi(c.y * 10.0))
			if done.has(key): continue      # two rooms sharing a doorway get one pair of doors
			done[key] = true
			var level := OfficeFloors.level_of(c.x)
			_door(c, bool(sides[k][1]), String(names.get(rm.id, String(rm.id).to_upper())), rm.id in GLASS_ROOMS, level, fpp_shell)
			rooms_with_doors[rm.id] = true


## A pair of leaves across a doorway centred at c; `across_x`: the wall runs along x.
func _door(c: Vector2, across_x: bool, title: String, glass: bool, level: int, fpp_shell: Node3D) -> void:
	var along := Vector3(1, 0, 0) if across_x else Vector3(0, 0, 1)
	var w := GAP / 2.0 - 0.03
	# the frame: a post each side, the head above (first person only: from above the walls are low)
	for s in [-1.0, 1.0]:
		var post: MeshInstance3D = mg._box(Vector3(0.09, H + 0.08, 0.46) if across_x else Vector3(0.46, H + 0.08, 0.09), _frame,
			Vector3(c.x, (H + 0.08) / 2.0, c.y) + along * s * (GAP / 2.0 + 0.02))
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var head: MeshInstance3D = mg._box(Vector3(GAP + 0.2, 0.12, 0.46) if across_x else Vector3(0.46, 0.12, GAP + 0.2), _frame,
		Vector3(c.x, H + 0.06, c.y), fpp_shell)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in [-1.0, 1.0]:
		var hinge: Vector3 = Vector3(c.x, 0.0, c.y) + along * float(s) * (GAP / 2.0 - 0.01)
		var leaf := DoorLeaf.new()
		leaf.mass = 22.0; leaf.gravity_scale = 0.0
		leaf.angular_damp = 1.5; leaf.linear_damp = 4.0
		leaf.can_sleep = true; leaf.level = level
		leaf.custom_integrator = false
		leaf.collision_layer = 2; leaf.collision_mask = 4         # pushed by people (layer 4), nothing else
		var basis := Basis.IDENTITY if across_x else Basis(Vector3.UP, -PI / 2.0)     # local x runs along the doorway
		leaf.transform = Transform3D(basis, hinge + Vector3(0, H / 2.0, 0))           # the body's origin is the hinge
		leaf.closed_basis = basis
		leaf.axis_lock_linear_x = true; leaf.axis_lock_linear_y = true; leaf.axis_lock_linear_z = true
		leaf.axis_lock_angular_x = true; leaf.axis_lock_angular_z = true             # it only turns round the hinge
		leaf.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		leaf.center_of_mass = Vector3(-float(s) * w / 2.0, 0, 0)
		var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(w, H, THICK * 2.0)
		cs.shape = bs; cs.position = Vector3(-float(s) * w / 2.0, 0, 0); leaf.add_child(cs)
		var vis := Node3D.new(); leaf.add_child(vis)
		var slab_at := Node3D.new(); slab_at.position = Vector3(-float(s) * w / 2.0, 0, 0); vis.add_child(slab_at)
		_leaf_look(slab_at, w, glass, s, title)
		main.world.add_child(leaf)
		leaves.append(leaf)
		visuals.append(vis)


## What a leaf looks like: wood (or glass in a frame), a steel push plate and bar on both faces, the
## room's name at eye height. Built in the leaf's frame: x along it, z through it.
func _leaf_look(vis: Node3D, w: float, glass: bool, side: float, title: String) -> void:
	var slab := MeshInstance3D.new(); var bm := BoxMesh.new()
	if glass:
		bm.size = Vector3(w - 0.12, H - 0.16, THICK * 0.5); slab.mesh = bm; slab.material_override = _glass
		for e in [[Vector3(w, 0.08, THICK), Vector3(0, H / 2.0 - 0.04, 0)], [Vector3(w, 0.08, THICK), Vector3(0, -H / 2.0 + 0.04, 0)],
				[Vector3(0.06, H, THICK), Vector3(w / 2.0 - 0.03, 0, 0)], [Vector3(0.06, H, THICK), Vector3(-w / 2.0 + 0.03, 0, 0)]]:
			var f := MeshInstance3D.new(); var fm := BoxMesh.new(); fm.size = e[0]; f.mesh = fm; f.material_override = _steel
			f.position = e[1]; vis.add_child(f)
	else:
		bm.size = Vector3(w, H, THICK); slab.mesh = bm; slab.material_override = _wood
	vis.add_child(slab)
	var free_edge := -side * (w / 2.0 - 0.16)        # the edge away from the hinge: the push bar is there
	for face in [-1.0, 1.0]:
		var plate := MeshInstance3D.new(); var pm := BoxMesh.new(); pm.size = Vector3(0.12, 0.32, 0.006)
		plate.mesh = pm; plate.material_override = _steel
		plate.position = Vector3(free_edge, 0.05, face * (THICK / 2.0 + 0.004)); vis.add_child(plate)
		var bar := MeshInstance3D.new(); var cm := CylinderMesh.new()
		cm.top_radius = 0.012; cm.bottom_radius = 0.012; cm.height = 0.5; cm.radial_segments = 8
		bar.mesh = cm; bar.material_override = _steel
		bar.position = Vector3(free_edge, -0.05, face * (THICK / 2.0 + 0.05)); vis.add_child(bar)
		var l := Label3D.new()
		l.text = title; l.font = font; l.font_size = 48; l.pixel_size = 0.0028
		l.modulate = Color(0.12, 0.1, 0.14) if not glass else Color(0.95, 0.95, 0.97)
		l.outline_size = 0 if not glass else 8; l.outline_modulate = Color(0.1, 0.1, 0.12)
		l.width = (w - 0.2) / l.pixel_size; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.position = Vector3(0, 0.5, face * (THICK / 2.0 + 0.003))
		if face < 0: l.rotation.y = PI
		l.double_sided = false
		vis.add_child(l)
	for mi in vis.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## First person: full-height doors. From above: as low as the walls, so the rooms stay in view.
func set_view(fpp: bool) -> void:
	var k := 1.0 if fpp else LOW / H
	for v in visuals:
		(v as Node3D).scale = Vector3(1, k, 1)
		(v as Node3D).position = Vector3(0, -(H - H * k) / 2.0, 0)


## Each frame: people's bodies where they stand (they push the doors), doors locked while the CEO is
## in a meeting, only your level's doors awake.
func tick(people_at: Dictionary, level: int, ceo_locked: bool) -> void:
	for id in people_at.keys():
		var p: Vector3 = people_at[id]
		if not pushers.has(id):
			var b := AnimatableBody3D.new()
			b.sync_to_physics = true
			b.collision_layer = 4; b.collision_mask = 0
			var cs := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.4; cap.height = 1.7
			cs.shape = cap; cs.position = Vector3(0, 0.85, 0); b.add_child(cs)
			main.world.add_child(b)
			b.global_position = p
			pushers[id] = b
		var body: AnimatableBody3D = pushers[id]
		if body.global_position.distance_to(p) > 3.0:     # a jump (lift, another level): don't sweep through doors
			body.sync_to_physics = false; body.global_position = p; body.sync_to_physics = true
		else:
			body.global_position = p
	for id in pushers.keys():
		if not people_at.has(id):
			(pushers[id] as Node).queue_free(); pushers.erase(id)
	for leaf in leaves:
		var l: DoorLeaf = leaf
		var mode := Node.PROCESS_MODE_INHERIT if l.level == level else Node.PROCESS_MODE_DISABLED     # off: out of the physics
		if l.process_mode != mode: l.process_mode = mode
		l.locked = ceo_locked and absf(l.global_position.x - 120.0) < 3.0 and l.global_position.z < -10.0 and l.global_position.z > -12.0
