extends Node3D
## 庇护所动态构建与热替换管理器（Slice 1 + Slice 3）
## 支持 Lv0 破旧的小木屋 -> Lv1 普通的小木屋 -> Lv2 坚固的小木屋 -> Lv3 普通的石屋 原地热替换，
## 按等级逐级解锁：升级木牌（全等级）、可开关木门与基础工作台（Lv1）、简易火堆（Lv2）、简易储物箱（Lv3）。

const Config = preload("res://scripts/core/game_config.gd")
const InteractableScript = preload("res://scripts/world/shelter_interactable.gd")

const FLOOR_TOP_Y: float = 0.02

const P = preload("res://scripts/assets/palette_config.gd")
const G = preload("res://scripts/assets/geometry.gd")
const Flame = preload("res://scripts/assets/flame.gd")
const Cabin = preload("res://scripts/assets/cabin.gd")
var _cabin: Cabin
var _night := 0.0
var _dusk := 0.0

var current_level: int = 0
var max_durability: int = 100
var current_durability: int = 100
var defense: int = 0

var _shelter_config: Dictionary = {}
var _structure_root: Node3D
var _functional_mounts: Node3D
var _materials: Dictionary = {}
var _station_nodes: Dictionary = {}
var _station_footprints: Array[Rect2] = []
var _wall_meshes: Array[MeshInstance3D] = []
var _wall_flash_timer: float = 0.0
var _campfire_light: OmniLight3D
var _campfire_pulse_time: float = 0.0
var _is_game_over: bool = false


func _ready() -> void:
	add_to_group("shelter_manager")
	EventBus.lighting_changed.connect(_light_level)
	if DisplayServer.get_name() != "headless":
		for tier in range(1, Config.MAX_SHELTER_LEVEL + 1):
			Cabin.new().prepare(Config.get_shelter_config(tier))
	_init_shared_materials()
	build_shelter(0, null, false)
	if not EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.connect(_on_game_over_triggered)


func _exit_tree() -> void:
	if EventBus.lighting_changed.is_connected(_light_level):
		EventBus.lighting_changed.disconnect(_light_level)
	if EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.disconnect(_on_game_over_triggered)


func _on_game_over_triggered(_reason: String) -> void:
	_is_game_over = true


func _process(delta: float) -> void:
	var keep_processing: bool = false

	if _wall_flash_timer > 0.0:
		_wall_flash_timer -= delta
		if _wall_flash_timer <= 0.0:
			_set_wall_damage_flash(false)
		else:
			keep_processing = true

	if _campfire_light != null and is_instance_valid(_campfire_light):
		keep_processing = true
		_campfire_pulse_time += delta * 5.2
		var pulse: float = sin(_campfire_pulse_time) * 0.10 + sin(_campfire_pulse_time * 2.3) * 0.05
		_campfire_light.light_energy = 1.18 + pulse
	if not keep_processing:
		set_process(false)


func _light_level(night: float, dusk: float) -> void:
	_night = night
	_dusk = dusk
	_cabin.light_level(night, dusk)


func _init_shared_materials() -> void:
	var colors := {
		"wood_main": P.PLANK[0], "wood_clean": P.PLANK[1],
		"wood_dark": P.TRIM, "crate_wood": P.FLOOR_WOOD,
		"stone_trim": P.STONE[2], "iron_trim": P.IRON, "plaque_bg": P.PAPER,
	}
	for key: String in colors:
		if not G.materials.has(key):
			var mat := StandardMaterial3D.new()
			mat.albedo_color = colors[key]
			mat.roughness = 0.86
			G.materials[key] = mat
		_materials[key] = G.materials[key]


