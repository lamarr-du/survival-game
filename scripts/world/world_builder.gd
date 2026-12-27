extends Node3D
## 灰盒世界与第 1 天白天氛围构建器（Slice 1）
## 严格适配 gl_compatibility，仅使用轻量天空、方向暖光与普通深度雾效，不开启任何高开销后处理。

const Config = preload("res://scripts/core/game_config.gd")
const GatherableNodeScript = preload("res://scripts/world/gatherable_node.gd")
const DayAnimalScript = preload("res://scripts/entities/day_animal.gd")
const NightMonsterScript = preload("res://scripts/entities/night_monster.gd")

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
var _rocks_root: Node3D
var _iron_ores_root: Node3D
var _animals_root: Node3D
var _monsters_root: Node3D
var _world_environment: WorldEnvironment
var _sun_light: DirectionalLight3D
var _spawned_tree_count: int = 0
var _spawned_rock_count: int = 0
var _spawned_iron_ore_count: int = 0
var _occupied_positions: Array[Vector2] = []

var _trunk_mat: StandardMaterial3D
var _foliage_mats: Array[StandardMaterial3D] = []
var _rock_mats: Array[StandardMaterial3D] = []
var _ore_base_mat: StandardMaterial3D
var _ore_vein_mat: StandardMaterial3D
var _ore_rust_mat: StandardMaterial3D
var _regen_serial: int = 100
var _pending_night_spawns: Array[Dictionary] = []
var _is_night_spawning_active: bool = false
var _night_elapsed: float = 0.0
var _monster_serial: int = 0

var _is_endless_mode: bool = false
var _is_victory_paused: bool = false
var _tide_active: bool = false
var _tide_day: int = 0
var _tide_wave_index: int = 0
var _tide_total_waves: int = 3
var _tide_in_break: bool = false
var _tide_break_timer: float = 0.0
var _tide_wave_elapsed: float = 0.0
var _tide_stat_multiplier: float = 1.0
var _last_break_sec_sent: int = -1


func _ready() -> void:
	_occupied_positions.clear()
	_init_shared_materials()
	_build_daytime_atmosphere()
	_build_ground()
	_build_greybox_trees()
	_build_gatherable_rocks()
	_build_gatherable_iron_ores()
	_build_day_animals()
	_monsters_root = Node3D.new()
	_monsters_root.name = "NightMonsters"
	add_child(_monsters_root)

	if not EventBus.day_started.is_connected(_on_day_started):
		EventBus.day_started.connect(_on_day_started)
	if not EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.connect(_on_phase_changed)
	if not EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.connect(_on_game_over_triggered)
	if not EventBus.victory_triggered.is_connected(_on_victory_triggered):
		EventBus.victory_triggered.connect(_on_victory_triggered)
	if not EventBus.endless_mode_entered.is_connected(_on_endless_mode_entered):
		EventBus.endless_mode_entered.connect(_on_endless_mode_entered)


func _exit_tree() -> void:
	if EventBus.day_started.is_connected(_on_day_started):
		EventBus.day_started.disconnect(_on_day_started)
	if EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.disconnect(_on_phase_changed)
	if EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.disconnect(_on_game_over_triggered)
	if EventBus.victory_triggered.is_connected(_on_victory_triggered):
		EventBus.victory_triggered.disconnect(_on_victory_triggered)
	if EventBus.endless_mode_entered.is_connected(_on_endless_mode_entered):
		EventBus.endless_mode_entered.disconnect(_on_endless_mode_entered)


func _on_game_over_triggered(_reason: String) -> void:
	_stop_night_spawning()


func _on_victory_triggered(_stats_summary: Dictionary) -> void:
	_is_victory_paused = true
	_stop_night_spawning()


func _on_endless_mode_entered() -> void:
	_is_endless_mode = true
	_is_victory_paused = false


