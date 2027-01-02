class_name NightMonster
extends CharacterBody3D
## 夜间敌对野怪实体（Lv1 小野狗 / Lv2 成年野狗 / Lv3 狂暴野狗头领）
## 碰撞层 Layer 5（enemy），碰撞掩码含 Layer 1（world）、Layer 2（player）与 Layer 6（shield_barrier）。
## 夜晚暗雾中带两颗暗红自发光眼珠；支持追击玩家、被保护罩阻拦徘徊、Day 4+ 攻屋破防、火把击退硬直与天亮撤离。

const River = preload("res://scripts/world/river.gd")
const Config = preload("res://scripts/core/game_config.gd")

enum State {
	CHASE_PLAYER,
	PATROL_SHIELD,
	APPROACH_SHELTER,
	ATTACK_SHELTER,
	RETREAT_DAWN,
}

const MONSTER_GRAVITY: float = 14.0
const HIT_FLASH_DURATION: float = 0.13
const PLAYER_ATTACK_RANGE: float = 1.95

const G = preload("res://scripts/assets/geometry.gd")
const P = preload("res://scripts/assets/palette_config.gd")
const Gatherable = preload("res://scripts/world/gatherable_node.gd")
const Creature = preload("res://scripts/assets/creature.gd")
var _rig: Creature

var monster_level: int = 1
var monster_id: String = "wild_pup"
var monster_name: String = "小野狗"
var display_name: String = "Lv1 小野狗"
var is_boss: bool = false
var max_health: int = 30
var current_health: int = 30
var shelter_attack: int = 10
var player_attack: int = 8
var attack_cooldown: float = 1.4
var move_speed: float = 4.2
var body_scale: float = 1.0
var drops: Dictionary = {}

var state: State = State.APPROACH_SHELTER

var _rng := RandomNumberGenerator.new()
var _visual_root: Node3D
var _mesh_instances: Array[MeshInstance3D] = []
var _attack_timer: float = 0.6
var _shield_bump_timer: float = 1.5
var _patrol_orbit_sign: float = 1.0
var _approach_angle: float = 0.0
var _blocked_time := 0.0
var _detour_time := 0.0
var _detour_dir := Vector3.ZERO
var _knockback_velocity: Vector3 = Vector3.ZERO
var _stun_timer: float = 0.0
var _retreat_timer: float = 0.0
var _flash_timer: float = 0.0
var _is_dead: bool = false
var _is_game_over: bool = false
var _is_victory_paused: bool = false
var _hit_tween: Tween
var _lunge_tween: Tween

var _player_ref: Node3D
var _shelter_ref: Node3D
var _shield_ref: Node3D


func configure(level: int, seed_value: int = 0, stat_multiplier: float = 1.0) -> void:
	monster_level = level
	var mult: float = maxf(1.0, stat_multiplier)
	var cfg: Dictionary = Config.get_night_monster_config(level)
	monster_id = String(cfg.get("id", "wild_pup"))
	monster_name = String(cfg.get("name", "小野狗"))
	display_name = String(cfg.get("display_name", "Lv%d %s" % [level, monster_name]))
	is_boss = bool(cfg.get("is_boss", level >= 3))
	max_health = int(roundf(float(cfg.get("max_health", 30)) * mult))
	current_health = max_health
	shelter_attack = int(roundf(float(cfg.get("shelter_attack", cfg.get("attack", 10))) * mult))
	player_attack = int(roundf(float(cfg.get("player_attack", 8)) * mult))
	attack_cooldown = float(cfg.get("attack_cooldown", 1.4))
	move_speed = float(cfg.get("move_speed", 4.2))
	body_scale = float(cfg.get("scale", 1.0))
	drops = (cfg.get("drops", {"fang": 1, "fur": 1}) as Dictionary).duplicate()

	_rng.seed = seed_value if seed_value != 0 else (Config.WORLD_LAYOUT_SEED + level * 311)
	_patrol_orbit_sign = -1.0 if _rng.randf() < 0.5 else 1.0
	_approach_angle = _rng.randf_range(0.0, TAU)


