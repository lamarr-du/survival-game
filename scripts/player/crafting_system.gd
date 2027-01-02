class_name CraftingSystem
extends Node
## 庇护所升级、工作台工具/武器制作与简易火堆烤肉系统（Slice 3）
## 集中负责等级权限校验、防重复制作、材料原子扣减与结果通知。

const Config = preload("res://scripts/core/game_config.gd")

var _survival_stats: Node
var _shelter_manager: Node3D
var _player_ref: Node3D


func setup(stats: Node, shelter: Node3D, player: Node3D) -> void:
	_survival_stats = stats
	_shelter_manager = shelter
	_player_ref = player


func get_shelter_level() -> int:
	if _shelter_manager != null and _shelter_manager.has_method("get_current_level"):
		return int(_shelter_manager.get_current_level())
	return 0


func get_shelter_status() -> Dictionary:
	if _shelter_manager != null and _shelter_manager.has_method("get_shelter_status"):
		return _shelter_manager.get_shelter_status()
	return Config.get_shelter_config(0)


func get_survival_stats() -> Node:
	return _survival_stats


# ==============================================================================
# 庇护所 Lv0 -> Lv1 -> Lv2 -> Lv3 升级校验与执行
# ==============================================================================
func can_upgrade_shelter() -> Dictionary:
	var cur_level: int = get_shelter_level()
	if cur_level >= Config.MAX_SHELTER_LEVEL:
		return {
			"ok": false,
			"maxed": true,
			"reason": "已达到当前最高等级（Lv3 普通的石屋）",
			"next_level": cur_level,
			"next_config": {},
			"cost": {},
		}

	var next_level: int = cur_level + 1
	var next_cfg: Dictionary = Config.get_shelter_config(next_level)
	var cost: Dictionary = next_cfg.get("upgrade_cost", {}) as Dictionary

	var inside: bool = _shelter_manager != null and _shelter_manager.can_use_indoor_station(_player_ref)
	if not inside or _survival_stats == null or not _survival_stats.has_items(cost):
		return {
			"ok": false,
			"maxed": false,
			"reason": "升级材料不足" if inside else "请进屋后使用升级牌",
			"next_level": next_level,
			"next_config": next_cfg,
			"cost": cost,
		}

	return {
		"ok": true,
		"maxed": false,
		"reason": "",
		"next_level": next_level,
		"next_config": next_cfg,
		"cost": cost,
	}


func try_upgrade_shelter() -> bool:
	var check: Dictionary = can_upgrade_shelter()
	if not bool(check.get("ok", false)):
		EventBus.toast_requested.emit(String(check.get("reason", "无法升级庇护所")), "warn")
		return false

	var next_level: int = int(check["next_level"])
	var next_cfg: Dictionary = check["next_config"] as Dictionary
	var cost: Dictionary = check["cost"] as Dictionary

	if not _survival_stats.consume_items(cost):
		EventBus.toast_requested.emit("升级材料不足", "warn")
		return false

	if _shelter_manager == null or not _shelter_manager.upgrade_to_level(next_level, _player_ref):
		return false

	var next_name: String = String(next_cfg.get("name", "庇护所"))
	EventBus.toast_requested.emit("庇护所升级成功：Lv%d %s！" % [next_level, next_name], "gain")
	return true


# ==============================================================================
# 基础工作台：工具与简易武器制作校验与执行
# ==============================================================================
func _can_manage_gear() -> bool:
	return get_shelter_level() >= 1 and _shelter_manager.can_use_indoor_station(_player_ref)


func toggle_storage(tool_id: String) -> bool:
	return _can_manage_gear() and _survival_stats.toggle_tool_storage(tool_id)


func kit_requirement(id: String) -> String:
	if not Config.FIELD_KITS.has(id) or not _can_manage_gear():
		return "需在屋内工作台"
	var kit: Dictionary = Config.FIELD_KITS[id]
	if _survival_stats.get_item_count(id) > 0:
		return "已装配 · 剩 %d 次" % _survival_stats.get_item_count(id)
	if not kit.tool.is_empty() and not _survival_stats.has_tool(kit.tool):
		return "需先制作" + Config.get_tool_config(kit.tool).name
	if not _survival_stats.has_items(kit.cost):
		return "材料不足"
	return ""


func craft_kit(id: String) -> bool:
	if not kit_requirement(id).is_empty():
		return false
	var kit: Dictionary = Config.FIELD_KITS[id]
	if not _survival_stats.consume_items(kit.cost):
		return false
	_survival_stats.add_item(id, kit.uses)
	EventBus.toast_requested.emit("已装配%s · 可用 %d 次" % [kit.name, kit.uses], "gain")
	return true


func coat_requirement() -> String:
	if not _can_manage_gear():
		return "需在屋内工作台"
	if _survival_stats.coat:
		return "已穿戴"
	if not _survival_stats.has_items(Config.WARM_COAT_COST):
		return "材料不足"
	return ""


