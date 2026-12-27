extends CharacterBody3D
## 第一人称玩家控制器（Slice 1 + Slice 2 + Slice 3）
## 负责 WASD 移动、重力与跳跃、鼠标平滑视角、Esc 释放鼠标、准星 Layer 3 射线检测、
## 装备切换（Q/滚轮）与 6 套灰盒手持模型（含火把无阴影暖光）、E 键功能台/木门交互及模态面板暂停。

const Config = preload("res://scripts/core/game_config.gd")
const SurvivalStatsScript = preload("res://scripts/player/survival_stats.gd")

const HAND_REST_POS: Vector3 = Vector3(0.35, -0.31, -0.50)
const HAND_REST_ROT_DEG: Vector3 = Vector3(-8.0, -16.0, 8.0)
const MAX_STATION_INTERACT_DIST: float = 3.4

var _head_pivot: Node3D
var _camera: Camera3D
var _collision_shape: CollisionShape3D
var _interact_ray: RayCast3D
var _repair_wall_ray: RayCast3D
var _hand_pivot: Node3D
var _active_tool_visual: Node3D
var _tool_visuals: Dictionary = {}
var _torch_light: OmniLight3D
var _torch_flame_mesh: MeshInstance3D
var _survival_stats: SurvivalStatsScript
var _shelter_manager: Node3D
var _day_night_cycle: Node
var _hud: CanvasLayer

var _pitch_rad: float = 0.0
var _swing_cooldown_timer: float = 0.0
var _swing_tween: Tween
var _walk_bob_time: float = 0.0
var _torch_flicker_time: float = 0.0
var _skip_hold_swing_until_release: bool = false
var _is_modal_open: bool = false
var _is_game_over: bool = false
var _is_victory_open: bool = false
var _last_hover_signature: String = ""

var _repair_hold_elapsed: float = 0.0
var _repair_warn_cooldown: float = 0.0
var _is_showing_repair_bar: bool = false
var _camera_shake_timer: float = 0.0
var _camera_shake_duration: float = 0.2
var _camera_shake_intensity: float = 0.0
var _shake_rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("player")
	_shake_rng.randomize()
	_configure_collision()
	_build_components()
	if not EventBus.equipped_item_changed.is_connected(_on_equipped_item_changed):
		EventBus.equipped_item_changed.connect(_on_equipped_item_changed)
	if not EventBus.ui_modal_toggled.is_connected(_on_ui_modal_toggled):
		EventBus.ui_modal_toggled.connect(_on_ui_modal_toggled)
	if not EventBus.shelter_damaged.is_connected(_on_shelter_damaged):
		EventBus.shelter_damaged.connect(_on_shelter_damaged)
	if not EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.connect(_on_game_over_triggered)
	if not EventBus.victory_triggered.is_connected(_on_victory_triggered):
		EventBus.victory_triggered.connect(_on_victory_triggered)
	if not EventBus.endless_mode_entered.is_connected(_on_endless_mode_entered):
		EventBus.endless_mode_entered.connect(_on_endless_mode_entered)
	_apply_equipped_tool_visual(Config.DEFAULT_EQUIPPED_TOOL)
	_set_mouse_captured(true)


func _exit_tree() -> void:
	if EventBus.equipped_item_changed.is_connected(_on_equipped_item_changed):
		EventBus.equipped_item_changed.disconnect(_on_equipped_item_changed)
	if EventBus.ui_modal_toggled.is_connected(_on_ui_modal_toggled):
		EventBus.ui_modal_toggled.disconnect(_on_ui_modal_toggled)
	if EventBus.shelter_damaged.is_connected(_on_shelter_damaged):
		EventBus.shelter_damaged.disconnect(_on_shelter_damaged)
	if EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.disconnect(_on_game_over_triggered)
	if EventBus.victory_triggered.is_connected(_on_victory_triggered):
		EventBus.victory_triggered.disconnect(_on_victory_triggered)
	if EventBus.endless_mode_entered.is_connected(_on_endless_mode_entered):
		EventBus.endless_mode_entered.disconnect(_on_endless_mode_entered)


func set_world_refs(shelter_mgr: Node3D, day_night: Node, hud_ref: CanvasLayer) -> void:
	_shelter_manager = shelter_mgr
	_day_night_cycle = day_night
	_hud = hud_ref


func _configure_collision() -> void:
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(Config.LAYER_PLAYER, true)
	# 仅与 world（Layer 1）碰撞，绝不与 shield_barrier（Layer 6）碰撞，确保玩家自由进出保护罩
	set_collision_mask_value(Config.LAYER_WORLD, true)