func _ready() -> void:
	_configure_collision()
	_build_body()
	if not EventBus.day_started.is_connected(_on_day_started):
		EventBus.day_started.connect(_on_day_started)
	if not EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.connect(_on_game_over_triggered)
	if not EventBus.victory_triggered.is_connected(_on_victory_triggered):
		EventBus.victory_triggered.connect(_on_victory_triggered)
	if not EventBus.endless_mode_entered.is_connected(_on_endless_mode_entered):
		EventBus.endless_mode_entered.connect(_on_endless_mode_entered)
	if is_boss:
		EventBus.boss_hp_changed.emit(display_name, current_health, max_health, true)


func _exit_tree() -> void:
	if EventBus.day_started.is_connected(_on_day_started):
		EventBus.day_started.disconnect(_on_day_started)
	if EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.disconnect(_on_game_over_triggered)
	if EventBus.victory_triggered.is_connected(_on_victory_triggered):
		EventBus.victory_triggered.disconnect(_on_victory_triggered)
	if EventBus.endless_mode_entered.is_connected(_on_endless_mode_entered):
		EventBus.endless_mode_entered.disconnect(_on_endless_mode_entered)


func _configure_collision() -> void:
	floor_snap_length = 0.32
	floor_constant_speed = true
	collision_layer = 0
	collision_mask = 0
	# Layer 5（enemy）：被玩家近战检测，被保护罩 Layer 6 拦截
	set_collision_layer_value(Config.LAYER_ENEMY, true)
	set_collision_mask_value(Config.LAYER_WORLD, true)
	set_collision_mask_value(Config.LAYER_PLAYER, true)
	set_collision_mask_value(Config.LAYER_SHIELD_BARRIER, true)


func _build_body() -> void:
	if _visual_root != null:
		return

	var col := CollisionShape3D.new()
	col.name = "MonsterHitbox"
	# 圆底沿斜坡网格滑行，避免方盒前缘在三角形接缝处被判作撞墙。
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45 * body_scale
	capsule.height = 1.05 * body_scale
	col.shape = capsule
	col.position = Vector3.UP * capsule.height * 0.5
	add_child(col)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	_visual_root.scale = Vector3.ONE * body_scale
	add_child(_visual_root)
	_rig = Creature.new()
	_visual_root.add_child(_rig)
	_rig.build("dog", monster_level, position.x)
	_rig.add_contact(self, body_scale)
	_mesh_instances = _rig.parts


func _on_day_started(_new_day: int) -> void:
	begin_dawn_retreat()


func _on_game_over_triggered(_reason: String) -> void:
	_is_game_over = true


func _on_victory_triggered(_stats_summary: Dictionary) -> void:
	_is_victory_paused = true


func _on_endless_mode_entered() -> void:
	_is_victory_paused = false


func begin_dawn_retreat() -> void:
	if _is_dead:
		return
	state = State.RETREAT_DAWN
	_retreat_timer = 0.0


func _physics_process(delta: float) -> void:
	if _is_dead or _is_game_over or _is_victory_paused:
		return

	_rig.animate(delta, self, true)
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_set_hit_flash(false)

	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)

	if not is_on_floor():
		velocity.y -= MONSTER_GRAVITY * delta

	if state == State.RETREAT_DAWN:
		_process_dawn_retreat(delta)
		return

	if _stun_timer > 0.0:
		_stun_timer = maxf(0.0, _stun_timer - delta)
		velocity.x = _knockback_velocity.x
		velocity.z = _knockback_velocity.z
		_knockback_velocity = _knockback_velocity.lerp(Vector3.ZERO, clampf(7.5 * delta, 0.0, 1.0))
		move_and_slide()
		return

	var player: Node3D = _resolve_group_node("player", _player_ref)
	_player_ref = player
	var shelter: Node3D = _resolve_group_node("shelter_manager", _shelter_ref)
	_shelter_ref = shelter
	var shield: Node3D = _resolve_group_node("shelter_shield", _shield_ref)
	_shield_ref = shield

	var shield_active: bool = (shield != null and bool(shield.is_shield_active))
	var player_in_shield: bool = (shield_active and shield.is_player_in_safe_zone())
	var player_indoors: bool = false
	if player != null and shelter != null and shelter.has_method("is_point_inside_interior"):
		player_indoors = bool(shelter.is_point_inside_interior(player.global_position))

	# 远征时留在庇护所战场。已经咬到身边的野狗仍会追击。
	var near_hunt := player != null and (player.position.length() < 100 or position.distance_to(player.position) < 26)
	if near_hunt and not player_indoors and not player_in_shield:
		state = State.CHASE_PLAYER
		_process_chase_player(delta, player)
	elif shield_active and shield != null:
		state = State.PATROL_SHIELD
		_process_patrol_shield(delta, shield)
	elif shelter != null:
		_process_shelter_assault(delta, shelter)

	if state != State.APPROACH_SHELTER and state != State.CHASE_PLAYER:
		_blocked_time = 0.0
		_detour_time = 0.0
	move_and_slide()


