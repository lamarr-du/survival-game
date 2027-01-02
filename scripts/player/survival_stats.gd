class_name SurvivalStats
extends Node
## 玩家生理状态与背包物资管理器（Slice 2）
## 负责生命/饥饿/口渴随时间克制衰减、初始物资消耗（喝水/吃面包）、采集与狩猎掉落入包及调试快捷键接口。

const Config = preload("res://scripts/core/game_config.gd")

var health: float = Config.MAX_HEALTH
var hunger: float = Config.MAX_HUNGER
var thirst: float = Config.MAX_THIRST
var equipped_tool_id: String = Config.DEFAULT_EQUIPPED_TOOL
var stored_tools: Array[String] = []
var owned_tools: Array[String] = [Config.DEFAULT_EQUIPPED_TOOL]
var inventory: Dictionary = {}
const Regions = preload("res://scripts/world/regions.gd")
var stamina := 100.0
var exhausted := false
var cold := 0.0
var coat := false
var decay_enabled: bool = true

var monsters_killed: int = 0
var bosses_killed: int = 0
var total_wood_gathered: int = 0

var _last_emitted_health: float = -1.0
var _last_emitted_hunger: float = -1.0
var _last_emitted_thirst: float = -1.0
var _is_game_over: bool = false
var _is_victory_paused: bool = false


func _ready() -> void:
	_reset_initial_state()
	if not EventBus.items_gained.is_connected(_on_items_gained):
		EventBus.items_gained.connect(_on_items_gained)
	if not EventBus.monster_killed.is_connected(_on_monster_killed):
		EventBus.monster_killed.connect(_on_monster_killed)
	if not EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.connect(_on_game_over_triggered)
	if not EventBus.victory_triggered.is_connected(_on_victory_triggered):
		EventBus.victory_triggered.connect(_on_victory_triggered)
	if not EventBus.endless_mode_entered.is_connected(_on_endless_mode_entered):
		EventBus.endless_mode_entered.connect(_on_endless_mode_entered)


func _exit_tree() -> void:
	if EventBus.items_gained.is_connected(_on_items_gained):
		EventBus.items_gained.disconnect(_on_items_gained)
	if EventBus.monster_killed.is_connected(_on_monster_killed):
		EventBus.monster_killed.disconnect(_on_monster_killed)
	if EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.disconnect(_on_game_over_triggered)
	if EventBus.victory_triggered.is_connected(_on_victory_triggered):
		EventBus.victory_triggered.disconnect(_on_victory_triggered)
	if EventBus.endless_mode_entered.is_connected(_on_endless_mode_entered):
		EventBus.endless_mode_entered.disconnect(_on_endless_mode_entered)


func _on_game_over_triggered(_reason: String) -> void:
	_is_game_over = true
	decay_enabled = false


func _on_victory_triggered(_stats_summary: Dictionary) -> void:
	_is_victory_paused = true


func _on_endless_mode_entered() -> void:
	_is_victory_paused = false


func _on_monster_killed(_monster_level: int, _monster_name: String, is_boss: bool) -> void:
	monsters_killed += 1
	if is_boss:
		bosses_killed += 1


func _reset_initial_state() -> void:
	health = Config.MAX_HEALTH
	hunger = Config.MAX_HUNGER
	thirst = Config.MAX_THIRST
	equipped_tool_id = Config.DEFAULT_EQUIPPED_TOOL
	stored_tools.clear()
	owned_tools = [Config.DEFAULT_EQUIPPED_TOOL]
	inventory = Config.INITIAL_INVENTORY.duplicate()
	monsters_killed = 0
	bosses_killed = 0
	total_wood_gathered = 0
	stamina = 100.0
	exhausted = false
	cold = 0.0
	coat = false
	_is_game_over = false
	_is_victory_paused = false


func _process(delta: float) -> void:
	advance_needs(delta)