func _build_components() -> void:
	_collision_shape = CollisionShape3D.new()
	_collision_shape.name = "BodyCollision"
	var capsule := CapsuleShape3D.new()
	capsule.radius = Config.PLAYER_CAPSULE_RADIUS
	capsule.height = Config.PLAYER_CAPSULE_HEIGHT
	_collision_shape.shape = capsule
	_collision_shape.position = Vector3(0.0, Config.PLAYER_CAPSULE_HEIGHT * 0.5, 0.0)
	add_child(_collision_shape)

	_survival_stats = SurvivalStatsScript.new()
	_survival_stats.name = "SurvivalStats"
	add_child(_survival_stats)

	_head_pivot = Node3D.new()
	_head_pivot.name = "HeadPivot"
	_head_pivot.position = Vector3(0.0, Config.PLAYER_EYE_HEIGHT, 0.0)
	add_child(_head_pivot)

	_camera = Camera3D.new()
	_camera.name = "PlayerCamera"
	_camera.fov = 75.0
	_camera.near = 0.05
	_camera.far = 160.0
	_camera.current = true
	_head_pivot.add_child(_camera)

	_build_interact_ray()
	_build_all_tool_viewmodels()


func _build_interact_ray() -> void:
	var tool_cfg: Dictionary = Config.get_tool_config(Config.DEFAULT_EQUIPPED_TOOL)
	var tool_range: float = float(tool_cfg.get("range", 3.0))

	_interact_ray = RayCast3D.new()
	_interact_ray.name = "InteractRay"
	_interact_ray.target_position = Vector3(0.0, 0.0, -tool_range)
	_interact_ray.collision_mask = 0
	# 检测 Layer 3（interactable）与 Layer 5（enemy），保持不检测 Layer 1（world）
	_interact_ray.set_collision_mask_value(Config.LAYER_INTERACTABLE, true)
	_interact_ray.set_collision_mask_value(Config.LAYER_ENEMY, true)
	_interact_ray.collide_with_bodies = true
	_interact_ray.collide_with_areas = false
	_interact_ray.enabled = true
	_camera.add_child(_interact_ray)

	# 轻量辅助射线：仅在屋内修补时检测 Layer 1（ShelterWorldBody 内墙）
	_repair_wall_ray = RayCast3D.new()
	_repair_wall_ray.name = "RepairWallRay"
	_repair_wall_ray.target_position = Vector3(0.0, 0.0, -3.0)
	_repair_wall_ray.collision_mask = 0
	_repair_wall_ray.set_collision_mask_value(Config.LAYER_WORLD, true)
	_repair_wall_ray.collide_with_bodies = true
	_repair_wall_ray.collide_with_areas = false
	_repair_wall_ray.enabled = true
	_camera.add_child(_repair_wall_ray)


func _build_all_tool_viewmodels() -> void:
	_hand_pivot = Node3D.new()
	_hand_pivot.name = "HandToolPivot"
	_hand_pivot.position = HAND_REST_POS
	_hand_pivot.rotation_degrees = HAND_REST_ROT_DEG
	_camera.add_child(_hand_pivot)

	_tool_visuals.clear()
	_tool_visuals["rusty_hatchet"] = _build_rusty_hatchet_mesh()
	_tool_visuals["stone_axe"] = _build_stone_axe_mesh()
	_tool_visuals["iron_axe"] = _build_iron_axe_mesh()
	_tool_visuals["wooden_spear"] = _build_wooden_spear_mesh()
	_tool_visuals["torch"] = _build_torch_mesh()
	_tool_visuals["iron_dagger"] = _build_iron_dagger_mesh()

	for key: Variant in _tool_visuals.keys():
		var model: Node3D = _tool_visuals[key] as Node3D
		model.visible = false
		_hand_pivot.add_child(model)


func _build_rusty_hatchet_mesh() -> Node3D:
	var root := Node3D.new()
	root.name = "RustyHatchetMesh"

	var handle_mat := _make_tool_mat(Color(0.42, 0.29, 0.17), 0.92)
	var grip_mat := _make_tool_mat(Color(0.24, 0.16, 0.11), 0.95)
	var rusty_iron_mat := _make_tool_mat(Color(0.42, 0.25, 0.18), 0.84, 0.40)
	var blade_edge_mat := _make_tool_mat(Color(0.58, 0.52, 0.47), 0.65, 0.55)
	var rust_spot_mat := _make_tool_mat(Color(0.54, 0.24, 0.11), 0.92)

	_add_viewmodel_box(root, "HandleShaft", Vector3(0.040, 0.42, 0.048), Vector3(0.0, 0.0, 0.0), handle_mat)
	_add_viewmodel_box(root, "HandleGrip", Vector3(0.046, 0.13, 0.054), Vector3(0.0, -0.14, 0.0), grip_mat)
	_add_viewmodel_box(root, "AxeHeadBase", Vector3(0.052, 0.12, 0.16), Vector3(0.0, 0.16, -0.055), rusty_iron_mat)
	_add_viewmodel_box(root, "AxePoll", Vector3(0.048, 0.095, 0.045), Vector3(0.0, 0.16, 0.04), rusty_iron_mat)
	_add_viewmodel_box(root, "AxeBladeEdge", Vector3(0.022, 0.145, 0.065), Vector3(0.0, 0.155, -0.155), blade_edge_mat)
	_add_viewmodel_box(root, "RustPatchLeft", Vector3(0.008, 0.065, 0.085), Vector3(-0.028, 0.165, -0.06), rust_spot_mat)
	_add_viewmodel_box(root, "RustPatchRight", Vector3(0.008, 0.055, 0.075), Vector3(0.028, 0.15, -0.05), rust_spot_mat)
	return root