func _process_chase_player(delta: float, player: Node3D) -> void:
	var to_player := River.waypoint(position, player.position) - position
	to_player.y = 0.0
	var dist: float = to_player.length()
	var reach := global_position.distance_to(player.global_position)
	if dist > 0.01:
		var dir := _approach_direction(to_player / dist, delta)
		_face_direction(dir, delta, 10.0)
		if reach > PLAYER_ATTACK_RANGE * 0.82:
			velocity.x = lerpf(velocity.x, dir.x * move_speed, clampf(9.0 * delta, 0.0, 1.0))
			velocity.z = lerpf(velocity.z, dir.z * move_speed, clampf(9.0 * delta, 0.0, 1.0))
		else:
			velocity.x = lerpf(velocity.x, 0.0, clampf(12.0 * delta, 0.0, 1.0))
			velocity.z = lerpf(velocity.z, 0.0, clampf(12.0 * delta, 0.0, 1.0))

	if reach <= PLAYER_ATTACK_RANGE and _attack_timer <= 0.0:
		var bite := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.65,
			player.global_position + Vector3.UP * 0.8, 1 << (Config.LAYER_WORLD - 1))
		if not get_world_3d().direct_space_state.intersect_ray(bite).is_empty():
			return
		_attack_timer = attack_cooldown
		_play_lunge_feedback()
		if player.has_method("apply_monster_damage"):
			player.apply_monster_damage(player_attack, display_name)