func advance_needs(delta: float) -> void:
	if _is_game_over or _is_victory_paused or not decay_enabled:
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
		if health <= 0.0:
			_trigger_player_death()
			return

	if _should_emit_stats():
		_emit_stats()


func apply_damage(amount: float, source_name: String = "") -> void:
	if _is_game_over or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	_emit_stats()
	if not source_name.is_empty():
		EventBus.toast_requested.emit("受到 %s 攻击：生命 -%d" % [source_name, int(roundf(amount))], "danger")
	if health <= 0.0:
		_trigger_player_death()


func _trigger_player_death() -> void:
	if _is_game_over:
		return
	_is_game_over = true
	decay_enabled = false
	health = 0.0
	_emit_stats()
	EventBus.game_over_triggered.emit("你倒在了灰雾荒原中")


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
	EventBus.equipped_item_changed.emit(equipped_tool_id)


func refill_water() -> bool:
	var missing := Config.WATER_CAPACITY - get_item_count("water")
	if missing <= 0:
		EventBus.toast_requested.emit("水瓶已满，按 1 喝水", "info")
		return false
	add_item("water", missing)
	EventBus.toast_requested.emit("泉水已装满 · 矿泉水 +%d，按 1 喝水" % missing, "gain")
	return true


func consume_water() -> bool:
	var count: int = get_item_count("water")
	if count <= 0:
		EventBus.toast_requested.emit("水喝完了，出屋沿小径走 7 米，到右手边的泉眼按 E 装水", "warn")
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


## 快捷键 3：优先食用烤鸡肉，其次烤兔肉，同步回复饥饿与生命
func consume_cooked_meat(preferred_item: String = "") -> bool:
	var target_item: String = ""
	if not preferred_item.is_empty() and get_item_count(preferred_item) > 0:
		target_item = preferred_item
	elif get_item_count("cooked_chicken") > 0:
		target_item = "cooked_chicken"
	elif get_item_count("cooked_rabbit") > 0:
		target_item = "cooked_rabbit"

	if target_item.is_empty():
		EventBus.toast_requested.emit("背包中没有烤肉，请先在 Lv2 简易火堆烤制", "warn")
		return false

	if hunger >= Config.MAX_HUNGER - 0.01 and health >= Config.MAX_HEALTH - 0.01:
		EventBus.toast_requested.emit("饥饿与生命值均已满，暂不需要食用烤肉", "info")
		return false

	var hunger_restore: float = Config.COOKED_CHICKEN_HUNGER_RESTORE if target_item == "cooked_chicken" else Config.COOKED_RABBIT_HUNGER_RESTORE
	var health_restore: float = Config.COOKED_CHICKEN_HEALTH_RESTORE if target_item == "cooked_chicken" else Config.COOKED_RABBIT_HEALTH_RESTORE

	var before_hunger: float = hunger
	var before_health: float = health
	inventory[target_item] = get_item_count(target_item) - 1
	hunger = minf(Config.MAX_HUNGER, hunger + hunger_restore)
	health = minf(Config.MAX_HEALTH, health + health_restore)

	var gained_hunger: int = int(roundf(hunger - before_hunger))
	var gained_health: int = int(roundf(health - before_health))
	_emit_inventory()
	_emit_stats()
	EventBus.toast_requested.emit(
		"食用 %s：饥饿 +%d、生命 +%d" % [Config.get_item_name(target_item), gained_hunger, gained_health],
		"heal"
	)
	return true


func add_item(item_id: String, amount: int) -> void:
	if amount <= 0:
		return
	inventory[item_id] = get_item_count(item_id) + amount
	_emit_inventory()


func has_items(cost: Dictionary) -> bool:
	for key: Variant in cost.keys():
		var item_id: String = String(key)
		var required: int = int(cost[key])
		if required > 0 and get_item_count(item_id) < required:
			return false
	return true