func _build_stone_axe_mesh() -> Node3D:
	var root := Node3D.new()
	root.name = "StoneAxeMesh"

	var handle_mat := _make_tool_mat(Color(0.49, 0.35, 0.20), 0.90)
	var lash_mat := _make_tool_mat(Color(0.62, 0.50, 0.34), 0.95)
	var stone_mat := _make_tool_mat(Color(0.52, 0.53, 0.55), 0.92)
	var stone_edge := _make_tool_mat(Color(0.66, 0.67, 0.69), 0.85)

	_add_viewmodel_box(root, "HandleShaft", Vector3(0.044, 0.48, 0.050), Vector3(0.0, 0.02, 0.0), handle_mat)
	_add_viewmodel_box(root, "LashingWrap", Vector3(0.060, 0.11, 0.085), Vector3(0.0, 0.19, -0.01), lash_mat)
	_add_viewmodel_box(root, "StoneHead", Vector3(0.068, 0.135, 0.19), Vector3(0.0, 0.19, -0.07), stone_mat)
	_add_viewmodel_box(root, "StoneEdge", Vector3(0.036, 0.155, 0.070), Vector3(0.0, 0.185, -0.175), stone_edge)
	return root


func _build_iron_axe_mesh() -> Node3D:
	var root := Node3D.new()
	root.name = "IronAxeMesh"

	var handle_mat := _make_tool_mat(Color(0.35, 0.24, 0.15), 0.88)
	var grip_mat := _make_tool_mat(Color(0.18, 0.14, 0.12), 0.94)
	var iron_mat := _make_tool_mat(Color(0.36, 0.40, 0.45), 0.45, 0.78)
	var edge_mat := _make_tool_mat(Color(0.76, 0.80, 0.85), 0.28, 0.88)

	_add_viewmodel_box(root, "HandleShaft", Vector3(0.044, 0.52, 0.050), Vector3(0.0, 0.04, 0.0), handle_mat)
	_add_viewmodel_box(root, "HandleGrip", Vector3(0.050, 0.15, 0.056), Vector3(0.0, -0.15, 0.0), grip_mat)
	_add_viewmodel_box(root, "IronHead", Vector3(0.058, 0.145, 0.20), Vector3(0.0, 0.21, -0.07), iron_mat)
	_add_viewmodel_box(root, "IronPoll", Vector3(0.054, 0.11, 0.055), Vector3(0.0, 0.21, 0.05), iron_mat)
	_add_viewmodel_box(root, "IronBladeEdge", Vector3(0.020, 0.185, 0.080), Vector3(0.0, 0.205, -0.195), edge_mat)
	return root


func _build_wooden_spear_mesh() -> Node3D:
	var root := Node3D.new()
	root.name = "WoodenSpearMesh"

	var pole_mat := _make_tool_mat(Color(0.50, 0.36, 0.21), 0.90)
	var bind_mat := _make_tool_mat(Color(0.30, 0.21, 0.14), 0.95)
	var tip_mat := _make_tool_mat(Color(0.58, 0.59, 0.60), 0.82)

	# 前伸细长木杆 + 绑绳 + 尖石矛头
	var pole := _add_viewmodel_box(root, "SpearShaft", Vector3(0.036, 0.036, 0.96), Vector3(-0.02, 0.02, -0.20), pole_mat)
	pole.rotation_degrees = Vector3(6.0, 6.0, 0.0)
	_add_viewmodel_box(root, "SpearBinding", Vector3(0.048, 0.048, 0.09), Vector3(-0.05, 0.06, -0.63), bind_mat)
	var tip_base := _add_viewmodel_box(root, "SpearTipBase", Vector3(0.052, 0.028, 0.14), Vector3(-0.06, 0.075, -0.73), tip_mat)
	tip_base.rotation_degrees = Vector3(6.0, 6.0, 0.0)
	var tip_point := _add_viewmodel_box(root, "SpearTipPoint", Vector3(0.028, 0.018, 0.11), Vector3(-0.07, 0.086, -0.84), tip_mat)
	tip_point.rotation_degrees = Vector3(6.0, 6.0, 0.0)
	return root


