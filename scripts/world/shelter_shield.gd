extends Node3D
## 前 3 天新手保护罩（Slice 1 + Slice 3 + Slice 4）
## 严格实现双层碰撞机制：
## 1. SafeZoneArea (Area3D, Layer 4 safe_zone, Mask Layer 2 player)：
##    - Day 1–3：球形覆盖保护罩区域；
##    - Day 4+ 护盾消散后：精准切换为贴合当前庇护所室内尺寸的 BoxShape3D，继续判定玩家是否在屋内安全区。
## 2. ShieldBarrierBody (StaticBody3D, Layer 6 shield_barrier, Mask Layer 5 enemy)：
##    - Day 1–3：仅物理阻挡夜间野怪，不阻挡玩家；
##    - Day 4 清晨 06:00：永久消散并禁用碰撞（disabled = true）。

const Config = preload("res://scripts/core/game_config.gd")

const P = preload("res://scripts/assets/palette_config.gd")
const SHIELD = preload("res://scripts/assets/shield.gdshader")
var _ripples := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
var _next_ripple := 0

var shield_radius: float = Config.SHIELD_RADIUS
var remaining_days: int = Config.SHIELD_DURATION_DAYS
var is_shield_active: bool = true

var safe_zone_area: Area3D
var barrier_body: StaticBody3D
var barrier_shape: CollisionShape3D
var visual_mesh: MeshInstance3D

var _safe_zone_col: CollisionShape3D
var _safe_zone_sphere: SphereShape3D
var _safe_zone_box: BoxShape3D
var _barrier_sphere: SphereShape3D
var _visual_sphere_mesh: SphereMesh
var _shield_mat: ShaderMaterial
var _shelter_interior_size: float = 3.0
var _shelter_wall_height: float = 2.4
var _tracked_player: Node3D
var _is_player_inside: bool = false
var _initial_synced: bool = false
var _expire_tween: Tween


func _ready() -> void:
	add_to_group("shelter_shield")
	_build_safe_zone_area()
	_build_shield_barrier()
	_build_visual_dome()
	set_process(false)
	EventBus.shield_contact.connect(pulse_hit_feedback)
	if not EventBus.shelter_upgraded.is_connected(_on_shelter_upgraded):
		EventBus.shelter_upgraded.connect(_on_shelter_upgraded)
	if not EventBus.day_started.is_connected(_on_day_started):
		EventBus.day_started.connect(_on_day_started)


func _exit_tree() -> void:
	if EventBus.shelter_upgraded.is_connected(_on_shelter_upgraded):
		EventBus.shelter_upgraded.disconnect(_on_shelter_upgraded)
	if EventBus.day_started.is_connected(_on_day_started):
		EventBus.day_started.disconnect(_on_day_started)


func _build_safe_zone_area() -> void:
	safe_zone_area = Area3D.new()
	safe_zone_area.name = "SafeZoneArea"
	safe_zone_area.collision_layer = 0
	safe_zone_area.collision_mask = 0
	safe_zone_area.set_collision_layer_value(Config.LAYER_SAFE_ZONE, true)
	safe_zone_area.set_collision_mask_value(Config.LAYER_PLAYER, true)
	safe_zone_area.monitoring = true
	safe_zone_area.monitorable = true

	_safe_zone_col = CollisionShape3D.new()
	_safe_zone_col.name = "SafeZoneCollision"
	_safe_zone_sphere = SphereShape3D.new()
	_safe_zone_sphere.radius = shield_radius
	_safe_zone_box = BoxShape3D.new()
	_safe_zone_box.size = Vector3(_shelter_interior_size, _shelter_wall_height + 0.6, _shelter_interior_size)
	_safe_zone_col.shape = _safe_zone_sphere
	safe_zone_area.add_child(_safe_zone_col)

	safe_zone_area.body_entered.connect(_on_safe_zone_body_entered)
	safe_zone_area.body_exited.connect(_on_safe_zone_body_exited)
	add_child(safe_zone_area)


