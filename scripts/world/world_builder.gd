extends Node3D
## 林地、资源、生物和初始天光构建器
## 严格适配 gl_compatibility，仅使用轻量天空、方向暖光与普通深度雾效，不开启任何高开销后处理。

const Config = preload("res://scripts/core/game_config.gd")
const GatherableNodeScript = preload("res://scripts/world/gatherable_node.gd")
const DayAnimalScript = preload("res://scripts/entities/day_animal.gd")
const NightMonsterScript = preload("res://scripts/entities/night_monster.gd")

const Spring = preload("res://scripts/world/spring.gd")
const Landscape = preload("res://scripts/assets/landscape.gd")
const G = preload("res://scripts/assets/geometry.gd")

var restoring := false
var discoveries: Dictionary = {}
var landmarks := Landscape.Sites.new()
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

var _last_forest_hour := -1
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
	_build_daytime_atmosphere()
	_build_ground()
	var spring := Spring.new()
	spring.name = "Spring"
	spring.position = Vector3(1.6, 0, -7.2)
	add_child(spring)
	_build_trees()
	_build_gatherable_rocks()
	_build_gatherable_iron_ores()
	_build_day_animals()
	if not restoring:
		populate_outer_forest()
	EventBus.time_updated.connect(_on_forest_time)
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
	if EventBus.time_updated.is_connected(_on_forest_time):
		EventBus.time_updated.disconnect(_on_forest_time)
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


func _build_daytime_atmosphere() -> void:
	_world_environment = WorldEnvironment.new()
	_world_environment.name = "DaytimeEnvironment"

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.3
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.1
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_sky_affect = 0.06
	env.fog_depth_curve = 1.1
	_world_environment.environment = env
	add_child(_world_environment)

	_sun_light = DirectionalLight3D.new()
	_sun_light.name = "DaytimeSun"
	_sun_light.shadow_enabled = true
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun_light.directional_shadow_max_distance = 31.0
	_sun_light.shadow_bias = 0.05
	add_child(_sun_light)


func _build_ground() -> void:
	_ground_body = StaticBody3D.new()
	_ground_body.name = "Ground"
	_ground_body.collision_layer = 0
	_ground_body.collision_mask = 0
	_ground_body.set_collision_layer_value(Config.LAYER_WORLD, true)

	Landscape.ground(_ground_body)
	Landscape.crags(_ground_body)
	Landscape.River.build(_ground_body)
	add_child(landmarks)
	landmarks.build(Landscape)
	for side in 4:
		var wall := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(Config.WORLD_GROUND_SIZE, 256, 2)
		wall.shape = box
		wall.rotation.y = side * PI * 0.5
		wall.position = wall.basis.z * (Config.FOREST_LIMIT + 1.0)
		_ground_body.add_child(wall)
	add_child(_ground_body)
	if DisplayServer.get_name() != "headless":
		Landscape.dress(self)


func _build_trees() -> void:
	_trees_root = Node3D.new()
	_trees_root.name = "Pines"
	add_child(_trees_root)
	if restoring:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED

	var placed_positions: Array[Vector2] = []
	var attempts: int = 0
	var max_attempts: int = 400

	while placed_positions.size() < Config.NEAR_WORLD_TREE_COUNT and attempts < max_attempts:
		attempts += 1
		var angle: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(Config.WORLD_TREE_MIN_DIST, Config.WORLD_TREE_MAX_DIST)
		var candidate := Vector2(cos(angle) * dist, sin(angle) * dist)

		# 留出木屋门前（-Z 方向）开阔视野走廊，增强出屋第一印象
		if not Landscape.can_place(candidate):
			continue

		if _is_too_close_to_list(candidate, placed_positions, Config.WORLD_TREE_MIN_SPACING):
			continue

		placed_positions.append(candidate)
		_occupied_positions.append(candidate)
		var tree_node: GatherableNodeScript = _create_gatherable_tree(
			placed_positions.size(),
			Vector3(candidate.x, 0.0, candidate.y),
			rng
		)
		_trees_root.add_child(tree_node)

	_spawned_tree_count = placed_positions.size()


