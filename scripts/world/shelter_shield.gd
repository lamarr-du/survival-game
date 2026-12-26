extends Node3D
## 前 3 天新手保护罩（Slice 1）
## 严格实现双层碰撞机制：
## 1. SafeZoneArea (Area3D, Layer 4 safe_zone, Mask Layer 2 player)：检测玩家进出并派发 EventBus 信号。
## 2. ShieldBarrierBody (StaticBody3D, Layer 6 shield_barrier, Mask Layer 5 enemy)：仅阻挡夜间野怪，不阻挡玩家。

const Config = preload("res://scripts/core/game_config.gd")

const SHIELD_SHADER_CODE: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec3 shield_color : source_color = vec3(0.42, 0.78, 1.0);
uniform float base_alpha : hint_range(0.0, 0.4) = 0.05;
uniform float rim_alpha : hint_range(0.0, 0.8) = 0.34;
uniform float fresnel_power : hint_range(0.5, 8.0) = 2.5;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (v_world_pos.y < -0.05) {
		discard;
	}
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fresnel = pow(max(1.0 - ndotv, 0.0001), fresnel_power);
	float ground_ring = (1.0 - smoothstep(0.0, 0.55, abs(v_world_pos.y))) * 0.25;
	float subtle_band = (sin(v_world_pos.y * 4.5 - TIME * 1.1) * 0.5 + 0.5) * 0.025;
	float pulse = 0.93 + 0.07 * sin(TIME * 1.5);
	ALBEDO = shield_color;
	ALPHA = clamp((base_alpha + subtle_band + fresnel * rim_alpha + ground_ring) * pulse, 0.0, 0.62);
}
"""

var shield_radius: float = Config.SHIELD_RADIUS
var remaining_days: int = Config.SHIELD_DURATION_DAYS
var is_shield_active: bool = true

var safe_zone_area: Area3D
var barrier_body: StaticBody3D
var barrier_shape: CollisionShape3D
var visual_mesh: MeshInstance3D

var _safe_zone_sphere: SphereShape3D
var _barrier_sphere: SphereShape3D
var _visual_sphere_mesh: SphereMesh
var _is_player_inside: bool = false
var _initial_synced: bool = false


func _ready() -> void:
	_build_safe_zone_area()
	_build_shield_barrier()
	_build_visual_dome()
	if not EventBus.shelter_upgraded.is_connected(_on_shelter_upgraded):
		EventBus.shelter_upgraded.connect(_on_shelter_upgraded)


func _exit_tree() -> void:
	if EventBus.shelter_upgraded.is_connected(_on_shelter_upgraded):
		EventBus.shelter_upgraded.disconnect(_on_shelter_upgraded)


func _build_safe_zone_area() -> void:
	safe_zone_area = Area3D.new()
	safe_zone_area.name = "SafeZoneArea"
	safe_zone_area.collision_layer = 0
	safe_zone_area.collision_mask = 0
	safe_zone_area.set_collision_layer_value(Config.LAYER_SAFE_ZONE, true)
	safe_zone_area.set_collision_mask_value(Config.LAYER_PLAYER, true)
	safe_zone_area.monitoring = true
	safe_zone_area.monitorable = true

	var col := CollisionShape3D.new()
	col.name = "SafeZoneCollision"
	_safe_zone_sphere = SphereShape3D.new()
	_safe_zone_sphere.radius = shield_radius
	col.shape = _safe_zone_sphere
	safe_zone_area.add_child(col)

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
	_visual_sphere_mesh.radial_segments = 36
	_visual_sphere_mesh.rings = 20
	visual_mesh.mesh = _visual_sphere_mesh

	var shader := Shader.new()
	shader.code = SHIELD_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = shader
	visual_mesh.material_override = mat

	add_child(visual_mesh)


func _on_shelter_upgraded(_new_level: int, shelter_data: Dictionary) -> void:
	var target_radius: float = float(shelter_data.get("shield_radius", Config.SHIELD_RADIUS))
	set_shield_radius(target_radius)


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


func _on_safe_zone_body_entered(body: Node3D) -> void:
	if _is_player_body(body):
		_set_player_inside(true)


func _on_safe_zone_body_exited(body: Node3D) -> void:
	if _is_player_body(body):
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


## 主场景装配完成后同步初始安全区状态，避免首帧等待物理回调出现状态空白
func sync_initial_state(player: Node3D) -> void:
	if player == null:
		return
	var inside: bool = global_position.distance_to(player.global_position) <= shield_radius
	_initial_synced = false
	_set_player_inside(inside)


## 为 Slice 4（Day 4 保护罩消散）预留清晰开关接口
func set_shield_active(active: bool) -> void:
	is_shield_active = active
	if barrier_shape != null:
		barrier_shape.disabled = not active
	if barrier_body != null:
		barrier_body.set_collision_layer_value(Config.LAYER_SHIELD_BARRIER, active)
	if visual_mesh != null:
		visual_mesh.visible = active


func is_player_in_safe_zone() -> bool:
	return _is_player_inside