func _build_shield_barrier() -> void:
	barrier_body = StaticBody3D.new()
	barrier_body.name = "ShieldBarrierBody"
	barrier_body.collision_layer = 0
	barrier_body.collision_mask = 0
	# 物理阻挡层放在 Layer 6，仅面向 Layer 5 enemy，绝不阻挡 Layer 2 player
	barrier_body.set_collision_layer_value(Config.LAYER_SHIELD_BARRIER, true)
	barrier_body.set_collision_mask_value(Config.LAYER_ENEMY, true)

	barrier_shape = CollisionShape3D.new()
	barrier_shape.name = "ShieldBarrierCollision"
	_barrier_sphere = SphereShape3D.new()
	_barrier_sphere.radius = shield_radius
	barrier_shape.shape = _barrier_sphere
	barrier_body.add_child(barrier_shape)

	add_child(barrier_body)


func _build_visual_dome() -> void:
	visual_mesh = MeshInstance3D.new()
	visual_mesh.name = "ShieldDomeVisual"
	visual_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_visual_sphere_mesh = SphereMesh.new()
	_visual_sphere_mesh.radius = shield_radius
	_visual_sphere_mesh.height = shield_radius * 2.0
	_visual_sphere_mesh.radial_segments = 112
	_visual_sphere_mesh.rings = 54
	visual_mesh.mesh = _visual_sphere_mesh

	_shield_mat = ShaderMaterial.new()
	_shield_mat.shader = SHIELD
	_shield_mat.set_shader_parameter("ice", P.ICE)
	_shield_mat.set_shader_parameter("rim", P.RIM)
	_shield_mat.set_shader_parameter("impacts", _ripples)
	_shield_mat.render_priority = 2
	visual_mesh.material_override = _shield_mat

	add_child(visual_mesh)


func _on_shelter_upgraded(new_level: int, shelter_data: Dictionary) -> void:
	var cfg: Dictionary = Config.get_shelter_config(new_level)
	_shelter_interior_size = float(shelter_data.get("interior_size", cfg.get("interior_size", 3.0)))
	_shelter_wall_height = float(cfg.get("wall_height", 2.4))
	var target_radius: float = float(shelter_data.get("shield_radius", Config.SHIELD_RADIUS))
	set_shield_radius(target_radius)
	if not is_shield_active:
		_apply_indoor_safe_zone_box()
		_resync_player_inside_state()


func _on_day_started(new_day: int) -> void:
	if new_day >= Config.SHIELD_DURATION_DAYS + 1:
		if is_shield_active:
			expire_shield()
	else:
		remaining_days = maxi(1, Config.SHIELD_DURATION_DAYS - new_day + 1)


func set_shield_radius(new_radius: float) -> void:
	shield_radius = maxf(2.0, new_radius)
	if _safe_zone_sphere != null:
		_safe_zone_sphere.radius = shield_radius
	if _barrier_sphere != null:
		_barrier_sphere.radius = shield_radius
	if _visual_sphere_mesh != null:
		_visual_sphere_mesh.radius = shield_radius
		_visual_sphere_mesh.height = shield_radius * 2.0


func get_shield_radius() -> float:
	return shield_radius


func _apply_indoor_safe_zone_box() -> void:
	if _safe_zone_col == null or _safe_zone_box == null:
		return
	var box_h: float = _shelter_wall_height + 0.6
	_safe_zone_box.size = Vector3(_shelter_interior_size, box_h, _shelter_interior_size)
	_safe_zone_col.shape = _safe_zone_box
	_safe_zone_col.position = Vector3(0.0, box_h * 0.5, 0.0)


func _apply_shield_safe_zone_sphere() -> void:
	if _safe_zone_col == null or _safe_zone_sphere == null:
		return
	_safe_zone_col.shape = _safe_zone_sphere
	_safe_zone_col.position = Vector3.ZERO


## 第 3 晚结束进入第 4 天清晨时触发保护罩永久消散
func expire_shield() -> void:
	if not is_shield_active:
		return
	is_shield_active = false
	remaining_days = 0

	# 立即彻底禁用 Layer 6（shield_barrier）碰撞，野怪可直接逼近庇护所
	if barrier_shape != null:
		barrier_shape.disabled = true
	if barrier_body != null:
		barrier_body.set_collision_layer_value(Config.LAYER_SHIELD_BARRIER, false)

	# 保留 Layer 4（safe_zone）室内安全区检测并精准贴合当前庇护所室内尺寸
	_apply_indoor_safe_zone_box()
	_resync_player_inside_state()

	# 播放短暂闪烁与淡出动画后隐藏保护罩网格（无头环境直接隐藏确保确定性）
	if visual_mesh != null:
		if DisplayServer.get_name() == "headless" or not is_inside_tree() or _shield_mat == null:
			visual_mesh.visible = false
		else:
			if _expire_tween != null and _expire_tween.is_valid():
				_expire_tween.kill()
			_expire_tween = create_tween()
			_expire_tween.tween_method(_set_fade_alpha, 1.0, 0.25, 0.14)
			_expire_tween.tween_method(_set_fade_alpha, 0.25, 0.85, 0.12)
			_expire_tween.tween_method(_set_fade_alpha, 0.85, 0.0, 0.52)
			_expire_tween.tween_callback(func() -> void:
				if visual_mesh != null:
					visual_mesh.visible = false
			)

	EventBus.shield_expired.emit()
	EventBus.toast_requested.emit("新手保护罩已消散！夜间野怪将直接攻击庇护所，请注意升级防御或屋内修补", "warn")