func build_shelter(level: int = 0, player: Node3D = null, emit_upgrade_signal: bool = false) -> void:
	var was_inside := player != null and can_use_indoor_station(player)

	if _structure_root != null:
		remove_child(_structure_root)
		_structure_root.queue_free()
		_structure_root = null

	_station_nodes.clear()
	_station_footprints.clear()
	_wall_meshes.clear()
	_wall_flash_timer = 0.0
	_campfire_light = null
	set_process(false)

	current_level = clampi(level, 0, Config.MAX_SHELTER_LEVEL)
	_shelter_config = Config.get_shelter_config(current_level)
	max_durability = int(_shelter_config.get("max_durability", 100))
	current_durability = max_durability
	defense = int(_shelter_config.get("defense", 0))

	_structure_root = Node3D.new()
	_structure_root.name = "ShelterStructure_Lv%d" % current_level
	add_child(_structure_root)

	_functional_mounts = Node3D.new()
	_functional_mounts.name = "FunctionalMounts"
	_structure_root.add_child(_functional_mounts)

	_build_shell(_shelter_config, current_level)

	if was_inside:
		ensure_player_inside_bounds(player)

	if emit_upgrade_signal:
		EventBus.shelter_upgraded.emit(current_level, get_shelter_status())


func can_use_indoor_station(player: Node3D) -> bool:
	if player == null:
		return false
	var p := to_local(player.global_position)
	var half_in := get_interior_size() * 0.5
	if absf(p.x) < float(_shelter_config["door_width"]) * 0.5 and p.z < -half_in + Config.PLAYER_CAPSULE_RADIUS:
		return false
	return (absf(p.x) < half_in and absf(p.z) < half_in
		and p.y >= -0.05 and p.y < float(_shelter_config["wall_height"]) - Config.PLAYER_EYE_HEIGHT)


func upgrade_to_level(new_level: int, player: Node3D = null) -> bool:
	var clamped: int = clampi(new_level, 0, Config.MAX_SHELTER_LEVEL)
	if clamped <= current_level or (player != null and not can_use_indoor_station(player)):
		return false
	build_shelter(clamped, player, true)
	return true


func sync_initial_state() -> void:
	EventBus.shelter_upgraded.emit(current_level, get_shelter_status())


# ==============================================================================
# 四级庇护所沿用相同的碰撞布局，外观按等级独立生成。
# ==============================================================================
func _build_shell(cfg: Dictionary, tier: int) -> void:
	var interior_size: float = float(cfg["interior_size"])
	var wall_height: float = float(cfg["wall_height"])
	var wall_thick: float = float(cfg["wall_thickness"])
	var door_width: float = float(cfg["door_width"])
	var door_height: float = float(cfg["door_height"])

	var half_in: float = interior_size * 0.5
	var wall_center_offset: float = half_in + wall_thick * 0.5
	var outer_span: float = interior_size + wall_thick * 2.0

	var physics_body: StaticBody3D = _create_shelter_world_body()
	var visuals_root := Node3D.new()
	visuals_root.name = "ShelterVisuals"
	_structure_root.add_child(visuals_root)

	var floor_thickness: float = 0.06 if tier == 0 else 0.08
	var floor_y: float = FLOOR_TOP_Y - floor_thickness * 0.5
	_add_box_collider(physics_body, "FloorCollision", Vector3(outer_span, floor_thickness, outer_span), Vector3(0.0, floor_y, 0.0))
	_add_box_collider(physics_body, "SouthWallCollision", Vector3(outer_span, wall_height, wall_thick), Vector3(0.0, FLOOR_TOP_Y + wall_height * 0.5, wall_center_offset))
	_add_box_collider(physics_body, "WestWallCollision", Vector3(wall_thick, wall_height, interior_size), Vector3(-wall_center_offset, FLOOR_TOP_Y + wall_height * 0.5, 0.0))
	_add_box_collider(physics_body, "EastWallCollision", Vector3(wall_thick, wall_height, interior_size), Vector3(wall_center_offset, FLOOR_TOP_Y + wall_height * 0.5, 0.0))

	var half_door: float = door_width * 0.5
	var side_wall_width: float = (outer_span - door_width) * 0.5
	var left_center_x: float = -half_door - side_wall_width * 0.5
	var right_center_x: float = half_door + side_wall_width * 0.5
	_add_box_collider(physics_body, "NorthWallLeftCollision", Vector3(side_wall_width, wall_height, wall_thick), Vector3(left_center_x, FLOOR_TOP_Y + wall_height * 0.5, -wall_center_offset))
	_add_box_collider(physics_body, "NorthWallRightCollision", Vector3(side_wall_width, wall_height, wall_thick), Vector3(right_center_x, FLOOR_TOP_Y + wall_height * 0.5, -wall_center_offset))

	var lintel_height: float = maxf(0.22, wall_height - door_height)
	var lintel_center_y: float = FLOOR_TOP_Y + door_height + lintel_height * 0.5
	_add_box_collider(physics_body, "NorthDoorLintelCollision", Vector3(door_width, lintel_height, wall_thick), Vector3(0.0, lintel_center_y, -wall_center_offset))

	# 4. 按等级绘制差异化墙面外观（Lv1 整齐木板 / Lv2 加固原木 / Lv3 浅灰石砌）
	var roof_span: float = outer_span + (0.42 if tier == 0 else 0.56)
	var roof_thickness: float = 0.16 if tier >= 2 else (0.13 if tier == 1 else 0.12)
	var roof_y: float = FLOOR_TOP_Y + wall_height + roof_thickness * 0.5
	_add_box_collider(physics_body, "RoofCollision", Vector3(roof_span, roof_thickness, roof_span), Vector3(0.0, roof_y, 0.0))

	_cabin = Cabin.new()
	_wall_meshes.append(_cabin.build(visuals_root, cfg))
	_light_level(_night, _dusk)
	if tier > 0:
		_build_operable_door(door_width, door_height, wall_center_offset, tier)
		_build_workbench(half_in, tier)
	_build_upgrade_board(half_in)
	_build_repair_pillar(half_in)

	# Lv2+：简易火堆（带轻量暖色无阴影 OmniLight3D）
	if tier >= 2:
		_build_campfire(half_in)

	# Lv3：简易储物箱（替换低级装饰木箱）；Lv1-Lv2 保留初始装饰箱
	if tier >= 3:
		_build_storage_chest(half_in)
	else:
		_build_initial_supplies_crate(physics_body, _structure_root, half_in)


