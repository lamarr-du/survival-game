class_name DayAnimal
extends CharacterBody3D
## 白天普通生物灰盒实体（Slice 2：Lv1 小白兔 / Lv2 小鸡）
## 仅开启 Layer 3（interactable）供玩家准星与挥斧命中，移动与 Layer 1（world）碰撞，
## 并严格保持在保护罩外围空地范围内游走与受惊逃跑。

const Config = preload("res://scripts/core/game_config.gd")

enum State {
	IDLE,
	WANDER,
	FLEE,
}

const ANIMAL_GRAVITY: float = 14.0
const HIT_FLASH_DURATION: float = 0.13

static var _shared_hit_flash_mat: StandardMaterial3D

var animal_level: int = 1
var animal_id: String = "white_rabbit"
var animal_name: String = "小白兔"
var display_name: String = "Lv1 小白兔"
var max_health: int = 20
var current_health: int = 20
var drops: Dictionary = {}

var wander_speed: float = 1.35
var flee_speed: float = 4.2
var flee_speed_min: float = 3.9
var flee_speed_max: float = 4.5
var hop_velocity: float = 3.4
var hop_interval: float = 0.55
var zigzag_interval: float = 0.9
var alert_radius: float = 5.5
var safe_flee_distance: float = 13.0

var state: State = State.IDLE

var _rng := RandomNumberGenerator.new()
var _visual_root: Node3D
var _mesh_instances: Array[MeshInstance3D] = []
var _move_dir: Vector3 = Vector3.FORWARD
var _state_timer: float = 1.5
var _hop_timer: float = 0.2
var _zigzag_timer: float = 0.3
var _flee_min_timer: float = 0.0
var _current_flee_speed: float = 4.0
var _zigzag_angle_rad: float = 0.0
var _idle_bob_time: float = 0.0
var _last_threat_pos: Vector3 = Vector3.ZERO
var _has_threat_pos: bool = false
var _player_ref: Node3D
var _is_dead: bool = false
var _hit_tween: Tween
var _flash_timer: float = 0.0


func configure(level: int, seed_value: int = 0) -> void:
	animal_level = level
	var cfg: Dictionary = Config.get_day_animal_config(level)
	animal_id = String(cfg.get("id", "white_rabbit"))
	animal_name = String(cfg.get("name", "小白兔"))
	display_name = String(cfg.get("display_name", "Lv%d %s" % [level, animal_name]))
	max_health = int(cfg.get("max_health", 20))
	current_health = max_health
	drops = (cfg.get("drops", {}) as Dictionary).duplicate()

	wander_speed = float(cfg.get("wander_speed", 1.35))
	flee_speed = float(cfg.get("flee_speed", 4.2))
	flee_speed_min = float(cfg.get("flee_speed_min", flee_speed))
	flee_speed_max = float(cfg.get("flee_speed_max", flee_speed))
	hop_velocity = float(cfg.get("hop_velocity", 3.0))
	hop_interval = float(cfg.get("hop_interval", 0.6))
	zigzag_interval = float(cfg.get("zigzag_interval", 0.5))
	alert_radius = float(cfg.get("alert_radius", 5.2))
	safe_flee_distance = float(cfg.get("safe_flee_distance", 12.0))
	_current_flee_speed = flee_speed

	_rng.seed = seed_value if seed_value != 0 else (Config.WORLD_LAYOUT_SEED + level * 97)


func _ready() -> void:
	_configure_collision()
	_build_body()
	_pick_initial_state()


func _configure_collision() -> void:
	collision_layer = 0
	collision_mask = 0
	# 开启 Layer 3（interactable）供玩家准星射线与近战挥斧命中
	set_collision_layer_value(Config.LAYER_INTERACTABLE, true)
	# 移动仅与 Layer 1（world：地面、树木、碎石、木屋）碰撞
	set_collision_mask_value(Config.LAYER_WORLD, true)


func _build_body() -> void:
	if _visual_root != null:
		return

	# 适当放宽碰撞盒，确保第一人称下挥斧命中手感舒适不空挥
	var col := CollisionShape3D.new()
	col.name = "HitboxCollision"
	var box := BoxShape3D.new()
	if animal_level == 1:
		box.size = Vector3(0.68, 0.78, 0.82)
	else:
		box.size = Vector3(0.66, 0.76, 0.74)
	col.shape = box
	col.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	add_child(col)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	if animal_level == 1:
		_build_rabbit_visuals(_visual_root)
	else:
		_build_chicken_visuals(_visual_root)


