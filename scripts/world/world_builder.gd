extends Node3D
## 灰盒世界与第 1 天白天氛围构建器（Slice 1）
## 严格适配 gl_compatibility，仅使用轻量天空、方向暖光与普通深度雾效，不开启任何高开销后处理。

const Config = preload("res://scripts/core/game_config.gd")

const GROUND_SHADER_CODE: String = """
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// 2m subtle grass grid and broad tonal variation for clear walking speed cues
	vec2 tile = floor(v_world_pos.xz * 0.5);
	float checker = mod(tile.x + tile.y, 2.0);
	vec2 large_tile = floor(v_world_pos.xz * 0.125);
	float patch_var = mod(large_tile.x * 3.0 + large_tile.y * 5.0, 3.0) * 0.025;

	vec3 grass_a = vec3(0.32, 0.45, 0.25);
	vec3 grass_b = vec3(0.28, 0.41, 0.22);
	vec3 grass_col = mix(grass_a, grass_b, checker) + vec3(patch_var * 0.4, patch_var, patch_var * 0.3);

	// Compacted dirt clearing around the shelter and a short path out the north doorway
	float dist_center = length(v_world_pos.xz);
	float clearing_mask = 1.0 - smoothstep(2.4, 5.4, dist_center);
	float path_mask = (1.0 - smoothstep(0.45, 1.35, abs(v_world_pos.x)))
		* step(1.2, -v_world_pos.z)
		* (1.0 - smoothstep(1.2, 9.5, -v_world_pos.z));
	vec3 dirt_col = vec3(0.44, 0.39, 0.30);

	ALBEDO = mix(grass_col, dirt_col, clamp(clearing_mask * 0.72 + path_mask * 0.45, 0.0, 0.8));
	ROUGHNESS = 0.94;
	SPECULAR = 0.08;
}
"""

var _ground_body: StaticBody3D
var _trees_root: Node3D
var _world_environment: WorldEnvironment
var _sun_light: DirectionalLight3D
var _spawned_tree_count: int = 0


func _ready() -> void:
	_build_daytime_atmosphere()
	_build_ground()
	_build_greybox_trees()


func _build_daytime_atmosphere() -> void:
	_world_environment = WorldEnvironment.new()
	_world_environment.name = "DaytimeEnvironment"

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.40, 0.67, 0.92)
	sky_mat.sky_horizon_color = Color(0.78, 0.84, 0.87)
	sky_mat.ground_bottom_color = Color(0.33, 0.40, 0.33)
	sky_mat.ground_horizon_color = Color(0.75, 0.81, 0.84)
	sky_mat.sun_angle_max = 26.0
	sky_mat.sun_curve = 0.14
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.65
	env.ambient_light_energy = 0.58
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC

	# 轻量远景浅灰薄雾（兼容 gl_compatibility），营造空地外围神秘边界感
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.79, 0.83, 0.86)
	env.fog_light_energy = 1.0
	env.fog_depth_begin = 17.0
	env.fog_depth_end = 54.0
	env.fog_density = 0.88

	# 显式关闭高开销特效，确保 4GB 显存流畅运行
	env.volumetric_fog_enabled = false
	env.sdfgi_enabled = false
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.glow_enabled = false

	_world_environment.environment = env
	add_child(_world_environment)

	_sun_light = DirectionalLight3D.new()
	_sun_light.name = "DaytimeSun"
	_sun_light.light_color = Color(1.0, 0.95, 0.85)
	_sun_light.light_energy = 1.25
	_sun_light.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
	_sun_light.shadow_enabled = true
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun_light.directional_shadow_max_distance = 50.0
	_sun_light.shadow_bias = 0.05
	add_child(_sun_light)


func _build_ground() -> void:
	_ground_body = StaticBody3D.new()
	_ground_body.name = "Ground"
	_ground_body.collision_layer = 0
	_ground_body.collision_mask = 0
	_ground_body.set_collision_layer_value(Config.LAYER_WORLD, true)

	var col_shape := CollisionShape3D.new()
	col_shape.name = "GroundCollision"
	var box := BoxShape3D.new()
	box.size = Vector3(Config.WORLD_GROUND_SIZE, 1.0, Config.WORLD_GROUND_SIZE)
	col_shape.shape = box
	col_shape.position = Vector3(0.0, -0.5, 0.0)
	_ground_body.add_child(col_shape)

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "GroundMesh"
	var plane := PlaneMesh.new()
	plane.size = Vector2(Config.WORLD_GROUND_SIZE, Config.WORLD_GROUND_SIZE)
	mesh_instance.mesh = plane

	var shader := Shader.new()
	shader.code = GROUND_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mesh_instance.material_override = mat
	_ground_body.add_child(mesh_instance)

	add_child(_ground_body)