func _init_shared_materials() -> void:
	_trunk_mat = StandardMaterial3D.new()
	_trunk_mat.albedo_color = Color(0.36, 0.25, 0.16)
	_trunk_mat.roughness = 0.92

	_foliage_mats.clear()
	for col: Color in [Color(0.20, 0.42, 0.22), Color(0.24, 0.47, 0.24), Color(0.17, 0.37, 0.20)]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.roughness = 0.88
		_foliage_mats.append(mat)

	_rock_mats.clear()
	for col: Color in [Color(0.47, 0.48, 0.50), Color(0.40, 0.42, 0.44), Color(0.55, 0.54, 0.52)]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.roughness = 0.94
		_rock_mats.append(mat)

	_ore_base_mat = StandardMaterial3D.new()
	_ore_base_mat.albedo_color = Color(0.24, 0.27, 0.31)
	_ore_base_mat.metallic = 0.62
	_ore_base_mat.roughness = 0.56

	_ore_vein_mat = StandardMaterial3D.new()
	_ore_vein_mat.albedo_color = Color(0.40, 0.44, 0.50)
	_ore_vein_mat.metallic = 0.80
	_ore_vein_mat.roughness = 0.36

	_ore_rust_mat = StandardMaterial3D.new()
	_ore_rust_mat.albedo_color = Color(0.46, 0.28, 0.19)
	_ore_rust_mat.metallic = 0.38
	_ore_rust_mat.roughness = 0.78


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

		if _is_too_close_to_list(candidate, placed_positions, Config.WORLD_TREE_MIN_SPACING):
			continue

		placed_positions.append(candidate)
		_occupied_positions.append(candidate)
		var foliage_mat: StandardMaterial3D = _foliage_mats[placed_positions.size() % _foliage_mats.size()]
		var tree_node: GatherableNodeScript = _create_gatherable_tree(
			placed_positions.size(),
			Vector3(candidate.x, 0.0, candidate.y),
			rng,
			_trunk_mat,
			foliage_mat
		)
		_trees_root.add_child(tree_node)

	_spawned_tree_count = placed_positions.size()


func _create_gatherable_tree(
	index: int,
	pos: Vector3,
	rng: RandomNumberGenerator,
	trunk_mat: StandardMaterial3D,
	foliage_mat: StandardMaterial3D
) -> GatherableNodeScript:
	var tree: GatherableNodeScript = GatherableNodeScript.new()
	tree.name = "GreyboxTree_%02d" % index
	tree.position = pos
	tree.rotation.y = rng.randf_range(0.0, TAU)
	tree.configure_from_type("tree")

	var visual_root: Node3D = tree.get_visual_root()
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
	visual_root.add_child(trunk_mesh_inst)
	tree.register_visual_mesh(trunk_mesh_inst)

	var trunk_col := CollisionShape3D.new()
	trunk_col.name = "TrunkCollision"
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = maxf(trunk_bottom_r, 0.34)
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
	visual_root.add_child(lower_crown)
	tree.register_visual_mesh(lower_crown)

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
	visual_root.add_child(upper_crown)
	tree.register_visual_mesh(upper_crown)

	return tree


func _build_gatherable_rocks() -> void:
	_rocks_root = Node3D.new()
	_rocks_root.name = "GatherableRocks"
	add_child(_rocks_root)

	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED + 101

	# 优先在门前左右视野内放置 2 处碎石堆，出屋即可直观发现并试砍
	var seed_candidates: Array[Vector2] = [
		Vector2(-4.4, -7.8),
		Vector2(4.6, -9.2),
	]

	var placed_count: int = 0
	for preset: Vector2 in seed_candidates:
		if placed_count >= Config.WORLD_ROCK_COUNT:
			break
		if _is_too_close_to_list(preset, _occupied_positions, 2.8):
			continue
		placed_count += 1
		_occupied_positions.append(preset)
		var rock_node: GatherableNodeScript = _create_gatherable_rock(
			placed_count,
			Vector3(preset.x, 0.0, preset.y),
			rng,
			_rock_mats
		)
		_rocks_root.add_child(rock_node)

	var attempts: int = 0
	var max_attempts: int = 400
	while placed_count < Config.WORLD_ROCK_COUNT and attempts < max_attempts:
		attempts += 1
		var angle: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(Config.WORLD_ROCK_MIN_DIST, Config.WORLD_ROCK_MAX_DIST)
		var candidate := Vector2(cos(angle) * dist, sin(angle) * dist)

		# 避开门前紧贴道路中心线
		if candidate.y < -4.5 and candidate.y > -10.0 and absf(candidate.x) < 2.2:
			continue
		if _is_too_close_to_list(candidate, _occupied_positions, Config.WORLD_ROCK_MIN_SPACING):
			continue

		placed_count += 1
		_occupied_positions.append(candidate)
		var rock_node: GatherableNodeScript = _create_gatherable_rock(
			placed_count,
			Vector3(candidate.x, 0.0, candidate.y),
			rng,
			_rock_mats
		)
		_rocks_root.add_child(rock_node)

	_spawned_rock_count = placed_count


