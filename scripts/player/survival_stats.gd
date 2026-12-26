class_name SurvivalStats
extends Node
## 玩家生理状态与背包物资管理器（Slice 2）
## 负责生命/饥饿/口渴随时间克制衰减、初始物资消耗（喝水/吃面包）、采集与狩猎掉落入包及调试快捷键接口。

const Config = preload("res://scripts/core/game_config.gd")

var health: float = Config.MAX_HEALTH
var hunger: float = Config.MAX_HUNGER
var thirst: float = Config.MAX_THIRST
var equipped_tool_id: String = Config.DEFAULT_EQUIPPED_TOOL
var inventory: Dictionary = {}
var decay_enabled: bool = true

var _last_emitted_health: float = -1.0
var _last_emitted_hunger: float = -1.0
var _last_emitted_thirst: float = -1.0


func _ready() -> void:
	_reset_initial_state()
	if not EventBus.items_gained.is_connected(_on_items_gained):
		EventBus.items_gained.connect(_on_items_gained)


func _exit_tree() -> void:
	if EventBus.items_gained.is_connected(_on_items_gained):
		EventBus.items_gained.disconnect(_on_items_gained)


func _reset_initial_state() -> void:
	health = Config.MAX_HEALTH
	hunger = Config.MAX_HUNGER
	thirst = Config.MAX_THIRST
	equipped_tool_id = Config.DEFAULT_EQUIPPED_TOOL
	inventory = Config.INITIAL_INVENTORY.duplicate()


func _process(delta: float) -> void:
	if not decay_enabled:
		return

	hunger = maxf(0.0, hunger - Config.HUNGER_DECAY_PER_SEC * delta)
	thirst = maxf(0.0, thirst - Config.THIRST_DECAY_PER_SEC * delta)

	var hp_loss: float = 0.0
	if hunger <= 0.0:
		hp_loss += Config.STARVATION_HP_LOSS_PER_SEC * delta
	if thirst <= 0.0:
		hp_loss += Config.DEHYDRATION_HP_LOSS_PER_SEC * delta
	if hp_loss > 0.0:
		health = maxf(0.0, health - hp_loss)

	if _should_emit_stats():
		_emit_stats()


func _should_emit_stats() -> bool:
	if absf(health - _last_emitted_health) >= 0.1:
		return true
	if absf(hunger - _last_emitted_hunger) >= 0.1:
		return true
	if absf(thirst - _last_emitted_thirst) >= 0.1:
		return true
	if (health == 0.0 and _last_emitted_health > 0.0) or (hunger == 0.0 and _last_emitted_hunger > 0.0) or (thirst == 0.0 and _last_emitted_thirst > 0.0):
		return true
	return false


func _emit_stats() -> void:
	_last_emitted_health = health
	_last_emitted_hunger = hunger
	_last_emitted_thirst = thirst
	EventBus.stats_changed.emit(health, hunger, thirst)


func _emit_inventory() -> void:
	EventBus.inventory_changed.emit(inventory.duplicate())


func emit_all_states() -> void:
	_emit_stats()
	_emit_inventory()


func consume_water() -> bool:
	var count: int = get_item_count("water")
	if count <= 0:
		EventBus.toast_requested.emit("矿泉水已耗尽，无法喝水", "warn")
		return false
	if thirst >= Config.MAX_THIRST - 0.01:
		EventBus.toast_requested.emit("口渴值已满，暂不需要喝水", "info")
		return false

	var before: float = thirst
	inventory["water"] = count - 1
	thirst = minf(Config.MAX_THIRST, thirst + Config.WATER_THIRST_RESTORE)
	var gained: int = int(roundf(thirst - before))
	_emit_inventory()
	_emit_stats()
	EventBus.toast_requested.emit("喝下 1 瓶矿泉水：口渴 +%d" % gained, "heal")
	return true


func consume_bread() -> bool:
	var count: int = get_item_count("bread")
	if count <= 0:
		EventBus.toast_requested.emit("面包已耗尽，无法进食", "warn")
		return false
	if hunger >= Config.MAX_HUNGER - 0.01:
		EventBus.toast_requested.emit("饥饿值已满，暂不需要进食", "info")
		return false

	var before: float = hunger
	inventory["bread"] = count - 1
	hunger = minf(Config.MAX_HUNGER, hunger + Config.BREAD_HUNGER_RESTORE)
	var gained: int = int(roundf(hunger - before))
	_emit_inventory()
	_emit_stats()
	EventBus.toast_requested.emit("吃下 1 个面包：饥饿 +%d" % gained, "heal")
	return true


func add_item(item_id: String, amount: int) -> void:
	if amount <= 0:
		return
	inventory[item_id] = get_item_count(item_id) + amount
	_emit_inventory()


func _on_items_gained(drops: Dictionary, source_name: String) -> void:
	if drops.is_empty():
		return
	var gained_parts: Array[String] = []
	for key: Variant in drops.keys():
		var item_id: String = String(key)
		var amount: int = int(drops[key])
		if amount <= 0:
			continue
		inventory[item_id] = get_item_count(item_id) + amount
		gained_parts.append("%s +%d" % [Config.get_item_name(item_id), amount])

	if gained_parts.is_empty():
		return

	_emit_inventory()
	var summary: String = "、".join(gained_parts)
	if source_name.is_empty():
		EventBus.toast_requested.emit("获得 %s" % summary, "gain")
	else:
		EventBus.toast_requested.emit("%s：获得 %s" % [source_name, summary], "gain")


## 调试键 F8：快速扣减饥饿与口渴，便于验证吃喝回复手感
func debug_drain_needs(amount: float = Config.DEBUG_DRAIN_AMOUNT) -> void:
	var drain: float = maxf(0.0, amount)
	hunger = maxf(0.0, hunger - drain)
	thirst = maxf(0.0, thirst - drain)
	_emit_stats()
	EventBus.toast_requested.emit("[调试 F8] 饥饿与口渴各扣除 %d" % int(roundf(drain)), "warn")


## 调试键 F9：回满生命/饥饿/口渴，并补充 1 瓶矿泉水与 1 个面包
func debug_refill_all() -> void:
	health = Config.MAX_HEALTH
	hunger = Config.MAX_HUNGER
	thirst = Config.MAX_THIRST
	inventory["water"] = get_item_count("water") + Config.DEBUG_REFILL_SUPPLIES_COUNT
	inventory["bread"] = get_item_count("bread") + Config.DEBUG_REFILL_SUPPLIES_COUNT
	_emit_stats()
	_emit_inventory()
	EventBus.toast_requested.emit("[调试 F9] 状态已回满，补充 矿泉水 +1、面包 +1", "heal")


func get_item_count(item_id: String) -> int:
	return int(inventory.get(item_id, 0))


func get_inventory_snapshot() -> Dictionary:
	return inventory.duplicate()


func get_equipped_tool_id() -> String:
	return equipped_tool_id


func get_equipped_tool_name() -> String:
	var cfg: Dictionary = get_equipped_tool_config()
	return String(cfg.get("name", "生锈手斧"))


func get_equipped_tool_config() -> Dictionary:
	return Config.get_tool_config(equipped_tool_id)


func get_health() -> float:
	return health


func get_hunger() -> float:
	return hunger


func get_thirst() -> float:
	return thirst
