class_name ShelterInteractable
extends StaticBody3D
## 庇护所室内可交互点与可开关木门（Slice 3）
## 挂载 Layer 3（interactable）供准星检测与按 E 交互；实体家具与门板同时开启 Layer 1（world）。

const Config = preload("res://scripts/core/game_config.gd")

var access_check: Callable
var interact_type: String = "upgrade"
var display_name: String = "庇护所升级牌"
var action_verb: String = "交互"
var blocks_world: bool = false

var is_door_open: bool = false
var _door_hinge_pivot: Node3D
var _door_open_angle_deg: float = 95.0
var _door_tween: Tween


func configure_station(
	type_id: String,
	name_text: String,
	verb_text: String,
	enable_world_collision: bool = true
) -> void:
	interact_type = type_id
	display_name = name_text
	action_verb = verb_text
	blocks_world = enable_world_collision
	_configure_collision()


func configure_door(hinge_pivot: Node3D, name_text: String = "木门", open_angle_deg: float = 95.0) -> void:
	interact_type = "door"
	display_name = name_text
	action_verb = "打开"
	blocks_world = true
	_door_hinge_pivot = hinge_pivot
	_door_open_angle_deg = open_angle_deg
	is_door_open = false
	_configure_collision()


func _ready() -> void:
	_configure_collision()


func _configure_collision() -> void:
	collision_layer = 0
	collision_mask = 0
	if blocks_world:
		set_collision_layer_value(Config.LAYER_WORLD, true)
	set_collision_layer_value(Config.LAYER_INTERACTABLE, true)


func get_interact_info() -> Dictionary:
	if interact_type == "door":
		return {
			"valid": true,
			"kind": "door",
			"station_type": "door",
			"prompt_key": "E",
			"action": "关闭" if is_door_open else "打开",
			"name": display_name,
		}
	if interact_type == "repair":
		return {
			"valid": true,
			"kind": "repair_pillar",
			"station_type": "repair",
			"prompt_key": "按住 E",
			"action": action_verb,
			"name": display_name,
		}
	return {
		"valid": true,
		"kind": "station",
		"station_type": interact_type,
		"prompt_key": "E",
		"action": action_verb,
		"name": display_name,
	}


func interact(interactor: Node = null) -> bool:
	if access_check.is_valid() and not access_check.call(interactor):
		EventBus.toast_requested.emit("请进屋后使用升级牌", "warn")
		return false
	if interact_type == "door":
		toggle_door()
		return true
	if interact_type == "repair":
		return false
	EventBus.station_interacted.emit(interact_type)
	return true


func restore_door(open: bool) -> void:
	is_door_open = open
	_door_hinge_pivot.rotation_degrees.y = _door_open_angle_deg if open else 0.0


func toggle_door() -> void:
	is_door_open = not is_door_open
	EventBus.sound_requested.emit("door")
	if _door_hinge_pivot == null:
		return
	var target_yaw_deg: float = _door_open_angle_deg if is_door_open else 0.0
	if not is_inside_tree():
		_door_hinge_pivot.rotation_degrees.y = target_yaw_deg
		return
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	_door_tween = _door_hinge_pivot.create_tween()
	_door_tween.set_trans(Tween.TRANS_SINE)
	_door_tween.set_ease(Tween.EASE_OUT)
	_door_tween.tween_property(_door_hinge_pivot, "rotation_degrees:y", target_yaw_deg, 0.28)