func _build_upgrade_board(half_in: float) -> void:
	var board := InteractableScript.new()
	board.access_check = can_use_indoor_station
	board.name = "ShelterUpgradeBoard"
	var label_name: String = "庇护所升级牌" if current_level < Config.MAX_SHELTER_LEVEL else "庇护所信息牌"
	var verb: String = "升级" if current_level < Config.MAX_SHELTER_LEVEL else "查看"
	board.configure_station("upgrade", label_name, verb, false)
	board.position = Vector3(-half_in + 0.07, FLOOR_TOP_Y + 1.32, -0.35)

	_add_box_collider(board, "UpgradeBoardCollision", Vector3(0.18, 0.72, 0.72), Vector3(0.03, 0.0, 0.0))
	Cabin.plaque(board, current_level)
	_functional_mounts.add_child(board)
	_station_nodes["upgrade"] = board


func _build_repair_pillar(half_in: float) -> void:
	var pillar: StaticBody3D = InteractableScript.new()
	pillar.name = "ShelterRepairPillar"
	pillar.configure_station("repair", "庇护所修补柱", "修补", false)
	pillar.position = Vector3(0.0, FLOOR_TOP_Y, half_in - 0.12)

	var col_h: float = 1.65
	_add_box_collider(pillar, "RepairPillarCollision", Vector3(0.42, col_h, 0.26), Vector3(0.0, col_h * 0.5, -0.02))
	var post_mat: Material = _materials["stone_trim"] if current_level >= 3 else _materials["wood_dark"]
	_add_box_mesh(pillar, "RepairBeam", Vector3(0.24, 1.55, 0.14), Vector3(0.0, 0.775, 0.0), post_mat)
	_add_box_mesh(pillar, "RepairBraceTop", Vector3(0.32, 0.12, 0.18), Vector3(0.0, 1.38, -0.02), _materials["iron_trim"])
	_add_box_mesh(pillar, "RepairBraceMid", Vector3(0.30, 0.12, 0.18), Vector3(0.0, 0.86, -0.02), _materials["plaque_bg"])
	_add_box_mesh(pillar, "RepairBraceBase", Vector3(0.32, 0.14, 0.18), Vector3(0.0, 0.07, -0.02), _materials["iron_trim"])

	for signum: float in [-1, 1]:
		var band := _add_box_mesh_returning(pillar, "repair_mark", Vector3(0.04, 0.21, 0.025), Vector3(0, 1.162, -0.081), _materials["plaque_bg"])
		band.rotation.z = signum * PI / 4
	_functional_mounts.add_child(pillar)
	_station_nodes["repair"] = pillar


