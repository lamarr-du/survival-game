extends Node3D
## 庇护所动态构建与热替换管理器（Slice 1 + Slice 3）
## 支持 Lv0 破旧的小木屋 -> Lv1 普通的小木屋 -> Lv2 坚固的小木屋 -> Lv3 普通的石屋 原地热替换，
## 按等级逐级解锁：升级木牌（全等级）、可开关木门与基础工作台（Lv1）、简易火堆（Lv2）、简易储物箱（Lv3）。

const Config = preload("res://scripts/core/game_config.gd")
const InteractableScript = preload("res://scripts/world/shelter_interactable.gd")

const FLOOR_TOP_Y: float = 0.02

static var _shared_damage_flash_mat: StandardMaterial3D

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
var _campfire_flames: Array[MeshInstance3D] = []
var _campfire_pulse_time: float = 0.0
var _is_game_over: bool = false


func _ready() -> void:
	add_to_group("shelter_manager")
	_init_shared_materials()
	build_shelter(0, null, false)
	if not EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.connect(_on_game_over_triggered)


func _exit_tree() -> void:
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
		for idx: int in range(_campfire_flames.size()):
			var flame: MeshInstance3D = _campfire_flames[idx]
			if is_instance_valid(flame):
				var phase: float = _campfire_pulse_time * 1.4 + float(idx) * 1.3
				flame.scale = Vector3(1.0 + sin(phase) * 0.08, 1.0 + cos(phase * 1.3) * 0.14, 1.0 + sin(phase) * 0.08)

	if not keep_processing:
		set_process(false)


func _init_shared_materials() -> void:
	_materials["wood_main"] = _make_mat(Color(0.45, 0.33, 0.21), 0.92)
	_materials["wood_weathered"] = _make_mat(Color(0.38, 0.28, 0.19), 0.95)
	_materials["wood_clean"] = _make_mat(Color(0.53, 0.39, 0.24), 0.88)
	_materials["wood_log"] = _make_mat(Color(0.39, 0.27, 0.16), 0.92)
	_materials["wood_dark"] = _make_mat(Color(0.28, 0.20, 0.13), 0.94)
	_materials["wood_floor"] = _make_mat(Color(0.41, 0.31, 0.20), 0.90)
	_materials["crate_wood"] = _make_mat(Color(0.54, 0.40, 0.24), 0.88)
	_materials["door_wood"] = _make_mat(Color(0.48, 0.34, 0.20), 0.88)
	_materials["stone_wall_a"] = _make_mat(Color(0.58, 0.60, 0.62), 0.94)
	_materials["stone_wall_b"] = _make_mat(Color(0.50, 0.52, 0.55), 0.95)
	_materials["stone_trim"] = _make_mat(Color(0.42, 0.44, 0.47), 0.94)
	_materials["stone_floor"] = _make_mat(Color(0.46, 0.48, 0.50), 0.92)
	_materials["roof_slate"] = _make_mat(Color(0.32, 0.35, 0.39), 0.90)
	_materials["iron_trim"] = _make_mat(Color(0.26, 0.28, 0.31), 0.55, 0.65)
	_materials["plaque_bg"] = _make_mat(Color(0.66, 0.53, 0.35), 0.86)
	_materials["charred_wood"] = _make_mat(Color(0.18, 0.13, 0.10), 0.96)

	var flame_outer := StandardMaterial3D.new()
	flame_outer.albedo_color = Color(1.0, 0.48, 0.14)
	flame_outer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_materials["flame_outer"] = flame_outer

	var flame_core := StandardMaterial3D.new()
	flame_core.albedo_color = Color(1.0, 0.84, 0.32)
	flame_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_materials["flame_core"] = flame_core


