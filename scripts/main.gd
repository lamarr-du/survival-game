extends Node3D
## 主场景装配脚本（薄场景、厚代码）
## 按顺序挂载林地世界（资源/白天动物/夜间野怪与兽潮）、昼夜与无尽循环、
## Lv0–Lv3 庇护所（破防与修补）、前 3 天保护罩（Day 4 消散）、9527 号区域聊天频道、
## 第一人称玩家、制作与烤肉系统及 HUD/交互面板/通关与失败结算弹窗。

const Feedback = preload("res://scripts/assets/feedback.gd")
const WorldBuilderScript = preload("res://scripts/world/world_builder.gd")
const DayNightCycleScript = preload("res://scripts/core/day_night_cycle.gd")
const ShelterManagerScript = preload("res://scripts/world/shelter_manager.gd")
const ShelterShieldScript = preload("res://scripts/world/shelter_shield.gd")
const PlayerControllerScript = preload("res://scripts/player/player_controller.gd")
const SurvivalStatsScript = preload("res://scripts/player/survival_stats.gd")
const CraftingSystemScript = preload("res://scripts/player/crafting_system.gd")
const ChatChannelScript = preload("res://scripts/ui/chat_channel.gd")
const HudBuilderScript = preload("res://scripts/ui/hud_builder.gd")

const PauseMenu = preload("res://scripts/ui/pause_menu.gd")
const RunSave = preload("res://scripts/core/run_save.gd")
# 独立槽位保留原林地存档；画质与全屏设置继续沿用。
const WORLD_PREFIX := "user://region_9527_wilds_"
var save_prefix := WORLD_PREFIX
var display_path := "user://region_9527_display.cfg"
var _save_elapsed := 0.0
var _fallback := false
var expedition := preload("res://scripts/world/expedition.gd").new()
var world_builder: WorldBuilderScript
var day_night_cycle: DayNightCycleScript
var shelter_manager: Node3D
var shelter_shield: Node3D
var player: CharacterBody3D
var survival_stats: SurvivalStatsScript
var crafting_system: CraftingSystemScript
var chat_channel: ChatChannelScript
var hud: CanvasLayer
var pause_menu: PauseMenu


func _ready() -> void:
	var data := _start_session()
	world_builder = WorldBuilderScript.new()
	world_builder.restoring = not data.is_empty()
	world_builder.name = "WorldBuilder"
	add_child(world_builder)

	day_night_cycle = DayNightCycleScript.new()
	day_night_cycle.name = "DayNightCycle"
	add_child(day_night_cycle)
	day_night_cycle.setup(world_builder.get_world_environment(), world_builder.get_sun_light())

	shelter_manager = ShelterManagerScript.new()
	shelter_manager.name = "ShelterManager"
	add_child(shelter_manager)

	shelter_shield = ShelterShieldScript.new()
	shelter_shield.name = "ShelterShield"
	add_child(shelter_shield)

	player = PlayerControllerScript.new()
	player.name = "Player"
	# 出生在 Lv0 破旧的小木屋正中，默认面朝 -Z（门框外侧林间空地）
	player.position = shelter_manager.get_spawn_position()
	player.rotation = Vector3.ZERO
	add_child(player)
	survival_stats = player.get_survival_stats()

	crafting_system = CraftingSystemScript.new()
	crafting_system.name = "CraftingSystem"
	add_child(crafting_system)
	crafting_system.setup(survival_stats, shelter_manager, player)

	chat_channel = ChatChannelScript.new()
	chat_channel.name = "ChatChannel"
	add_child(chat_channel)

	hud = HudBuilderScript.new()
	hud.name = "HUD"
	add_child(hud)
	hud.set_crafting_system(crafting_system)
	hud.set_slice5_refs(day_night_cycle, chat_channel)

	player.set_world_refs(shelter_manager, day_night_cycle, hud)

	# 同步首帧昼夜时钟、庇护所状态、安全区、生理数值、背包、手持装备与 9527 号区域频道
	add_child(Feedback.new())
	add_child(expedition)
	expedition.setup(self)
	if not data.is_empty():
		RunSave.restore(self, data)
	day_night_cycle.sync_initial_state()
	shelter_manager.sync_initial_state()
	shelter_shield.sync_initial_state(player)
	player.sync_initial_ui_state()
	chat_channel.sync_initial_state()
	pause_menu = PauseMenu.new()
	pause_menu.setup(self)
	if not data.is_empty():
		if day_night_cycle.has_won_main_goal and not day_night_cycle.is_endless_mode:
			day_night_cycle.has_won_main_goal = false
			day_night_cycle._check_and_trigger_main_victory()
		EventBus.toast_requested.emit("已从备份恢复进度" if _fallback else "已恢复第 %d 天的进度" % day_night_cycle.current_day, "info")
	elif _fallback:
		EventBus.toast_requested.emit("自动档无法读取，按 F6 尝试手动档", "warn")


func _start_session() -> Dictionary:
	var tree := get_tree()
	if tree.has_meta("next_run"):
		var pending: Dictionary = tree.get_meta("next_run")
		tree.remove_meta("next_run")
		save_prefix = pending.prefix
		if save_prefix != WORLD_PREFIX:
			display_path = save_prefix + "display.cfg"
		_fallback = pending.fallback
		return pending.data
	if tree.current_scene != self:
		# 独立装配的测试场景不访问玩家存档。
		save_prefix = ""
	if save_prefix.is_empty():
		return {}
	return _read_slot("auto")


func _read_slot(slot: String) -> Dictionary:
	var path := save_prefix + slot + ".sav"
	var data := RunSave.read(path)
	_fallback = data.is_empty() and (FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"))
	if _fallback:
		data = RunSave.read(path + ".bak")
	return data


func save_run(slot: String) -> bool:
	if save_prefix.is_empty() or player.is_game_over() or not is_inside_tree():
		return false
	var ok := RunSave.write(save_prefix + slot + ".sav", RunSave.capture(self))
	if not ok:
		EventBus.toast_requested.emit("存档失败，请检查磁盘空间与写入权限", "danger")
	elif slot == "manual":
		EventBus.toast_requested.emit("已手动保存 · F6 读取", "gain")
	return ok


func restart_run(data: Dictionary = {}) -> void:
	var tree := get_tree()
	tree.set_meta("next_run", {"data": data, "prefix": save_prefix, "fallback": _fallback and not data.is_empty()})
	if tree.reload_current_scene() != OK:
		tree.remove_meta("next_run")
		EventBus.toast_requested.emit("无法重新加载场景", "danger")


func _input(event: InputEvent) -> void:
	if save_prefix.is_empty() or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_F5:
			if not player.is_game_over():
				save_run("manual")
		KEY_F3, KEY_F6:
			var slot := "manual" if event.keycode == KEY_F6 else "auto"
			var data := _read_slot(slot)
			if data.is_empty():
				EventBus.toast_requested.emit("存档损坏或版本不兼容" if _fallback else "尚未保存该进度", "warn")
			else:
				restart_run.call_deferred(data)


func _process(delta: float) -> void:
	if save_prefix.is_empty() or player.is_game_over() or player.is_victory_open():
		return
	_save_elapsed += delta
	if _save_elapsed >= 30.0:
		_save_elapsed = 0.0
		save_run("auto")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		save_run("auto")
