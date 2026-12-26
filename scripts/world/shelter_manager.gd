extends Node3D
## 庇护所动态构建与热替换管理器（Slice 1：Lv0 破旧的小木屋）
## 采用可热替换的容器结构，为后续 Slice 3 升级（Lv0 -> Lv1 -> Lv2 -> Lv3）预留干净接口。

const Config = preload("res://scripts/core/game_config.gd")

const FLOOR_TOP_Y: float = 0.02

var current_level: int = 0
var _shelter_config: Dictionary = {}
var _structure_root: Node3D
var _functional_mounts: Node3D
var _materials: Dictionary = {}


func _ready() -> void:
	_init_shared_materials()
	build_shelter(0)


func _init_shared_materials() -> void:
	var wood_main := StandardMaterial3D.new()
	wood_main.albedo_color = Color(0.45, 0.33, 0.21)
	wood_main.roughness = 0.92
	_materials["wood_main"] = wood_main

	var wood_weathered := StandardMaterial3D.new()
	wood_weathered.albedo_color = Color(0.38, 0.28, 0.19)
	wood_weathered.roughness = 0.95
	_materials["wood_weathered"] = wood_weathered

	var wood_dark := StandardMaterial3D.new()
	wood_dark.albedo_color = Color(0.28, 0.20, 0.13)
	wood_dark.roughness = 0.94
	_materials["wood_dark"] = wood_dark

	var wood_floor := StandardMaterial3D.new()
	wood_floor.albedo_color = Color(0.41, 0.31, 0.20)
	wood_floor.roughness = 0.90
	_materials["wood_floor"] = wood_floor

	var crate_wood := StandardMaterial3D.new()
	crate_wood.albedo_color = Color(0.54, 0.40, 0.24)
	crate_wood.roughness = 0.88
	_materials["crate_wood"] = crate_wood


## 按指定等级重建庇护所（Slice 1 实现 Lv0 破旧的小木屋，后续切片扩展 Lv1-Lv3）
func build_shelter(level: int = 0) -> void:
	if _structure_root != null:
		remove_child(_structure_root)
		_structure_root.queue_free()
		_structure_root = null

	current_level = clampi(level, 0, 3)
	_shelter_config = Config.get_shelter_config(current_level)

	_structure_root = Node3D.new()
	_structure_root.name = "ShelterStructure_Lv%d" % current_level
	add_child(_structure_root)

	_functional_mounts = Node3D.new()
	_functional_mounts.name = "FunctionalMounts"
	_structure_root.add_child(_functional_mounts)

	# Slice 1 仅构建 Lv0 破旧的小木屋
	_build_lv0_shabby_cabin(_shelter_config)