func _build_operable_door(door_width: float, door_height: float, wall_center_offset: float, tier: int) -> void:
	var hinge_pivot := Node3D.new()
	hinge_pivot.name = "ShelterDoorPivot"
	var half_door: float = door_width * 0.5
	hinge_pivot.position = Vector3(-half_door + 0.02, FLOOR_TOP_Y, -wall_center_offset)
	_functional_mounts.add_child(hinge_pivot)

	var panel_w: float = door_width - 0.05
	var panel_h: float = door_height - 0.04
	var panel_t: float = 0.09

	var door_body: StaticBody3D = InteractableScript.new()
	door_body.name = "ShelterDoor"
	door_body.configure_door(hinge_pivot, "木门", 95.0)
	door_body.position = Vector3(panel_w * 0.5, panel_h * 0.5, 0.0)
	hinge_pivot.add_child(door_body)

	_add_box_collider(door_body, "DoorCollision", Vector3(panel_w, panel_h, panel_t + 0.04), Vector3.ZERO)
	Cabin.door_leaf(door_body, panel_w, panel_h, tier)
	_station_nodes["door"] = door_body


func _build_workbench(half_in: float, tier: int) -> void:
	var bench := InteractableScript.new()
	bench.access_check = can_use_indoor_station
	bench.name = "BasicWorkbench"
	bench.configure_station("workbench", "基础工作台", "使用", true)

	var bench_w: float = 0.72
	var bench_l: float = 1.24
	var bench_h: float = 0.88
	var pos := Vector3(half_in - bench_w * 0.5 - 0.10, FLOOR_TOP_Y, -0.45)
	bench.position = pos

	_add_box_collider(bench, "WorkbenchCollision", Vector3(bench_w + 0.06, bench_h + 0.18, bench_l + 0.06), Vector3(0.0, (bench_h + 0.18) * 0.5, 0.0))
	# 桌面与下层隔板
	_add_box_mesh(bench, "TableTop", Vector3(bench_w, 0.09, bench_l), Vector3(0.0, bench_h - 0.045, 0.0), _materials["wood_clean"])
	_add_box_mesh(bench, "LowerShelf", Vector3(bench_w - 0.10, 0.05, bench_l - 0.14), Vector3(0.0, 0.26, 0.0), _materials["wood_main"])
	# 四条桌腿
	for lx: float in [-1.0, 1.0]:
		for lz: float in [-1.0, 1.0]:
			_add_box_mesh(
				bench,
				"Leg_%d_%d" % [int(lx), int(lz)],
				Vector3(0.08, bench_h - 0.08, 0.08),
				Vector3(lx * (bench_w * 0.5 - 0.07), (bench_h - 0.08) * 0.5, lz * (bench_l * 0.5 - 0.09)),
				_materials["wood_dark"]
			)
	Cabin.bench_tools(bench, bench_h, tier >= 3)
	_functional_mounts.add_child(bench)
	_station_nodes["workbench"] = bench
	_station_footprints.append(Rect2(pos.x - bench_w * 0.5 - 0.2, pos.z - bench_l * 0.5 - 0.2, bench_w + 0.4, bench_l + 0.4))


func _build_campfire(half_in: float) -> void:
	var fire := InteractableScript.new()
	fire.access_check = can_use_indoor_station
	fire.name = "SimpleCampfire"
	fire.configure_station("campfire", "简易火堆", "烤肉", true)

	var pos := Vector3(-half_in + 0.86, FLOOR_TOP_Y, half_in - 0.86)
	fire.position = pos

	_add_box_collider(fire, "CampfireCollision", Vector3(0.96, 0.62, 0.96), Vector3(0.0, 0.31, 0.0))

	if not G.meshes.has("hearth"):
		var geo := G.new()
		for i in 11:
			var a := TAU * i / 11.0
			geo.spindle(Vector3(0.39 * cos(a), 0.072, 0.39 * sin(a)), Vector3(0.23, 0.18, 0.25), P.STONE[i % 4], G.OVAL, 7, Vector3(0, -a, 0), 0.0)
		for i in 4:
			var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 1.4)
			var base := Vector3.UP * (0.055 + i * 0.031)
			geo.rod(base - dir * 0.31, base + dir * 0.31, 0.056, 0.052, P.LEATHER)
		geo.bake("hearth")
	G.mount(fire, G.meshes["hearth"], "hearth")
	Flame.add(fire, false)
	_campfire_light = OmniLight3D.new()
	_campfire_light.name = "CampfireLight"
	_campfire_light.light_color = P.LIGHT
	_campfire_light.light_energy = 1.18
	_campfire_light.omni_range = 5.6
	_campfire_light.omni_attenuation = 1.4
	_campfire_light.shadow_enabled = false
	_campfire_light.position = Vector3(0.0, 0.56, 0.0)
	fire.add_child(_campfire_light)

	_functional_mounts.add_child(fire)
	_station_nodes["campfire"] = fire
	_station_footprints.append(Rect2(pos.x - 0.68, pos.z - 0.68, 1.36, 1.36))
	set_process(true)