func _build_torch_mesh() -> Node3D:
	var root := Node3D.new()
	root.name = "TorchMesh"

	var stick_mat := _make_tool_mat(Color(0.40, 0.27, 0.16), 0.93)
	var wrap_mat := _make_tool_mat(Color(0.34, 0.22, 0.14), 0.95)
	var flame_outer := StandardMaterial3D.new()
	flame_outer.albedo_color = Color(1.0, 0.52, 0.16)
	flame_outer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var flame_core := StandardMaterial3D.new()
	flame_core.albedo_color = Color(1.0, 0.88, 0.36)
	flame_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_add_viewmodel_box(root, "TorchStick", Vector3(0.044, 0.42, 0.044), Vector3(0.0, -0.02, 0.0), stick_mat)
	_add_viewmodel_box(root, "TorchClothWrap", Vector3(0.064, 0.11, 0.064), Vector3(0.0, 0.19, 0.0), wrap_mat)
	_torch_flame_mesh = _add_viewmodel_box(root, "TorchFlameOuter", Vector3(0.088, 0.14, 0.088), Vector3(0.0, 0.30, 0.0), flame_outer)
	_add_viewmodel_box(root, "TorchFlameCore", Vector3(0.052, 0.10, 0.052), Vector3(0.0, 0.29, 0.0), flame_core)

	# 手持暖色照明光（严格关闭阴影，保护 4GB 显存帧率，为 Slice 4 夜晚铺路）
	_torch_light = OmniLight3D.new()
	_torch_light.name = "TorchOmniLight"
	_torch_light.light_color = Color(1.0, 0.68, 0.34)
	_torch_light.light_energy = 1.35
	_torch_light.omni_range = 9.0
	_torch_light.omni_attenuation = 1.3
	_torch_light.shadow_enabled = false
	_torch_light.position = Vector3(0.0, 0.34, -0.06)
	root.add_child(_torch_light)
	return root


func _build_iron_dagger_mesh() -> Node3D:
	var root := Node3D.new()
	root.name = "IronDaggerMesh"

	var grip_mat := _make_tool_mat(Color(0.24, 0.16, 0.12), 0.94)
	var guard_mat := _make_tool_mat(Color(0.32, 0.35, 0.39), 0.50, 0.72)
	var blade_mat := _make_tool_mat(Color(0.76, 0.80, 0.86), 0.26, 0.90)

	_add_viewmodel_box(root, "DaggerGrip", Vector3(0.036, 0.18, 0.042), Vector3(0.0, -0.08, 0.0), grip_mat)
	_add_viewmodel_box(root, "DaggerGuard", Vector3(0.11, 0.028, 0.052), Vector3(0.0, 0.02, 0.0), guard_mat)
	var blade := _add_viewmodel_box(root, "DaggerBlade", Vector3(0.018, 0.26, 0.056), Vector3(0.0, 0.155, -0.01), blade_mat)
	blade.rotation_degrees = Vector3(-10.0, 0.0, 0.0)
	var tip := _add_viewmodel_box(root, "DaggerTip", Vector3(0.014, 0.09, 0.034), Vector3(0.0, 0.305, -0.035), blade_mat)
	tip.rotation_degrees = Vector3(-10.0, 0.0, 0.0)
	return root