func consume_items(cost: Dictionary) -> bool:
	if not has_items(cost):
		return false
	for key: Variant in cost.keys():
		var item_id: String = String(key)
		var required: int = int(cost[key])
		if required > 0:
			inventory[item_id] = get_item_count(item_id) - required
	_emit_inventory()
	return true


func has_tool(tool_id: String) -> bool:
	return owned_tools.has(tool_id)


func get_owned_tools() -> Array[String]:
	return owned_tools.duplicate()


func unlock_tool(tool_id: String, auto_equip: bool = false) -> bool:
	if not Config.TOOLS.has(tool_id):
		return false
	if not owned_tools.has(tool_id):
		owned_tools.append(tool_id)
	if auto_equip:
		equip_tool(tool_id)
	else:
		_emit_inventory()
	return true


func carried_tools() -> Array[String]:
	var result: Array[String] = []
	for tool: String in owned_tools:
		if not stored_tools.has(tool):
			result.append(tool)
	return result


func toggle_tool_storage(tool_id: String) -> bool:
	if not has_tool(tool_id):
		return false
	if stored_tools.has(tool_id):
		stored_tools.erase(tool_id)
	else:
		if carried_tools().size() <= 1:
			EventBus.toast_requested.emit("至少保留一件随身工具", "warn")
			return false
		stored_tools.append(tool_id)
		if equipped_tool_id == tool_id:
			return equip_tool(carried_tools()[0])
	_emit_inventory()
	return true


func equip_tool(tool_id: String) -> bool:
	if not owned_tools.has(tool_id) or stored_tools.has(tool_id):
		return false
	equipped_tool_id = tool_id
	EventBus.equipped_item_changed.emit(equipped_tool_id)
	return true


func cycle_equipped_tool(step: int = 1) -> String:
	var carried := carried_tools()
	if carried.size() <= 1:
		return equipped_tool_id
	var idx := carried.find(equipped_tool_id)
	var next_tool_id := carried[posmod(idx + step, carried.size())]
	if next_tool_id != equipped_tool_id:
		equip_tool(next_tool_id)
		EventBus.toast_requested.emit("切换装备：%s" % get_equipped_tool_name(), "info")
	return equipped_tool_id


func active_weapon_kit() -> String:
	for id: String in Config.FIELD_KITS:
		if Config.FIELD_KITS[id].tool == equipped_tool_id and get_item_count(id) > 0:
			return id
	return ""


func use_kit(id: String) -> int:
	var uses := get_item_count(id)
	if uses <= 0:
		return 0
	var kit: Dictionary = Config.FIELD_KITS[id]
	inventory[id] = uses - 1
	_emit_inventory()
	if uses == 1:
		EventBus.toast_requested.emit("%s已用尽，可回工作台补做" % kit.name, "info")
	return kit.power


func _on_items_gained(drops: Dictionary, source_name: String) -> void:
	if drops.is_empty():
		return
	var gained_parts: Array[String] = []
	var hints: Array[String] = []
	for key: Variant in drops.keys():
		var item_id: String = String(key)
		var amount: int = int(drops[key])
		if amount <= 0:
			continue
		if get_item_count(item_id) == 0:
			match item_id:
				"fur": hints.append("屋内按 V 用两张毛皮制保暖衣，也可升级木屋、做火把和护垫")
				"feather": hints.append("羽毛配毛皮可做羽绒护垫")
				"fang": hints.append("兽牙配木材可做兽牙矛尖")
				"boss_fang": hints.append("头领兽牙配铁矿石可做头领牙刃")
		inventory[item_id] = get_item_count(item_id) + amount
		if item_id == "wood":
			total_wood_gathered += amount
		gained_parts.append("%s +%d" % [Config.get_item_name(item_id), amount])

	if gained_parts.is_empty():
		return

	_emit_inventory()
	var summary: String = "、".join(gained_parts)
	if not hints.is_empty():
		EventBus.toast_requested.emit("材料用途 · " + "，".join(hints), "info")
	if source_name.is_empty():
		EventBus.toast_requested.emit("获得 %s" % summary, "gain")
	else:
		EventBus.toast_requested.emit("%s：获得 %s" % [source_name, summary], "gain")


