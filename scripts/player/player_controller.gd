extends CharacterBody3D
## 第一人称玩家控制器（Slice 1 + Slice 2）
## 负责 WASD 移动、重力与跳跃、鼠标平滑视角、Esc 释放鼠标、准星 Layer 3 射线检测、
## 生锈手斧灰盒挥击与生理背包快捷交互。

const Config = preload("res://scripts/core/game_config.gd")
const SurvivalStatsScript = preload("res://scripts/player/survival_stats.gd")

const HAND_REST_POS: Vector3 = Vector3(0.35, -0.31, -0.50)
const HAND_REST_ROT_DEG: Vector3 = Vector3(-8.0, -16.0, 8.0)

var _head_pivot: Node3D
var _camera: Camera3D
var _collision_shape: CollisionShape3D
var _interact_ray: RayCast3D
var _hand_pivot: Node3D
var _hatchet_visual: Node3D
var _survival_stats: SurvivalStatsScript

var _pitch_rad: float = 0.0
var _swing_cooldown_timer: float = 0.0
var _swing_tween: Tween
var _walk_bob_time: float = 0.0
var _skip_hold_swing_until_release: bool = false
var _last_hover_signature: String = ""


func _ready() -> void:
	add_to_group("player")
	_configure_collision()
	_build_components()
	_set_mouse_captured(true)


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
	_build_rusty_hatchet_viewmodel()


func _build_interact_ray() -> void:
	var tool_cfg: Dictionary = Config.get_tool_config(Config.DEFAULT_EQUIPPED_TOOL)
	var tool_range: float = float(tool_cfg.get("range", 3.0))

	_interact_ray = RayCast3D.new()
	_interact_ray.name = "InteractRay"
	_interact_ray.target_position = Vector3(0.0, 0.0, -tool_range)
	_interact_ray.collision_mask = 0
	# 严格仅检测 Layer 3（interactable：树木、碎石堆、白天生物）
	_interact_ray.set_collision_mask_value(Config.LAYER_INTERACTABLE, true)
	_interact_ray.collide_with_bodies = true
	_interact_ray.collide_with_areas = false
	_interact_ray.enabled = true
	_camera.add_child(_interact_ray)


func _build_rusty_hatchet_viewmodel() -> void:
	_hand_pivot = Node3D.new()
	_hand_pivot.name = "HandToolPivot"
	_hand_pivot.position = HAND_REST_POS
	_hand_pivot.rotation_degrees = HAND_REST_ROT_DEG
	_camera.add_child(_hand_pivot)

	_hatchet_visual = Node3D.new()
	_hatchet_visual.name = "RustyHatchetMesh"
	_hand_pivot.add_child(_hatchet_visual)

	var handle_mat := StandardMaterial3D.new()
	handle_mat.albedo_color = Color(0.42, 0.29, 0.17)
	handle_mat.roughness = 0.92

	var grip_mat := StandardMaterial3D.new()
	grip_mat.albedo_color = Color(0.24, 0.16, 0.11)
	grip_mat.roughness = 0.95

	var rusty_iron_mat := StandardMaterial3D.new()
	rusty_iron_mat.albedo_color = Color(0.42, 0.25, 0.18)
	rusty_iron_mat.metallic = 0.40
	rusty_iron_mat.roughness = 0.84

	var blade_edge_mat := StandardMaterial3D.new()
	blade_edge_mat.albedo_color = Color(0.58, 0.52, 0.47)
	blade_edge_mat.metallic = 0.55
	blade_edge_mat.roughness = 0.65

	var rust_spot_mat := StandardMaterial3D.new()
	rust_spot_mat.albedo_color = Color(0.54, 0.24, 0.11)
	rust_spot_mat.roughness = 0.92

	# 木质短斧柄
	_add_viewmodel_box(_hatchet_visual, "HandleShaft", Vector3(0.040, 0.42, 0.048), Vector3(0.0, 0.0, 0.0), handle_mat)
	# 底部防滑缠布握把
	_add_viewmodel_box(_hatchet_visual, "HandleGrip", Vector3(0.046, 0.13, 0.054), Vector3(0.0, -0.14, 0.0), grip_mat)
	# 斧头主铁块（生锈暗褐色）
	_add_viewmodel_box(_hatchet_visual, "AxeHeadBase", Vector3(0.052, 0.12, 0.16), Vector3(0.0, 0.16, -0.055), rusty_iron_mat)
	# 斧背尾锤
	_add_viewmodel_box(_hatchet_visual, "AxePoll", Vector3(0.048, 0.095, 0.045), Vector3(0.0, 0.16, 0.04), rusty_iron_mat)
	# 前探斧刃（偏薄磨损金属边）
	_add_viewmodel_box(_hatchet_visual, "AxeBladeEdge", Vector3(0.022, 0.145, 0.065), Vector3(0.0, 0.155, -0.155), blade_edge_mat)
	# 两侧锈斑细节
	_add_viewmodel_box(_hatchet_visual, "RustPatchLeft", Vector3(0.008, 0.065, 0.085), Vector3(-0.028, 0.165, -0.06), rust_spot_mat)
	_add_viewmodel_box(_hatchet_visual, "RustPatchRight", Vector3(0.008, 0.055, 0.075), Vector3(0.028, 0.15, -0.05), rust_spot_mat)


