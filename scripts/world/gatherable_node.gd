class_name GatherableNode
extends StaticBody3D
## 可采集世界节点（树木 / 碎石堆，Slice 2）
## 同时开启 Layer 1（world）阻挡移动与 Layer 3（interactable）供准星射线检测。
## 受击时扣除耐久并触发轻量抖动/闪白反馈，归零后销毁并经 EventBus 直接将产出计入背包。

const Config = preload("res://scripts/core/game_config.gd")

const HIT_FLASH_DURATION: float = 0.09

static var _shared_hit_flash_mat: StandardMaterial3D

var node_type: String = "tree"
var display_name: String = "树木"
var action_verb: String = "砍伐"
var max_durability: int = 30
var current_durability: int = 30
var drop_item: String = "wood"
var drop_amount: int = 3
var required_tool_tier: int = 0
var tier_hint: String = ""

var _visual_root: Node3D
var _mesh_instances: Array[MeshInstance3D] = []
var _is_depleted: bool = false
var _hit_tween: Tween
var _flash_timer: float = 0.0


func _ready() -> void:
	_configure_collision()
	_ensure_visual_root()
	set_process(false)


func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_set_hit_flash(false)
			set_process(false)


func configure_from_type(type_id: String) -> void:
	var cfg: Dictionary = Config.get_gatherable_config(type_id)
	node_type = String(cfg.get("id", type_id))
	display_name = String(cfg.get("name", "树木"))
	action_verb = String(cfg.get("action_verb", "砍伐"))
	max_durability = int(cfg.get("max_durability", 30))
	current_durability = max_durability
	drop_item = String(cfg.get("drop_item", "wood"))
	drop_amount = int(cfg.get("drop_amount", 3))
	required_tool_tier = int(cfg.get("required_tool_tier", 0))
	tier_hint = String(cfg.get("tier_hint", ""))
	_configure_collision()


func _configure_collision() -> void:
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(Config.LAYER_WORLD, true)
	set_collision_layer_value(Config.LAYER_INTERACTABLE, true)


func get_visual_root() -> Node3D:
	return _ensure_visual_root()


func _ensure_visual_root() -> Node3D:
	if _visual_root == null:
		_visual_root = Node3D.new()
		_visual_root.name = "VisualRoot"
		add_child(_visual_root)
	return _visual_root


func register_visual_mesh(mesh_inst: MeshInstance3D) -> void:
	if mesh_inst != null and not _mesh_instances.has(mesh_inst):
		_mesh_instances.append(mesh_inst)


func get_interact_info() -> Dictionary:
	if _is_depleted:
		return {"valid": false}
	return {
		"valid": true,
		"kind": "gatherable",
		"node_type": node_type,
		"action": action_verb,
		"name": display_name,
		"hp": current_durability,
		"max_hp": max_durability,
		"required_tool_tier": required_tool_tier,
	}


func apply_hit(damage: int, _attacker_pos: Vector3 = Vector3.ZERO, tool_mining_tier: int = 0) -> bool:
	if _is_depleted:
		return false

	if tool_mining_tier < required_tool_tier:
		var msg: String = tier_hint if not tier_hint.is_empty() else "需要更高级的工具才能开采"
		EventBus.toast_requested.emit(msg, "warn")
		return false

	if damage <= 0:
		return false

	current_durability = maxi(0, current_durability - damage)
	if current_durability <= 0:
		_is_depleted = true
		collision_layer = 0
		if _hit_tween != null and _hit_tween.is_valid():
			_hit_tween.kill()
		_set_hit_flash(false)
		EventBus.items_gained.emit({drop_item: drop_amount}, display_name)
		queue_free()
		return true

	_play_hit_feedback()
	return true


func _play_hit_feedback() -> void:
	_set_hit_flash(true)
	_flash_timer = HIT_FLASH_DURATION
	set_process(true)

	if not is_inside_tree():
		return
	var visual: Node3D = _ensure_visual_root()
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	visual.scale = Vector3.ONE
	_hit_tween = create_tween()
	_hit_tween.tween_property(visual, "scale", Vector3(1.08, 0.93, 1.08), 0.045)
	_hit_tween.tween_property(visual, "scale", Vector3.ONE, 0.065)


func _set_hit_flash(enabled: bool) -> void:
	var overlay: Material = _get_hit_flash_material() if enabled else null
	for mesh_inst: MeshInstance3D in _mesh_instances:
		if is_instance_valid(mesh_inst):
			mesh_inst.material_overlay = overlay


static func _get_hit_flash_material() -> StandardMaterial3D:
	if _shared_hit_flash_mat == null:
		_shared_hit_flash_mat = StandardMaterial3D.new()
		_shared_hit_flash_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.45)
		_shared_hit_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shared_hit_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _shared_hit_flash_mat


func is_depleted() -> bool:
	return _is_depleted