func _create_gatherable_tree(
	index: int,
	pos: Vector3,
	rng: RandomNumberGenerator
) -> GatherableNodeScript:
	var tree: GatherableNodeScript = GatherableNodeScript.new()
	tree.name = "Pine_%02d" % index
	tree.position = pos + Vector3.UP * Landscape.altitude(pos.x, pos.z)
	tree.set_meta("layout_state", rng.state)
	tree.rotation.y = rng.randf_range(0.0, TAU)
	tree.configure_from_type("tree")

	var visual_root: Node3D = tree.get_visual_root()
	var trunk_height: float = rng.randf_range(2.6, 3.8)
	var trunk_bottom_r: float = rng.randf_range(0.22, 0.32)
	var trunk_col := CollisionShape3D.new()
	trunk_col.name = "TrunkCollision"
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = maxf(trunk_bottom_r, 0.34)
	cyl_shape.height = trunk_height
	trunk_col.shape = cyl_shape
	trunk_col.position = Vector3(0.0, trunk_height * 0.5, 0.0)
	tree.add_child(trunk_col)

	# Preserve the layout RNG stream, including the old crown dimensions.
	var height := rng.randf_range(2.2, 3.0)
	var radius := rng.randf_range(1.25, 1.75)
	var model := G.mount(visual_root, Landscape.pine(index % 4, false, Landscape.Regions.region(Vector2(pos.x, pos.z)) == Landscape.Regions.SNOW), "pine")
	model.scale = Vector3(radius / 1.5, (trunk_height + height) / 5.2, radius / 1.5)
	tree.register_visual_mesh(model)
	return tree


func _build_gatherable_rocks() -> void:
	_rocks_root = Node3D.new()
	_rocks_root.name = "GatherableRocks"
	add_child(_rocks_root)
	if restoring:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED + 101

	# 优先在门前左右视野内放置 2 处碎石堆，出屋即可直观发现并试砍
	var seed_candidates: Array[Vector2] = [
		Vector2(-4.4, -7.8),
		Vector2(4.6, -9.2),
	]

	var placed_count: int = 0
	for preset: Vector2 in seed_candidates:
		if placed_count >= Config.NEAR_WORLD_ROCK_COUNT:
			break
		if _is_too_close_to_list(preset, _occupied_positions, 2.8):
			continue
		placed_count += 1
		_occupied_positions.append(preset)
		var rock_node: GatherableNodeScript = _create_gatherable_rock(
			placed_count,
			Vector3(preset.x, 0.0, preset.y),
			rng
		)
		_rocks_root.add_child(rock_node)

	var attempts: int = 0
	var max_attempts: int = 400
	while placed_count < Config.NEAR_WORLD_ROCK_COUNT and attempts < max_attempts:
		attempts += 1
		var angle: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(Config.WORLD_ROCK_MIN_DIST, Config.WORLD_ROCK_MAX_DIST)
		var candidate := Vector2(cos(angle) * dist, sin(angle) * dist)

		# 避开门前紧贴道路中心线
		if not Landscape.can_place(candidate):
			continue
		if _is_too_close_to_list(candidate, _occupied_positions, Config.WORLD_ROCK_MIN_SPACING):
			continue

		placed_count += 1
		_occupied_positions.append(candidate)
		var rock_node: GatherableNodeScript = _create_gatherable_rock(
			placed_count,
			Vector3(candidate.x, 0.0, candidate.y),
			rng
		)
		_rocks_root.add_child(rock_node)

	_spawned_rock_count = placed_count