func _build_storage_chest(half_in: float) -> void:
	var chest := InteractableScript.new()
	chest.access_check = can_use_indoor_station
	chest.name = "SimpleStorageChest"
	chest.configure_station("storage", "简易储物箱", "查看", true)

	var chest_size := Vector3(0.84, 0.58, 0.56)
	var pos := Vector3(half_in - chest_size.x * 0.5 - 0.20, FLOOR_TOP_Y, half_in - chest_size.z * 0.5 - 0.20)
	chest.position = pos

	_add_box_collider(chest, "StorageCollision", chest_size + Vector3(0.06, 0.10, 0.06), Vector3(0.0, (chest_size.y + 0.10) * 0.5, 0.0))
	_add_box_mesh(chest, "ChestBody", chest_size, Vector3(0.0, chest_size.y * 0.5, 0.0), _materials["crate_wood"])
	_add_box_mesh(chest, "ChestLid", Vector3(chest_size.x + 0.04, 0.08, chest_size.z + 0.04), Vector3(0.0, chest_size.y + 0.02, 0.0), _materials["wood_dark"])
	_add_box_mesh(chest, "ChestBandL", Vector3(0.07, chest_size.y + 0.06, chest_size.z + 0.06), Vector3(-chest_size.x * 0.30, chest_size.y * 0.5 + 0.01, 0.0), _materials["iron_trim"])
	_add_box_mesh(chest, "ChestBandR", Vector3(0.07, chest_size.y + 0.06, chest_size.z + 0.06), Vector3(chest_size.x * 0.30, chest_size.y * 0.5 + 0.01, 0.0), _materials["iron_trim"])
	_add_box_mesh(chest, "ChestClasp", Vector3(0.11, 0.13, 0.05), Vector3(0.0, chest_size.y * 0.72, -chest_size.z * 0.5 - 0.02), _materials["iron_trim"])

	_functional_mounts.add_child(chest)
	_station_nodes["storage"] = chest
	_station_footprints.append(Rect2(pos.x - chest_size.x * 0.5 - 0.2, pos.z - chest_size.z * 0.5 - 0.2, chest_size.x + 0.4, chest_size.z + 0.4))


func _create_shelter_world_body() -> StaticBody3D:
	var physics_body := StaticBody3D.new()
	physics_body.name = "ShelterWorldBody"
	physics_body.collision_layer = 0
	physics_body.collision_mask = 0
	physics_body.set_collision_layer_value(Config.LAYER_WORLD, true)
	_structure_root.add_child(physics_body)
	return physics_body