## 调试键 F7：发放一套升级与制作测试物资
func debug_grant_test_supplies() -> void:
	for key: Variant in Config.DEBUG_GRANT_SUPPLIES.keys():
		var item_id: String = String(key)
		var amount: int = int(Config.DEBUG_GRANT_SUPPLIES[key])
		if amount > 0:
			inventory[item_id] = get_item_count(item_id) + amount
	_emit_inventory()
	EventBus.toast_requested.emit("[调试 F7] 已发放测试物资（木/石+30、铁矿+15、生肉+3、毛皮/羽毛+5）", "gain")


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


func get_total_cooked_meat_count() -> int:
	return get_item_count("cooked_rabbit") + get_item_count("cooked_chicken")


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


func sew_coat(indoors: bool) -> bool:
	if coat:
		EventBus.toast_requested.emit("已穿保暖衣", "info")
		return false
	if not indoors or not consume_items(Config.WARM_COAT_COST):
		EventBus.toast_requested.emit("回木屋按 V 缝制保暖衣 · 需要毛皮 ×2", "info")
		return false
	coat = true
	_emit_inventory()
	EventBus.toast_requested.emit("已穿保暖衣 · 雪岭不再失温", "success")
	return true


func advance_travel(delta: float, zone: String, daylight: bool, sprint: bool) -> float:
	if not decay_enabled or _is_game_over or _is_victory_paused:
		return 1.0
	if exhausted and stamina >= Config.SPRINT_RECOVER_THRESHOLD:
		exhausted = false
	var running := sprint and not exhausted and stamina > 0.0
	stamina = clampf(stamina + delta * (-Config.STAMINA_DRAIN_PER_SEC if running else Config.STAMINA_RECOVER_PER_SEC), 0, 100)
	if stamina <= 0:
		exhausted = true
	var freezing := zone == Regions.SNOW and not coat and equipped_tool_id != "torch"
	var before := cold
	cold = clampf(cold + delta * (Config.SNOW_COLD_GAIN_PER_SEC if freezing else -Config.WARM_COLD_RECOVER_PER_SEC), 0, 100)
	if before < 75 and cold >= 75:
		EventBus.toast_requested.emit("快冻僵了！换火把或往南撤离雪岭", "danger")
	if cold >= 100:
		apply_damage(Config.HYPOTHERMIA_HP_LOSS_PER_SEC * delta)
	if zone == Regions.SAND and daylight:
		thirst = maxf(0, thirst - (Config.SAND_THIRST_EXTRA_SPRINT if running else Config.SAND_THIRST_EXTRA_WALK) * delta)
	return Config.SPRINT_SPEED_MULTIPLIER if running else 1.0


func travel_text(p: Vector2, daylight: bool, warm := false) -> String:
	var zone := Regions.region(p)
	var result := zone
	if warm:
		result += " · 营火庇护"
	elif zone == Regions.SNOW:
		if coat or equipped_tool_id == "torch":
			result += " · 已保暖"
		else:
			result += " · 失温 %d%%" % int(cold)
			result += "\n换火把或向南撤离"
	elif zone == Regions.SAND and daylight:
		result += " · 酷热\n加速缺水 · 1 饮水"
	elif p.y < -160 and not coat:
		result += "\n前方严寒 · 备火把或毛皮衣"
	elif p.x > 16 and p.y > 70 and maxf(p.x, p.y) > 162 and daylight:
		result += "\n东南酷热 · 备足水"
	if stamina < 99.9:
		result += "\n体力 %d%%  %s" % [int(stamina), "喘息" if exhausted else "Shift 跑"]
	return result
