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
static func light(world: Node3D, background: Color) -> Array:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = background
	var sky_m := ProceduralSkyMaterial.new()
	sky_m.sky_top_color = Color(0.62, 0.7, 0.86)
	sky_m.sky_horizon_color = Color(0.86, 0.84, 0.82)
	sky_m.ground_horizon_color = Color(0.55, 0.5, 0.47)
	sky_m.ground_bottom_color = Color(0.28, 0.25, 0.24)
	var sky := Sky.new(); sky.sky_material = sky_m
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.glow_enabled = true; env.glow_intensity = 0.25; env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.2
	env.adjustment_enabled = true; env.adjustment_contrast = 1.06; env.adjustment_saturation = 1.04
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-58), deg_to_rad(28), 0)
	sun.light_color = Color(1.0, 0.95, 0.88); sun.light_energy = 1.15
	sun.shadow_enabled = true; sun.shadow_blur = 1.6; sun.shadow_opacity = 0.85
	sun.directional_shadow_max_distance = 40
	world.add_child(sun)
	return [we, sun]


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


static func _quad(parent: Node3D, size: Vector2, pos: Vector3, yaw: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = size
	mi.mesh = pm; mi.material_override = m
	mi.position = pos; mi.rotation.y = yaw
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