func _build_initial_supplies_crate(
	physics_body: StaticBody3D,
	visuals_root: Node3D,
	half_in: float
) -> void:
	var crate_size := Vector3(0.62, 0.46, 0.48)
	var crate_pos := Vector3(
		half_in - crate_size.x * 0.5 - 0.14,
		FLOOR_TOP_Y + crate_size.y * 0.5,
		half_in - crate_size.z * 0.5 - 0.14
	)
	_add_box_collider(physics_body, "InitialSuppliesCrateCollision", crate_size, crate_pos)

	var crate_group := Node3D.new()
	crate_group.name = "InitialSuppliesCrate"
	crate_group.position = crate_pos
	visuals_root.add_child(crate_group)

	_add_box_mesh(crate_group, "CrateBody", crate_size, Vector3.ZERO, _materials["crate_wood"])
	_add_box_mesh(crate_group, "CrateLid", Vector3(crate_size.x + 0.03, 0.05, crate_size.z + 0.03), Vector3(0.0, crate_size.y * 0.5 - 0.015, 0.0), _materials["wood_dark"])
	_add_box_mesh(crate_group, "CrateBandLeft", Vector3(0.06, crate_size.y + 0.01, crate_size.z + 0.02), Vector3(-crate_size.x * 0.32, 0.0, 0.0), _materials["wood_dark"])
	_add_box_mesh(crate_group, "CrateBandRight", Vector3(0.06, crate_size.y + 0.01, crate_size.z + 0.02), Vector3(crate_size.x * 0.32, 0.0, 0.0), _materials["wood_dark"])
	_station_footprints.append(Rect2(crate_pos.x - crate_size.x * 0.5 - 0.18, crate_pos.z - crate_size.z * 0.5 - 0.18, crate_size.x + 0.36, crate_size.z + 0.36))


func _add_box_collider(parent: StaticBody3D, node_name: String, box_size: Vector3, pos: Vector3) -> void:
	var col := CollisionShape3D.new()
	col.name = node_name
	var shape := BoxShape3D.new()
	shape.size = box_size
	col.shape = shape
	col.position = pos
	parent.add_child(col)


func _add_box_mesh(
	parent: Node3D,
	node_name: String,
	box_size: Vector3,
	pos: Vector3,
	mat: Material
) -> void:
	_add_box_mesh_returning(parent, node_name, box_size, pos, mat)


func _add_box_mesh_returning(
	parent: Node3D,
	node_name: String,
	box_size: Vector3,
	pos: Vector3,
	mat: Material
) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = node_name
	if not G.meshes.has("unit_box"):
		var geo := G.new()
		geo.box(Vector3.ZERO, Vector3.ONE, Color.WHITE)
		geo.bake("unit_box")
	mesh_inst.mesh = G.meshes["unit_box"]
	mesh_inst.scale = box_size
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	parent.add_child(mesh_inst)
	return mesh_inst


# ==============================================================================
# Slice 4：夜间野怪攻屋破防结算、受击闪红反馈与屋内修补
# ==============================================================================
func apply_monster_attack(raw_atk: int, attacker_name: String = "") -> int:
	if _is_game_over or raw_atk <= 0 or current_durability <= 0:
		return 0
	var actual_dmg: int = maxi(0, raw_atk - defense)
	var blocked: bool = actual_dmg == 0
	var src_name: String = attacker_name if not attacker_name.is_empty() else "夜间野怪"

	if not blocked:
		current_durability = maxi(0, current_durability - actual_dmg)
		_trigger_wall_damage_flash()
		EventBus.toast_requested.emit("庇护所受击 -%d（%s）" % [actual_dmg, src_name], "danger")
	else:
		EventBus.toast_requested.emit("未破防（0 伤害）— 防御已抵挡 %s" % src_name, "heal")

	EventBus.shelter_damaged.emit(raw_atk, actual_dmg, current_durability, max_durability, blocked)
	if current_durability <= 0:
		_is_game_over = true
		EventBus.game_over_triggered.emit("庇护所已被野怪摧毁")
	return actual_dmg


func _trigger_wall_damage_flash() -> void:
	_set_wall_damage_flash(true)
	_wall_flash_timer = 0.18
	set_process(true)


func _set_wall_damage_flash(enabled: bool) -> void:
	var overlay: Material = _get_damage_flash_material() if enabled else null
	for mesh_inst: MeshInstance3D in _wall_meshes:
		if is_instance_valid(mesh_inst):
			mesh_inst.material_overlay = overlay


static func _get_damage_flash_material() -> StandardMaterial3D:
	return G.flash("wall_hit", P.WALL_HIT)


func get_repair_spec() -> Dictionary:
	if current_level >= 3:
		return {
			"item_id": "stone",
			"item_name": Config.get_item_name("stone"),
			"cost": Config.SHELTER_REPAIR_STONE_COST,
			"restore": Config.SHELTER_REPAIR_STONE_RESTORE,
		}
	return {
		"item_id": "wood",
		"item_name": Config.get_item_name("wood"),
		"cost": Config.SHELTER_REPAIR_WOOD_COST,
		"restore": Config.SHELTER_REPAIR_WOOD_RESTORE,
	}


