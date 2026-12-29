class_name OfficeLook
extends RefCounted
## The office's lighting and the small touches that make it read as a real place, all cheap enough
## for the web build (GL Compatibility: no SSAO or baked lighting there, so contact shadows are faked):
##
## - light: a sky-coloured ambient (bright from above, darker from the sides, so shapes read) instead of
##   one flat colour, a warmer sun with soft shadows, filmic AgX tone mapping and gentler glow.
## - contact shadows: a soft dark patch under every piece of furniture and along the foot of every wall,
##   where light can't reach in a real room. Without them things look pasted onto the floor.
## - walls: clean painted plaster (the photo texture's dirt left out, only its surface kept).

## Realistic furniture (Poly Haven, CC0) in place of the matching Kenney pieces. Each is fitted to the
## piece's footprint without stretching.
## Seat height above a plain chair's for the swapped-in sofas and armchairs (metres).
## Swapped models that face the other way from the blocks they replace.
const FURNITURE_YAW := {}
const SEAT_LIFT := {"loungeSofa": 0.12, "loungeSofaLong": 0.12, "loungeDesignSofa": 0.12, "loungeChair": 0.08, "loungeChairRelax": 0.08}
const FURNITURE := {
	"pottedPlant": "potted_plant_04",
	"chair": "painted_wooden_chair_01", "loungeChair": "modern_arm_chair_01", "loungeChairRelax": "modern_arm_chair_01",
	"chairDesk": "mid_century_lounge_chair",
	"loungeSofa": "sofa_02", "loungeSofaLong": "sofa_02", "loungeDesignSofa": "sofa_02",
	"tableRound": "round_wooden_table_01",
	"tableCoffee": "modern_coffee_table_01", "tableCoffeeSquare": "modern_coffee_table_01",
	"desk": "metal_office_desk",
	"bookcaseOpen": "wooden_display_shelves_01", "bookcaseOpenLow": "wooden_display_shelves_01",
}

const WALL_PAINT := Color(0.93, 0.91, 0.88)


## The world environment and the sun. Returns [WorldEnvironment, DirectionalLight3D].
## The sky is a real one (a Poly Haven HDRI): seen outdoors, and everywhere it gives the ambient light
## and the reflections their colour, so shadows are tinted blue by the sky and lit sides warm by the sun.
const SKY_HDRI := "res://assets/polyhaven/sky/kloofendal_48d_partly_cloudy_puresky_2k.hdr"

static func light(world: Node3D, background: Color) -> Array:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = background
	var sky := Sky.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load(SKY_HDRI)
	pano.energy_multiplier = 1.0
	sky.sky_material = pano
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.sky_rotation = Vector3(0, deg_to_rad(SKY_YAW), 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.glow_enabled = true; env.glow_intensity = 0.3; env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.fog_mode = Environment.FOG_MODE_DEPTH; env.fog_light_color = Color(0.78, 0.82, 0.88)     # used on the ground level (the city): the haze takes the sky's colour
	env.fog_depth_begin = 160.0; env.fog_depth_end = 560.0; env.fog_density = 1.0; env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.6           # far things take the sky's colour behind them
	env.fog_sun_scatter = 0.25                 # and the haze glows warmer toward the sun
	env.adjustment_enabled = true; env.adjustment_contrast = 1.08; env.adjustment_saturation = 1.05
	we.environment = env
	world.add_child(we)
	# the sun: from the side and lower down (late morning), so faces and walls get light on one side
	# and shade on the other instead of flat light from straight above; warm, against the blue sky fill
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(SUN_YAW), 0)
	sun.light_color = Color(1.0, 0.9, 0.78); sun.light_energy = 1.35
	sun.shadow_enabled = true; sun.shadow_blur = 1.2; sun.shadow_opacity = 0.9
	sun.shadow_bias = 0.08; sun.shadow_normal_bias = 3.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.25
	sun.directional_shadow_max_distance = 45
	sun.directional_shadow_fade_start = 0.85
	world.add_child(sun)
	return [we, sun]


## Where the sun stands (degrees round from north) and the sky turned to put its bright side there.
const SUN_YAW := 35.0
const SKY_YAW := 45.0


