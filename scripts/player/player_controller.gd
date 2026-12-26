extends CharacterBody3D
## 第一人称玩家控制器（Slice 1）
## 负责 WASD 移动、重力与跳跃、鼠标平滑视角、Esc 释放与左键重新锁定鼠标。

const Config = preload("res://scripts/core/game_config.gd")

var _head_pivot: Node3D
var _camera: Camera3D
var _collision_shape: CollisionShape3D
var _pitch_rad: float = 0.0


func _ready() -> void:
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


func _unhandled_input(event: InputEvent) -> void:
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
		if mouse_btn.pressed and mouse_btn.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				_set_mouse_captured(true)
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


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func _set_mouse_captured(captured: bool) -> void:
	if _is_headless():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func get_camera() -> Camera3D:
	return _camera


func get_pitch_degrees() -> float:
	return rad_to_deg(_pitch_rad)