func craft_coat() -> bool:
	if not coat_requirement().is_empty():
		return false
	return _survival_stats.sew_coat(true)


func can_craft_tool(tool_id: String) -> Dictionary:
	if not Config.TOOLS.has(tool_id):
		return {"ok": false, "reason": "未知配方", "owned": false, "locked": true, "cost": {}}

	var cfg: Dictionary = Config.TOOLS[tool_id] as Dictionary
	var cost: Dictionary = cfg.get("recipe", {}) as Dictionary
	var req_lv: int = int(cfg.get("unlock_shelter_level", 1))

	if not bool(cfg.get("craftable", false)):
		return {"ok": false, "reason": "该装备无需制作", "owned": true, "locked": false, "cost": cost}

	if _survival_stats != null and _survival_stats.has_tool(tool_id):
		return {"ok": false, "reason": "已拥有该装备，无需重复制作", "owned": true, "locked": false, "cost": cost}

	if get_shelter_level() < req_lv:
		var req_shelter_name: String = String(Config.get_shelter_config(req_lv).get("name", "Lv%d 庇护所" % req_lv))
		return {
			"ok": false,
			"reason": "需庇护所达到 Lv%d %s" % [req_lv, req_shelter_name],
			"owned": false,
			"locked": true,
			"required_level": req_lv,
			"cost": cost,
		}

	if _survival_stats == null or not _survival_stats.has_items(cost):
		return {"ok": false, "reason": "材料不足", "owned": false, "locked": false, "cost": cost}

	return {"ok": true, "reason": "", "owned": false, "locked": false, "cost": cost}


func try_craft_tool(tool_id: String, auto_equip: bool = true) -> bool:
	var check: Dictionary = can_craft_tool(tool_id)
	if not bool(check.get("ok", false)):
		EventBus.toast_requested.emit(String(check.get("reason", "无法制作")), "warn")
		return false

	var cfg: Dictionary = Config.TOOLS[tool_id] as Dictionary
	var cost: Dictionary = cfg.get("recipe", {}) as Dictionary
	if not _survival_stats.consume_items(cost):
		EventBus.toast_requested.emit("材料不足", "warn")
		return false

	_survival_stats.unlock_tool(tool_id, auto_equip)
	var tool_name: String = String(cfg.get("name", tool_id))
	if auto_equip:
		EventBus.toast_requested.emit("制作成功：获得并装备 %s" % tool_name, "gain")
	else:
		EventBus.toast_requested.emit("制作成功：获得 %s" % tool_name, "gain")
	return true


# ==============================================================================
# 简易火堆：烤肉配方校验与执行（Lv2 坚固的小木屋解锁）
# ==============================================================================
func can_cook_recipe(recipe_id: String) -> Dictionary:
	var cfg: Dictionary = Config.get_cooking_recipe(recipe_id)
	if cfg.is_empty():
		return {"ok": false, "reason": "未知烤肉配方", "locked": true, "cost": {}}

	var req_lv: int = int(cfg.get("unlock_shelter_level", 2))
	var cost: Dictionary = cfg.get("cost", {}) as Dictionary

	if get_shelter_level() < req_lv:
		var req_shelter_name: String = String(Config.get_shelter_config(req_lv).get("name", "Lv%d 庇护所" % req_lv))
		return {
			"ok": false,
			"reason": "需庇护所达到 Lv%d %s" % [req_lv, req_shelter_name],
			"locked": true,
			"required_level": req_lv,
			"cost": cost,
		}

	if _shelter_manager == null or not _shelter_manager.can_use_indoor_station(_player_ref):
		return {"ok": false, "reason": "请进屋后使用简易火堆", "locked": false, "cost": cost}

	if _survival_stats == null or not _survival_stats.has_items(cost):
		return {"ok": false, "reason": "食材或木材不足", "locked": false, "cost": cost}

	return {"ok": true, "reason": "", "locked": false, "cost": cost}


func try_cook_recipe(recipe_id: String) -> bool:
	var check: Dictionary = can_cook_recipe(recipe_id)
	if not bool(check.get("ok", false)):
		EventBus.toast_requested.emit(String(check.get("reason", "无法烤制")), "warn")
		return false

	var cfg: Dictionary = Config.get_cooking_recipe(recipe_id)
	var cost: Dictionary = cfg.get("cost", {}) as Dictionary
	if not _survival_stats.consume_items(cost):
		EventBus.toast_requested.emit("食材或木材不足", "warn")
		return false

	var output_item: String = String(cfg.get("output_item", recipe_id))
	var output_amount: int = int(cfg.get("output_amount", 1))
	_survival_stats.add_item(output_item, output_amount)
	EventBus.toast_requested.emit("烤制完成：获得 %s +%d" % [Config.get_item_name(output_item), output_amount], "gain")
	return true