func _build_lv0_shabby_cabin(cfg: Dictionary) -> void:
	var interior_size: float = float(cfg["interior_size"])
	var wall_height: float = float(cfg["wall_height"])
	var wall_thick: float = float(cfg["wall_thickness"])
	var door_width: float = float(cfg["door_width"])
	var door_height: float = float(cfg["door_height"])

	var half_in: float = interior_size * 0.5
	var wall_center_offset: float = half_in + wall_thick * 0.5
	var outer_span: float = interior_size + wall_thick * 2.0

	var physics_body := StaticBody3D.new()
	physics_body.name = "ShelterWorldBody"
	physics_body.collision_layer = 0
	physics_body.collision_mask = 0
	physics_body.set_collision_layer_value(Config.LAYER_WORLD, true)
	_structure_root.add_child(physics_body)

	var visuals_root := Node3D.new()
	visuals_root.name = "ShelterVisuals"
	_structure_root.add_child(visuals_root)

	# 1. 木地板（顶面 y = 0.02，避免与地面 Z-fighting 且进出零卡脚）
	var floor_thickness: float = 0.06
	var floor_y: float = FLOOR_TOP_Y - floor_thickness * 0.5
	_add_box_collider(
		physics_body,
		"FloorCollision",
		Vector3(outer_span, floor_thickness, outer_span),
		Vector3(0.0, floor_y, 0.0)
	)
	_add_box_mesh(
		visuals_root,
		"FloorPlanksBase",
		Vector3(outer_span, floor_thickness, outer_span),
		Vector3(0.0, floor_y, 0.0),
		_materials["wood_floor"]
	)
	# 门前旧门槛木条（低矮装饰，不阻碍通行）
	_add_box_mesh(
		visuals_root,
		"DoorThreshold",
		Vector3(door_width + 0.16, 0.025, 0.24),
		Vector3(0.0, FLOOR_TOP_Y + 0.005, -wall_center_offset),
		_materials["wood_dark"]
	)

	# 2. 四角立柱（稳固灰盒轮廓）
	var post_size := Vector3(0.18, wall_height + 0.06, 0.18)
	var post_y: float = FLOOR_TOP_Y + post_size.y * 0.5
	var corners: Array[Vector2] = [
		Vector2(-wall_center_offset, -wall_center_offset),
		Vector2(wall_center_offset, -wall_center_offset),
		Vector2(-wall_center_offset, wall_center_offset),
		Vector2(wall_center_offset, wall_center_offset),
	]
	for idx: int in range(corners.size()):
		var c: Vector2 = corners[idx]
		_add_box_mesh(
			visuals_root,
			"CornerPost_%d" % idx,
			post_size,
			Vector3(c.x, post_y, c.y),
			_materials["wood_dark"]
		)

	# 3. 南墙（+Z，玩家背后）：整体实体碰撞 + 带透风缝隙的破木板外观
	_add_box_collider(
		physics_body,
		"SouthWallCollision",
		Vector3(outer_span, wall_height, wall_thick),
		Vector3(0.0, FLOOR_TOP_Y + wall_height * 0.5, wall_center_offset)
	)
	_build_drafty_plank_wall_x(
		visuals_root,
		"SouthWallPlanks",
		-half_in,
		half_in,
		FLOOR_TOP_Y,
		FLOOR_TOP_Y + wall_height,
		wall_center_offset,
		wall_thick * 0.72
	)

	# 4. 西墙（-X）与东墙（+X）：整体实体碰撞 + 透风破木板外观
	_add_box_collider(
		physics_body,
		"WestWallCollision",
		Vector3(wall_thick, wall_height, interior_size),
		Vector3(-wall_center_offset, FLOOR_TOP_Y + wall_height * 0.5, 0.0)
	)
	_build_drafty_plank_wall_z(
		visuals_root,
		"WestWallPlanks",
		-half_in,
		half_in,
		FLOOR_TOP_Y,
		FLOOR_TOP_Y + wall_height,
		-wall_center_offset,
		wall_thick * 0.72
	)

	_add_box_collider(
		physics_body,
		"EastWallCollision",
		Vector3(wall_thick, wall_height, interior_size),
		Vector3(wall_center_offset, FLOOR_TOP_Y + wall_height * 0.5, 0.0)
	)
	_build_drafty_plank_wall_z(
		visuals_root,
		"EastWallPlanks",
		-half_in,
		half_in,
		FLOOR_TOP_Y,
		FLOOR_TOP_Y + wall_height,
		wall_center_offset,
		wall_thick * 0.72
	)

	# 5. 北墙（-Z，朝前门洞）：1.2m × 2.05m 宽敞门框，绝不卡住玩家胶囊体（直径 0.7m，高 1.8m）
	var half_door: float = door_width * 0.5
	var side_wall_width: float = (outer_span - door_width) * 0.5
	var left_center_x: float = -half_door - side_wall_width * 0.5
	var right_center_x: float = half_door + side_wall_width * 0.5

	_add_box_collider(
		physics_body,
		"NorthWallLeftCollision",
		Vector3(side_wall_width, wall_height, wall_thick),
		Vector3(left_center_x, FLOOR_TOP_Y + wall_height * 0.5, -wall_center_offset)
	)
	_build_drafty_plank_wall_x(
		visuals_root,
		"NorthLeftPlanks",
		-half_in,
		-half_door,
		FLOOR_TOP_Y,
		FLOOR_TOP_Y + wall_height,
		-wall_center_offset,
		wall_thick * 0.72
	)

	_add_box_collider(
		physics_body,
		"NorthWallRightCollision",
		Vector3(side_wall_width, wall_height, wall_thick),
		Vector3(right_center_x, FLOOR_TOP_Y + wall_height * 0.5, -wall_center_offset)
	)
	_build_drafty_plank_wall_x(
		visuals_root,
		"NorthRightPlanks",
		half_door,
		half_in,
		FLOOR_TOP_Y,
		FLOOR_TOP_Y + wall_height,
		-wall_center_offset,
		wall_thick * 0.72
	)

	var lintel_height: float = maxf(0.18, wall_height - door_height)
	var lintel_center_y: float = FLOOR_TOP_Y + door_height + lintel_height * 0.5
	_add_box_collider(
		physics_body,
		"NorthDoorLintelCollision",
		Vector3(door_width, lintel_height, wall_thick),
		Vector3(0.0, lintel_center_y, -wall_center_offset)
	)
	_add_box_mesh(
		visuals_root,
		"NorthDoorLintelMesh",
		Vector3(door_width + 0.14, lintel_height, wall_thick * 0.9),
		Vector3(0.0, lintel_center_y, -wall_center_offset),
		_materials["wood_dark"]
	)

	# 门框左右木框装饰条（放在门洞外沿，保持净宽 1.2m 不缩水）
	var frame_post_w: float = 0.07
	_add_box_mesh(
		visuals_root,
		"DoorFrameLeft",
		Vector3(frame_post_w, door_height, wall_thick + 0.03),
		Vector3(-half_door - frame_post_w * 0.5, FLOOR_TOP_Y + door_height * 0.5, -wall_center_offset),
		_materials["wood_dark"]
	)
	_add_box_mesh(
		visuals_root,
		"DoorFrameRight",
		Vector3(frame_post_w, door_height, wall_thick + 0.03),
		Vector3(half_door + frame_post_w * 0.5, FLOOR_TOP_Y + door_height * 0.5, -wall_center_offset),
		_materials["wood_dark"]
	)

	# 6. 简易破旧木屋顶（带微出檐与内侧横梁，留 1-2 条细小透光缝）
	var roof_span: float = outer_span + 0.42
	var roof_thickness: float = 0.12
	var roof_y: float = FLOOR_TOP_Y + wall_height + roof_thickness * 0.5
	_add_box_collider(
		physics_body,
		"RoofCollision",
		Vector3(roof_span, roof_thickness, roof_span),
		Vector3(0.0, roof_y, 0.0)
	)
	# 横梁 2 根
	for beam_idx: int in range(2):
		var beam_z: float = -0.65 if beam_idx == 0 else 0.65
		_add_box_mesh(
			visuals_root,
			"RoofRafter_%d" % beam_idx,
			Vector3(outer_span, 0.10, 0.12),
			Vector3(0.0, FLOOR_TOP_Y + wall_height - 0.04, beam_z),
			_materials["wood_dark"]
		)
	# 屋顶木板条（留极细缝隙）
	var roof_board_count: int = 8
	var board_step: float = roof_span / float(roof_board_count)
	for b_idx: int in range(roof_board_count):
		var bx: float = -roof_span * 0.5 + board_step * (float(b_idx) + 0.5)
		var gap: float = 0.025 if (b_idx % 3 == 1) else 0.01
		var mat_key: String = "wood_weathered" if (b_idx % 2 == 0) else "wood_main"
		_add_box_mesh(
			visuals_root,
			"RoofBoard_%d" % b_idx,
			Vector3(board_step - gap, 0.07, roof_span),
			Vector3(bx, roof_y + 0.02, 0.0),
			_materials[mat_key]
		)

	# 7. 屋内角落 1 个不可交互的初始物资木箱灰盒占位（Layer 1 world，暂不做交互）
	_build_initial_supplies_crate_placeholder(physics_body, visuals_root, half_in)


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
		_add_box_mesh(
			parent,
			"%s_%d" % [group_name, idx],
			Vector3(width, plank_h, plank_depth),
			Vector3(center_x, plank_y, z_pos + z_jitter),
			_materials[mat_key]
		)

	# 竖向加固木条，增加破旧木板结构真实感
	var batten_offset: float = 0.045 if z_pos > 0.0 else -0.045
	_add_box_mesh(
		parent,
		"%s_Batten" % group_name,
		Vector3(0.08, height - 0.08, 0.06),
		Vector3(center_x, y_min + height * 0.5, z_pos - batten_offset),
		_materials["wood_dark"]
	)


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
		_add_box_mesh(
			parent,
			"%s_%d" % [group_name, idx],
			Vector3(plank_depth, plank_h, length),
			Vector3(x_pos + x_jitter, plank_y, center_z),
			_materials[mat_key]
		)

	var batten_offset: float = 0.045 if x_pos > 0.0 else -0.045
	_add_box_mesh(
		parent,
		"%s_Batten" % group_name,
		Vector3(0.06, height - 0.08, 0.08),
		Vector3(x_pos - batten_offset, y_min + height * 0.5, center_z),
		_materials["wood_dark"]
	)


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

	_add_box_mesh(
		crate_group,
		"CrateBody",
		crate_size,
		Vector3.ZERO,
		_materials["crate_wood"]
	)
	_add_box_mesh(
		crate_group,
		"CrateLid",
		Vector3(crate_size.x + 0.03, 0.05, crate_size.z + 0.03),
		Vector3(0.0, crate_size.y * 0.5 - 0.015, 0.0),
		_materials["wood_dark"]
	)
	_add_box_mesh(
		crate_group,
		"CrateBandLeft",
		Vector3(0.06, crate_size.y + 0.01, crate_size.z + 0.02),
		Vector3(-crate_size.x * 0.32, 0.0, 0.0),
		_materials["wood_dark"]
	)
	_add_box_mesh(
		crate_group,
		"CrateBandRight",
		Vector3(0.06, crate_size.y + 0.01, crate_size.z + 0.02),
		Vector3(crate_size.x * 0.32, 0.0, 0.0),
		_materials["wood_dark"]
	)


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
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = box_size
	mesh_inst.mesh = mesh
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	parent.add_child(mesh_inst)


func get_current_level() -> int:
	return current_level


func get_shelter_name() -> String:
	return String(_shelter_config.get("name", "破旧的小木屋"))


func get_interior_size() -> float:
	return float(_shelter_config.get("interior_size", 3.0))


func get_spawn_position() -> Vector3:
	return Vector3(0.0, FLOOR_TOP_Y + 0.03, 0.0)


## 热替换升级时调用，确保玩家坐标留在新室内安全范围内不被新墙体卡住
func ensure_player_inside_bounds(player: Node3D) -> void:
	if player == null:
		return
	var safe_half: float = maxf(0.5, get_interior_size() * 0.5 - Config.PLAYER_CAPSULE_RADIUS - 0.15)
	var p: Vector3 = player.global_position
	p.x = clampf(p.x, -safe_half, safe_half)
	p.z = clampf(p.z, -safe_half, safe_half)
	p.y = maxf(p.y, FLOOR_TOP_Y + 0.03)
	player.global_position = p


func get_structure_root() -> Node3D:
	return _structure_root