## Day 1-3 夜间野怪撞击护盾时的轻微受击闪烁（庇护所零伤害）
func pulse_hit_feedback(point := Vector3.FORWARD) -> void:
	if not is_shield_active or _shield_mat == null:
		return
	var hit := global_position + (point - global_position).normalized() * shield_radius
	_ripples[_next_ripple] = Vector4(hit.x, hit.y, hit.z, 1.0)
	_next_ripple = (_next_ripple + 1) % _ripples.size()
	set_process(true)
	EventBus.impact.emit("shield", hit)


func _process(delta: float) -> void:
	var active := false
	for i in _ripples.size():
		_ripples[i].w = maxf(0.0, _ripples[i].w - delta * 1.32)
		active = active or _ripples[i].w > 0.0
	_shield_mat.set_shader_parameter("impacts", _ripples)
	set_process(active)


func _set_fade_alpha(val: float) -> void:
	if _shield_mat != null:
		_shield_mat.set_shader_parameter("fade_alpha", val)


func _on_safe_zone_body_entered(body: Node3D) -> void:
	if _is_player_body(body):
		_tracked_player = body
		_set_player_inside(true)


func _on_safe_zone_body_exited(body: Node3D) -> void:
	if _is_player_body(body):
		_tracked_player = body
		_set_player_inside(false)


func _is_player_body(body: Node3D) -> bool:
	if body is CollisionObject3D:
		return (body as CollisionObject3D).get_collision_layer_value(Config.LAYER_PLAYER)
	return false


func _set_player_inside(inside: bool) -> void:
	if _initial_synced and _is_player_inside == inside:
		return
	_initial_synced = true
	_is_player_inside = inside
	EventBus.safe_zone_changed.emit(_is_player_inside)


func _is_point_in_current_safe_zone(world_pos: Vector3) -> bool:
	if is_shield_active:
		return global_position.distance_to(world_pos) <= shield_radius
	var half_in: float = _shelter_interior_size * 0.5
	return absf(world_pos.x - global_position.x) <= half_in and absf(world_pos.z - global_position.z) <= half_in


func _resync_player_inside_state() -> void:
	var player: Node3D = _tracked_player
	if not is_instance_valid(player) and is_inside_tree():
		var players: Array[Node] = get_tree().get_nodes_in_group("player")
		if players.size() > 0 and players[0] is Node3D:
			player = players[0] as Node3D
	if is_instance_valid(player):
		_tracked_player = player
		_set_player_inside(_is_point_in_current_safe_zone(player.global_position))


## 主场景装配完成后同步初始安全区状态，避免首帧等待物理回调出现状态空白
func sync_initial_state(player: Node3D) -> void:
	if player == null:
		return
	_tracked_player = player
	var inside: bool = _is_point_in_current_safe_zone(player.global_position)
	_initial_synced = false
	_set_player_inside(inside)


func set_shield_active(active: bool) -> void:
	is_shield_active = active
	if barrier_shape != null:
		barrier_shape.disabled = not active
	if barrier_body != null:
		barrier_body.set_collision_layer_value(Config.LAYER_SHIELD_BARRIER, active)
	if visual_mesh != null:
		visual_mesh.visible = active
		if active and _shield_mat != null:
			_shield_mat.set_shader_parameter("fade_alpha", 1.0)
	if active:
		_apply_shield_safe_zone_sphere()
	else:
		_apply_indoor_safe_zone_box()
	_resync_player_inside_state()


func is_player_in_safe_zone() -> bool:
	return _is_player_inside


func is_shield_expired() -> bool:
	return not is_shield_active