## Clean painted walls: the plaster's surface bumps, none of its stains.
static func wall_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = WALL_PAINT
	m.roughness = 0.92
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/grey_plaster_nor_gl_1k.jpg")
	m.normal_scale = 0.35
	m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3.ONE * 0.5
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## The ceiling (first person). Real ceilings are lit by light bouncing off the floor and walls, which
## the web renderer can't work out, so it glows a little of its own colour instead of going dark grey.
static func ceiling_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.89, 0.87)
	m.roughness = 0.95
	m.emission_enabled = true; m.emission = Color(0.92, 0.9, 0.86); m.emission_energy_multiplier = 0.5
	return m


## Recessed light panels in a grid across the ceiling (first person), one draw call. `walls`: Rect2s on
## the x/z map; a panel that would cross one is left out.
static func light_panels(parent: Node3D, area: Rect2, y: float, walls: Array, step := 3.0) -> void:
	var spots: Array = []
	var z := area.position.y + step / 2.0
	while z < area.end.y:
		var x := area.position.x + step / 2.0
		while x < area.end.x:
			var free := true
			for w in walls:
				if (w as Rect2).grow(0.45).has_point(Vector2(x, z)): free = false; break
			if free: spots.append(Vector3(x, y, z))
			x += step
		z += step
	if spots.is_empty(): return
	var quad := BoxMesh.new(); quad.size = Vector3(0.6, 0.02, 1.2)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true; m.emission = Color(1.0, 0.98, 0.94); m.emission_energy_multiplier = 1.6
	quad.material = m
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad; mm.instance_count = spots.size()
	for i in spots.size(): mm.set_instance_transform(i, Transform3D(Basis(), spots[i]))
	var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)


## A skirting board along the foot of every wall (both sides), all in one mesh: the dark line where
## wall meets floor that every real room has.
static func skirting(parent: Node3D, walls: Array) -> void:
	if walls.is_empty(): return
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const H := 0.09
	const OUT := 0.012
	for w in walls:
		var r: Rect2 = (w as Rect2).grow(OUT)
		_box_into(st, Vector3(r.get_center().x, H / 2.0, r.get_center().y), Vector3(r.size.x, H, r.size.y))
	st.generate_normals()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.32, 0.3, 0.29); m.roughness = 0.55
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## The four sides of a box (no top or bottom) into a SurfaceTool, flat shaded.
static func _box_into(st: SurfaceTool, c: Vector3, s: Vector3) -> void:
	var h := s / 2.0
	var faces := [
		[Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)],      # +z
		[Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z)],  # -z
		[Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z)],      # +x
		[Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z)],  # -x
		[Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z)],      # top
	]
	for f in faces:
		for i in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(c + (f[i] as Vector3))


static var _blob_mat: ShaderMaterial
static var _edge_mat: ShaderMaterial

## Soft shadow quads. The blob is dark over a rounded box in the middle and fades out round it
## (the furniture stands over the dark part); the edge fades from the wall (u = 0) outwards.
const BLOB := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform float strength = 0.55;
void fragment() {
	vec2 q = max(abs(UV - 0.5) - vec2(0.3), vec2(0.0));
	float d = clamp(length(q) / 0.2, 0.0, 1.0);
	ALBEDO = vec3(0.05, 0.045, 0.06);
	ALPHA = strength * pow(1.0 - d, 1.8);
}"""
const EDGE := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform float strength = 0.5;
void fragment() {
	ALBEDO = vec3(0.05, 0.045, 0.06);
	ALPHA = strength * pow(1.0 - UV.x, 2.4);
}"""


static func _shader_mat(code: String) -> ShaderMaterial:
	var sh := Shader.new(); sh.code = code
	var m := ShaderMaterial.new(); m.shader = sh
	m.render_priority = -1
	return m


static func _mats() -> void:
	if _blob_mat != null: return
	_blob_mat = _shader_mat(BLOB)
	_edge_mat = _shader_mat(EDGE)


static func _quad(parent: Node3D, size: Vector2, pos: Vector3, yaw: float, m: Material, down := false) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = size
	mi.mesh = pm; mi.material_override = m
	mi.position = pos; mi.rotation.y = yaw
	if down: mi.rotation.z = PI; mi.rotation.y = -yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## A soft shadow along both sides of every wall (walls: Rect2s on the x/z map, at floor level).