func _build_rabbit_visuals(root: Node3D) -> void:
	var fur_white := _make_mat(Color(0.95, 0.95, 0.96), 0.88)
	var fur_soft := _make_mat(Color(0.89, 0.89, 0.91), 0.90)
	var ear_pink := _make_mat(Color(0.95, 0.72, 0.76), 0.85)
	var dark_eye := _make_mat(Color(0.10, 0.09, 0.11), 0.40)

	# 白色主体躯干
	_add_box_part(root, "Body", Vector3(0.34, 0.28, 0.50), Vector3(0.0, 0.20, 0.02), fur_white)
	# 略抬起的头部（朝向 -Z）
	_add_box_part(root, "Head", Vector3(0.24, 0.22, 0.24), Vector3(0.0, 0.35, -0.23), fur_white)
	# 两只醒目的竖直长耳（白耳廓 + 浅粉耳心）
	_add_box_part(root, "EarLeft", Vector3(0.065, 0.30, 0.08), Vector3(-0.075, 0.58, -0.21), fur_white)
	_add_box_part(root, "EarRight", Vector3(0.065, 0.30, 0.08), Vector3(0.075, 0.58, -0.21), fur_white)
	_add_box_part(root, "EarLeftInner", Vector3(0.032, 0.22, 0.025), Vector3(-0.075, 0.57, -0.245), ear_pink)
	_add_box_part(root, "EarRightInner", Vector3(0.032, 0.22, 0.025), Vector3(0.075, 0.57, -0.245), ear_pink)
	# 圆润白尾与浅粉鼻尖、黑眼睛
	_add_box_part(root, "Tail", Vector3(0.13, 0.13, 0.13), Vector3(0.0, 0.22, 0.29), fur_soft)
	_add_box_part(root, "Nose", Vector3(0.05, 0.04, 0.04), Vector3(0.0, 0.34, -0.36), ear_pink)
	_add_box_part(root, "EyeLeft", Vector3(0.03, 0.035, 0.03), Vector3(-0.12, 0.38, -0.28), dark_eye)
	_add_box_part(root, "EyeRight", Vector3(0.03, 0.035, 0.03), Vector3(0.12, 0.38, -0.28), dark_eye)
	# 前后小爪子
	_add_box_part(root, "PawFL", Vector3(0.08, 0.08, 0.12), Vector3(-0.11, 0.04, -0.15), fur_soft)
	_add_box_part(root, "PawFR", Vector3(0.08, 0.08, 0.12), Vector3(0.11, 0.04, -0.15), fur_soft)
	_add_box_part(root, "PawBL", Vector3(0.10, 0.09, 0.16), Vector3(-0.12, 0.045, 0.15), fur_soft)
	_add_box_part(root, "PawBR", Vector3(0.10, 0.09, 0.16), Vector3(0.12, 0.045, 0.15), fur_soft)