func _add_viewmodel_box(
	parent: Node3D,
	part_name: String,
	box_size: Vector3,
	pos: Vector3,
	mat: StandardMaterial3D
) -> void:
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = part_name
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box := BoxMesh.new()
	box.size = box_size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	parent.add_child(mesh_inst)


func _unhandled_input(event: InputEvent) -> void:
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

	_update_hand_walk_bob(delta)

	if not _is_headless() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if not Input.is_action_pressed("primary_action"):
			_skip_hold_swing_until_release = false
		elif not _skip_hold_swing_until_release and _swing_cooldown_timer <= 0.0:
			try_primary_action()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= Config.PLAYER_GRAVITY * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = Config.PLAYER_JUMP_VELOCITY

	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish_dir: Vector3 = global_basis * Vector3(input_vec.x, 0.0, input_vec.y)
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()

	var accel: float = Config.PLAYER_GROUND_ACCEL if is_on_floor() else Config.PLAYER_AIR_ACCEL
	var blend: float = clampf(accel * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, wish_dir.x * Config.PLAYER_MOVE_SPEED, blend)
	velocity.z = lerpf(velocity.z, wish_dir.z * Config.PLAYER_MOVE_SPEED, blend)

	move_and_slide()
	_update_hover_target(false)


func _update_hand_walk_bob(delta: float) -> void:
	if _hatchet_visual == null:
		return
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.4:
		_walk_bob_time += delta * (6.5 + horiz_speed * 0.7)
		var bob_x: float = cos(_walk_bob_time * 0.5) * 0.010
		var bob_y: float = absf(sin(_walk_bob_time * 0.5)) * 0.014
		_hatchet_visual.position = _hatchet_visual.position.lerp(Vector3(bob_x, -bob_y, 0.0), clampf(10.0 * delta, 0.0, 1.0))
	else:
		_hatchet_visual.position = _hatchet_visual.position.lerp(Vector3.ZERO, clampf(8.0 * delta, 0.0, 1.0))


func try_primary_action() -> bool:
	if _swing_cooldown_timer > 0.0:
		return false

	var tool_cfg: Dictionary = _survival_stats.get_equipped_tool_config() if _survival_stats != null else Config.get_tool_config(Config.DEFAULT_EQUIPPED_TOOL)
	_swing_cooldown_timer = float(tool_cfg.get("cooldown", 0.45))
	_play_hatchet_swing_animation()

	if _interact_ray != null:
		_interact_ray.force_raycast_update()
		if _interact_ray.is_colliding():
			var collider: Object = _interact_ray.get_collider()
			if collider != null and collider.has_method("apply_hit"):
				var info: Dictionary = collider.get_interact_info() if collider.has_method("get_interact_info") else {}
				var kind: String = String(info.get("kind", "gatherable"))
				var damage: int = int(tool_cfg.get("attack_damage", 10)) if kind == "animal" else int(tool_cfg.get("gather_damage", 10))
				collider.apply_hit(damage, global_position)
				_update_hover_target(true)
	return true


func _play_hatchet_swing_animation() -> void:
	if _hand_pivot == null or not is_inside_tree():
		return
	if _swing_tween != null and _swing_tween.is_valid():
		_swing_tween.kill()

	_hand_pivot.position = HAND_REST_POS
	_hand_pivot.rotation_degrees = HAND_REST_ROT_DEG

	_swing_tween = create_tween()
	# 轻微抬斧蓄力
	_swing_tween.tween_property(_hand_pivot, "rotation_degrees", HAND_REST_ROT_DEG + Vector3(20.0, 8.0, -8.0), 0.06)
	_swing_tween.parallel().tween_property(_hand_pivot, "position", HAND_REST_POS + Vector3(0.03, 0.04, 0.03), 0.06)

	# 快速前劈
	_swing_tween.tween_property(_hand_pivot, "rotation_degrees", HAND_REST_ROT_DEG + Vector3(-58.0, -24.0, 24.0), 0.10)
	_swing_tween.parallel().tween_property(_hand_pivot, "position", HAND_REST_POS + Vector3(-0.08, -0.07, -0.11), 0.10)

	# 平滑回正
	_swing_tween.tween_property(_hand_pivot, "rotation_degrees", HAND_REST_ROT_DEG, 0.22)
	_swing_tween.parallel().tween_property(_hand_pivot, "position", HAND_REST_POS, 0.22)


func _update_hover_target(force: bool) -> void:
	if _interact_ray == null:
		return
	var info: Dictionary = {"valid": false}
	var signature: String = "none"

	if _interact_ray.is_colliding():
		var collider: Object = _interact_ray.get_collider()
		if collider != null and collider.has_method("get_interact_info"):
			var raw_info: Dictionary = collider.get_interact_info()
			if bool(raw_info.get("valid", false)):
				info = raw_info
				signature = "%d:%s:%d/%d" % [
					collider.get_instance_id(),
					String(info.get("name", "")),
					int(info.get("hp", 0)),
					int(info.get("max_hp", 0)),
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


func get_pitch_degrees() -> float:
	return rad_to_deg(_pitch_rad)