func _make_mat(col: Color, roughness_val: float, metallic_val: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = roughness_val
	mat.metallic = metallic_val
	return mat


## 原地热替换重建庇护所（Lv0 ~ Lv3）
func build_shelter(level: int = 0, player: Node3D = null, emit_upgrade_signal: bool = false) -> void:
	var old_interior_size: float = get_interior_size() if not _shelter_config.is_empty() else 3.0

	if _structure_root != null:
		remove_child(_structure_root)
		_structure_root.queue_free()
		_structure_root = null

	_station_nodes.clear()
	_station_footprints.clear()
	_wall_meshes.clear()
	_wall_flash_timer = 0.0
	_campfire_light = null
	_campfire_flames.clear()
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

	match current_level:
		0:
			_build_lv0_shabby_cabin(_shelter_config)
		1:
			_build_upgraded_shelter(_shelter_config, 1)
		2:
			_build_upgraded_shelter(_shelter_config, 2)
		3:
			_build_upgraded_shelter(_shelter_config, 3)

	if player != null:
		_adjust_player_after_rebuild(player, old_interior_size)

	if emit_upgrade_signal:
		EventBus.shelter_upgraded.emit(current_level, get_shelter_status())


func upgrade_to_level(new_level: int, player: Node3D = null) -> bool:
	var clamped: int = clampi(new_level, 0, Config.MAX_SHELTER_LEVEL)
	if clamped <= current_level:
		return false
	build_shelter(clamped, player, true)
	return true


func sync_initial_state() -> void:
	EventBus.shelter_upgraded.emit(current_level, get_shelter_status())


# ==============================================================================
# Lv0：破旧的小木屋（保留 Slice 1 透风破木板造型 + 新增墙面升级木牌）
# ==============================================================================
func _build_lv0_shabby_cabin(cfg: Dictionary) -> void:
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

	# 1. 木地板
	var floor_thickness: float = 0.06
	var floor_y: float = FLOOR_TOP_Y - floor_thickness * 0.5
	_add_box_collider(physics_body, "FloorCollision", Vector3(outer_span, floor_thickness, outer_span), Vector3(0.0, floor_y, 0.0))
	_add_box_mesh(visuals_root, "FloorPlanksBase", Vector3(outer_span, floor_thickness, outer_span), Vector3(0.0, floor_y, 0.0), _materials["wood_floor"])
	_add_box_mesh(visuals_root, "DoorThreshold", Vector3(door_width + 0.16, 0.025, 0.24), Vector3(0.0, FLOOR_TOP_Y + 0.005, -wall_center_offset), _materials["wood_dark"])

	# 2. 四角立柱
	var post_size := Vector3(0.18, wall_height + 0.06, 0.18)
	var post_y: float = FLOOR_TOP_Y + post_size.y * 0.5
	for idx: int in range(4):
		var sx: float = -1.0 if (idx % 2 == 0) else 1.0
		var sz: float = -1.0 if (idx < 2) else 1.0
		_add_box_mesh(visuals_root, "CornerPost_%d" % idx, post_size, Vector3(sx * wall_center_offset, post_y, sz * wall_center_offset), _materials["wood_dark"])

	# 3. 南/西/东墙（透风破木板）
	_add_box_collider(physics_body, "SouthWallCollision", Vector3(outer_span, wall_height, wall_thick), Vector3(0.0, FLOOR_TOP_Y + wall_height * 0.5, wall_center_offset))
	_build_drafty_plank_wall_x(visuals_root, "SouthWallPlanks", -half_in, half_in, FLOOR_TOP_Y, FLOOR_TOP_Y + wall_height, wall_center_offset, wall_thick * 0.72)

	_add_box_collider(physics_body, "WestWallCollision", Vector3(wall_thick, wall_height, interior_size), Vector3(-wall_center_offset, FLOOR_TOP_Y + wall_height * 0.5, 0.0))
	_build_drafty_plank_wall_z(visuals_root, "WestWallPlanks", -half_in, half_in, FLOOR_TOP_Y, FLOOR_TOP_Y + wall_height, -wall_center_offset, wall_thick * 0.72)

	_add_box_collider(physics_body, "EastWallCollision", Vector3(wall_thick, wall_height, interior_size), Vector3(wall_center_offset, FLOOR_TOP_Y + wall_height * 0.5, 0.0))
	_build_drafty_plank_wall_z(visuals_root, "EastWallPlanks", -half_in, half_in, FLOOR_TOP_Y, FLOOR_TOP_Y + wall_height, wall_center_offset, wall_thick * 0.72)

	# 4. 北墙（开放式门洞，无门板）
	var half_door: float = door_width * 0.5
	var side_wall_width: float = (outer_span - door_width) * 0.5
	_add_box_collider(physics_body, "NorthWallLeftCollision", Vector3(side_wall_width, wall_height, wall_thick), Vector3(-half_door - side_wall_width * 0.5, FLOOR_TOP_Y + wall_height * 0.5, -wall_center_offset))
	_build_drafty_plank_wall_x(visuals_root, "NorthLeftPlanks", -half_in, -half_door, FLOOR_TOP_Y, FLOOR_TOP_Y + wall_height, -wall_center_offset, wall_thick * 0.72)
	_add_box_collider(physics_body, "NorthWallRightCollision", Vector3(side_wall_width, wall_height, wall_thick), Vector3(half_door + side_wall_width * 0.5, FLOOR_TOP_Y + wall_height * 0.5, -wall_center_offset))
	_build_drafty_plank_wall_x(visuals_root, "NorthRightPlanks", half_door, half_in, FLOOR_TOP_Y, FLOOR_TOP_Y + wall_height, -wall_center_offset, wall_thick * 0.72)

	var lintel_height: float = maxf(0.18, wall_height - door_height)
	var lintel_center_y: float = FLOOR_TOP_Y + door_height + lintel_height * 0.5
	_add_box_collider(physics_body, "NorthDoorLintelCollision", Vector3(door_width, lintel_height, wall_thick), Vector3(0.0, lintel_center_y, -wall_center_offset))
	_add_box_mesh(visuals_root, "NorthDoorLintelMesh", Vector3(door_width + 0.14, lintel_height, wall_thick * 0.9), Vector3(0.0, lintel_center_y, -wall_center_offset), _materials["wood_dark"])

	var frame_post_w: float = 0.07
	_add_box_mesh(visuals_root, "DoorFrameLeft", Vector3(frame_post_w, door_height, wall_thick + 0.03), Vector3(-half_door - frame_post_w * 0.5, FLOOR_TOP_Y + door_height * 0.5, -wall_center_offset), _materials["wood_dark"])
	_add_box_mesh(visuals_root, "DoorFrameRight", Vector3(frame_post_w, door_height, wall_thick + 0.03), Vector3(half_door + frame_post_w * 0.5, FLOOR_TOP_Y + door_height * 0.5, -wall_center_offset), _materials["wood_dark"])

	# 5. 破旧屋顶
	var roof_span: float = outer_span + 0.42
	var roof_thickness: float = 0.12
	var roof_y: float = FLOOR_TOP_Y + wall_height + roof_thickness * 0.5
	_add_box_collider(physics_body, "RoofCollision", Vector3(roof_span, roof_thickness, roof_span), Vector3(0.0, roof_y, 0.0))
	for beam_idx: int in range(2):
		var beam_z: float = -0.65 if beam_idx == 0 else 0.65
		_add_box_mesh(visuals_root, "RoofRafter_%d" % beam_idx, Vector3(outer_span, 0.10, 0.12), Vector3(0.0, FLOOR_TOP_Y + wall_height - 0.04, beam_z), _materials["wood_dark"])
	var roof_board_count: int = 8
	var board_step: float = roof_span / float(roof_board_count)
	for b_idx: int in range(roof_board_count):
		var bx: float = -roof_span * 0.5 + board_step * (float(b_idx) + 0.5)
		var gap: float = 0.025 if (b_idx % 3 == 1) else 0.01
		var mat_key: String = "wood_weathered" if (b_idx % 2 == 0) else "wood_main"
		_add_box_mesh(visuals_root, "RoofBoard_%d" % b_idx, Vector3(board_step - gap, 0.07, roof_span), Vector3(bx, roof_y + 0.02, 0.0), _materials[mat_key])

	# 6. 初始物资木箱占位（不可交互）、室内升级木牌与核心修补柱
	_build_initial_supplies_crate_placeholder(physics_body, visuals_root, half_in)
	_build_upgrade_board(half_in)
	_build_repair_pillar(half_in)


# ==============================================================================
# Lv1 / Lv2 / Lv3：完整木屋 -> 加固原木屋 -> 普通石屋（面积扩张 + 逐级解锁功能区）
# ==============================================================================
func _build_upgraded_shelter(cfg: Dictionary, tier: int) -> void:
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

	var floor_mat: Material = _materials["stone_floor"] if tier == 3 else _materials["wood_floor"]
	var post_mat: Material = _materials["stone_trim"] if tier == 3 else _materials["wood_dark"]
	var trim_mat: Material = _materials["stone_trim"] if tier == 3 else _materials["wood_dark"]

	# 1. 地板与门槛
	var floor_thickness: float = 0.08
	var floor_y: float = FLOOR_TOP_Y - floor_thickness * 0.5
	_add_box_collider(physics_body, "FloorCollision", Vector3(outer_span, floor_thickness, outer_span), Vector3(0.0, floor_y, 0.0))
	_add_box_mesh(visuals_root, "FloorBase", Vector3(outer_span, floor_thickness, outer_span), Vector3(0.0, floor_y, 0.0), floor_mat)
	_add_box_mesh(visuals_root, "DoorThreshold", Vector3(door_width + 0.24, 0.03, wall_thick + 0.12), Vector3(0.0, FLOOR_TOP_Y + 0.005, -wall_center_offset), trim_mat)

	# 2. 四角强化立柱 / 石柱
	var post_w: float = 0.22 if tier == 1 else (0.28 if tier == 2 else 0.34)
	var post_size := Vector3(post_w, wall_height + 0.10, post_w)
	var post_y: float = FLOOR_TOP_Y + post_size.y * 0.5
	for idx: int in range(4):
		var sx: float = -1.0 if (idx % 2 == 0) else 1.0
		var sz: float = -1.0 if (idx < 2) else 1.0
		_add_box_mesh(visuals_root, "CornerPost_%d" % idx, post_size, Vector3(sx * wall_center_offset, post_y, sz * wall_center_offset), post_mat)

	# 3. 墙体碰撞体（严格保持在 Layer 1 world）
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
	_build_styled_wall_x(visuals_root, "SouthWallVisual", -half_in, half_in, FLOOR_TOP_Y, FLOOR_TOP_Y + wall_height, wall_center_offset, wall_thick, tier)
	_build_styled_wall_z(visuals_root, "WestWallVisual", -half_in, half_in, FLOOR_TOP_Y, FLOOR_TOP_Y + wall_height, -wall_center_offset, wall_thick, tier)
	_build_styled_wall_z(visuals_root, "EastWallVisual", -half_in, half_in, FLOOR_TOP_Y, FLOOR_TOP_Y + wall_height, wall_center_offset, wall_thick, tier)
	_build_styled_wall_x(visuals_root, "NorthLeftVisual", -half_in, -half_door, FLOOR_TOP_Y, FLOOR_TOP_Y + wall_height, -wall_center_offset, wall_thick, tier)
	_build_styled_wall_x(visuals_root, "NorthRightVisual", half_door, half_in, FLOOR_TOP_Y, FLOOR_TOP_Y + wall_height, -wall_center_offset, wall_thick, tier)

	# 门楣与门框
	_add_box_mesh(visuals_root, "NorthDoorLintelMesh", Vector3(door_width + 0.18, lintel_height, wall_thick + 0.03), Vector3(0.0, lintel_center_y, -wall_center_offset), trim_mat)
	var frame_w: float = 0.08
	_add_box_mesh(visuals_root, "DoorFrameLeft", Vector3(frame_w, door_height, wall_thick + 0.05), Vector3(-half_door - frame_w * 0.5, FLOOR_TOP_Y + door_height * 0.5, -wall_center_offset), trim_mat)
	_add_box_mesh(visuals_root, "DoorFrameRight", Vector3(frame_w, door_height, wall_thick + 0.05), Vector3(half_door + frame_w * 0.5, FLOOR_TOP_Y + door_height * 0.5, -wall_center_offset), trim_mat)

	# 5. 结实屋顶与内侧横梁
	var roof_span: float = outer_span + 0.56
	var roof_thickness: float = 0.16 if tier >= 2 else 0.13
	var roof_y: float = FLOOR_TOP_Y + wall_height + roof_thickness * 0.5
	_add_box_collider(physics_body, "RoofCollision", Vector3(roof_span, roof_thickness, roof_span), Vector3(0.0, roof_y, 0.0))

	var roof_main_mat: Material = _materials["roof_slate"] if tier == 3 else (_materials["wood_log"] if tier == 2 else _materials["wood_main"])
	_add_box_mesh(visuals_root, "RoofMainSlab", Vector3(roof_span, roof_thickness, roof_span), Vector3(0.0, roof_y, 0.0), roof_main_mat)
	# 屋檐封边条与顶部微坡叠层，提升各等级剪影区分度
	_add_box_mesh(visuals_root, "RoofCapTier", Vector3(roof_span - 0.55, 0.10, roof_span - 0.55), Vector3(0.0, roof_y + roof_thickness * 0.5 + 0.05, 0.0), trim_mat)
	for beam_idx: int in range(3):
		var bz: float = lerpf(-half_in * 0.65, half_in * 0.65, float(beam_idx) * 0.5)
		_add_box_mesh(visuals_root, "RoofRafter_%d" % beam_idx, Vector3(outer_span, 0.12, 0.14), Vector3(0.0, FLOOR_TOP_Y + wall_height - 0.05, bz), _materials["wood_dark"])

	# 6. 可开关木门（Lv1 起）
	_build_operable_door(door_width, door_height, wall_center_offset, tier)

	# 7. 固定升级木牌与核心修补柱（全等级）
	_build_upgrade_board(half_in)
	_build_repair_pillar(half_in)

	# 8. 按等级严格落位核心功能区（每级只增 1 项核心交互点）
	# Lv1+：基础工作台
	_build_workbench(half_in, tier)

	# Lv2+：简易火堆（带轻量暖色无阴影 OmniLight3D）
	if tier >= 2:
		_build_campfire(half_in)

	# Lv3：简易储物箱（替换低级装饰木箱）；Lv1-Lv2 保留初始装饰箱
	if tier >= 3:
		_build_storage_chest(half_in)
	else:
		_build_initial_supplies_crate_placeholder(physics_body, visuals_root, half_in)


func _build_styled_wall_x(
	parent: Node3D,
	group_name: String,
	x_min: float,
	x_max: float,
	y_min: float,
	y_max: float,
	z_pos: float,
	wall_thick: float,
	tier: int
) -> void:
	var width: float = x_max - x_min
	if width <= 0.05:
		return
	var height: float = y_max - y_min
	var cx: float = (x_min + x_max) * 0.5
	var cy: float = y_min + height * 0.5

	if tier == 1:
		# Lv1 普通的小木屋：严密平整木墙 + 底座踢脚线 + 顶部压条
		_add_wall_mesh(parent, group_name + "_Solid", Vector3(width, height, wall_thick * 0.92), Vector3(cx, cy, z_pos), _materials["wood_clean"])
		_add_wall_mesh(parent, group_name + "_BaseTrim", Vector3(width, 0.14, wall_thick + 0.04), Vector3(cx, y_min + 0.07, z_pos), _materials["wood_dark"])
		_add_wall_mesh(parent, group_name + "_TopTrim", Vector3(width, 0.12, wall_thick + 0.04), Vector3(cx, y_max - 0.06, z_pos), _materials["wood_dark"])
	elif tier == 2:
		# Lv2 坚固的小木屋：堆叠原木横梁墙体 + 加固立柱
		var log_count: int = 9
		var step_h: float = height / float(log_count)
		for idx: int in range(log_count):
			var mat: Material = _materials["wood_log"] if (idx % 2 == 0) else _materials["wood_main"]
			var bulge: float = 0.03 if (idx % 2 == 0) else -0.01
			_add_wall_mesh(parent, "%s_Log_%d" % [group_name, idx], Vector3(width + 0.04, step_h - 0.01, wall_thick + bulge), Vector3(cx, y_min + step_h * (float(idx) + 0.5), z_pos), mat)
		_add_wall_mesh(parent, group_name + "_MidBrace", Vector3(0.14, height, wall_thick + 0.06), Vector3(cx, cy, z_pos), _materials["wood_dark"])
	else:
		# Lv3 普通的石屋：浅灰错缝石砌墙体 + 石材基座与檐口
		var course_count: int = 7
		var step_h: float = height / float(course_count)
		for idx: int in range(course_count):
			var mat: Material = _materials["stone_wall_a"] if (idx % 2 == 0) else _materials["stone_wall_b"]
			var depth_var: float = 0.02 if (idx % 2 == 0) else 0.0
			_add_wall_mesh(parent, "%s_Course_%d" % [group_name, idx], Vector3(width, step_h - 0.012, wall_thick + depth_var), Vector3(cx, y_min + step_h * (float(idx) + 0.5), z_pos), mat)
		_add_wall_mesh(parent, group_name + "_StonePlinth", Vector3(width + 0.04, 0.24, wall_thick + 0.07), Vector3(cx, y_min + 0.12, z_pos), _materials["stone_trim"])
		_add_wall_mesh(parent, group_name + "_StoneCornice", Vector3(width + 0.04, 0.14, wall_thick + 0.06), Vector3(cx, y_max - 0.07, z_pos), _materials["stone_trim"])


func _build_styled_wall_z(
	parent: Node3D,
	group_name: String,
	z_min: float,
	z_max: float,
	y_min: float,
	y_max: float,
	x_pos: float,
	wall_thick: float,
	tier: int
) -> void:
	var length: float = z_max - z_min
	if length <= 0.05:
		return
	var height: float = y_max - y_min
	var cz: float = (z_min + z_max) * 0.5
	var cy: float = y_min + height * 0.5

	if tier == 1:
		_add_wall_mesh(parent, group_name + "_Solid", Vector3(wall_thick * 0.92, height, length), Vector3(x_pos, cy, cz), _materials["wood_clean"])
		_add_wall_mesh(parent, group_name + "_BaseTrim", Vector3(wall_thick + 0.04, 0.14, length), Vector3(x_pos, y_min + 0.07, cz), _materials["wood_dark"])
		_add_wall_mesh(parent, group_name + "_TopTrim", Vector3(wall_thick + 0.04, 0.12, length), Vector3(x_pos, y_max - 0.06, cz), _materials["wood_dark"])
	elif tier == 2:
		var log_count: int = 9
		var step_h: float = height / float(log_count)
		for idx: int in range(log_count):
			var mat: Material = _materials["wood_log"] if (idx % 2 == 0) else _materials["wood_main"]
			var bulge: float = 0.03 if (idx % 2 == 0) else -0.01
			_add_wall_mesh(parent, "%s_Log_%d" % [group_name, idx], Vector3(wall_thick + bulge, step_h - 0.01, length + 0.04), Vector3(x_pos, y_min + step_h * (float(idx) + 0.5), cz), mat)
		_add_wall_mesh(parent, group_name + "_MidBrace", Vector3(wall_thick + 0.06, height, 0.14), Vector3(x_pos, cy, cz), _materials["wood_dark"])
	else:
		var course_count: int = 7
		var step_h: float = height / float(course_count)
		for idx: int in range(course_count):
			var mat: Material = _materials["stone_wall_a"] if (idx % 2 == 0) else _materials["stone_wall_b"]
			var depth_var: float = 0.02 if (idx % 2 == 0) else 0.0
			_add_wall_mesh(parent, "%s_Course_%d" % [group_name, idx], Vector3(wall_thick + depth_var, step_h - 0.012, length), Vector3(x_pos, y_min + step_h * (float(idx) + 0.5), cz), mat)
		_add_wall_mesh(parent, group_name + "_StonePlinth", Vector3(wall_thick + 0.07, 0.24, length + 0.04), Vector3(x_pos, y_min + 0.12, cz), _materials["stone_trim"])
		_add_wall_mesh(parent, group_name + "_StoneCornice", Vector3(wall_thick + 0.06, 0.14, length + 0.04), Vector3(x_pos, y_max - 0.07, cz), _materials["stone_trim"])


# ==============================================================================
# 室内功能台与可开关木门（全部挂载 Layer 3 interactable）
# ==============================================================================
func _build_upgrade_board(half_in: float) -> void:
	var board: StaticBody3D = InteractableScript.new()
	board.name = "ShelterUpgradeBoard"
	var label_name: String = "庇护所升级牌" if current_level < Config.MAX_SHELTER_LEVEL else "庇护所信息牌"
	var verb: String = "升级" if current_level < Config.MAX_SHELTER_LEVEL else "查看"
	board.configure_station("upgrade", label_name, verb, false)
	board.position = Vector3(-half_in + 0.07, FLOOR_TOP_Y + 1.32, -0.35)

	_add_box_collider(board, "UpgradeBoardCollision", Vector3(0.18, 0.72, 0.72), Vector3(0.03, 0.0, 0.0))
	_add_box_mesh(board, "BoardFrame", Vector3(0.06, 0.62, 0.68), Vector3.ZERO, _materials["wood_dark"])
	_add_box_mesh(board, "BoardSurface", Vector3(0.05, 0.50, 0.56), Vector3(0.025, 0.0, 0.0), _materials["plaque_bg"])
	_add_box_mesh(board, "BoardHeaderStrip", Vector3(0.04, 0.09, 0.44), Vector3(0.042, 0.14, 0.0), _materials["iron_trim"])
	_add_box_mesh(board, "BoardLineA", Vector3(0.03, 0.045, 0.36), Vector3(0.042, 0.0, 0.0), _materials["wood_dark"])
	_add_box_mesh(board, "BoardLineB", Vector3(0.03, 0.045, 0.28), Vector3(0.042, -0.11, 0.0), _materials["wood_dark"])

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
	_add_box_mesh(door_body, "DoorPanel", Vector3(panel_w, panel_h, panel_t), Vector3.ZERO, _materials["door_wood"])

	var brace_mat: Material = _materials["iron_trim"] if tier >= 3 else _materials["wood_dark"]
	_add_box_mesh(door_body, "DoorCrossTop", Vector3(panel_w - 0.08, 0.11, panel_t + 0.03), Vector3(0.0, panel_h * 0.28, 0.0), brace_mat)
	_add_box_mesh(door_body, "DoorCrossBottom", Vector3(panel_w - 0.08, 0.11, panel_t + 0.03), Vector3(0.0, -panel_h * 0.28, 0.0), brace_mat)
	# 双侧门把手
	_add_box_mesh(door_body, "HandleOuter", Vector3(0.06, 0.14, 0.06), Vector3(panel_w * 0.36, -0.05, -panel_t * 0.5 - 0.03), _materials["iron_trim"])
	_add_box_mesh(door_body, "HandleInner", Vector3(0.06, 0.14, 0.06), Vector3(panel_w * 0.36, -0.05, panel_t * 0.5 + 0.03), _materials["iron_trim"])

	_station_nodes["door"] = door_body


func _build_workbench(half_in: float, tier: int) -> void:
	var bench: StaticBody3D = InteractableScript.new()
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
	# 台面工具灰盒小道具（砧块 + 木料），Lv3 额外配铁砧色块
	_add_box_mesh(bench, "PropAnvil", Vector3(0.22, 0.14, 0.30), Vector3(-0.06, bench_h + 0.07, -0.26), _materials["iron_trim"] if tier >= 3 else _materials["stone_trim"])
	_add_box_mesh(bench, "PropTimber", Vector3(0.18, 0.08, 0.38), Vector3(0.10, bench_h + 0.04, 0.24), _materials["wood_log"])

	_functional_mounts.add_child(bench)
	_station_nodes["workbench"] = bench
	_station_footprints.append(Rect2(pos.x - bench_w * 0.5 - 0.2, pos.z - bench_l * 0.5 - 0.2, bench_w + 0.4, bench_l + 0.4))


func _build_campfire(half_in: float) -> void:
	var fire: StaticBody3D = InteractableScript.new()
	fire.name = "SimpleCampfire"
	fire.configure_station("campfire", "简易火堆", "烤肉", true)

	var pos := Vector3(-half_in + 0.86, FLOOR_TOP_Y, half_in - 0.86)
	fire.position = pos

	_add_box_collider(fire, "CampfireCollision", Vector3(0.96, 0.62, 0.96), Vector3(0.0, 0.31, 0.0))

	# 6 块围边灰盒石块
	for idx: int in range(6):
		var angle: float = float(idx) * (TAU / 6.0)
		_add_box_mesh(
			fire,
			"RingStone_%d" % idx,
			Vector3(0.22, 0.14, 0.18),
			Vector3(cos(angle) * 0.38, 0.07, sin(angle) * 0.38),
			_materials["stone_trim"]
		)

	# 交叉木柴
	var log_a := _add_box_mesh_returning(fire, "FireLogA", Vector3(0.54, 0.09, 0.10), Vector3(0.0, 0.09, 0.0), _materials["charred_wood"])
	log_a.rotation_degrees.y = 35.0
	var log_b := _add_box_mesh_returning(fire, "FireLogB", Vector3(0.54, 0.09, 0.10), Vector3(0.0, 0.11, 0.0), _materials["charred_wood"])
	log_b.rotation_degrees.y = -40.0

	# 轻量无光照暖色火焰灰盒块（呼吸脉动）
	var flame_a := _add_box_mesh_returning(fire, "FlameOuter", Vector3(0.22, 0.32, 0.22), Vector3(0.0, 0.26, 0.0), _materials["flame_outer"])
	flame_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_a.rotation_degrees.y = 22.0
	var flame_b := _add_box_mesh_returning(fire, "FlameCore", Vector3(0.13, 0.24, 0.13), Vector3(0.02, 0.28, -0.02), _materials["flame_core"])
	flame_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_campfire_flames.append(flame_a)
	_campfire_flames.append(flame_b)

	# 暖色呼吸点光源：严格关闭阴影保护 4GB 显存帧率
	_campfire_light = OmniLight3D.new()
	_campfire_light.name = "CampfireLight"
	_campfire_light.light_color = Color(1.0, 0.62, 0.28)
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
	var chest: StaticBody3D = InteractableScript.new()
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


func _build_drafty_plank_wall_x(
	parent: Node3D,
	group_name: String,
	x_min: float,
	x_max: float,
	y_min: float,
	y_max: float,
	z_pos: float,
	plank_depth: float
) -> void:
	var width: float = x_max - x_min
	if width <= 0.05:
		return
	var height: float = y_max - y_min
	var center_x: float = (x_min + x_max) * 0.5

	var plank_count: int = 8
	var pitch: float = height / float(plank_count)
	var gap: float = 0.035

	for idx: int in range(plank_count):
		var plank_h: float = maxf(0.12, pitch - gap)
		var plank_y: float = y_min + pitch * (float(idx) + 0.5)
		var mat_key: String = "wood_main" if (idx % 2 == 0) else "wood_weathered"
		var z_jitter: float = 0.008 if (idx % 3 == 0) else -0.006
		_add_wall_mesh(parent, "%s_%d" % [group_name, idx], Vector3(width, plank_h, plank_depth), Vector3(center_x, plank_y, z_pos + z_jitter), _materials[mat_key])

	var batten_offset: float = 0.045 if z_pos > 0.0 else -0.045
	_add_wall_mesh(parent, "%s_Batten" % group_name, Vector3(0.08, height - 0.08, 0.06), Vector3(center_x, y_min + height * 0.5, z_pos - batten_offset), _materials["wood_dark"])


func _build_drafty_plank_wall_z(
	parent: Node3D,
	group_name: String,
	z_min: float,
	z_max: float,
	y_min: float,
	y_max: float,
	x_pos: float,
	plank_depth: float
) -> void:
	var length: float = z_max - z_min
	if length <= 0.05:
		return
	var height: float = y_max - y_min
	var center_z: float = (z_min + z_max) * 0.5

	var plank_count: int = 8
	var pitch: float = height / float(plank_count)
	var gap: float = 0.035

	for idx: int in range(plank_count):
		var plank_h: float = maxf(0.12, pitch - gap)
		var plank_y: float = y_min + pitch * (float(idx) + 0.5)
		var mat_key: String = "wood_weathered" if (idx % 2 == 0) else "wood_main"
		var x_jitter: float = 0.008 if (idx % 3 == 1) else -0.006
		_add_wall_mesh(parent, "%s_%d" % [group_name, idx], Vector3(plank_depth, plank_h, length), Vector3(x_pos + x_jitter, plank_y, center_z), _materials[mat_key])

	var batten_offset: float = 0.045 if x_pos > 0.0 else -0.045
	_add_wall_mesh(parent, "%s_Batten" % group_name, Vector3(0.06, height - 0.08, 0.08), Vector3(x_pos - batten_offset, y_min + height * 0.5, center_z), _materials["wood_dark"])


func _build_initial_supplies_crate_placeholder(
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


func _add_wall_mesh(
	parent: Node3D,
	node_name: String,
	box_size: Vector3,
	pos: Vector3,
	mat: Material
) -> void:
	var mesh_inst: MeshInstance3D = _add_box_mesh_returning(parent, node_name, box_size, pos, mat)
	_wall_meshes.append(mesh_inst)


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
	var mesh := BoxMesh.new()
	mesh.size = box_size
	mesh_inst.mesh = mesh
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
	if _shared_damage_flash_mat == null:
		_shared_damage_flash_mat = StandardMaterial3D.new()
		_shared_damage_flash_mat.albedo_color = Color(1.0, 0.22, 0.18, 0.42)
		_shared_damage_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shared_damage_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _shared_damage_flash_mat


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


## 热替换升级后防卡墙保护：确保玩家不被新墙体或新功能台卡住
func _adjust_player_after_rebuild(player: Node3D, _old_interior_size: float) -> void:
	var p: Vector3 = player.global_position
	var wall_thick: float = float(_shelter_config.get("wall_thickness", 0.20))
	var half_in: float = get_interior_size() * 0.5
	var outer_half: float = half_in + wall_thick + Config.PLAYER_CAPSULE_RADIUS + 0.25

	# 如果玩家原本就在屋外很远的位置，不需要拉回室内
	if absf(p.x) > outer_half or absf(p.z) > outer_half:
		return

	ensure_player_inside_bounds(player)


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