func _build_greybox_trees() -> void:
	_trees_root = Node3D.new()
	_trees_root.name = "GreyboxTrees"
	add_child(_trees_root)

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.36, 0.25, 0.16)
	trunk_mat.roughness = 0.92

	var foliage_mats: Array[StandardMaterial3D] = []
	var foliage_colors: Array[Color] = [
		Color(0.20, 0.42, 0.22),
		Color(0.24, 0.47, 0.24),
		Color(0.17, 0.37, 0.20),
	]
	for col: Color in foliage_colors:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.roughness = 0.88
		foliage_mats.append(mat)

	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED

	var placed_positions: Array[Vector2] = []
	var attempts: int = 0
	var max_attempts: int = 400

	while placed_positions.size() < Config.WORLD_TREE_COUNT and attempts < max_attempts:
		attempts += 1
		var angle: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(Config.WORLD_TREE_MIN_DIST, Config.WORLD_TREE_MAX_DIST)
		var candidate := Vector2(cos(angle) * dist, sin(angle) * dist)

		# 留出木屋门前（-Z 方向）开阔视野走廊，增强出屋第一印象
		if candidate.y < -2.0 and candidate.y > -16.0 and absf(candidate.x) < 3.2:
			continue

		var too_close: bool = false
		for existing: Vector2 in placed_positions:
			if existing.distance_to(candidate) < Config.WORLD_TREE_MIN_SPACING:
				too_close = true
				break
		if too_close:
			continue

		placed_positions.append(candidate)
		var foliage_mat: StandardMaterial3D = foliage_mats[placed_positions.size() % foliage_mats.size()]
		var tree_node: StaticBody3D = _create_greybox_tree(
			placed_positions.size(),
			Vector3(candidate.x, 0.0, candidate.y),
			rng,
			trunk_mat,
			foliage_mat
		)
		_trees_root.add_child(tree_node)

	_spawned_tree_count = placed_positions.size()


func _create_greybox_tree(
	index: int,
	pos: Vector3,
	rng: RandomNumberGenerator,
	trunk_mat: StandardMaterial3D,
	foliage_mat: StandardMaterial3D
) -> StaticBody3D:
	var tree := StaticBody3D.new()
	tree.name = "GreyboxTree_%02d" % index
	tree.position = pos
	tree.rotation.y = rng.randf_range(0.0, TAU)
	tree.collision_layer = 0
	tree.collision_mask = 0
	tree.set_collision_layer_value(Config.LAYER_WORLD, true)

	var trunk_height: float = rng.randf_range(2.6, 3.8)
	var trunk_bottom_r: float = rng.randf_range(0.22, 0.32)
	var trunk_top_r: float = trunk_bottom_r * 0.72

	var trunk_mesh_inst := MeshInstance3D.new()
	trunk_mesh_inst.name = "TrunkMesh"
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = trunk_top_r
	trunk_mesh.bottom_radius = trunk_bottom_r
	trunk_mesh.height = trunk_height
	trunk_mesh.radial_segments = 8
	trunk_mesh_inst.mesh = trunk_mesh
	trunk_mesh_inst.material_override = trunk_mat
	trunk_mesh_inst.position = Vector3(0.0, trunk_height * 0.5, 0.0)
	tree.add_child(trunk_mesh_inst)

	var trunk_col := CollisionShape3D.new()
	trunk_col.name = "TrunkCollision"
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = trunk_bottom_r
	cyl_shape.height = trunk_height
	trunk_col.shape = cyl_shape
	trunk_col.position = Vector3(0.0, trunk_height * 0.5, 0.0)
	tree.add_child(trunk_col)

	# 双层基础圆锥灰盒树冠，保持低面数且林间剪影自然
	var lower_crown_h: float = rng.randf_range(2.2, 3.0)
	var lower_crown_r: float = rng.randf_range(1.25, 1.75)
	var lower_crown := MeshInstance3D.new()
	lower_crown.name = "LowerCrown"
	var lower_mesh := CylinderMesh.new()
	lower_mesh.top_radius = 0.14
	lower_mesh.bottom_radius = lower_crown_r
	lower_mesh.height = lower_crown_h
	lower_mesh.radial_segments = 8
	lower_crown.mesh = lower_mesh
	lower_crown.material_override = foliage_mat
	lower_crown.position = Vector3(0.0, trunk_height + lower_crown_h * 0.25, 0.0)
	tree.add_child(lower_crown)

	var upper_crown_h: float = lower_crown_h * 0.8
	var upper_crown_r: float = lower_crown_r * 0.72
	var upper_crown := MeshInstance3D.new()
	upper_crown.name = "UpperCrown"
	var upper_mesh := CylinderMesh.new()
	upper_mesh.top_radius = 0.05
	upper_mesh.bottom_radius = upper_crown_r
	upper_mesh.height = upper_crown_h
	upper_mesh.radial_segments = 8
	upper_crown.mesh = upper_mesh
	upper_crown.material_override = foliage_mat
	upper_crown.position = Vector3(0.0, trunk_height + lower_crown_h * 0.72, 0.0)
	tree.add_child(upper_crown)

	return tree


func get_tree_count() -> int:
	return _spawned_tree_count


func get_trees_root() -> Node3D:
	return _trees_root


func get_ground_body() -> StaticBody3D:
	return _ground_body


func get_world_environment() -> WorldEnvironment:
	return _world_environment