func _create_gatherable_rock(
	index: int,
	pos: Vector3,
	rng: RandomNumberGenerator
) -> GatherableNodeScript:
	var rock: GatherableNodeScript = GatherableNodeScript.new()
	rock.name = "RockPile_%02d" % index
	rock.position = pos + Vector3.UP * Landscape.altitude(pos.x, pos.z)
	rock.set_meta("layout_state", rng.state)
	rock.rotation.y = rng.randf_range(0.0, TAU)
	rock.configure_from_type("rock")

	var visual_root: Node3D = rock.get_visual_root()
	var scale_factor: float = rng.randf_range(0.92, 1.16)

	# Keep layout and daily respawn seeds independent of new mesh detail.
	for i in 13:
		rng.randf()
	visual_root.scale = Vector3.ONE * scale_factor
	rock.register_visual_mesh(G.mount(visual_root, Landscape.stones(false, index % 3), "boulders"))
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
	if restoring:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED + 151

	# 在外圈门前左前方预放 1 处易辨识的铁矿脉，方便玩家探索外圈时发现
	var seed_candidates: Array[Vector2] = [
		Vector2(-6.8, -15.2),
	]

	var placed_count: int = 0
	for preset: Vector2 in seed_candidates:
		if placed_count >= Config.NEAR_WORLD_IRON_ORE_COUNT:
			break
		if _is_too_close_to_list(preset, _occupied_positions, 3.0):
			continue
		placed_count += 1
		_occupied_positions.append(preset)
		var ore_node: GatherableNodeScript = _create_gatherable_iron_ore(
			placed_count,
			Vector3(preset.x, 0.0, preset.y),
			rng
		)
		_iron_ores_root.add_child(ore_node)

	var attempts: int = 0
	var max_attempts: int = 400
	while placed_count < Config.NEAR_WORLD_IRON_ORE_COUNT and attempts < max_attempts:
		attempts += 1
		var angle: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(Config.WORLD_IRON_MIN_DIST, Config.WORLD_IRON_MAX_DIST)
		var candidate := Vector2(cos(angle) * dist, sin(angle) * dist)

		if not Landscape.can_place(candidate):
			continue
		if _is_too_close_to_list(candidate, _occupied_positions, Config.WORLD_IRON_MIN_SPACING):
			continue

		placed_count += 1
		_occupied_positions.append(candidate)
		var ore_node: GatherableNodeScript = _create_gatherable_iron_ore(
			placed_count,
			Vector3(candidate.x, 0.0, candidate.y),
			rng
		)
		_iron_ores_root.add_child(ore_node)

	_spawned_iron_ore_count = placed_count


func _create_gatherable_iron_ore(
	index: int,
	pos: Vector3,
	rng: RandomNumberGenerator
) -> GatherableNodeScript:
	var ore: GatherableNodeScript = GatherableNodeScript.new()
	ore.name = "IronOre_%02d" % index
	ore.position = pos + Vector3.UP * Landscape.altitude(pos.x, pos.z)
	ore.set_meta("layout_state", rng.state)
	ore.rotation.y = rng.randf_range(0.0, TAU)
	ore.configure_from_type("iron_ore")

	var visual_root: Node3D = ore.get_visual_root()
	var scale_factor: float = rng.randf_range(0.95, 1.18)

	# 深灰金属色多面体主矿块
	# Keep layout and daily respawn seeds independent of new mesh detail.
	for i in 10:
		rng.randf()
	visual_root.scale = Vector3.ONE * scale_factor
	ore.register_visual_mesh(G.mount(visual_root, Landscape.stones(true, index % 3), "boulders"))
	ore.register_visual_mesh(G.mount(visual_root, Landscape.stones(true, index % 3, true), "ore_seams"))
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
	if restoring:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED + 202

	var animal_positions: Array[Vector2] = []
	# 优先在门前稍远处各布 1 只小白兔与 1 只小鸡，方便开局出门即可观察对比
	var rabbit_presets: Array[Vector2] = [Vector2(-2.6, -11.5)]
	var chicken_presets: Array[Vector2] = [Vector2(3.1, -12.4)]

	_spawn_animal_group(1, Config.NEAR_WORLD_RABBIT_COUNT, "WhiteRabbit", rabbit_presets, animal_positions, rng)
	_spawn_animal_group(2, Config.NEAR_WORLD_CHICKEN_COUNT, "Chicken", chicken_presets, animal_positions, rng)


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
	animal.position = Vector3(pos_xz.x, Landscape.altitude(pos_xz.x, pos_xz.y) + 0.05, pos_xz.y)
	if node_name.begins_with("Wild_"):
		animal.habitat = pos_xz
	animal.configure(level, seed_val)
	return animal


# ==============================================================================
# Slice 4 + Slice 5：每日三次局部资源再生、普通夜间刷怪与第 7 晚/无尽三波兽潮调度
# ==============================================================================
func _process(delta: float) -> void:
	if _is_victory_paused:
		return
	if _tide_active:
		_process_beast_tide(delta)
		return
	if not _is_night_spawning_active:
		return
	var previous := int(_night_elapsed / Config.NIGHT_PACK_INTERVAL)
	_night_elapsed += delta
	var interval := int(_night_elapsed / Config.NIGHT_PACK_INTERVAL)
	if interval > previous and _night_elapsed < Config.NIGHT_DURATION_SEC - 5.0:
		_spawn_patrol(interval)
	if _pending_night_spawns.is_empty():
		return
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