func _create_gatherable_rock(
	index: int,
	pos: Vector3,
	rng: RandomNumberGenerator,
	rock_mats: Array[StandardMaterial3D]
) -> GatherableNodeScript:
	var rock: GatherableNodeScript = GatherableNodeScript.new()
	rock.name = "RockPile_%02d" % index
	rock.position = pos
	rock.rotation.y = rng.randf_range(0.0, TAU)
	rock.configure_from_type("rock")

	var visual_root: Node3D = rock.get_visual_root()
	var scale_factor: float = rng.randf_range(0.92, 1.16)

	# 主碎石块（低面数棱角感灰盒石块）
	var main_inst := MeshInstance3D.new()
	main_inst.name = "MainBoulder"
	var main_mesh := SphereMesh.new()
	main_mesh.radius = 0.56 * scale_factor
	main_mesh.height = 0.82 * scale_factor
	main_mesh.radial_segments = 6
	main_mesh.rings = 3
	main_inst.mesh = main_mesh
	main_inst.material_override = rock_mats[index % rock_mats.size()]
	main_inst.position = Vector3(0.0, 0.34 * scale_factor, 0.0)
	main_inst.rotation = Vector3(0.14, rng.randf_range(0.0, TAU), -0.10)
	visual_root.add_child(main_inst)
	rock.register_visual_mesh(main_inst)

	# 周围 3 块大小错落的小碎石，组成易辨识的“碎石堆”轮廓
	var sub_offsets: Array[Vector3] = [
		Vector3(0.46, 0.20, 0.22),
		Vector3(-0.42, 0.18, 0.28),
		Vector3(0.10, 0.17, -0.45),
	]
	for sub_idx: int in range(sub_offsets.size()):
		var sub_inst := MeshInstance3D.new()
		sub_inst.name = "SubStone_%d" % sub_idx
		var sub_mesh := BoxMesh.new()
		var s: float = rng.randf_range(0.28, 0.42) * scale_factor
		sub_mesh.size = Vector3(s * 1.15, s * 0.78, s)
		sub_inst.mesh = sub_mesh
		sub_inst.material_override = rock_mats[(index + sub_idx + 1) % rock_mats.size()]
		sub_inst.position = sub_offsets[sub_idx] * scale_factor
		sub_inst.rotation = Vector3(
			rng.randf_range(-0.25, 0.25),
			rng.randf_range(0.0, TAU),
			rng.randf_range(-0.25, 0.25)
		)
		visual_root.add_child(sub_inst)
		rock.register_visual_mesh(sub_inst)

	# 宽松圆柱碰撞体，既阻挡通行又让第一人称俯视开采轻松命中
	var rock_col := CollisionShape3D.new()
	rock_col.name = "RockCollision"
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.74 * scale_factor
	cyl.height = 0.86 * scale_factor
	rock_col.shape = cyl
	rock_col.position = Vector3(0.0, 0.43 * scale_factor, 0.0)
	rock.add_child(rock_col)

	return rock


func _build_gatherable_iron_ores() -> void:
	_iron_ores_root = Node3D.new()
	_iron_ores_root.name = "GatherableIronOres"
	add_child(_iron_ores_root)

	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED + 151

	# 在外圈门前左前方预放 1 处易辨识的铁矿脉，方便玩家探索外圈时发现
	var seed_candidates: Array[Vector2] = [
		Vector2(-6.8, -15.2),
	]

	var placed_count: int = 0
	for preset: Vector2 in seed_candidates:
		if placed_count >= Config.WORLD_IRON_ORE_COUNT:
			break
		if _is_too_close_to_list(preset, _occupied_positions, 3.0):
			continue
		placed_count += 1
		_occupied_positions.append(preset)
		var ore_node: GatherableNodeScript = _create_gatherable_iron_ore(
			placed_count,
			Vector3(preset.x, 0.0, preset.y),
			rng,
			_ore_base_mat,
			_ore_vein_mat,
			_ore_rust_mat
		)
		_iron_ores_root.add_child(ore_node)

	var attempts: int = 0
	var max_attempts: int = 400
	while placed_count < Config.WORLD_IRON_ORE_COUNT and attempts < max_attempts:
		attempts += 1
		var angle: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(Config.WORLD_IRON_MIN_DIST, Config.WORLD_IRON_MAX_DIST)
		var candidate := Vector2(cos(angle) * dist, sin(angle) * dist)

		if _is_too_close_to_list(candidate, _occupied_positions, Config.WORLD_IRON_MIN_SPACING):
			continue

		placed_count += 1
		_occupied_positions.append(candidate)
		var ore_node: GatherableNodeScript = _create_gatherable_iron_ore(
			placed_count,
			Vector3(candidate.x, 0.0, candidate.y),
			rng,
			_ore_base_mat,
			_ore_vein_mat,
			_ore_rust_mat
		)
		_iron_ores_root.add_child(ore_node)

	_spawned_iron_ore_count = placed_count


