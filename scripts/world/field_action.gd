extends StaticBody3D
## 瞄准 E 的野外交互点。保留独立的实体碰撞，地标可以共用一张网格。
const Config = preload("res://scripts/core/game_config.gd")
var label: String
var verb: String
var handler: Callable


func _init(title: String, action: String, callback: Callable, size: Vector3) -> void:
	label = title
	verb = action
	handler = callback
	collision_layer = 1 << (Config.LAYER_INTERACTABLE - 1)
	collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)


func get_interact_info() -> Dictionary:
	return {"valid": true, "kind": "station", "station_type": "outdoor", "name": label, "action": verb}


func interact(player: Node3D) -> bool:
	if player.global_position.distance_to(global_position) > 3.6:
		return false
	return handler.call(player)