static func wall_shadows(parent: Node3D, walls: Array, y := 0.03) -> void:
	_mats()
	print("LOOK wall shadows: ", walls.size())
	const W := 0.55
	for w in walls:
		var r: Rect2 = w
		var c := r.get_center()
		if r.size.x < r.size.y:      # runs north-south: shadows to the west and east
			_quad(parent, Vector2(W, r.size.y), Vector3(r.position.x - W / 2.0, y, c.y), PI, _edge_mat)
			_quad(parent, Vector2(W, r.size.y), Vector3(r.end.x + W / 2.0, y, c.y), 0.0, _edge_mat)
		else:                         # runs east-west: shadows to the north and south
			_quad(parent, Vector2(W, r.size.x), Vector3(c.x, y, r.position.y - W / 2.0), PI / 2.0, _edge_mat)
			_quad(parent, Vector2(W, r.size.x), Vector3(c.x, y, r.end.y + W / 2.0), -PI / 2.0, _edge_mat)


## The same soft shadow along the top of every wall, on the ceiling (first person): light doesn't
## reach into the corner where wall meets ceiling (what SSAO would find; the web renderer has none).
static func ceiling_shadows(parent: Node3D, walls: Array, y: float) -> void:
	_mats()
	const W := 0.7
	for w in walls:
		var r: Rect2 = w
		var c := r.get_center()
		if r.size.x < r.size.y:
			_quad(parent, Vector2(W, r.size.y), Vector3(r.position.x - W / 2.0, y, c.y), PI, _edge_mat, true)
			_quad(parent, Vector2(W, r.size.y), Vector3(r.end.x + W / 2.0, y, c.y), 0.0, _edge_mat, true)
		else:
			_quad(parent, Vector2(W, r.size.x), Vector3(c.x, y, r.position.y - W / 2.0), PI / 2.0, _edge_mat, true)
			_quad(parent, Vector2(W, r.size.x), Vector3(c.x, y, r.end.y + W / 2.0), -PI / 2.0, _edge_mat, true)


## Hard floors polished: tiles and laminate catch the sky and the lights (carpet and concrete stay dull).
## (Reflection probes would show the room in them, but the web renderer ignores them.)
static func polish_floors(cache: Dictionary) -> void:
	for k in cache:
		var m: StandardMaterial3D = cache[k]
		if String(k).begins_with("floor_tiles"): m.roughness = 0.32
		elif String(k).begins_with("laminate"): m.roughness = 0.5


## Dust in the air (first person): a few dozen motes drifting slowly round you, catching the light.
static func dust(cam: Camera3D) -> void:
	var p := CPUParticles3D.new()
	p.amount = 60; p.lifetime = 9.0; p.preprocess = 9.0
	p.local_coords = false              # left where they are as you walk through them
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; p.emission_box_extents = Vector3(3.0, 1.2, 3.0)
	p.position = Vector3(0, -0.3, -2.5)
	p.direction = Vector3(0, 1, 0); p.spread = 180.0
	p.initial_velocity_min = 0.01; p.initial_velocity_max = 0.04
	p.gravity = Vector3(0, -0.004, 0)
	p.scale_amount_min = 0.6; p.scale_amount_max = 1.4
	var q := QuadMesh.new(); q.size = Vector2(0.008, 0.008)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.97, 0.9, 0.35)
	q.material = m
	p.mesh = q
	p.color_ramp = Gradient.new()
	p.color_ramp.set_color(0, Color(1, 1, 1, 0)); p.color_ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp.add_point(0.2, Color(1, 1, 1, 1)); p.color_ramp.add_point(0.8, Color(1, 1, 1, 1))
	p.name = "Dust"
	p.visible = false                   # first person only (office_main shows it)
	cam.add_child(p)