func _create_gatherable_iron_ore(
	index: int,
	pos: Vector3,
	rng: RandomNumberGenerator,
	ore_base_mat: StandardMaterial3D,
	ore_vein_mat: StandardMaterial3D,
	ore_rust_mat: StandardMaterial3D
) -> GatherableNodeScript:
	var ore: GatherableNodeScript = GatherableNodeScript.new()
	ore.name = "IronOre_%02d" % index
	ore.position = pos
	ore.rotation.y = rng.randf_range(0.0, TAU)
	ore.configure_from_type("iron_ore")

	var visual_root: Node3D = ore.get_visual_root()
	var scale_factor: float = rng.randf_range(0.95, 1.18)

	# 深灰金属色多面体主矿块
	var core_inst := MeshInstance3D.new()
	core_inst.name = "IronCore"
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.60 * scale_factor
	core_mesh.height = 0.94 * scale_factor
	core_mesh.radial_segments = 5
	core_mesh.rings = 2
	core_inst.mesh = core_mesh
	core_inst.material_override = ore_base_mat
	core_inst.position = Vector3(0.0, 0.42 * scale_factor, 0.0)
	core_inst.rotation = Vector3(0.18, rng.randf_range(0.0, TAU), -0.14)
	visual_root.add_child(core_inst)
	ore.register_visual_mesh(core_inst)

	# 斜插金属矿晶棱块 + 少量铁锈色矿斑，与浅灰碎石堆一眼可辨
	var crystal_offsets: Array[Vector3] = [
		Vector3(0.36, 0.42, 0.16),
		Vector3(-0.34, 0.36, 0.24),
		Vector3(0.05, 0.56, -0.32),
	]
	for c_idx: int in range(crystal_offsets.size()):
		var vein_inst := MeshInstance3D.new()
		vein_inst.name = "IronVein_%d" % c_idx
		var vein_mesh := BoxMesh.new()
		vein_mesh.size = Vector3(0.28, 0.52, 0.24) * scale_factor
		vein_inst.mesh = vein_mesh
		vein_inst.material_override = ore_vein_mat if (c_idx % 2 == 0) else ore_rust_mat
		vein_inst.position = crystal_offsets[c_idx] * scale_factor
		vein_inst.rotation = Vector3(
			rng.randf_range(-0.55, 0.55),
			rng.randf_range(0.0, TAU),
			rng.randf_range(-0.55, 0.55)
		)
		visual_root.add_child(vein_inst)
		ore.register_visual_mesh(vein_inst)

	var ore_col := CollisionShape3D.new()
	ore_col.name = "IronOreCollision"
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.78 * scale_factor
	cyl.height = 0.98 * scale_factor
	ore_col.shape = cyl
	ore_col.position = Vector3(0.0, 0.49 * scale_factor, 0.0)
	ore.add_child(ore_col)

	return ore


func _build_day_animals() -> void:
	_animals_root = Node3D.new()
	_animals_root.name = "DayAnimals"
	add_child(_animals_root)

	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED + 202

	var animal_positions: Array[Vector2] = []
	# 优先在门前稍远处各布 1 只小白兔与 1 只小鸡，方便开局出门即可观察对比
	var rabbit_presets: Array[Vector2] = [Vector2(-2.6, -11.5)]
	var chicken_presets: Array[Vector2] = [Vector2(3.1, -12.4)]

	_spawn_animal_group(1, Config.WORLD_RABBIT_COUNT, "WhiteRabbit", rabbit_presets, animal_positions, rng)
	_spawn_animal_group(2, Config.WORLD_CHICKEN_COUNT, "Chicken", chicken_presets, animal_positions, rng)


func _spawn_animal_group(
	level: int,
	target_count: int,
	prefix: String,
	presets: Array[Vector2],
	animal_positions: Array[Vector2],
	rng: RandomNumberGenerator
) -> void:
	var spawned: int = 0

	for preset: Vector2 in presets:
		if spawned >= target_count:
			break
		if not _is_too_close_to_list(preset, _occupied_positions, 1.8):
			spawned += 1
			animal_positions.append(preset)
			var animal: DayAnimalScript = _create_day_animal(level, "%s_%02d" % [prefix, spawned], preset, rng.randi())
			_animals_root.add_child(animal)

	var attempts: int = 0
	var max_attempts: int = 300
	while spawned < target_count and attempts < max_attempts:
		attempts += 1
		var angle: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(Config.ANIMAL_SPAWN_MIN_DIST, Config.ANIMAL_SPAWN_MAX_DIST)
		var candidate := Vector2(cos(angle) * dist, sin(angle) * dist)

		if _is_too_close_to_list(candidate, _occupied_positions, 2.2):
			continue
		if _is_too_close_to_list(candidate, animal_positions, 3.2):
			continue

		spawned += 1
		animal_positions.append(candidate)
		var animal: DayAnimalScript = _create_day_animal(level, "%s_%02d" % [prefix, spawned], candidate, rng.randi())
		_animals_root.add_child(animal)