func _build_chicken_visuals(root: Node3D) -> void:
	var body_cream := _make_mat(Color(0.95, 0.85, 0.44), 0.88)
	var wing_warm := _make_mat(Color(0.87, 0.74, 0.34), 0.90)
	var comb_red := _make_mat(Color(0.86, 0.17, 0.15), 0.75)
	var beak_orange := _make_mat(Color(0.94, 0.56, 0.14), 0.80)
	var dark_eye := _make_mat(Color(0.09, 0.08, 0.08), 0.40)

	# 浅黄/米色小圆躯干与两侧小翅膀
	_add_box_part(root, "Body", Vector3(0.29, 0.25, 0.38), Vector3(0.0, 0.25, 0.0), body_cream)
	_add_box_part(root, "WingLeft", Vector3(0.05, 0.16, 0.24), Vector3(-0.17, 0.25, 0.01), wing_warm)
	_add_box_part(root, "WingRight", Vector3(0.05, 0.16, 0.24), Vector3(0.17, 0.25, 0.01), wing_warm)
	_add_box_part(root, "TailTuft", Vector3(0.14, 0.15, 0.12), Vector3(0.0, 0.35, 0.21), wing_warm)
	# 头部 + 醒目红色小鸡冠 + 垂肉 + 橙黄尖嘴
	_add_box_part(root, "Head", Vector3(0.20, 0.20, 0.20), Vector3(0.0, 0.41, -0.18), body_cream)
	_add_box_part(root, "Comb", Vector3(0.055, 0.11, 0.16), Vector3(0.0, 0.55, -0.17), comb_red)
	_add_box_part(root, "Wattle", Vector3(0.05, 0.07, 0.05), Vector3(0.0, 0.34, -0.28), comb_red)
	_add_box_part(root, "Beak", Vector3(0.075, 0.055, 0.14), Vector3(0.0, 0.40, -0.33), beak_orange)
	_add_box_part(root, "EyeLeft", Vector3(0.03, 0.03, 0.03), Vector3(-0.10, 0.44, -0.22), dark_eye)
	_add_box_part(root, "EyeRight", Vector3(0.03, 0.03, 0.03), Vector3(0.10, 0.44, -0.22), dark_eye)
	# 两只细橙色小脚
	_add_box_part(root, "LegLeft", Vector3(0.04, 0.14, 0.04), Vector3(-0.07, 0.07, 0.0), beak_orange)
	_add_box_part(root, "LegRight", Vector3(0.04, 0.14, 0.04), Vector3(0.07, 0.07, 0.0), beak_orange)
	_add_box_part(root, "FootLeft", Vector3(0.07, 0.025, 0.10), Vector3(-0.07, 0.012, -0.02), beak_orange)
	_add_box_part(root, "FootRight", Vector3(0.07, 0.025, 0.10), Vector3(0.07, 0.012, -0.02), beak_orange)