func _is_player_remote() -> bool:
	var parent := get_parent()
	if parent == null or not ("player" in parent) or parent.player == null:
		return false
	var p: Vector3 = parent.player.position
	return Vector2(p.x, p.z).length() > Config.REMOTE_CAMP_DIST


func _spawn_patrol(interval: int) -> void:
	if _is_player_remote():
		return
	var day: int = get_parent().day_night_cycle.current_day
	var cap := 5 if day <= 3 else (6 if day == 4 else 7)
	var active := get_night_monsters()
	var count := mini(2, cap - active.size())
	if count <= 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED + day * 991 + interval * 43
	var angles: Array[float] = []
	var occupied := _collect_active_occupied_positions()
	var player: Node3D = get_parent().player
	var player_pos := Vector2(player.position.x, player.position.z)
	for monster: NightMonsterScript in active:
		occupied.append(Vector2(monster.position.x, monster.position.z))
	var mult := Config.get_endless_stat_multiplier(day) if _is_endless_mode else 1.0
	for i in count:
		for attempt in 16:
			var pos := _pick_night_spawn_position(rng, angles)
			if pos.distance_to(player_pos) < 10.0 or _is_too_close_to_list(pos, occupied, 1.6):
				continue
			var level := 2 if day >= 5 and i == 1 and interval % 2 == 0 else 1
			spawn_night_monster(level, pos, mult)
			occupied.append(pos)
			break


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
		_replenish(new_day, 6, Config.DAWN_REGEN_RATIO)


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

	# 保留开场节奏，后续巡猎队按在场数量补充。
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
		if _is_player_remote():
			delayed_levels = [1]
		else:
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
	monster.position = Vector3(pos_xz.x, Landscape.altitude(pos_xz.x, pos_xz.y) + 0.08, pos_xz.y)
	monster.configure(level, Config.WORLD_LAYOUT_SEED + _monster_serial * 73, stat_multiplier)
	_monsters_root.add_child(monster)
	return monster


func is_beast_tide_active() -> bool:
	return _tide_active


func get_active_beast_tide_wave() -> int:
	return _tide_wave_index


func _on_forest_time(day: int, hour: float, phase: String) -> void:
	# 首次同步只记录时间，避免读档重复补给。
	var stamp := day * 24 + int(hour)
	if phase == "day" and _last_forest_hour >= day * 24:
		for target: int in [10, 14]:
			if _last_forest_hour < day * 24 + target and hour >= target:
				_replenish(day, target, Config.DAY_REGEN_RATIO)
	_last_forest_hour = stamp


func populate_outer_forest() -> void:
	# 新开局按外圈配额布置，内圈保留独立的首日资源。
	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED + 701
	for ore: Vector2 in Landscape.Sites.ORES:
		_regen_serial += 1
		_iron_ores_root.add_child(_create_gatherable_iron_ore(_regen_serial, Vector3(ore.x, 0, ore.y), rng))
	_replenish(0, 0, 1.0, true)
	_spawned_tree_count = _trees_root.get_child_count()
	_spawned_rock_count = _rocks_root.get_child_count()
	_spawned_iron_ore_count = _iron_ores_root.get_child_count()