func _create_day_animal(level: int, node_name: String, pos_xz: Vector2, seed_val: int) -> DayAnimalScript:
	var animal: DayAnimalScript = DayAnimalScript.new()
	animal.name = node_name
	animal.position = Vector3(pos_xz.x, 0.05, pos_xz.y)
	animal.configure(level, seed_val)
	return animal


# ==============================================================================
# Slice 4 + Slice 5：每日 06:00 局部资源再生、普通夜间刷怪与第 7 晚/无尽三波兽潮调度
# ==============================================================================
func _process(delta: float) -> void:
	if _is_victory_paused:
		return
	if _tide_active:
		_process_beast_tide(delta)
		return
	if not _is_night_spawning_active or _pending_night_spawns.is_empty():
		return
	_night_elapsed += delta
	var remaining: Array[Dictionary] = []
	for entry: Dictionary in _pending_night_spawns:
		if _night_elapsed >= float(entry.get("delay", 0.0)):
			spawn_night_monster(
				int(entry.get("level", 1)),
				entry.get("pos", Vector2.ZERO) as Vector2,
				float(entry.get("mult", 1.0))
			)
		else:
			remaining.append(entry)
	_pending_night_spawns = remaining


func _stop_night_spawning() -> void:
	_is_night_spawning_active = false
	_pending_night_spawns.clear()
	_night_elapsed = 0.0
	if _tide_active or _tide_in_break:
		_tide_active = false
		_tide_in_break = false
		_tide_break_timer = 0.0
		_tide_wave_elapsed = 0.0
		_last_break_sec_sent = -1
		EventBus.beast_tide_break_updated.emit(0.0, 0, 0, false)


func _on_day_started(new_day: int) -> void:
	_stop_night_spawning()
	EventBus.boss_hp_changed.emit("", 0, 0, false)
	if new_day > Config.INITIAL_DAY:
		_regenerate_daily_resources(new_day)


func _on_phase_changed(day: int, new_phase: String) -> void:
	if new_phase == "night":
		if Config.is_beast_tide_day(day, _is_endless_mode):
			_start_beast_tide(day)
		else:
			_schedule_night_monster_wave(day)
	else:
		_stop_night_spawning()


func _start_beast_tide(day: int) -> void:
	_stop_night_spawning()
	_tide_active = true
	_tide_day = day
	_tide_wave_index = 0
	_tide_total_waves = Config.DAY7_BEAST_TIDE_WAVES.size()
	_tide_in_break = false
	_tide_break_timer = 0.0
	_tide_wave_elapsed = 0.0
	_tide_stat_multiplier = Config.get_endless_stat_multiplier(day)
	_last_break_sec_sent = -1
	_spawn_next_beast_tide_wave()


func _process_beast_tide(delta: float) -> void:
	if _tide_in_break:
		_tide_break_timer = maxf(0.0, _tide_break_timer - delta)
		var sec_left: int = int(ceilf(_tide_break_timer))
		if sec_left != _last_break_sec_sent and _tide_break_timer > 0.0:
			_last_break_sec_sent = sec_left
			EventBus.beast_tide_break_updated.emit(_tide_break_timer, _tide_wave_index + 1, _tide_total_waves, true)
		if _tide_break_timer <= 0.0:
			_tide_in_break = false
			_last_break_sec_sent = -1
			EventBus.beast_tide_break_updated.emit(0.0, 0, 0, false)
			_spawn_next_beast_tide_wave()
		return

	if _tide_wave_index < _tide_total_waves:
		_tide_wave_elapsed += delta
		var wave_cleared: bool = get_night_monsters().is_empty()
		if wave_cleared or _tide_wave_elapsed >= Config.BEAST_TIDE_WAVE_TIMEOUT_SEC:
			_tide_in_break = true
			_tide_break_timer = Config.BEAST_TIDE_BREAK_DURATION_SEC
			_last_break_sec_sent = int(ceilf(_tide_break_timer))
			EventBus.beast_tide_break_updated.emit(_tide_break_timer, _tide_wave_index + 1, _tide_total_waves, true)