func _make_mat(col: Color, roughness_val: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = roughness_val
	return mat


func _add_box_part(
	parent: Node3D,
	part_name: String,
	box_size: Vector3,
	pos: Vector3,
	mat: StandardMaterial3D
) -> void:
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = part_name
	var box := BoxMesh.new()
	box.size = box_size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	parent.add_child(mesh_inst)
	_mesh_instances.append(mesh_inst)


func _pick_initial_state() -> void:
	var angle: float = _rng.randf_range(0.0, TAU)
	_move_dir = Vector3(cos(angle), 0.0, sin(angle)).normalized()
	rotation.y = atan2(-_move_dir.x, -_move_dir.z)
	if _rng.randf() < 0.5:
		state = State.IDLE
		_state_timer = _rng.randf_range(0.8, 2.2)
	else:
		state = State.WANDER
		_state_timer = _rng.randf_range(1.6, 3.6)


func _physics_process(delta: float) -> void:
	if _is_dead:
		return

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_set_hit_flash(false)

	var player: Node3D = _resolve_player()
	var dist_to_player: float = INF
	var player_pos: Vector3 = Vector3.ZERO
	if player != null:
		player_pos = player.global_position
		var delta_xz := Vector2(global_position.x - player_pos.x, global_position.z - player_pos.z)
		dist_to_player = delta_xz.length()
		if dist_to_player < alert_radius and state != State.FLEE:
			_enter_flee(player_pos)

	if not is_on_floor():
		velocity.y -= ANIMAL_GRAVITY * delta

	match state:
		State.IDLE:
			_process_idle(delta)
		State.WANDER:
			_process_wander(delta)
		State.FLEE:
			_process_flee(delta, player_pos, dist_to_player)

	move_and_slide()
	_enforce_clearing_bounds()


func _process_idle(delta: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, clampf(10.0 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, 0.0, clampf(10.0 * delta, 0.0, 1.0))
	_idle_bob_time += delta * 2.4
	if _visual_root != null:
		_visual_root.position.y = sin(_idle_bob_time) * 0.015

	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_wander()


func _process_wander(delta: float) -> void:
	if _visual_root != null:
		_visual_root.position.y = lerpf(_visual_root.position.y, 0.0, clampf(10.0 * delta, 0.0, 1.0))

	if is_on_wall():
		_pick_safe_wander_dir()

	_move_dir = _steer_within_bounds(_move_dir)
	var target_vel := _move_dir * wander_speed
	velocity.x = lerpf(velocity.x, target_vel.x, clampf(8.0 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, target_vel.z, clampf(8.0 * delta, 0.0, 1.0))
	_face_direction(_move_dir, delta, 7.0)

	# 小白兔漫步时偶尔轻跳一小步，增强生物辨识度
	if animal_level == 1 and is_on_floor():
		_hop_timer -= delta
		if _hop_timer <= 0.0:
			velocity.y = hop_velocity * 0.48
			_hop_timer = _rng.randf_range(1.1, 2.0)

	_state_timer -= delta
	if _state_timer <= 0.0:
		state = State.IDLE
		_state_timer = _rng.randf_range(1.2, 3.0)


func _process_flee(delta: float, player_pos: Vector3, dist_to_player: float) -> void:
	if _visual_root != null:
		_visual_root.position.y = lerpf(_visual_root.position.y, 0.0, clampf(12.0 * delta, 0.0, 1.0))

	_flee_min_timer = maxf(0.0, _flee_min_timer - delta)
	var threat_pos: Vector3 = player_pos if dist_to_player < INF else _last_threat_pos
	var away := Vector3(global_position.x - threat_pos.x, 0.0, global_position.z - threat_pos.z)
	if away.length_squared() < 0.001:
		away = _move_dir
	else:
		away = away.normalized()

	if animal_level == 1:
		# Lv1 小白兔：短距快跑 + 连续跳跃冲刺
		_zigzag_timer -= delta
		if _zigzag_timer <= 0.0:
			_zigzag_angle_rad = _rng.randf_range(-0.22, 0.22)
			_current_flee_speed = _rng.randf_range(flee_speed_min, flee_speed_max)
			_zigzag_timer = zigzag_interval

		var desired_dir := away.rotated(Vector3.UP, _zigzag_angle_rad)
		desired_dir = _steer_within_bounds(desired_dir)
		_move_dir = desired_dir

		if is_on_floor():
			_hop_timer -= delta
			if _hop_timer <= 0.0:
				velocity.y = hop_velocity
				_hop_timer = hop_interval
	else:
		# Lv2 小鸡：受惊时频繁变向乱窜 + 变速，但冲刺爆发不如兔子
		_zigzag_timer -= delta
		if _zigzag_timer <= 0.0 or is_on_wall():
			var sign_dir: float = -1.0 if _rng.randf() < 0.5 else 1.0
			_zigzag_angle_rad = sign_dir * _rng.randf_range(0.45, 0.95)
			_current_flee_speed = _rng.randf_range(flee_speed_min, flee_speed_max)
			_zigzag_timer = zigzag_interval * _rng.randf_range(0.75, 1.25)

		var desired_dir := away.rotated(Vector3.UP, _zigzag_angle_rad)
		desired_dir = _steer_within_bounds(desired_dir)
		_move_dir = desired_dir

		if is_on_floor():
			_hop_timer -= delta
			if _hop_timer <= 0.0:
				velocity.y = hop_velocity
				_hop_timer = hop_interval * _rng.randf_range(0.8, 1.35)

	var target_vel := _move_dir * _current_flee_speed
	velocity.x = lerpf(velocity.x, target_vel.x, clampf(10.0 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, target_vel.z, clampf(10.0 * delta, 0.0, 1.0))
	_face_direction(_move_dir, delta, 12.0)

	if _flee_min_timer <= 0.0 and dist_to_player >= safe_flee_distance:
		_enter_wander()


func _enter_wander() -> void:
	state = State.WANDER
	_state_timer = _rng.randf_range(2.0, 4.2)
	_pick_safe_wander_dir()


func _enter_flee(threat_pos: Vector3) -> void:
	state = State.FLEE
	_last_threat_pos = threat_pos
	_has_threat_pos = true
	_flee_min_timer = 2.4
	_hop_timer = 0.08
	_zigzag_timer = 0.0
	_current_flee_speed = flee_speed


func _pick_safe_wander_dir() -> void:
	var angle: float = _rng.randf_range(0.0, TAU)
	var candidate := Vector3(cos(angle), 0.0, sin(angle)).normalized()
	_move_dir = _steer_within_bounds(candidate)


func _steer_within_bounds(dir: Vector3) -> Vector3:
	var flat_pos := Vector3(global_position.x, 0.0, global_position.z)
	var dist_center: float = flat_pos.length()
	var result := Vector3(dir.x, 0.0, dir.z)
	if result.length_squared() < 0.0001:
		result = Vector3.FORWARD
	else:
		result = result.normalized()

	# 靠近保护罩外沿时向外侧和切线偏转，绝不闯入保护罩内部
	if dist_center < Config.ANIMAL_MIN_DIST_FROM_CENTER + 1.2 and dist_center > 0.01:
		var outward := flat_pos / dist_center
		if result.dot(outward) < 0.25:
			var tangent := Vector3(-outward.z, 0.0, outward.x)
			if result.dot(tangent) < 0.0:
				tangent = -tangent
			result = (outward * 0.72 + tangent * 0.68).normalized()

	# 靠近空地外边界时向中心方向拉回
	if dist_center > Config.ANIMAL_MAX_DIST_FROM_CENTER - 2.0 and dist_center > 0.01:
		var inward := -flat_pos / dist_center
		result = (result * 0.35 + inward * 0.85).normalized()

	return result


func _enforce_clearing_bounds() -> void:
	var flat_pos := Vector2(global_position.x, global_position.z)
	var dist: float = flat_pos.length()
	var hard_min: float = Config.ANIMAL_MIN_DIST_FROM_CENTER - 0.5
	if dist < hard_min:
		var outward_2d: Vector2 = flat_pos.normalized() if dist > 0.001 else Vector2(0.0, -1.0)
		global_position.x = outward_2d.x * hard_min
		global_position.z = outward_2d.y * hard_min
	elif dist > Config.ANIMAL_MAX_DIST_FROM_CENTER:
		var clamped_2d: Vector2 = flat_pos.normalized() * Config.ANIMAL_MAX_DIST_FROM_CENTER
		global_position.x = clamped_2d.x
		global_position.z = clamped_2d.y


func _face_direction(dir: Vector3, delta: float, turn_speed: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var target_yaw: float = atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))


func _resolve_player() -> Node3D:
	if is_instance_valid(_player_ref):
		return _player_ref
	if not is_inside_tree():
		return null
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.size() > 0 and players[0] is Node3D:
		_player_ref = players[0] as Node3D
		return _player_ref
	return null


func get_interact_info() -> Dictionary:
	if _is_dead:
		return {"valid": false}
	return {
		"valid": true,
		"kind": "animal",
		"animal_id": animal_id,
		"action": "攻击",
		"name": display_name,
		"hp": current_health,
		"max_hp": max_health,
	}


func apply_hit(damage: int, attacker_pos: Vector3 = Vector3.ZERO) -> bool:
	if _is_dead or damage <= 0:
		return false

	current_health = maxi(0, current_health - damage)
	if current_health <= 0:
		_is_dead = true
		collision_layer = 0
		if _hit_tween != null and _hit_tween.is_valid():
			_hit_tween.kill()
		_set_hit_flash(false)
		EventBus.items_gained.emit(drops.duplicate(), display_name)
		queue_free()
		return true

	# 受击立即惊逃 + 轻量受惊跳跃与轻微击退
	var threat: Vector3 = attacker_pos
	if threat == Vector3.ZERO:
		var p: Node3D = _resolve_player()
		if p != null:
			threat = p.global_position
	_enter_flee(threat)

	var push_dir := Vector3(global_position.x - threat.x, 0.0, global_position.z - threat.z)
	if push_dir.length_squared() > 0.001:
		push_dir = push_dir.normalized()
		velocity.x = push_dir.x * (flee_speed * 0.95)
		velocity.z = push_dir.z * (flee_speed * 0.95)
	velocity.y = maxf(velocity.y, 2.8)

	_play_hit_feedback()
	return true


func _play_hit_feedback() -> void:
	_set_hit_flash(true)
	_flash_timer = HIT_FLASH_DURATION

	if not is_inside_tree() or _visual_root == null:
		return
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	_visual_root.scale = Vector3.ONE
	_hit_tween = create_tween()
	_hit_tween.tween_property(_visual_root, "scale", Vector3(1.16, 0.84, 1.16), 0.05)
	_hit_tween.tween_property(_visual_root, "scale", Vector3.ONE, 0.08)


func _set_hit_flash(enabled: bool) -> void:
	var overlay: Material = _get_hit_flash_material() if enabled else null
	for mesh_inst: MeshInstance3D in _mesh_instances:
		if is_instance_valid(mesh_inst):
			mesh_inst.material_overlay = overlay


static func _get_hit_flash_material() -> StandardMaterial3D:
	if _shared_hit_flash_mat == null:
		_shared_hit_flash_mat = StandardMaterial3D.new()
		_shared_hit_flash_mat.albedo_color = Color(1.0, 0.22, 0.18, 0.52)
		_shared_hit_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shared_hit_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _shared_hit_flash_mat


func is_dead() -> bool:
	return _is_dead