## A soft shadow under everything standing on the floor: each direct child of `root` (a piece of
## furniture, a desk, a plant) whose meshes reach the floor and stand at least knee high.
static func furniture_shadows(root: Node3D, skip: Array, y := 0.03) -> void:
	_mats()
	var holder := Node3D.new(); holder.name = "ContactShadows"
	for n in root.get_children():
		if not (n is Node3D) or n in skip: continue
		var box := _bounds(n as Node3D)
		if box.size == Vector3.ZERO: continue
		if box.position.y > 0.12 or box.size.y < 0.3: continue        # not on the floor, or flat (rugs, floors)
		if box.size.x > 7.0 or box.size.z > 7.0: continue                # floors, big room shells
		if box.size.x < 0.5 and box.size.z > 2.0 or box.size.z < 0.5 and box.size.x > 2.0: continue   # walls: done separately
		var c := box.get_center()
		var s := Vector2(box.size.x * 1.15 + 0.6, box.size.z * 1.15 + 0.6)
		_quad(holder, s, Vector3(c.x, y, c.z), 0.0, _blob_mat)
	root.add_child(holder)
	print("LOOK furniture shadows: ", holder.get_child_count())


static func _bounds(n: Node3D) -> AABB:
	var box := AABB(); var first := true
	var meshes: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D: meshes.append(n)
	for mi in meshes:
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.visible: continue
		var bb: AABB = m.global_transform * m.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	return box


## Something held in the hand: built in a frame where +X runs along the fingers, +Y is the back
## of the hand and Z is across the palm (office_main.gd turns it to fit the hand bone).
static func hand_prop(kind: String) -> Node3D:
	var root := Node3D.new()
	var part := func(mesh: Mesh, col: Color, pos: Vector3, rot := Vector3.ZERO, glow := 0.0) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var m := StandardMaterial3D.new()
		m.albedo_color = col; m.roughness = 0.6
		if glow > 0.0:
			m.emission_enabled = true; m.emission = col; m.emission_energy_multiplier = glow
		mi.material_override = m
		mi.position = pos; mi.rotation = rot
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var tube := func(r: float, h: float) -> CylinderMesh:
		var c := CylinderMesh.new()
		c.top_radius = r; c.bottom_radius = r; c.height = h; c.radial_segments = 10; c.rings = 1
		return c
	var across := Vector3(PI / 2, 0, 0)     # a cylinder along Z
	match kind:
		"smoke":     # between the first two fingers, the lit end away from the palm
			part.call(tube.call(0.0042, 0.026), Color(0.85, 0.55, 0.25), Vector3(0.075, -0.004, 0.0), across)
			part.call(tube.call(0.0042, 0.05), Color(0.96, 0.95, 0.92), Vector3(0.075, -0.004, -0.038), across)
			part.call(tube.call(0.0044, 0.006), Color(1.0, 0.35, 0.08), Vector3(0.075, -0.004, -0.066), across, 3.0)
		"vape":      # a slim pen in the fist
			part.call(tube.call(0.007, 0.1), Color(0.12, 0.13, 0.16), Vector3(0.06, -0.02, -0.02), across)
			part.call(tube.call(0.0072, 0.012), Color(0.3, 0.75, 1.0), Vector3(0.06, -0.02, -0.065), across, 2.0)
			part.call(tube.call(0.004, 0.014), Color(0.85, 0.85, 0.88), Vector3(0.06, -0.02, -0.078), across)
		"tea":       # a small cup, upright when the hand is raised
			var cup := CylinderMesh.new()
			cup.top_radius = 0.035; cup.bottom_radius = 0.027; cup.height = 0.075; cup.radial_segments = 14
			part.call(cup, Color(0.95, 0.95, 0.93), Vector3(0.07, -0.035, -0.02))
			part.call(tube.call(0.031, 0.004), Color(0.55, 0.32, 0.16), Vector3(0.07, 0.0, -0.02))
		"mic":       # a handheld mic in the fist, its head up when the hand is raised to the mouth
			part.call(tube.call(0.016, 0.17), Color(0.08, 0.08, 0.09), Vector3(0.06, 0.02, -0.02))
			var head := SphereMesh.new(); head.radius = 0.032; head.height = 0.064
			part.call(head, Color(0.55, 0.56, 0.6), Vector3(0.06, 0.12, -0.02))
		"jug":       # a steel water jug hanging from the hand
			var jug := CylinderMesh.new(); jug.top_radius = 0.06; jug.bottom_radius = 0.075; jug.height = 0.22; jug.radial_segments = 14
			part.call(jug, Color(0.8, 0.82, 0.85), Vector3(0.17, -0.02, -0.02), Vector3(0, 0, PI / 2))
	return root