## 供无头测试按步长推进兽潮计时与波次调度
func advance_beast_tide_seconds(seconds: float) -> void:
	var remaining: float = maxf(0.0, seconds)
	while remaining > 0.001 and _tide_active:
		var step: float = minf(1.0, remaining)
		_process_beast_tide(step)
		remaining -= step


func _spawn_next_beast_tide_wave() -> void:
	if _tide_wave_index >= _tide_total_waves:
		return
	_tide_wave_index += 1
	_tide_wave_elapsed = 0.0

	var wave_cfg: Dictionary = Config.DAY7_BEAST_TIDE_WAVES[_tide_wave_index - 1] as Dictionary
	var raw_spawns: Array = wave_cfg.get("spawns", []) as Array
	var has_boss: bool = bool(wave_cfg.get("has_boss", false))

	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED + _tide_day * 1301 + _tide_wave_index * 211 + _monster_serial * 17
	var used_angles: Array[float] = []

	# 优先确保 Boss（Lv3 狂暴野狗头领）必定生成，其余按同屏上限 8 只控制保证 4GB 独显流畅
	var boss_levels: Array[int] = []
	var normal_levels: Array[int] = []
	for lv_var: Variant in raw_spawns:
		var lv: int = int(lv_var)
		if lv >= 3:
			boss_levels.append(lv)
		else:
			normal_levels.append(lv)

	var active_monsters: Array[NightMonsterScript] = get_night_monsters()
	var current_active: int = active_monsters.size()
	var max_allowed_before_boss: int = maxi(0, Config.BEAST_TIDE_MAX_CONCURRENT_ENEMIES - boss_levels.size())
	if current_active > max_allowed_before_boss:
		var need_remove: int = current_active - max_allowed_before_boss
		for existing: NightMonsterScript in active_monsters:
			if need_remove <= 0:
				break
			if not existing.is_boss and is_instance_valid(existing):
				existing.queue_free()
				need_remove -= 1
				current_active -= 1

	for lv: int in boss_levels:
		var pos_xz: Vector2 = _pick_night_spawn_position(rng, used_angles)
		spawn_night_monster(lv, pos_xz, _tide_stat_multiplier)
		current_active += 1

	for lv: int in normal_levels:
		if current_active >= Config.BEAST_TIDE_MAX_CONCURRENT_ENEMIES:
			break
		var pos_xz: Vector2 = _pick_night_spawn_position(rng, used_angles)
		spawn_night_monster(lv, pos_xz, _tide_stat_multiplier)
		current_active += 1

	EventBus.beast_tide_wave_started.emit(_tide_day, _tide_wave_index, _tide_total_waves, has_boss)


func _schedule_night_monster_wave(day: int) -> void:
	_stop_night_spawning()
	_is_night_spawning_active = true

	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED + day * 977 + _monster_serial * 13

	# Day 1-3: 3 只 Lv1 小野狗；Day 4: 4 只 Lv1 小野狗；Day 5+: 3 只 Lv1 小野狗 + 2 只 Lv2 成年野狗
	var immediate_levels: Array[int] = []
	var delayed_levels: Array[int] = []
	if day <= 3:
		immediate_levels = [1, 1]
		delayed_levels = [1]
	elif day == 4:
		immediate_levels = [1, 1, 1]
		delayed_levels = [1]
	else:
		immediate_levels = [1, 1, 2]
		delayed_levels = [1, 2]

	var mult: float = Config.get_endless_stat_multiplier(day) if _is_endless_mode else 1.0
	var used_angles: Array[float] = []
	for lv: int in immediate_levels:
		var pos_xz: Vector2 = _pick_night_spawn_position(rng, used_angles)
		spawn_night_monster(lv, pos_xz, mult)

	var delay_cursor: float = 8.0
	for lv: int in delayed_levels:
		var pos_xz: Vector2 = _pick_night_spawn_position(rng, used_angles)
		_pending_night_spawns.append({
			"level": lv,
			"pos": pos_xz,
			"delay": delay_cursor,
			"mult": mult,
		})
		delay_cursor += 5.0


func _pick_night_spawn_position(rng: RandomNumberGenerator, used_angles: Array[float]) -> Vector2:
	var best_angle: float = rng.randf_range(0.0, TAU)
	for _attempt: int in range(16):
		var cand: float = rng.randf_range(0.0, TAU)
		var clear: bool = true
		for prev: float in used_angles:
			if absf(angle_difference(prev, cand)) < 0.55:
				clear = false
				break
		if clear:
			best_angle = cand
			break
	used_angles.append(best_angle)
	var dist: float = rng.randf_range(Config.NIGHT_MONSTER_SPAWN_MIN_DIST, Config.NIGHT_MONSTER_SPAWN_MAX_DIST)
	return Vector2(cos(best_angle) * dist, sin(best_angle) * dist)