func _process_patrol_shield(delta: float, shield: Node3D) -> void:
	var shield_r: float = float(shield.get_shield_radius()) if shield.has_method("get_shield_radius") else Config.SHIELD_RADIUS
	var flat_pos := Vector3(global_position.x, 0.0, global_position.z)
	var dist_center: float = flat_pos.length()
	var radial_in: Vector3 = (-flat_pos / dist_center) if dist_center > 0.01 else Vector3.FORWARD

	if dist_center > shield_r + 1.15:
		# 快速冲向保护罩外围
		velocity.x = lerpf(velocity.x, radial_in.x * move_speed, clampf(8.0 * delta, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, radial_in.z * move_speed, clampf(8.0 * delta, 0.0, 1.0))
		_face_direction(radial_in, delta, 9.0)
	else:
		# 被 Layer 6 阻挡后在保护罩边缘徘徊低吼，并偶尔空撞护盾触发视觉闪烁（零伤害）
		var tangent := Vector3(-radial_in.z, 0.0, radial_in.x) * _patrol_orbit_sign
		var prowl_dir: Vector3 = (tangent * 0.82 + radial_in * 0.25).normalized()
		velocity.x = lerpf(velocity.x, prowl_dir.x * (move_speed * 0.55), clampf(7.0 * delta, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, prowl_dir.z * (move_speed * 0.55), clampf(7.0 * delta, 0.0, 1.0))
		_face_direction(radial_in, delta, 8.0)

		_shield_bump_timer -= delta
		if _shield_bump_timer <= 0.0:
			_shield_bump_timer = _rng.randf_range(2.2, 3.6)
			_play_lunge_feedback()
			EventBus.shield_contact.emit(global_position + Vector3.UP * 0.67 * body_scale)


func _process_shelter_assault(delta: float, shelter: Node3D) -> void:
	var outer_half: float = float(shelter.get_outer_half_extent()) if shelter.has_method("get_outer_half_extent") else 1.8
	var chebyshev_dist: float = maxf(absf(global_position.x), absf(global_position.z))
	var attack_reach: float = outer_half + 1.05 * body_scale

	if chebyshev_dist <= attack_reach:
		state = State.ATTACK_SHELTER
		velocity.x = lerpf(velocity.x, 0.0, clampf(12.0 * delta, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, 0.0, clampf(12.0 * delta, 0.0, 1.0))
		var to_center := Vector3(-global_position.x, 0.0, -global_position.z)
		if to_center.length_squared() > 0.001:
			_face_direction(to_center.normalized(), delta, 10.0)
		if _attack_timer <= 0.0:
			var remote := _player_ref != null and _player_ref.position.length() > Config.REMOTE_CAMP_DIST
			_attack_timer = attack_cooldown * (Config.REMOTE_ASSAULT_COOLDOWN_MULT if remote else 1.0)
			_play_lunge_feedback()
			if shelter.has_method("apply_monster_attack"):
				var damage: int = shelter.apply_monster_attack(shelter_attack, display_name)
				var contact := global_position * (outer_half / maxf(0.01, chebyshev_dist))
				contact.y = 0.63 * body_scale
				EventBus.impact.emit("crack" if damage > 0 else "block", contact)
	else:
		state = State.APPROACH_SHELTER
		var target_ring_r: float = outer_half + 0.55
		var target_pos := Vector3(cos(_approach_angle) * target_ring_r, 0.0, sin(_approach_angle) * target_ring_r)
		target_pos = River.waypoint(position, target_pos)
		var to_target := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
		if to_target.length_squared() < 0.1:
			to_target = Vector3(-global_position.x, 0.0, -global_position.z)
		var dir := _approach_direction(to_target.normalized(), delta)
		velocity.x = lerpf(velocity.x, dir.x * move_speed, clampf(8.0 * delta, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, dir.z * move_speed, clampf(8.0 * delta, 0.0, 1.0))
		_face_direction(dir, delta, 10.0)


# 正面撞上树干或矿石时，滑动速度可能一直为零。沿碰撞面短暂侧绕后恢复原攻屋目标。
func _approach_direction(forward: Vector3, delta: float) -> Vector3:
	if _detour_time > 0.0:
		_detour_time -= delta
		return _detour_dir
	if not is_on_wall() or get_real_velocity().length_squared() > 0.04:
		_blocked_time = 0.0
		return forward
	_blocked_time += delta
	if _blocked_time >= 0.25:
		_blocked_time = 0.0
		for i in get_slide_collision_count():
			var hit := get_slide_collision(i)
			var obstacle := hit.get_collider() as StaticBody3D
			if obstacle == null or (not obstacle is Gatherable and state != State.CHASE_PLAYER):
				continue
			if hit.get_normal().y > cos(floor_max_angle):
				continue
			var tangent := Vector3.UP.cross(hit.get_normal()).normalized()
			if tangent.is_zero_approx():
				continue
			if tangent.dot(global_position - obstacle.global_position) < 0.0:
				tangent = -tangent
			_detour_dir = tangent
			_detour_time = (1.45 + body_scale * 0.8) / move_speed
			return tangent
	return forward


func _process_dawn_retreat(delta: float) -> void:
	_retreat_timer += delta
	var flat_pos := Vector3(global_position.x, 0.0, global_position.z)
	var dist_center: float = flat_pos.length()
	var away_dir: Vector3 = (flat_pos / dist_center) if dist_center > 0.01 else Vector3(0.0, 0.0, -1.0)

	velocity.x = away_dir.x * (move_speed * 2.15)
	velocity.z = away_dir.z * (move_speed * 2.15)
	_face_direction(away_dir, delta, 12.0)
	move_and_slide()

	if dist_center >= 32.0 or _retreat_timer >= 2.6:
		_is_dead = true
		collision_layer = 0
		if is_boss:
			EventBus.boss_hp_changed.emit(display_name, 0, max_health, false)
		queue_free()


func _face_direction(dir: Vector3, delta: float, turn_speed: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var target_yaw: float = atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))


func _resolve_group_node(group_name: String, cached: Node3D) -> Node3D:
	if is_instance_valid(cached):
		return cached
	if not is_inside_tree():
		return null
	var nodes: Array[Node] = get_tree().get_nodes_in_group(group_name)
	if nodes.size() > 0 and nodes[0] is Node3D:
		return nodes[0] as Node3D
	return null


func get_interact_info() -> Dictionary:
	if _is_dead or state == State.RETREAT_DAWN:
		return {"valid": false}
	return {
		"valid": true,
		"kind": "enemy",
		"enemy_id": monster_id,
		"action": "攻击",
		"name": display_name,
		"hp": current_health,
		"max_hp": max_health,
	}


func apply_hit(
	damage: int,
	attacker_pos: Vector3 = Vector3.ZERO,
	knockback_strength: float = 0.0,
	stun_duration: float = 0.0
) -> bool:
	if _is_dead or damage <= 0:
		return false

	current_health = maxi(0, current_health - damage)
	if is_boss:
		EventBus.boss_hp_changed.emit(display_name, current_health, max_health, current_health > 0)

	if current_health <= 0:
		_is_dead = true
		collision_layer = 0
		if _hit_tween != null and _hit_tween.is_valid():
			_hit_tween.kill()
		if _lunge_tween != null and _lunge_tween.is_valid():
			_lunge_tween.kill()
		_set_hit_flash(false)
		EventBus.monster_killed.emit(monster_level, display_name, is_boss)
		EventBus.items_gained.emit(drops.duplicate(), display_name)
		if is_boss:
			EventBus.toast_requested.emit("成功击败首领【%s】！" % display_name, "gain")
		queue_free()
		return true

	# 火把击退与短暂硬直
	if knockback_strength > 0.0:
		var away := Vector3(global_position.x - attacker_pos.x, 0.0, global_position.z - attacker_pos.z)
		if away.length_squared() < 0.001:
			away = global_basis.z
			away.y = 0.0
		away = away.normalized()
		if is_inside_tree():
			move_and_collide(away * Config.TORCH_KNOCKBACK_STEP)
		else:
			global_position += away * Config.TORCH_KNOCKBACK_STEP
		_knockback_velocity = away * knockback_strength
		_stun_timer = maxf(_stun_timer, stun_duration if stun_duration > 0.0 else Config.TORCH_STUN_DURATION)
		velocity.y = maxf(velocity.y, 2.2)

	_play_hit_feedback()
	return true


func _play_hit_feedback() -> void:
	_set_hit_flash(true)
	_flash_timer = HIT_FLASH_DURATION

	if not is_inside_tree() or _visual_root == null:
		return
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	var base_scale := Vector3.ONE * body_scale
	_visual_root.scale = base_scale
	_hit_tween = create_tween()
	_hit_tween.tween_property(_visual_root, "scale", Vector3(1.14, 0.86, 1.14) * body_scale, 0.05)
	_hit_tween.tween_property(_visual_root, "scale", base_scale, 0.08)


func _play_lunge_feedback() -> void:
	if not is_inside_tree() or _visual_root == null:
		return
	if _lunge_tween != null and _lunge_tween.is_valid():
		_lunge_tween.kill()
	_rig.attack = 1.0
	_visual_root.position = Vector3.ZERO
	_lunge_tween = create_tween()
	_lunge_tween.tween_property(_visual_root, "position", Vector3(0.0, 0.086, -0.22), 0.076)
	_lunge_tween.tween_property(_visual_root, "position", Vector3(0, 0.014, 0.093), 0.12)
	_lunge_tween.tween_property(_visual_root, "position", Vector3.ZERO, 0.12)


func _set_hit_flash(enabled: bool) -> void:
	var overlay: Material = _get_hit_flash_material() if enabled else null
	for mesh_inst: MeshInstance3D in _mesh_instances:
		if is_instance_valid(mesh_inst):
			mesh_inst.material_overlay = overlay


static func _get_hit_flash_material() -> StandardMaterial3D:
	return G.flash("hurt", P.HURT)


func is_dead() -> bool:
	return _is_dead


func is_retreating() -> bool:
	return state == State.RETREAT_DAWN