func needs_repair() -> bool:
	return current_durability < max_durability and current_durability > 0


func try_repair_once(stats: Node, emit_missing_toast: bool = true) -> bool:
	if _is_game_over or stats == null or not needs_repair():
		return false
	var spec: Dictionary = get_repair_spec()
	var item_id: String = String(spec["item_id"])
	var item_name: String = String(spec["item_name"])
	var cost: int = int(spec["cost"])
	var restore: int = int(spec["restore"])

	if int(stats.get_item_count(item_id)) < cost:
		if emit_missing_toast:
			EventBus.toast_requested.emit("缺少%s，无法修补庇护所" % item_name, "warn")
		return false

	if not bool(stats.consume_items({item_id: cost})):
		return false

	var before_hp: int = current_durability
	current_durability = mini(max_durability, current_durability + restore)
	var repaired_amount: int = current_durability - before_hp
	EventBus.shelter_repaired.emit(repaired_amount, current_durability, max_durability)
	EventBus.toast_requested.emit(
		"修补庇护所 +%d（消耗 %d %s，耐久 %d/%d）" % [repaired_amount, cost, item_name, current_durability, max_durability],
		"heal"
	)
	return true


func is_point_inside_interior(world_pos: Vector3) -> bool:
	var half_in: float = get_interior_size() * 0.5 + 0.12
	return absf(world_pos.x - global_position.x) <= half_in and absf(world_pos.z - global_position.z) <= half_in


func get_outer_half_extent() -> float:
	var wall_thick: float = float(_shelter_config.get("wall_thickness", 0.16))
	return get_interior_size() * 0.5 + wall_thick


## 将玩家坐标约束在当前庇护所室内安全空位，避开墙体与全部功能台包络
func ensure_player_inside_bounds(player: Node3D) -> void:
	if player == null:
		return
	var safe_half: float = maxf(0.55, get_interior_size() * 0.5 - Config.PLAYER_CAPSULE_RADIUS - 0.25)
	var p: Vector3 = player.global_position
	p.x = clampf(p.x, -safe_half, safe_half)
	p.z = clampf(p.z, -safe_half, safe_half)
	p.y = maxf(p.y, FLOOR_TOP_Y + 0.04)

	var p2 := Vector2(p.x, p.z)
	var overlaps_station: bool = false
	for rect: Rect2 in _station_footprints:
		if rect.has_point(p2):
			overlaps_station = true
			break

	if overlaps_station:
		# 室内正中区域始终保持畅通，安全平移回空位
		p.x = 0.0
		p.z = 0.15
		p.y = FLOOR_TOP_Y + 0.04

	player.global_position = p


func get_current_level() -> int:
	return current_level


func get_shelter_name() -> String:
	return String(_shelter_config.get("name", "破旧的小木屋"))


func get_interior_size() -> float:
	return float(_shelter_config.get("interior_size", 3.0))


func get_max_durability() -> int:
	return max_durability


func get_current_durability() -> int:
	return current_durability


func get_defense() -> int:
	return defense


func get_shield_radius() -> float:
	return float(_shelter_config.get("shield_radius", Config.SHIELD_RADIUS))


func get_shelter_status() -> Dictionary:
	return {
		"level": current_level,
		"name": get_shelter_name(),
		"interior_size": get_interior_size(),
		"max_durability": max_durability,
		"current_durability": current_durability,
		"defense": defense,
		"shield_radius": get_shield_radius(),
		"unlock_feature": String(_shelter_config.get("unlock_feature", "")),
	}


func get_spawn_position() -> Vector3:
	return Vector3(0.0, FLOOR_TOP_Y + 0.03, 0.0)


func get_structure_root() -> Node3D:
	return _structure_root


func get_station_node(station_type: String) -> Node3D:
	var node: Variant = _station_nodes.get(station_type, null)
	if node != null and is_instance_valid(node):
		return node as Node3D
	return null


func has_station(station_type: String) -> bool:
	return get_station_node(station_type) != null


func get_campfire_light() -> OmniLight3D:
	return _campfire_light