func spawn_night_monster(level: int, pos_xz: Vector2, stat_multiplier: float = 1.0) -> NightMonsterScript:
	if _monsters_root == null:
		return null
	_monster_serial += 1
	var monster: NightMonsterScript = NightMonsterScript.new()
	var prefix: String = "WildPup" if level == 1 else ("AdultWildDog" if level == 2 else "FrenziedDogLeader")
	monster.name = "%s_%03d" % [prefix, _monster_serial]
	monster.position = Vector3(pos_xz.x, 0.08, pos_xz.y)
	monster.configure(level, Config.WORLD_LAYOUT_SEED + _monster_serial * 73, stat_multiplier)
	_monsters_root.add_child(monster)
	return monster


func is_beast_tide_active() -> bool:
	return _tide_active


func get_active_beast_tide_wave() -> int:
	return _tide_wave_index


func _regenerate_daily_resources(day_num: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED + day_num * 541

	var occupied: Array[Vector2] = _collect_active_occupied_positions()
	var safe_min_r: float = maxf(Config.ANIMAL_MIN_DIST_FROM_CENTER, 8.2)
	var regenerated_total: int = 0

	# 1. 树木局部再生（约 35% 概率补回空缺，不超过初始上限）
	var active_trees: int = _count_active_gatherables(_trees_root)
	var missing_trees: int = maxi(0, Config.WORLD_TREE_COUNT - active_trees)
	for _i: int in range(missing_trees):
		if rng.randf() > Config.DAILY_REGEN_PROBABILITY:
			continue
		var pos_xz: Vector2 = _find_regen_position(rng, maxf(safe_min_r, Config.WORLD_TREE_MIN_DIST), Config.WORLD_TREE_MAX_DIST, occupied, Config.WORLD_TREE_MIN_SPACING)
		if pos_xz != Vector2.ZERO:
			_regen_serial += 1
			occupied.append(pos_xz)
			var foliage_mat: StandardMaterial3D = _foliage_mats[_regen_serial % _foliage_mats.size()]
			var tree_node: GatherableNodeScript = _create_gatherable_tree(_regen_serial, Vector3(pos_xz.x, 0.0, pos_xz.y), rng, _trunk_mat, foliage_mat)
			_trees_root.add_child(tree_node)
			regenerated_total += 1

	# 2. 碎石堆局部再生
	var active_rocks: int = _count_active_gatherables(_rocks_root)
	var missing_rocks: int = maxi(0, Config.WORLD_ROCK_COUNT - active_rocks)
	for _i: int in range(missing_rocks):
		if rng.randf() > Config.DAILY_REGEN_PROBABILITY:
			continue
		var pos_xz: Vector2 = _find_regen_position(rng, maxf(safe_min_r, Config.WORLD_ROCK_MIN_DIST), Config.WORLD_ROCK_MAX_DIST, occupied, Config.WORLD_ROCK_MIN_SPACING)
		if pos_xz != Vector2.ZERO:
			_regen_serial += 1
			occupied.append(pos_xz)
			var rock_node: GatherableNodeScript = _create_gatherable_rock(_regen_serial, Vector3(pos_xz.x, 0.0, pos_xz.y), rng, _rock_mats)
			_rocks_root.add_child(rock_node)
			regenerated_total += 1

	# 3. 铁矿石局部再生
	var active_ores: int = _count_active_gatherables(_iron_ores_root)
	var missing_ores: int = maxi(0, Config.WORLD_IRON_ORE_COUNT - active_ores)
	for _i: int in range(missing_ores):
		if rng.randf() > Config.DAILY_REGEN_PROBABILITY:
			continue
		var pos_xz: Vector2 = _find_regen_position(rng, Config.WORLD_IRON_MIN_DIST, Config.WORLD_IRON_MAX_DIST, occupied, Config.WORLD_IRON_MIN_SPACING)
		if pos_xz != Vector2.ZERO:
			_regen_serial += 1
			occupied.append(pos_xz)
			var ore_node: GatherableNodeScript = _create_gatherable_iron_ore(_regen_serial, Vector3(pos_xz.x, 0.0, pos_xz.y), rng, _ore_base_mat, _ore_vein_mat, _ore_rust_mat)
			_iron_ores_root.add_child(ore_node)
			regenerated_total += 1

	# 4. 白天小动物局部再生（小白兔 / 小鸡）
	var rabbit_alive: int = 0
	var chicken_alive: int = 0
	for animal: DayAnimalScript in get_day_animals():
		if animal.animal_level == 1:
			rabbit_alive += 1
		elif animal.animal_level == 2:
			chicken_alive += 1

	for _i: int in range(maxi(0, Config.WORLD_RABBIT_COUNT - rabbit_alive)):
		if rng.randf() > Config.DAILY_REGEN_PROBABILITY:
			continue
		var pos_xz: Vector2 = _find_regen_position(rng, Config.ANIMAL_SPAWN_MIN_DIST, Config.ANIMAL_SPAWN_MAX_DIST, occupied, 2.4)
		if pos_xz != Vector2.ZERO:
			_regen_serial += 1
			occupied.append(pos_xz)
			_animals_root.add_child(_create_day_animal(1, "WhiteRabbit_%03d" % _regen_serial, pos_xz, rng.randi()))
			regenerated_total += 1

	for _i: int in range(maxi(0, Config.WORLD_CHICKEN_COUNT - chicken_alive)):
		if rng.randf() > Config.DAILY_REGEN_PROBABILITY:
			continue
		var pos_xz: Vector2 = _find_regen_position(rng, Config.ANIMAL_SPAWN_MIN_DIST, Config.ANIMAL_SPAWN_MAX_DIST, occupied, 2.4)
		if pos_xz != Vector2.ZERO:
			_regen_serial += 1
			occupied.append(pos_xz)
			_animals_root.add_child(_create_day_animal(2, "Chicken_%03d" % _regen_serial, pos_xz, rng.randi()))
			regenerated_total += 1

	if regenerated_total > 0:
		EventBus.toast_requested.emit("清晨林间资源与小动物已自然再生（+%d 处）" % regenerated_total, "info")


func _collect_active_occupied_positions() -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for root_node: Node3D in [_trees_root, _rocks_root, _iron_ores_root, _animals_root]:
		if root_node == null:
			continue
		for child: Node in root_node.get_children():
			if child is Node3D and not child.is_queued_for_deletion():
				var pos: Vector3 = (child as Node3D).position
				pts.append(Vector2(pos.x, pos.z))
	return pts


func _count_active_gatherables(root_node: Node3D) -> int:
	if root_node == null:
		return 0
	var count: int = 0
	for child: Node in root_node.get_children():
		if child is GatherableNodeScript and not (child as GatherableNodeScript).is_depleted() and not child.is_queued_for_deletion():
			count += 1
	return count


func _find_regen_position(
	rng: RandomNumberGenerator,
	min_dist: float,
	max_dist: float,
	occupied: Array[Vector2],
	min_spacing: float
) -> Vector2:
	for _attempt: int in range(60):
		var angle: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(min_dist, max_dist)
		var cand := Vector2(cos(angle) * dist, sin(angle) * dist)
		if cand.y < -2.0 and cand.y > -12.0 and absf(cand.x) < 2.6:
			continue
		if not _is_too_close_to_list(cand, occupied, min_spacing):
			return cand
	return Vector2.ZERO


func _is_too_close_to_list(candidate: Vector2, points: Array[Vector2], min_dist: float) -> bool:
	for existing: Vector2 in points:
		if existing.distance_to(candidate) < min_dist:
			return true
	return false


func get_tree_count() -> int:
	return _spawned_tree_count


func get_trees_root() -> Node3D:
	return _trees_root


func get_rock_count() -> int:
	return _spawned_rock_count


func get_rocks_root() -> Node3D:
	return _rocks_root


func get_iron_ore_count() -> int:
	return _spawned_iron_ore_count


func get_iron_ores_root() -> Node3D:
	return _iron_ores_root


func get_animals_root() -> Node3D:
	return _animals_root


func get_day_animals() -> Array[DayAnimalScript]:
	var result: Array[DayAnimalScript] = []
	if _animals_root == null:
		return result
	for child: Node in _animals_root.get_children():
		if child is DayAnimalScript and not (child as DayAnimalScript).is_dead():
			result.append(child as DayAnimalScript)
	return result


func get_monsters_root() -> Node3D:
	return _monsters_root


func get_night_monsters() -> Array[NightMonsterScript]:
	var result: Array[NightMonsterScript] = []
	if _monsters_root == null:
		return result
	for child: Node in _monsters_root.get_children():
		if child is NightMonsterScript and not child.is_queued_for_deletion() and not (child as NightMonsterScript).is_dead():
			result.append(child as NightMonsterScript)
	return result


func get_ground_body() -> StaticBody3D:
	return _ground_body


func get_world_environment() -> WorldEnvironment:
	return _world_environment


func get_sun_light() -> DirectionalLight3D:
	return _sun_light