func _make_tool_mat(col: Color, roughness_val: float, metallic_val: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = roughness_val
	mat.metallic = metallic_val
	return mat


func _add_viewmodel_box(
	parent: Node3D,
	part_name: String,
	box_size: Vector3,
	pos: Vector3,
	mat: Material
) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = part_name
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box := BoxMesh.new()
	box.size = box_size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	parent.add_child(mesh_inst)
	return mesh_inst


func _on_equipped_item_changed(item_id: String) -> void:
	_apply_equipped_tool_visual(item_id)


func _apply_equipped_tool_visual(item_id: String) -> void:
	var target_id: String = item_id if _tool_visuals.has(item_id) else Config.DEFAULT_EQUIPPED_TOOL
	for key: Variant in _tool_visuals.keys():
		var model: Node3D = _tool_visuals[key] as Node3D
		var is_active: bool = (String(key) == target_id)
		model.visible = is_active
		if is_active:
			_active_tool_visual = model

	var tool_cfg: Dictionary = Config.get_tool_config(target_id)
	var tool_range: float = float(tool_cfg.get("range", 3.0))
	if _interact_ray != null:
		_interact_ray.target_position = Vector3(0.0, 0.0, -tool_range)
	if _torch_light != null:
		_torch_light.visible = bool(tool_cfg.get("emits_light", false))


func _on_ui_modal_toggled(is_open: bool) -> void:
	_is_modal_open = is_open
	_skip_hold_swing_until_release = true
	if is_open:
		_reset_repair_state()
	if not _is_game_over and not _is_victory_open:
		_set_mouse_captured(not is_open)


func _on_shelter_damaged(raw_atk: int, _actual_dmg: int, _cur_hp: int, _max_hp: int, blocked: bool) -> void:
	if _is_game_over or _is_victory_open:
		return
	if not blocked:
		if raw_atk >= 24:
			# Lv3 狂暴野狗头领攻屋：更强的撞击感与镜头微震
			_trigger_camera_shake(0.30, 0.056)
		else:
			_trigger_camera_shake(0.22, 0.032)
	elif _is_player_indoors():
		_trigger_camera_shake(0.11, 0.010)


func _on_game_over_triggered(_reason: String) -> void:
	_is_game_over = true
	_reset_repair_state()
	_last_hover_signature = ""
	EventBus.target_hovered.emit({"valid": false})
	_set_mouse_captured(false)


func _on_victory_triggered(_stats_summary: Dictionary) -> void:
	_is_victory_open = true
	_skip_hold_swing_until_release = true
	_reset_repair_state()
	_last_hover_signature = ""
	EventBus.target_hovered.emit({"valid": false})
	_set_mouse_captured(false)


func _on_endless_mode_entered() -> void:
	_is_victory_open = false
	_skip_hold_swing_until_release = true
	if not _is_game_over and not _is_modal_open:
		_set_mouse_captured(true)


func apply_monster_damage(raw_dmg: int, attacker_name: String = "") -> void:
	if _is_game_over or _is_victory_open or raw_dmg <= 0:
		return
	_trigger_camera_shake(0.24, 0.048)
	if _survival_stats != null:
		_survival_stats.apply_damage(float(raw_dmg), attacker_name)


func _trigger_camera_shake(duration: float, intensity: float) -> void:
	_camera_shake_duration = maxf(0.05, duration)
	_camera_shake_timer = maxf(_camera_shake_timer, duration)
	_camera_shake_intensity = maxf(_camera_shake_intensity, intensity)


func _update_camera_shake(delta: float) -> void:
	if _camera == null:
		return
	if _camera_shake_timer > 0.0:
		_camera_shake_timer = maxf(0.0, _camera_shake_timer - delta)
		var falloff: float = _camera_shake_timer / maxf(0.01, _camera_shake_duration)
		var amp: float = _camera_shake_intensity * falloff
		_camera.position = Vector3(
			_shake_rng.randf_range(-amp, amp),
			_shake_rng.randf_range(-amp, amp),
			0.0
		)
		if _camera_shake_timer <= 0.0:
			_camera_shake_intensity = 0.0
			_camera.position = Vector3.ZERO
	elif _camera.position != Vector3.ZERO:
		_camera.position = Vector3.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if _is_game_over or _is_victory_open:
		return

	# 调试快捷键随时可用（便于本地试玩快速验证）
	if event.is_action_pressed("debug_grant_supplies") and not event.is_echo():
		if _survival_stats != null:
			_survival_stats.debug_grant_test_supplies()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("debug_drain_stats") and not event.is_echo():
		if _survival_stats != null:
			_survival_stats.debug_drain_needs()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("debug_refill_stats") and not event.is_echo():
		if _survival_stats != null:
			_survival_stats.debug_refill_all()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("debug_next_phase") and not event.is_echo():
		if _day_night_cycle != null and _day_night_cycle.has_method("advance_to_next_phase"):
			_day_night_cycle.advance_to_next_phase()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("debug_jump_day4_dusk") and not event.is_echo():
		if _day_night_cycle != null and _day_night_cycle.has_method("jump_to_day_hour"):
			_day_night_cycle.jump_to_day_hour(4, 18.5)
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("debug_jump_day7_dusk") and not event.is_echo():
		if _day_night_cycle != null and _day_night_cycle.has_method("jump_to_day_hour"):
			_day_night_cycle.jump_to_day_hour(7, 18.5)
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("toggle_chat") and not event.is_echo():
		if _hud != null and _hud.has_method("toggle_chat_history"):
			_hud.toggle_chat_history()
		get_viewport().set_input_as_handled()
		return

	if _is_modal_open:
		return

	if event.is_action_pressed("use_water") and not event.is_echo():
		if _survival_stats != null:
			_survival_stats.consume_water()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("use_bread") and not event.is_echo():
		if _survival_stats != null:
			_survival_stats.consume_bread()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("use_cooked_meat") and not event.is_echo():
		if _survival_stats != null:
			_survival_stats.consume_cooked_meat()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("switch_tool") and not event.is_echo():
		if _survival_stats != null:
			_survival_stats.cycle_equipped_tool(1)
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("interact") and not event.is_echo():
		if try_interact():
			get_viewport().set_input_as_handled()
		return

	if _is_headless():
		return

	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			_set_mouse_captured(false)
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton:
		var mouse_btn: InputEventMouseButton = event as InputEventMouseButton
		if mouse_btn.button_index == MOUSE_BUTTON_LEFT:
			if mouse_btn.pressed:
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					_set_mouse_captured(true)
					_skip_hold_swing_until_release = true
				else:
					try_primary_action()
				get_viewport().set_input_as_handled()
			else:
				_skip_hold_swing_until_release = false
			return
		elif mouse_btn.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if mouse_btn.button_index == MOUSE_BUTTON_WHEEL_UP:
				if _survival_stats != null:
					_survival_stats.cycle_equipped_tool(-1)
				get_viewport().set_input_as_handled()
				return
			elif mouse_btn.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				if _survival_stats != null:
					_survival_stats.cycle_equipped_tool(1)
				get_viewport().set_input_as_handled()
				return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		rotate_y(-motion.relative.x * Config.PLAYER_MOUSE_SENSITIVITY)
		_pitch_rad = clampf(
			_pitch_rad - motion.relative.y * Config.PLAYER_MOUSE_SENSITIVITY,
			deg_to_rad(Config.PLAYER_PITCH_MIN_DEG),
			deg_to_rad(Config.PLAYER_PITCH_MAX_DEG)
		)
		if _head_pivot != null:
			_head_pivot.rotation.x = _pitch_rad


func _process(delta: float) -> void:
	if _swing_cooldown_timer > 0.0:
		_swing_cooldown_timer = maxf(0.0, _swing_cooldown_timer - delta)
	if _repair_warn_cooldown > 0.0:
		_repair_warn_cooldown = maxf(0.0, _repair_warn_cooldown - delta)

	_update_camera_shake(delta)
	_update_hand_walk_bob(delta)
	_update_torch_flicker(delta)

	if not _is_headless() and not _is_modal_open and not _is_game_over and not _is_victory_open and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if not Input.is_action_pressed("primary_action"):
			_skip_hold_swing_until_release = false
		elif not _skip_hold_swing_until_release and _swing_cooldown_timer <= 0.0:
			try_primary_action()


func _physics_process(delta: float) -> void:
	if _is_game_over or _is_victory_open:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= Config.PLAYER_GRAVITY * delta
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y -= Config.PLAYER_GRAVITY * delta
	elif not _is_modal_open and Input.is_action_just_pressed("jump"):
		velocity.y = Config.PLAYER_JUMP_VELOCITY

	var wish_dir: Vector3 = Vector3.ZERO
	if not _is_modal_open:
		var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		wish_dir = global_basis * Vector3(input_vec.x, 0.0, input_vec.y)
		wish_dir.y = 0.0
		if wish_dir.length_squared() > 0.0001:
			wish_dir = wish_dir.normalized()

	var accel: float = Config.PLAYER_GROUND_ACCEL if is_on_floor() else Config.PLAYER_AIR_ACCEL
	var blend: float = clampf(accel * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, wish_dir.x * Config.PLAYER_MOVE_SPEED, blend)
	velocity.z = lerpf(velocity.z, wish_dir.z * Config.PLAYER_MOVE_SPEED, blend)

	move_and_slide()
	_process_indoor_repair(delta)
	_update_hover_target(false)


func _update_hand_walk_bob(delta: float) -> void:
	if _active_tool_visual == null:
		return
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.4 and not _is_modal_open and not _is_game_over and not _is_victory_open:
		_walk_bob_time += delta * (6.5 + horiz_speed * 0.7)
		var bob_x: float = cos(_walk_bob_time * 0.5) * 0.010
		var bob_y: float = absf(sin(_walk_bob_time * 0.5)) * 0.014
		_active_tool_visual.position = _active_tool_visual.position.lerp(Vector3(bob_x, -bob_y, 0.0), clampf(10.0 * delta, 0.0, 1.0))
	else:
		_active_tool_visual.position = _active_tool_visual.position.lerp(Vector3.ZERO, clampf(8.0 * delta, 0.0, 1.0))


func _update_torch_flicker(delta: float) -> void:
	if _torch_light == null or not _torch_light.visible:
		return
	_torch_flicker_time += delta * 6.5
	_torch_light.light_energy = 1.35 + sin(_torch_flicker_time) * 0.12 + sin(_torch_flicker_time * 2.1) * 0.06
	if _torch_flame_mesh != null:
		var sy: float = 1.0 + sin(_torch_flicker_time * 1.4) * 0.12
		_torch_flame_mesh.scale = Vector3(1.0, sy, 1.0)


func try_interact() -> bool:
	if _is_game_over or _is_modal_open or _interact_ray == null:
		return false
	_interact_ray.force_raycast_update()
	if not _interact_ray.is_colliding():
		return false
	var hit_point: Vector3 = _interact_ray.get_collision_point()
	if _camera != null and _camera.global_position.distance_to(hit_point) > MAX_STATION_INTERACT_DIST:
		return false
	var collider: Object = _interact_ray.get_collider()
	if collider != null and collider.has_method("interact"):
		var ok: bool = bool(collider.interact(self))
		_update_hover_target(true)
		return ok
	return false


func try_primary_action() -> bool:
	if _is_game_over or _is_modal_open or _swing_cooldown_timer > 0.0:
		return false

	var tool_cfg: Dictionary = _survival_stats.get_equipped_tool_config() if _survival_stats != null else Config.get_tool_config(Config.DEFAULT_EQUIPPED_TOOL)
	var tool_id: String = String(tool_cfg.get("id", Config.DEFAULT_EQUIPPED_TOOL))
	_swing_cooldown_timer = float(tool_cfg.get("cooldown", 0.45))
	_play_tool_swing_animation(tool_id)

	if _interact_ray != null:
		_interact_ray.force_raycast_update()
		if _interact_ray.is_colliding():
			var collider: Object = _interact_ray.get_collider()
			if collider != null and collider.has_method("apply_hit"):
				var info: Dictionary = collider.get_interact_info() if collider.has_method("get_interact_info") else {}
				var kind: String = String(info.get("kind", "gatherable"))
				if kind == "enemy":
					var atk_dmg: int = int(tool_cfg.get("attack_damage", 8))
					if tool_id == "torch":
						collider.apply_hit(atk_dmg, global_position, Config.TORCH_KNOCKBACK_STRENGTH, Config.TORCH_STUN_DURATION)
					else:
						collider.apply_hit(atk_dmg, global_position, 0.0, 0.0)
				elif kind == "animal":
					var atk_dmg: int = int(tool_cfg.get("attack_damage", 8))
					collider.apply_hit(atk_dmg, global_position)
				else:
					var node_type: String = String(info.get("node_type", "tree"))
					var mining_tier: int = int(tool_cfg.get("mining_tier", 0))
					var gather_dmg: int = _get_gather_efficiency(tool_cfg, node_type)
					collider.apply_hit(gather_dmg, global_position, mining_tier)
				_update_hover_target(true)
	return true


func _get_gather_efficiency(tool_cfg: Dictionary, node_type: String) -> int:
	match node_type:
		"iron_ore":
			return int(tool_cfg.get("iron_efficiency", 0))
		"rock":
			return int(tool_cfg.get("stone_efficiency", tool_cfg.get("gather_damage", 10)))
		_:
			return int(tool_cfg.get("wood_efficiency", tool_cfg.get("gather_damage", 10)))


func _play_tool_swing_animation(tool_id: String) -> void:
	if _hand_pivot == null or not is_inside_tree():
		return
	if _swing_tween != null and _swing_tween.is_valid():
		_swing_tween.kill()

	_hand_pivot.position = HAND_REST_POS
	_hand_pivot.rotation_degrees = HAND_REST_ROT_DEG
	_swing_tween = create_tween()

	if tool_id == "wooden_spear":
		# 长矛前刺动作
		_swing_tween.tween_property(_hand_pivot, "position", HAND_REST_POS + Vector3(0.02, -0.01, 0.08), 0.06)
		_swing_tween.tween_property(_hand_pivot, "position", HAND_REST_POS + Vector3(-0.04, 0.02, -0.22), 0.09)
		_swing_tween.parallel().tween_property(_hand_pivot, "rotation_degrees", HAND_REST_ROT_DEG + Vector3(-6.0, -4.0, 0.0), 0.09)
		_swing_tween.tween_property(_hand_pivot, "position", HAND_REST_POS, 0.20)
		_swing_tween.parallel().tween_property(_hand_pivot, "rotation_degrees", HAND_REST_ROT_DEG, 0.20)
	elif tool_id == "iron_dagger":
		# 铁制短刀快速斜斩
		_swing_tween.tween_property(_hand_pivot, "rotation_degrees", HAND_REST_ROT_DEG + Vector3(14.0, 22.0, -18.0), 0.04)
		_swing_tween.tween_property(_hand_pivot, "rotation_degrees", HAND_REST_ROT_DEG + Vector3(-42.0, -38.0, 32.0), 0.08)
		_swing_tween.parallel().tween_property(_hand_pivot, "position", HAND_REST_POS + Vector3(-0.11, -0.05, -0.10), 0.08)
		_swing_tween.tween_property(_hand_pivot, "rotation_degrees", HAND_REST_ROT_DEG, 0.16)
		_swing_tween.parallel().tween_property(_hand_pivot, "position", HAND_REST_POS, 0.16)
	else:
		# 斧头与火把前劈挥击
		_swing_tween.tween_property(_hand_pivot, "rotation_degrees", HAND_REST_ROT_DEG + Vector3(20.0, 8.0, -8.0), 0.06)
		_swing_tween.parallel().tween_property(_hand_pivot, "position", HAND_REST_POS + Vector3(0.03, 0.04, 0.03), 0.06)
		_swing_tween.tween_property(_hand_pivot, "rotation_degrees", HAND_REST_ROT_DEG + Vector3(-58.0, -24.0, 24.0), 0.10)
		_swing_tween.parallel().tween_property(_hand_pivot, "position", HAND_REST_POS + Vector3(-0.08, -0.07, -0.11), 0.10)
		_swing_tween.tween_property(_hand_pivot, "rotation_degrees", HAND_REST_ROT_DEG, 0.20)
		_swing_tween.parallel().tween_property(_hand_pivot, "position", HAND_REST_POS, 0.20)


# ==============================================================================
# Slice 4：屋内按住 E 持续修补（面向内墙或核心修补柱）
# ==============================================================================
func _is_player_indoors() -> bool:
	if _shelter_manager == null or not _shelter_manager.has_method("is_point_inside_interior"):
		return false
	return bool(_shelter_manager.is_point_inside_interior(global_position))


func _is_aiming_at_repairable_surface() -> bool:
	if _is_modal_open or _is_game_over or _shelter_manager == null:
		return false
	if not _is_player_indoors() or not bool(_shelter_manager.needs_repair()):
		return false

	if _interact_ray != null and _interact_ray.is_colliding():
		var col: Object = _interact_ray.get_collider()
		if col != null and col.has_method("get_interact_info"):
			var info: Dictionary = col.get_interact_info()
			if String(info.get("kind", "")) == "repair_pillar":
				return true
			# 如果瞄准了其他交互站/木门/生物，优先响应原交互，不抢占 E 键
			return false

	if _repair_wall_ray != null:
		_repair_wall_ray.force_raycast_update()
		if _repair_wall_ray.is_colliding():
			var wall_col: Object = _repair_wall_ray.get_collider()
			if wall_col is Node and (wall_col as Node).name == "ShelterWorldBody":
				return true
	return false


func _process_indoor_repair(delta: float) -> void:
	if not Input.is_action_pressed("interact") or not _is_aiming_at_repairable_surface():
		_reset_repair_state()
		return

	if _survival_stats == null or _shelter_manager == null:
		_reset_repair_state()
		return

	var spec: Dictionary = _shelter_manager.get_repair_spec()
	var item_id: String = String(spec.get("item_id", "wood"))
	var item_name: String = String(spec.get("item_name", "木材"))
	var cost: int = int(spec.get("cost", 1))
	if _survival_stats.get_item_count(item_id) < cost:
		_reset_repair_state()
		if _repair_warn_cooldown <= 0.0:
			_repair_warn_cooldown = 1.5
			EventBus.toast_requested.emit("缺少%s，无法修补庇护所" % item_name, "warn")
		return

	_repair_hold_elapsed += delta
	var ratio: float = clampf(_repair_hold_elapsed / Config.SHELTER_REPAIR_HOLD_DURATION, 0.0, 1.0)
	_is_showing_repair_bar = true
	if _hud != null and _hud.has_method("set_repair_progress"):
		_hud.set_repair_progress(true, ratio, "正在修补庇护所（消耗 %d %s）..." % [cost, item_name])

	if _repair_hold_elapsed >= Config.SHELTER_REPAIR_HOLD_DURATION:
		_repair_hold_elapsed -= Config.SHELTER_REPAIR_HOLD_DURATION
		_shelter_manager.try_repair_once(_survival_stats, true)
		_update_hover_target(true)
		if not bool(_shelter_manager.needs_repair()):
			_reset_repair_state()


func _reset_repair_state() -> void:
	_repair_hold_elapsed = 0.0
	if _is_showing_repair_bar:
		_is_showing_repair_bar = false
		if _hud != null and _hud.has_method("set_repair_progress"):
			_hud.set_repair_progress(false, 0.0, "")


func _build_repair_hover_info() -> Dictionary:
	var spec: Dictionary = _shelter_manager.get_repair_spec()
	return {
		"valid": true,
		"kind": "repair",
		"prompt_key": "按住 E",
		"action": "修补庇护所",
		"cost_text": "消耗 %d %s" % [int(spec.get("cost", 1)), String(spec.get("item_name", "木材"))],
		"name": "庇护所",
		"hp": int(_shelter_manager.get_current_durability()),
		"max_hp": int(_shelter_manager.get_max_durability()),
	}


func _update_hover_target(force: bool) -> void:
	if _interact_ray == null:
		return
	var info: Dictionary = {"valid": false}
	var signature: String = "none"

	if not _is_modal_open and not _is_game_over:
		var matched_interact_ray: bool = false
		if _interact_ray.is_colliding():
			var collider: Object = _interact_ray.get_collider()
			if collider != null and collider.has_method("get_interact_info"):
				var raw_info: Dictionary = collider.get_interact_info()
				if bool(raw_info.get("valid", false)):
					var kind: String = String(raw_info.get("kind", ""))
					var within_limit: bool = true
					if (kind == "station" or kind == "door" or kind == "repair_pillar") and _camera != null:
						within_limit = _camera.global_position.distance_to(_interact_ray.get_collision_point()) <= MAX_STATION_INTERACT_DIST
					if within_limit:
						matched_interact_ray = true
						if kind == "repair_pillar":
							if _shelter_manager != null and _is_player_indoors() and bool(_shelter_manager.needs_repair()):
								info = _build_repair_hover_info()
							else:
								info = {
									"valid": true,
									"kind": "info_only",
									"name": "庇护所修补柱（耐久已满）",
								}
						else:
							info = raw_info
						signature = "%d:%s:%s:%s:%d/%d" % [
							collider.get_instance_id(),
							String(info.get("kind", "")),
							String(info.get("action", "")),
							String(info.get("name", "")),
							int(info.get("hp", -1)),
							int(info.get("max_hp", -1)),
						]

		if not matched_interact_ray and _is_aiming_at_repairable_surface():
			info = _build_repair_hover_info()
			signature = "wall_repair:%d/%d:%s" % [
				int(info.get("hp", -1)),
				int(info.get("max_hp", -1)),
				String(info.get("cost_text", "")),
			]

	if force or signature != _last_hover_signature:
		_last_hover_signature = signature
		EventBus.target_hovered.emit(info)


func sync_initial_ui_state() -> void:
	if _survival_stats != null:
		_survival_stats.emit_all_states()
	_last_hover_signature = ""
	EventBus.target_hovered.emit({"valid": false})


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func _set_mouse_captured(captured: bool) -> void:
	if _is_headless():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func get_camera() -> Camera3D:
	return _camera


func get_interact_ray() -> RayCast3D:
	return _interact_ray


func get_survival_stats() -> SurvivalStatsScript:
	return _survival_stats


func get_hand_tool_pivot() -> Node3D:
	return _hand_pivot


func get_active_tool_mesh_name() -> String:
	return _active_tool_visual.name if _active_tool_visual != null else ""


func get_torch_light() -> OmniLight3D:
	return _torch_light


func is_modal_open() -> bool:
	return _is_modal_open


func is_game_over() -> bool:
	return _is_game_over


func is_victory_open() -> bool:
	return _is_victory_open


func get_pitch_degrees() -> float:
	return rad_to_deg(_pitch_rad)