func _replenish(day: int, hour: int, ratio: float, outer_only := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = Config.WORLD_LAYOUT_SEED + day * 541 + hour * 97
	var occupied := _collect_active_occupied_positions()
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var player_xz := Vector2.INF
	if player != null:
		player_xz = Vector2(player.position.x, player.position.z)
	var rabbits := 0
	var wild := [0, 0]
	var animals := get_day_animals()
	for animal: DayAnimalScript in animals:
		if animal.habitat != Vector2.ZERO:
			wild[animal.animal_level - 1] += 1
		elif animal.animal_level == 1:
			rabbits += 1
	var missing := [
		Config.WORLD_TREE_COUNT - _count_active_gatherables(_trees_root),
		Config.WORLD_ROCK_COUNT - _count_active_gatherables(_rocks_root),
		Config.WORLD_IRON_ORE_COUNT - _count_active_gatherables(_iron_ores_root),
		Config.WORLD_RABBIT_COUNT - rabbits,
		Config.WORLD_CHICKEN_COUNT - (animals.size() - rabbits - wild[0] - wild[1]),
	]
	var spacing := [Config.WORLD_TREE_MIN_SPACING, Config.WORLD_ROCK_MIN_SPACING,
		Config.WORLD_IRON_MIN_SPACING, 2.4, 2.4]
	var min_radius := [Config.WORLD_TREE_MIN_DIST, Config.WORLD_ROCK_MIN_DIST,
		Config.WORLD_IRON_MIN_DIST, Config.ANIMAL_SPAWN_MIN_DIST, Config.ANIMAL_SPAWN_MIN_DIST]
	var added := 0
	for kind in missing.size():
		for i in ceili(missing[kind] * ratio):
			var spot := _find_regen_position(rng, min_radius[kind], occupied, spacing[kind],
				player_xz, outer_only, kind, _belt(kind, i, outer_only, rng))
			if spot == Vector2.ZERO:
				continue
			occupied.append(spot)
			_regen_serial += 1
			var pos := Vector3(spot.x, 0, spot.y)
			match kind:
				0: _trees_root.add_child(_create_gatherable_tree(_regen_serial, pos, rng))
				1: _rocks_root.add_child(_create_gatherable_rock(_regen_serial, pos, rng))
				2: _iron_ores_root.add_child(_create_gatherable_iron_ore(_regen_serial, pos, rng))
				3, 4:
					var prefix := "WhiteRabbit" if kind == 3 else "Chicken"
					_animals_root.add_child(_create_day_animal(kind - 2, "%s_%03d" % [prefix, _regen_serial], spot, rng.randi()))
			added += 1
	for i in 2:
		for j in ceili((4 - wild[i]) * ratio):
			var center := Vector2(0, -241) if i == 0 else Vector2(156, 228)
			for attempt in 60:
				var spot := center + Vector2(rng.randf_range(-37, 37), rng.randf_range(-15, 15))
				if not Landscape.can_place(spot) or spot.distance_to(player_xz) < 8 or _is_too_close_to_list(spot, occupied, 3):
					continue
				occupied.append(spot)
				_regen_serial += 1
				_animals_root.add_child(_create_day_animal(i + 1, "Wild_%d" % _regen_serial, spot, rng.randi()))
				added += 1
				break
	if added > 0 and not outer_only:
		EventBus.toast_requested.emit("林间资源与小动物已补充（+%d 处）" % added, "info")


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


# 初次布置保留中圈配额，后续补给也有机会落在每个距离带。
func _belt(kind: int, index: int, initial: bool, rng: RandomNumberGenerator) -> int:
	if kind >= 3:
		return 0
	if initial:
		if index < [360, 100, 60][kind]:
			return 1
		return 2 if index < [650, 240, 140][kind] else 0
	var roll := rng.randf()
	return 0 if roll < 0.45 else (1 if roll < 0.78 else 2)


func _find_regen_position(rng: RandomNumberGenerator, min_dist: float, occupied: Array[Vector2],
		spacing: float, player: Vector2, outer_only: bool, kind: int, belt: int) -> Vector2:
	var animal := kind >= 3
	var distant := belt > 0
	var limit := Config.FOREST_LIMIT - 4.0 if belt == 2 else 314.0
	for attempt in 100:
		# 给近郊保留补给机会，避免扩图后几天内屋旁资源被采空。
		var radius := limit if distant else 186.0
		if not distant and not outer_only and rng.randf() < 0.25:
			radius = 31.0
		elif animal and rng.randf() < 0.5:
			radius = 74.0
		var cand := Vector2(rng.randf_range(-radius, radius), rng.randf_range(-radius, radius))
		if distant:
			if belt == 2 and maxf(absf(cand.x), absf(cand.y)) < 320:
				continue
			var zone := Landscape.Regions.region(cand)
			if zone == Landscape.Regions.HOME:
				continue
			if kind == 0 and (zone == Landscape.Regions.SAND or (zone != Landscape.Regions.WOODS and rng.randf() > 0.10)):
				continue
			if kind == 2 and zone != Landscape.Regions.SNOW and zone != Landscape.Regions.SAND:
				continue
		if cand.length() < min_dist or cand.distance_squared_to(player) < 64.0:
			continue
		if outer_only and cand.length() < 37.0:
			continue
		if animal and cand.length() > Config.ANIMAL_MAX_DIST_FROM_CENTER:
			continue
		if not Landscape.can_place(cand):
			continue
		if not _is_too_close_to_list(cand, occupied, spacing):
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
