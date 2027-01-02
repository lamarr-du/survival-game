extends CanvasLayer
## HUD 与轻量交互面板构建器
## 纯代码动态构建准星及交互提示、左上角昼夜/无尽时钟与庇护所耐久进度条、右上角 9527 号区域频道缩略窗与 Tab 历史面板、
## 顶部兽潮波次条与 Lv3 Boss 血条、左下角生理状态条、底部快捷栏与资源条、修补进度条、交互模态面板及通关/失败结算弹窗。

const P = preload("res://scripts/assets/palette_config.gd")
const Mark = preload("res://scripts/ui/field_mark.gd")
const Config = preload("res://scripts/core/game_config.gd")

const SAFE_ZONE_IN_TEXT: String = "安全区：保护罩内"
const SAFE_ZONE_OUT_TEXT: String = "野外区域：已离开保护罩"
const INDOOR_SAFE_IN_TEXT: String = "安全区：庇护所室内"
const INDOOR_SAFE_OUT_TEXT: String = "野外区域：暴露在室外"
const SAFE_ZONE_IN_COLOR: Color = P.MINT
const SAFE_ZONE_OUT_COLOR: Color = P.GOLD

const CROSSHAIR_DEFAULT_COLOR: Color = P.TEXT
const CROSSHAIR_HOVER_COLOR: Color = P.GOLD

const MAX_ACTIVE_TOASTS: int = 2
const MAX_CHAT_PREVIEW_LINES: int = 3

var _crafting_system: Node
var _day_night_cycle: Node
var _chat_channel: Node

var _root_control: Control
var _crosshair_container: Control
var _crosshair_dot: ColorRect
var _hover_panel: PanelContainer
var _hover_label: Label
var _repair_panel: PanelContainer
var _repair_bar: ProgressBar
var _repair_label: Label

var _day_label: Label
var _shelter_label: Label
var _shelter_stats_label: Label
var _shelter_hp_bar: ProgressBar
var _shield_label: Label
var _safe_zone_label: Label
var _home_label: Label
var _kit_label: Label
var _bench_page := 0
var _chat_timeout: Timer
var _chat_log: RichTextLabel
var _clock_mark: Mark

var _beast_tide_panel: PanelContainer
var _beast_tide_label: Label
var _boss_hp_panel: PanelContainer
var _boss_name_label: Label
var _boss_hp_bar: ProgressBar
var _boss_hp_value_label: Label

var _chat_preview_panel: PanelContainer
var _survivor_count_label: Label
var _chat_preview_box: VBoxContainer

var _health_bar: ProgressBar
var _health_value_label: Label
var _hunger_bar: ProgressBar
var _hunger_value_label: Label
var _thirst_bar: ProgressBar
var _thirst_value_label: Label

var _tool_mark: Mark
var _tool_slot_label: Label
var _water_slot_label: Label
var _bread_slot_label: Label
var _cooked_meat_slot_label: Label
var _resource_summary_label: Label
var _toast_box: VBoxContainer

var _modal_backdrop: ColorRect
var _modal_title_label: Label
var _modal_subtitle_label: Label
var _modal_content_box: VBoxContainer
var _active_modal_type: String = ""

var _game_over_backdrop: ColorRect
var _game_over_reason_label: Label
var _game_over_days_label: Label
var _is_game_over: bool = false
var _last_game_over_reason: String = ""

var _victory_backdrop: ColorRect
var _victory_summary_label: Label
var _is_victory_visible: bool = false
var _is_endless_mode: bool = false

var _current_day: int = Config.INITIAL_DAY
var _current_shelter_defense: int = 0
var _is_shield_expired: bool = false
var _is_in_safe_zone: bool = true
var _last_toast_text: String = ""
var _last_boss_name: String = ""


func _ready() -> void:
	_build_hud()
	EventBus.safe_zone_changed.connect(_on_safe_zone_changed)
	EventBus.stats_changed.connect(_on_stats_changed)
	EventBus.inventory_changed.connect(_on_inventory_changed)
	EventBus.target_hovered.connect(_on_target_hovered)
	EventBus.toast_requested.connect(_on_toast_requested)
	EventBus.shelter_upgraded.connect(_on_shelter_upgraded)
	EventBus.equipped_item_changed.connect(_on_equipped_item_changed)
	EventBus.station_interacted.connect(_on_station_interacted)
	EventBus.time_updated.connect(_on_time_updated)
	EventBus.phase_changed.connect(_on_phase_changed)
	EventBus.day_started.connect(_on_day_started)
	EventBus.shield_expired.connect(_on_shield_expired)
	EventBus.shelter_damaged.connect(_on_shelter_damaged)
	EventBus.shelter_repaired.connect(_on_shelter_repaired)
	EventBus.game_over_triggered.connect(_on_game_over_triggered)
	EventBus.chat_message_received.connect(_on_chat_message_received)
	EventBus.survivor_count_updated.connect(_on_survivor_count_updated)
	EventBus.beast_tide_wave_started.connect(_on_beast_tide_wave_started)
	EventBus.beast_tide_break_updated.connect(_on_beast_tide_break_updated)
	EventBus.boss_hp_changed.connect(_on_boss_hp_changed)
	EventBus.victory_triggered.connect(_on_victory_triggered)
	EventBus.endless_mode_entered.connect(_on_endless_mode_entered)


func _exit_tree() -> void:
	if EventBus.safe_zone_changed.is_connected(_on_safe_zone_changed):
		EventBus.safe_zone_changed.disconnect(_on_safe_zone_changed)
	if EventBus.stats_changed.is_connected(_on_stats_changed):
		EventBus.stats_changed.disconnect(_on_stats_changed)
	if EventBus.inventory_changed.is_connected(_on_inventory_changed):
		EventBus.inventory_changed.disconnect(_on_inventory_changed)
	if EventBus.target_hovered.is_connected(_on_target_hovered):
		EventBus.target_hovered.disconnect(_on_target_hovered)
	if EventBus.toast_requested.is_connected(_on_toast_requested):
		EventBus.toast_requested.disconnect(_on_toast_requested)
	if EventBus.shelter_upgraded.is_connected(_on_shelter_upgraded):
		EventBus.shelter_upgraded.disconnect(_on_shelter_upgraded)
	if EventBus.equipped_item_changed.is_connected(_on_equipped_item_changed):
		EventBus.equipped_item_changed.disconnect(_on_equipped_item_changed)
	if EventBus.station_interacted.is_connected(_on_station_interacted):
		EventBus.station_interacted.disconnect(_on_station_interacted)
	if EventBus.time_updated.is_connected(_on_time_updated):
		EventBus.time_updated.disconnect(_on_time_updated)
	if EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.disconnect(_on_phase_changed)
	if EventBus.day_started.is_connected(_on_day_started):
		EventBus.day_started.disconnect(_on_day_started)
	if EventBus.shield_expired.is_connected(_on_shield_expired):
		EventBus.shield_expired.disconnect(_on_shield_expired)
	if EventBus.shelter_damaged.is_connected(_on_shelter_damaged):
		EventBus.shelter_damaged.disconnect(_on_shelter_damaged)
	if EventBus.shelter_repaired.is_connected(_on_shelter_repaired):
		EventBus.shelter_repaired.disconnect(_on_shelter_repaired)
	if EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.disconnect(_on_game_over_triggered)
	if EventBus.chat_message_received.is_connected(_on_chat_message_received):
		EventBus.chat_message_received.disconnect(_on_chat_message_received)
	if EventBus.survivor_count_updated.is_connected(_on_survivor_count_updated):
		EventBus.survivor_count_updated.disconnect(_on_survivor_count_updated)
	if EventBus.beast_tide_wave_started.is_connected(_on_beast_tide_wave_started):
		EventBus.beast_tide_wave_started.disconnect(_on_beast_tide_wave_started)
	if EventBus.beast_tide_break_updated.is_connected(_on_beast_tide_break_updated):
		EventBus.beast_tide_break_updated.disconnect(_on_beast_tide_break_updated)
	if EventBus.boss_hp_changed.is_connected(_on_boss_hp_changed):
		EventBus.boss_hp_changed.disconnect(_on_boss_hp_changed)
	if EventBus.victory_triggered.is_connected(_on_victory_triggered):
		EventBus.victory_triggered.disconnect(_on_victory_triggered)
	if EventBus.endless_mode_entered.is_connected(_on_endless_mode_entered):
		EventBus.endless_mode_entered.disconnect(_on_endless_mode_entered)


func set_crafting_system(crafting_sys: Node) -> void:
	_crafting_system = crafting_sys


func set_slice5_refs(day_night: Node, chat_chan: Node) -> void:
	_day_night_cycle = day_night
	_chat_channel = chat_chan


func _input(event: InputEvent) -> void:
	if _is_game_over or _is_victory_visible or _active_modal_type.is_empty():
		return
	if _active_modal_type == "chat_history" and event.is_action_pressed("toggle_chat") and not event.is_echo():
		close_modal()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_ESCAPE:
			close_modal()
			get_viewport().set_input_as_handled()


func _build_hud() -> void:
	_root_control = Control.new()
	_root_control.name = "HudRoot"
	_root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.theme = _create_cjk_theme()
	add_child(_root_control)

	_build_crosshair(_root_control)
	_build_hover_prompt(_root_control)
	_build_repair_progress_bar(_root_control)
	_build_top_left_panel(_root_control)
	_build_top_center_tide_and_boss(_root_control)
	_build_area_chat_preview(_root_control)
	_build_bottom_left_survival_panel(_root_control)
	_build_bottom_center_hotbar_and_resources(_root_control)
	_build_toast_area(_root_control)
	_build_modal_overlay(_root_control)
	_build_victory_overlay(_root_control)
	_build_game_over_overlay(_root_control)


func _create_cjk_theme() -> Theme:
	var theme := Theme.new()
	var sys_font := SystemFont.new()
	sys_font.font_names = PackedStringArray([
		"Microsoft YaHei UI",
		"Microsoft YaHei",
		"PingFang SC",
		"Noto Sans CJK SC",
		"WenQuanYi Micro Hei",
		"SimHei",
		"Sans-Serif",
	])
	theme.default_font = sys_font
	theme.default_font_size = 15
	return theme


func _build_crosshair(parent: Control) -> void:
	_crosshair_container = Control.new()
	_crosshair_container.name = "Crosshair"
	_crosshair_container.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_crosshair_container)

	var outline := ColorRect.new()
	outline.name = "CrosshairOutline"
	outline.color = P.SHADOW
	outline.size = Vector2(8.0, 8.0)
	outline.position = Vector2(-4.0, -4.0)
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_container.add_child(outline)

	_crosshair_dot = ColorRect.new()
	_crosshair_dot.name = "CrosshairDot"
	_crosshair_dot.color = CROSSHAIR_DEFAULT_COLOR
	_crosshair_dot.size = Vector2(4.0, 4.0)
	_crosshair_dot.position = Vector2(-2.0, -2.0)
	_crosshair_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_container.add_child(_crosshair_dot)
	var reticle := Mark.icon("reticle", P.TEXT, 24)
	reticle.position = Vector2(-12, -12)
	_crosshair_container.add_child(reticle)
	_crosshair_dot.rotation = PI * 0.25
	_crosshair_dot.position = Vector2(0, -2.8)
	outline.rotation = PI * 0.25
	outline.position = Vector2(0, -5.6)


func _build_hover_prompt(parent: Control) -> void:
	_hover_panel = PanelContainer.new()
	_hover_panel.name = "HoverTargetPanel"
	_hover_panel.anchor_left = 0.5
	_hover_panel.anchor_right = 0.5
	_hover_panel.anchor_top = 0.5
	_hover_panel.anchor_bottom = 0.5
	_hover_panel.offset_left = 0.0
	_hover_panel.offset_right = 0.0
	_hover_panel.offset_top = 24.0
	_hover_panel.offset_bottom = 24.0
	_hover_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hover_panel.grow_vertical = Control.GROW_DIRECTION_END
	_hover_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_panel.add_theme_stylebox_override("panel", _create_compact_panel_style(P.PANEL))
	_hover_panel.visible = false
	parent.add_child(_hover_panel)

	_hover_label = _create_status_label("HoverTargetLabel", "", P.TEXT, 15)
	_hover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hover_panel.add_child(_hover_label)


func _build_repair_progress_bar(parent: Control) -> void:
	_repair_panel = PanelContainer.new()
	_repair_panel.name = "RepairProgressPanel"
	_repair_panel.anchor_left = 0.5
	_repair_panel.anchor_right = 0.5
	_repair_panel.anchor_top = 0.5
	_repair_panel.anchor_bottom = 0.5
	_repair_panel.offset_left = 0.0
	_repair_panel.offset_right = 0.0
	_repair_panel.offset_top = 66.0
	_repair_panel.offset_bottom = 66.0
	_repair_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_repair_panel.grow_vertical = Control.GROW_DIRECTION_END
	_repair_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_repair_panel.add_theme_stylebox_override("panel", _create_compact_panel_style(P.PANEL))
	_repair_panel.visible = false
	parent.add_child(_repair_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_repair_panel.add_child(vbox)

	_repair_label = _create_status_label("RepairProgressLabel", "正在修补庇护所...", P.MINT, 13)
	_repair_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_repair_label)

	_repair_bar = ProgressBar.new()
	_repair_bar.name = "RepairProgressBar"
	_repair_bar.min_value = 0.0
	_repair_bar.max_value = 1.0
	_repair_bar.value = 0.0
	_repair_bar.show_percentage = false
	_repair_bar.custom_minimum_size = Vector2(200.0, 10.0)
	_repair_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = P.BAR
	bg_style.set_corner_radius_all(3)
	_repair_bar.add_theme_stylebox_override("background", bg_style)

	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = P.HEAL
	fill_style.set_corner_radius_all(3)
	_repair_bar.add_theme_stylebox_override("fill", fill_style)
	vbox.add_child(_repair_bar)


func _build_top_left_panel(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "StatusPanel"
	panel.position = Vector2(18.0, 18.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _create_panel_style())
	parent.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.name = "StatusList"
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var lv0_cfg: Dictionary = Config.get_shelter_config(0)
	var lv0_name: String = String(lv0_cfg.get("name", "破旧的小木屋"))
	var lv0_hp: int = int(lv0_cfg.get("max_durability", 100))
	var lv0_def: int = int(lv0_cfg.get("defense", 0))
	_current_shelter_defense = lv0_def

	_day_label = _create_status_label(
		"DayLabel",
		"第 %d 天 · %s (06:00)" % [Config.INITIAL_DAY, Config.INITIAL_DAY_PHASE_TEXT],
		P.GOLD,
		17
	)
	var clock_bar := HBoxContainer.new()
	clock_bar.add_theme_constant_override("separation", 8)
	_clock_mark = Mark.icon("day", P.GOLD, 26)
	clock_bar.add_child(_clock_mark)
	_day_label.add_theme_font_size_override("font_size", 19)
	clock_bar.add_child(_day_label)
	vbox.add_child(clock_bar)

	_shelter_label = _create_status_label(
		"ShelterLabel",
		"庇护所：Lv0 %s" % lv0_name,
		P.TEXT,
		15
	)
	vbox.add_child(_shelter_label)

	_shelter_stats_label = _create_status_label(
		"ShelterStatsLabel",
		"耐久：%d/%d  |  防御：%d" % [lv0_hp, lv0_hp, lv0_def],
		P.MUTE,
		14
	)
	vbox.add_child(_shelter_stats_label)

	_shelter_hp_bar = ProgressBar.new()
	_shelter_hp_bar.name = "ShelterHpBar"
	_shelter_hp_bar.min_value = 0.0
	_shelter_hp_bar.max_value = float(lv0_hp)
	_shelter_hp_bar.value = float(lv0_hp)
	_shelter_hp_bar.show_percentage = false
	_shelter_hp_bar.custom_minimum_size = Vector2(196.0, 6.0)
	_shelter_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sh_bg := StyleBoxFlat.new()
	sh_bg.bg_color = P.BAR
	sh_bg.set_corner_radius_all(3)
	_shelter_hp_bar.add_theme_stylebox_override("background", sh_bg)

	var sh_fill := StyleBoxFlat.new()
	sh_fill.bg_color = P.HEAL
	sh_fill.set_corner_radius_all(3)
	_shelter_hp_bar.add_theme_stylebox_override("fill", sh_fill)
	vbox.add_child(_shelter_hp_bar)

	_shield_label = _create_status_label(
		"ShieldLabel",
		"新手保护罩：剩余 %d 天" % Config.SHIELD_DURATION_DAYS,
		P.SKY,
		15
	)
	vbox.add_child(_shield_label)

	_safe_zone_label = _create_status_label(
		"SafeZoneLabel",
		SAFE_ZONE_IN_TEXT,
		SAFE_ZONE_IN_COLOR,
		15
	)
	vbox.add_child(_safe_zone_label)
	_home_label = _create_status_label("HomeDirection", "", P.GOLD, 14)
	_home_label.hide()
	vbox.add_child(_home_label)
	_kit_label = _create_status_label("KitUses", "", P.MINT, 14)
	_kit_label.hide()
	vbox.add_child(_kit_label)


func update_home_direction(local_home: Vector3, zone := "", stamina := 100.0) -> void:
	var distance := Vector2(local_home.x, local_home.z).length()
	_home_label.visible = distance >= 25.0 or stamina < 99.9
	if distance < 25.0:
		if _home_label.visible:
			_home_label.text = "体力 %d%%" % int(stamina)
		return
	var sector := posmod(roundi(atan2(local_home.x, -local_home.z) * 4.0 / PI), 8)
	var directions := ["正前方", "右前方", "右侧", "右后方", "正后方", "左后方", "左侧", "左前方"]
	_home_label.text = zone + "\n回屋  ·  %s  %d 米" % [directions[sector], roundi(distance)]


func _build_top_center_tide_and_boss(parent: Control) -> void:
	var stack := VBoxContainer.new()
	stack.name = "TopCenterAlertStack"
	stack.anchor_left = 0.5
	stack.anchor_right = 0.5
	stack.anchor_top = 0.0
	stack.anchor_bottom = 0.0
	stack.offset_left = 0.0
	stack.offset_right = 0.0
	stack.offset_top = 16.0
	stack.offset_bottom = 16.0
	stack.grow_horizontal = Control.GROW_DIRECTION_BOTH
	stack.grow_vertical = Control.GROW_DIRECTION_END
	stack.add_theme_constant_override("separation", 6)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(stack)

	# 兽潮波次与喘息修补倒计时提示条（仅兽潮期间显示）
	_beast_tide_panel = PanelContainer.new()
	_beast_tide_panel.name = "BeastTideBannerPanel"
	_beast_tide_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_beast_tide_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tide_style := _create_compact_panel_style(P.RISK)
	tide_style.border_color = P.ALERT
	_beast_tide_panel.add_theme_stylebox_override("panel", tide_style)
	_beast_tide_panel.visible = false
	stack.add_child(_beast_tide_panel)

	_beast_tide_label = _create_status_label("BeastTideBannerLabel", "", P.GOLD, 15)
	_beast_tide_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_beast_tide_panel.add_child(_beast_tide_label)

	# Lv3 狂暴野狗头领血条（仅 Boss 存活期间显示）
	_boss_hp_panel = PanelContainer.new()
	_boss_hp_panel.name = "BossHpPanel"
	_boss_hp_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_hp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var boss_style := _create_compact_panel_style(P.RISK)
	boss_style.border_color = P.ALERT
	_boss_hp_panel.add_theme_stylebox_override("panel", boss_style)
	_boss_hp_panel.visible = false
	stack.add_child(_boss_hp_panel)

	var boss_vbox := VBoxContainer.new()
	boss_vbox.add_theme_constant_override("separation", 4)
	boss_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_hp_panel.add_child(boss_vbox)

	var boss_hdr := HBoxContainer.new()
	boss_hdr.add_theme_constant_override("separation", 10)
	boss_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_vbox.add_child(boss_hdr)

	_boss_name_label = _create_status_label("BossNameLabel", "Lv3 狂暴野狗头领", P.ALERT, 14)
	_boss_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss_hdr.add_child(_boss_name_label)

	_boss_hp_value_label = _create_status_label("BossHpValueLabel", "140/140", P.TEXT, 13)
	boss_hdr.add_child(_boss_hp_value_label)

	_boss_hp_bar = ProgressBar.new()
	_boss_hp_bar.name = "BossHpBar"
	_boss_hp_bar.min_value = 0.0
	_boss_hp_bar.max_value = 140.0
	_boss_hp_bar.value = 140.0
	_boss_hp_bar.show_percentage = false
	_boss_hp_bar.custom_minimum_size = Vector2(320.0, 12.0)
	_boss_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var b_bg := StyleBoxFlat.new()
	b_bg.bg_color = P.BAR
	b_bg.set_corner_radius_all(3)
	_boss_hp_bar.add_theme_stylebox_override("background", b_bg)

	var b_fill := StyleBoxFlat.new()
	b_fill.bg_color = P.HEALTH
	b_fill.set_corner_radius_all(3)
	_boss_hp_bar.add_theme_stylebox_override("fill", b_fill)
	boss_vbox.add_child(_boss_hp_bar)


func _build_area_chat_preview(parent: Control) -> void:
	_chat_preview_panel = PanelContainer.new()
	_chat_preview_panel.name = "AreaChatPreviewPanel"
	_chat_preview_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_chat_preview_panel.offset_left = -350
	_chat_preview_panel.offset_right = -20
	_chat_preview_panel.offset_top = 20
	_chat_preview_panel.offset_bottom = 20
	_chat_preview_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_chat_preview_panel.grow_vertical = Control.GROW_DIRECTION_END
	_chat_timeout = Timer.new()
	_chat_timeout.one_shot = true
	_chat_timeout.wait_time = 12.0
	add_child(_chat_timeout)
	_chat_timeout.timeout.connect(_fold_chat)
	_chat_preview_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chat_style := _create_compact_panel_style(P.PANEL)
	chat_style.border_color = P.LINE
	_chat_preview_panel.add_theme_stylebox_override("panel", chat_style)
	parent.add_child(_chat_preview_panel)

	var vbox := VBoxContainer.new()
	vbox.name = "AreaChatPreviewVBox"
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_preview_panel.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header)

	_survivor_count_label = _create_status_label(
		"SurvivorCountLabel",
		"%s区 存活：%d / %d" % [Config.REGION_CODE, Config.REGION_TOTAL_SURVIVORS, Config.REGION_TOTAL_SURVIVORS],
		P.SKY,
		13
	)
	_survivor_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(Mark.icon("radio", P.MINT))
	header.add_child(_survivor_count_label)

	header.add_child(_create_status_label("ChatExpandHint", "Tab  频道    Esc  菜单", P.DIM, 12))

	var sep := HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(sep)

	_chat_preview_box = VBoxContainer.new()
	_chat_preview_box.name = "ChatPreviewMessages"
	_chat_preview_box.add_theme_constant_override("separation", 3)
	_chat_preview_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_chat_preview_box)


func _build_bottom_left_survival_panel(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "SurvivalStatsPanel"
	panel.anchor_left = 0.0
	panel.anchor_top = 1.0
	panel.anchor_right = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 18.0
	panel.offset_top = -18.0
	panel.offset_right = 18.0
	panel.offset_bottom = -18.0
	panel.grow_horizontal = Control.GROW_DIRECTION_END
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _create_panel_style())
	parent.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.name = "SurvivalBarsList"
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var hp_row: Dictionary = _create_stat_bar_row("生命", P.HEALTH, Config.MAX_HEALTH)
	_health_bar = hp_row["bar"] as ProgressBar
	_health_value_label = hp_row["value"] as Label
	vbox.add_child(hp_row["row"] as Control)

	var hunger_row: Dictionary = _create_stat_bar_row("饥饿", P.GOLD, Config.MAX_HUNGER)
	_hunger_bar = hunger_row["bar"] as ProgressBar
	_hunger_value_label = hunger_row["value"] as Label
	vbox.add_child(hunger_row["row"] as Control)

	var thirst_row: Dictionary = _create_stat_bar_row("口渴", P.SKY, Config.MAX_THIRST)
	_thirst_bar = thirst_row["bar"] as ProgressBar
	_thirst_value_label = thirst_row["value"] as Label
	vbox.add_child(thirst_row["row"] as Control)


func _create_stat_bar_row(title: String, fill_color: Color, max_val: float) -> Dictionary:
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title_lbl := _create_status_label(title + "Title", title, P.TEXT, 14)
	title_lbl.custom_minimum_size = Vector2(30.0, 0.0)
	hbox.add_child(Mark.icon(title, fill_color))
	hbox.add_child(title_lbl)

	var bar := ProgressBar.new()
	bar.name = title + "Bar"
	bar.min_value = 0.0
	bar.max_value = max_val
	bar.value = max_val
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(112.0, 8.0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = P.BAR
	bg_style.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg_style)

	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = fill_color
	fill_style.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill_style)
	hbox.add_child(bar)

	var val_lbl := _create_status_label(title + "Value", "%d/%d" % [int(max_val), int(max_val)], P.TEXT, 13)
	val_lbl.custom_minimum_size = Vector2(58.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hbox.add_child(val_lbl)

	return {"row": hbox, "bar": bar, "value": val_lbl}


func _build_bottom_center_hotbar_and_resources(parent: Control) -> void:
	var container := VBoxContainer.new()
	container.name = "BottomCenterStack"
	container.anchor_left = 0.5
	container.anchor_right = 0.5
	container.anchor_top = 1.0
	container.anchor_bottom = 1.0
	container.offset_left = 0.0
	container.offset_right = 0.0
	container.offset_top = -18.0
	container.offset_bottom = -18.0
	container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	container.grow_vertical = Control.GROW_DIRECTION_BEGIN
	container.add_theme_constant_override("separation", 6)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(container)

	# 快捷栏（当前手持装备 + [1] 矿泉水 + [2] 面包 + [3] 烤肉）
	var quickbar_panel := PanelContainer.new()
	quickbar_panel.name = "QuickConsumablesPanel"
	quickbar_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	quickbar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quickbar_panel.add_theme_stylebox_override("panel", _create_compact_panel_style(P.PANEL))
	container.add_child(quickbar_panel)

	var quick_hbox := HBoxContainer.new()
	quick_hbox.add_theme_constant_override("separation", 12)
	quick_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quickbar_panel.add_child(quick_hbox)

	var default_tool_name: String = String(Config.get_tool_config(Config.DEFAULT_EQUIPPED_TOOL).get("name", "生锈手斧"))
	_tool_slot_label = _create_status_label("ToolSlotLabel", "[手持] %s [Q/滚轮]" % default_tool_name, P.GOLD, 14)
	_tool_mark = Mark.icon("iron_axe", P.GOLD, 24)
	quick_hbox.add_child(_tool_mark)
	quick_hbox.add_child(_tool_slot_label)

	quick_hbox.add_child(_create_status_label("Sep1", "|", P.LINE, 14))

	_water_slot_label = _create_status_label("WaterSlotLabel", "[1] 矿泉水 x3", P.SKY, 14)
	quick_hbox.add_child(_water_slot_label)

	quick_hbox.add_child(_create_status_label("Sep2", "|", P.LINE, 14))

	_bread_slot_label = _create_status_label("BreadSlotLabel", "[2] 面包 x3", P.GOLD, 14)
	quick_hbox.add_child(_bread_slot_label)

	quick_hbox.add_child(_create_status_label("Sep3", "|", P.LINE, 14))

	_cooked_meat_slot_label = _create_status_label("CookedMeatSlotLabel", "[3] 烤肉 x0", P.DIM, 14)
	quick_hbox.add_child(_cooked_meat_slot_label)

	# 资源统计条（木材、石块、铁矿石、兔肉、鸡肉、毛皮、羽毛、兽牙、头领兽牙）
	var res_panel := PanelContainer.new()
	res_panel.name = "ResourceBarPanel"
	res_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	res_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_panel.add_theme_stylebox_override("panel", _create_compact_panel_style(P.PANEL))
	container.add_child(res_panel)

	_resource_summary_label = _create_status_label(
		"ResourceSummaryLabel",
		"木材 0  |  石块 0  |  铁矿石 0  |  兔肉 0  |  鸡肉 0  |  毛皮 0  |  羽毛 0  |  兽牙 0  |  头领兽牙 0",
		P.MUTE,
		14
	)
	_resource_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	res_panel.add_child(_resource_summary_label)


func _build_toast_area(parent: Control) -> void:
	_toast_box = VBoxContainer.new()
	_toast_box.name = "ToastContainer"
	_toast_box.anchor_left = 0.5
	_toast_box.anchor_right = 0.5
	_toast_box.anchor_top = 1.0
	_toast_box.anchor_bottom = 1.0
	_toast_box.offset_left = 0.0
	_toast_box.offset_right = 0.0
	_toast_box.offset_top = -114.0
	_toast_box.offset_bottom = -114.0
	_toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast_box.alignment = BoxContainer.ALIGNMENT_END
	_toast_box.add_theme_constant_override("separation", 5)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_toast_box)


# ==============================================================================
# Slice 3：轻量交互模态面板（升级 / 工作台 / 火堆烤肉 / 储物箱）
# ==============================================================================
func _build_modal_overlay(parent: Control) -> void:
	_modal_backdrop = ColorRect.new()
	_modal_backdrop.name = "StationModalBackdrop"
	_modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.color = P.VEIL
	_modal_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_backdrop.visible = false
	parent.add_child(_modal_backdrop)

	var center := CenterContainer.new()
	center.name = "ModalCenter"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_backdrop.add_child(center)

	var modal_panel := PanelContainer.new()
	modal_panel.name = "StationModalPanel"
	modal_panel.custom_minimum_size = Vector2(660.0, 0.0)
	modal_panel.add_theme_stylebox_override("panel", _create_modal_panel_style())
	center.add_child(modal_panel)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 12)
	modal_panel.add_child(outer_vbox)

	# 顶部标题栏 + 关闭按钮
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	outer_vbox.add_child(header)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)

	_modal_title_label = _create_status_label("ModalTitleLabel", "交互面板", P.TEXT, 20)
	title_col.add_child(_modal_title_label)

	_modal_subtitle_label = _create_status_label("ModalSubtitleLabel", "", P.MUTE, 13)
	title_col.add_child(_modal_subtitle_label)

	var close_btn := _create_action_button("关闭 (Esc)", P.SECONDARY, true)
	close_btn.custom_minimum_size = Vector2(104.0, 34.0)
	close_btn.pressed.connect(close_modal)
	header.add_child(close_btn)

	var sep := HSeparator.new()
	outer_vbox.add_child(sep)

	_modal_content_box = VBoxContainer.new()
	_modal_content_box.name = "ModalContentBox"
	_modal_content_box.add_theme_constant_override("separation", 10)
	outer_vbox.add_child(_modal_content_box)

	# 频道消息到达时排版，一直复用同一个文本控件，避免打开面板时创建大量控件。
	_chat_log = RichTextLabel.new()
	_chat_log.name = "ChatHistoryScroll"
	_chat_log.custom_minimum_size = Vector2(610, 360)
	_chat_log.add_theme_font_size_override("normal_font_size", 14)
	_chat_log.add_theme_constant_override("line_separation", 5)
	_chat_log.add_theme_constant_override("paragraph_separation", 6)
	_chat_log.scroll_following = true
	_chat_log.hide()
	outer_vbox.add_child(_chat_log)


# ==============================================================================
# Slice 5：主线 7 天通关结算弹窗（支持无缝进入无尽模式或重新开始）
# ==============================================================================
func _build_victory_overlay(parent: Control) -> void:
	_victory_backdrop = ColorRect.new()
	_victory_backdrop.name = "VictoryBackdrop"
	_victory_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory_backdrop.color = P.VEIL
	_victory_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_victory_backdrop.visible = false
	parent.add_child(_victory_backdrop)

	var center := CenterContainer.new()
	center.name = "VictoryCenter"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_victory_backdrop.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "VictoryPanel"
	panel.custom_minimum_size = Vector2(520.0, 0.0)
	panel.add_theme_stylebox_override("panel", _create_modal_panel_style())
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	vbox.add_child(Mark.icon("horizon", P.GOLD, 58))
	var title_lbl := _create_status_label("VictoryTitle", "熬过七日兽潮 · 幸存通关", P.GOLD, 24)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title_lbl)

	var subtitle_lbl := _create_status_label("VictorySubtitle", "第 8 天清晨的微光穿透迷雾，首轮七日生存大考已经结束。", P.SKY, 14)
	subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(subtitle_lbl)

	var summary_card := _create_modal_row_panel()
	_victory_summary_label = _create_status_label("VictorySummaryLabel", "", P.TEXT, 15)
	_victory_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_card.add_child(_victory_summary_label)
	vbox.add_child(summary_card)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vbox.add_child(btn_row)

	var endless_btn := _create_action_button("继续无尽模式", P.ACTIVE, true)
	endless_btn.name = "ContinueEndlessButton"
	endless_btn.custom_minimum_size = Vector2(180.0, 44.0)
	endless_btn.pressed.connect(_on_enter_endless_pressed)
	btn_row.add_child(endless_btn)

	var restart_btn := _create_action_button("重新开始", P.SECONDARY, true)
	restart_btn.name = "VictoryRestartButton"
	restart_btn.custom_minimum_size = Vector2(150.0, 44.0)
	restart_btn.pressed.connect(_on_restart_pressed)
	btn_row.add_child(restart_btn)


func _on_enter_endless_pressed() -> void:
	if _day_night_cycle != null and _day_night_cycle.has_method("enter_endless_mode"):
		_day_night_cycle.enter_endless_mode()


# ==============================================================================
# Slice 4：简洁失败结算弹窗（庇护所被毁或玩家阵亡）
# ==============================================================================
func _build_game_over_overlay(parent: Control) -> void:
	_game_over_backdrop = ColorRect.new()
	_game_over_backdrop.name = "GameOverBackdrop"
	_game_over_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_over_backdrop.color = P.VEIL
	_game_over_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_game_over_backdrop.visible = false
	parent.add_child(_game_over_backdrop)

	var center := CenterContainer.new()
	center.name = "GameOverCenter"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game_over_backdrop.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "GameOverPanel"
	panel.custom_minimum_size = Vector2(440.0, 0.0)
	panel.add_theme_stylebox_override("panel", _create_modal_panel_style())
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	vbox.add_child(Mark.icon("night", P.ALERT, 50))
	var title_lbl := _create_status_label("GameOverTitle", "求生失败", P.ALERT, 24)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title_lbl)

	_game_over_reason_label = _create_status_label("GameOverReasonLabel", "庇护所已被野怪摧毁", P.TEXT, 16)
	_game_over_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_over_reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_game_over_reason_label)

	_game_over_days_label = _create_status_label("GameOverDaysLabel", "存活至第 1 天", P.MUTE, 15)
	_game_over_days_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_game_over_days_label)

	var restart_btn := _create_action_button("重新开始", P.ACTIVE, true)
	restart_btn.name = "RestartButton"
	restart_btn.custom_minimum_size = Vector2(180.0, 42.0)
	restart_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	restart_btn.pressed.connect(_on_restart_pressed)
	vbox.add_child(restart_btn)


func _on_restart_pressed() -> void:
	if is_inside_tree():
		get_tree().current_scene.restart_run()


func toggle_chat_history() -> void:
	if _is_game_over or _is_victory_visible:
		return
	if _active_modal_type == "chat_history":
		close_modal()
	else:
		open_modal("chat_history")


func open_modal(modal_type: String) -> void:
	if _is_game_over or _is_victory_visible or modal_type.is_empty():
		return
	var was_open: bool = not _active_modal_type.is_empty()
	_bench_page = 0
	_active_modal_type = modal_type
	if _modal_backdrop != null:
		_modal_backdrop.visible = true
	if _crosshair_container != null:
		_crosshair_container.visible = false
	if _hover_panel != null:
		_hover_panel.visible = false

	_rebuild_modal_content()
	if not was_open:
		EventBus.ui_modal_toggled.emit(true)


func close_modal() -> void:
	if _active_modal_type.is_empty():
		return
	_active_modal_type = ""
	if _modal_backdrop != null:
		_modal_backdrop.visible = false
	if _crosshair_container != null and not _is_game_over and not _is_victory_visible:
		_crosshair_container.visible = true
	EventBus.ui_modal_toggled.emit(false)


func _rebuild_modal_content() -> void:
	if _modal_content_box == null or _active_modal_type.is_empty():
		return
	for child: Node in _modal_content_box.get_children():
		_modal_content_box.remove_child(child)
		child.queue_free()

	_chat_log.visible = _active_modal_type == "chat_history"
	match _active_modal_type:
		"upgrade":
			_populate_upgrade_modal()
		"workbench":
			_populate_workbench_modal()
		"campfire":
			_populate_campfire_modal()
		"storage":
			_populate_storage_modal()
		"chat_history":
			_populate_chat_history_modal()
		_:
			_modal_title_label.text = "交互面板"
			_modal_subtitle_label.text = ""


func _populate_upgrade_modal() -> void:
	_modal_title_label.text = "庇护所升级"
	if _crafting_system == null:
		_modal_subtitle_label.text = "升级系统尚未初始化"
		return

	var status: Dictionary = _crafting_system.get_shelter_status()
	var cur_lv: int = int(status.get("level", 0))
	var cur_name: String = String(status.get("name", "破旧的小木屋"))
	var cur_size: float = float(status.get("interior_size", 3.0))
	var cur_hp: int = int(status.get("max_durability", 100))
	var cur_def: int = int(status.get("defense", 0))
	_modal_subtitle_label.text = "当前：Lv%d %s  |  %dm × %dm  |  耐久 %d  |  防御 %d" % [cur_lv, cur_name, int(cur_size), int(cur_size), cur_hp, cur_def]

	var check: Dictionary = _crafting_system.can_upgrade_shelter()
	if bool(check.get("maxed", false)):
		var done_card := _create_modal_row_panel()
		var done_lbl := _create_status_label(
			"MaxedLabel",
			"当前已升级至本阶段最高等级：Lv3 普通的石屋（6m × 6m，防御 22，耐久 900）。\nLv4+ 更高阶石砌/砖石建筑留待无尽模式扩展。",
			P.MINT,
			15
		)
		done_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		done_card.add_child(done_lbl)
		_modal_content_box.add_child(done_card)
		return

	var next_lv: int = int(check.get("next_level", cur_lv + 1))
	var next_cfg: Dictionary = check.get("next_config", {}) as Dictionary
	var cost: Dictionary = check.get("cost", {}) as Dictionary
	var next_name: String = String(next_cfg.get("name", ""))
	var next_size: int = int(float(next_cfg.get("interior_size", 4.0)))
	var next_hp: int = int(next_cfg.get("max_durability", 250))
	var next_def: int = int(next_cfg.get("defense", 5))
	var next_unlock: String = String(next_cfg.get("unlock_feature", ""))

	var card := _create_modal_row_panel()
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	card.add_child(vbox)

	vbox.add_child(_create_status_label("NextTitle", "下一级目标：Lv%d %s" % [next_lv, next_name], P.GOLD, 17))
	vbox.add_child(_create_status_label("NextStats", "尺寸扩展：%dm × %dm   |   耐久上限：%d   |   防御：%d" % [next_size, next_size, next_hp, next_def], P.TEXT, 14))
	vbox.add_child(_create_status_label("NextUnlock", "核心解锁：%s" % next_unlock, P.SKY, 14))

	var req_box := HBoxContainer.new()
	req_box.add_theme_constant_override("separation", 12)
	vbox.add_child(req_box)
	req_box.add_child(_create_status_label("CostPrefix", "升级耗材：", P.MUTE, 14))
	_append_cost_badges(req_box, cost)

	var can_do: bool = bool(check.get("ok", false))
	var btn_text: String = "立即升级至 Lv%d" % next_lv if can_do else "材料不足"
	var btn_col: Color = P.ACTIVE if can_do else P.CARD
	var upgrade_btn := _create_action_button(btn_text, btn_col, can_do)
	upgrade_btn.custom_minimum_size = Vector2(200.0, 40.0)
	upgrade_btn.pressed.connect(func() -> void:
		if _crafting_system != null:
			_crafting_system.try_upgrade_shelter()
	)
	vbox.add_child(upgrade_btn)
	_modal_content_box.add_child(card)


func _select_bench_page(index: int) -> void:
	_bench_page = index
	_rebuild_modal_content()


func _populate_workbench_modal() -> void:
	_modal_title_label.text = "基础工作台"
	var cur_lv: int = _crafting_system.get_shelter_level() if _crafting_system != null else 0
	var cur_name: String = String(Config.get_shelter_config(cur_lv).get("name", ""))
	_modal_subtitle_label.text = "当前权限：Lv%d %s（Lv1 解锁石斧/木矛/火把；Lv3 普通的石屋解锁铁斧/铁制短刀）" % [cur_lv, cur_name]

	if _crafting_system == null:
		return
	var stats: Node = _crafting_system.get_survival_stats()
	var tabs := HBoxContainer.new()
	_modal_content_box.add_child(tabs)
	var titles := ["制作工具", "工具寄存", "狩猎材料"]
	for i in titles.size():
		var tab := _create_action_button(titles[i], P.ACTIVE if _bench_page == i else P.SECONDARY, true)
		tab.name = "BenchPage%d" % i
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_select_bench_page.bind(i))
		tabs.add_child(tab)
	if _bench_page == 1:
		_modal_subtitle_label.text = "寄存在屋里的装备不会出现在 Q / 滚轮切换中。至少随身保留一件。"
		_add_tool_storage(stats)
		return
	if _bench_page == 2:
		_modal_subtitle_label.text = "制成后自动装配，次数用尽可补做。毛皮也可用于升级木屋、制作火把和短刀。"
		_add_kit_recipes()
		return
	var equipped_id: String = stats.get_equipped_tool_id() if stats != null else ""

	for tool_id: String in Config.WORKBENCH_RECIPES_ORDER:
		var cfg: Dictionary = Config.get_tool_config(tool_id)
		var check: Dictionary = _crafting_system.can_craft_tool(tool_id)
		var req_lv: int = int(cfg.get("unlock_shelter_level", 1))
		var cost: Dictionary = cfg.get("recipe", {}) as Dictionary
		var owned: bool = bool(check.get("owned", false))
		var locked: bool = bool(check.get("locked", false))
		var can_craft: bool = bool(check.get("ok", false))

		var card := _create_modal_row_panel()
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 12)
		card.add_child(hbox)
		hbox.add_child(Mark.icon(tool_id, P.GOLD if not locked else P.DIM, 40))

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.add_theme_constant_override("separation", 4)
		hbox.add_child(info_col)

		var title_color: Color = P.MINT if owned else (P.DIM if locked else P.TEXT)
		var tag: String = "·  已装备" if (owned and tool_id == equipped_id) else ("·  已拥有" if owned else "·  Lv%d" % req_lv)
		info_col.add_child(_create_status_label(tool_id + "_Title", "%s  %s" % [String(cfg.get("name", tool_id)), tag], title_color, 15))
		info_col.add_child(_create_status_label(tool_id + "_Desc", String(cfg.get("desc", "")), P.MUTE, 13))

		var cost_row := HBoxContainer.new()
		cost_row.add_theme_constant_override("separation", 10)
		info_col.add_child(cost_row)
		cost_row.add_child(_create_status_label(tool_id + "_CostLbl", "配方：", P.MUTE, 13))
		_append_cost_badges(cost_row, cost)

		var btn: Button
		if stats.stored_tools.has(tool_id):
			btn = _create_action_button("取回工具", P.SECONDARY, true)
			btn.pressed.connect(_crafting_system.toggle_storage.bind(tool_id))
		elif owned:
			var is_equipped: bool = (tool_id == equipped_id)
			btn = _create_action_button("已装备" if is_equipped else "点击装备", P.SECONDARY if not is_equipped else P.CARD, not is_equipped)
			if not is_equipped:
				btn.pressed.connect(func() -> void:
					if stats != null:
						stats.equip_tool(tool_id)
				)
		elif locked:
			btn = _create_action_button("需 Lv%d 解锁" % req_lv, P.CARD, false)
		else:
			btn = _create_action_button("制作" if can_craft else "材料不足", P.ACTIVE if can_craft else P.CARD, can_craft)
			if can_craft:
				btn.pressed.connect(func() -> void:
					if _crafting_system != null:
						_crafting_system.try_craft_tool(tool_id, true)
				)

		btn.custom_minimum_size = Vector2(124.0, 40.0)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hbox.add_child(btn)
		_modal_content_box.add_child(card)


func _populate_campfire_modal() -> void:
	_modal_title_label.text = "简易火堆（烤肉）"
	_modal_subtitle_label.text = "将生肉与木材烤制成热食，按快捷键 [3] 随时食用回复饥饿与生命"
	if _crafting_system == null:
		return
	var stats: Node = _crafting_system.get_survival_stats()

	for recipe_id: String in Config.COOKING_RECIPES_ORDER:
		var cfg: Dictionary = Config.get_cooking_recipe(recipe_id)
		var check: Dictionary = _crafting_system.can_cook_recipe(recipe_id)
		var cost: Dictionary = cfg.get("cost", {}) as Dictionary
		var can_cook: bool = bool(check.get("ok", false))
		var out_item: String = String(cfg.get("output_item", recipe_id))
		var owned_cnt: int = stats.get_item_count(out_item) if stats != null else 0

		var card := _create_modal_row_panel()
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 12)
		card.add_child(hbox)

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.add_theme_constant_override("separation", 4)
		hbox.add_child(info_col)

		info_col.add_child(_create_status_label(recipe_id + "_Title", "%s（背包已有 x%d）" % [String(cfg.get("name", recipe_id)), owned_cnt], P.GOLD, 16))
		info_col.add_child(_create_status_label(recipe_id + "_Desc", String(cfg.get("desc", "")), P.MUTE, 13))

		var cost_row := HBoxContainer.new()
		cost_row.add_theme_constant_override("separation", 10)
		info_col.add_child(cost_row)
		cost_row.add_child(_create_status_label(recipe_id + "_CostLbl", "消耗：", P.MUTE, 13))
		_append_cost_badges(cost_row, cost)

		var btn := _create_action_button("烤制 x1" if can_cook else String(check.get("reason", "材料不足")), P.ACTIVE if can_cook else P.CARD, can_cook)
		btn.custom_minimum_size = Vector2(124.0, 40.0)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if can_cook:
			btn.pressed.connect(func() -> void:
				if _crafting_system != null:
					_crafting_system.try_cook_recipe(recipe_id)
			)
		hbox.add_child(btn)
		_modal_content_box.add_child(card)


func _populate_storage_modal() -> void:
	_modal_title_label.text = "简易储物箱"
	_modal_subtitle_label.text = "与工作台共用寄存工具。Q / 滚轮只切换随身装备。"
	if _crafting_system == null:
		return
	var stats: Node = _crafting_system.get_survival_stats()
	if stats == null:
		return

	var inv_card := _create_modal_row_panel()
	var inv_vbox := VBoxContainer.new()
	inv_vbox.add_theme_constant_override("separation", 6)
	inv_card.add_child(inv_vbox)
	inv_vbox.add_child(_create_status_label("InvTitle", "当前物资储备", P.GOLD, 15))

	var inv: Dictionary = stats.get_inventory_snapshot()
	var line1: String = "补给：矿泉水 x%d   |   面包 x%d   |   烤兔肉 x%d   |   烤鸡肉 x%d" % [
		int(inv.get("water", 0)),
		int(inv.get("bread", 0)),
		int(inv.get("cooked_rabbit", 0)),
		int(inv.get("cooked_chicken", 0)),
	]
	var line2: String = "建材与矿产：木材 x%d   |   石块 x%d   |   铁矿石 x%d" % [
		int(inv.get("wood", 0)),
		int(inv.get("stone", 0)),
		int(inv.get("iron_ore", 0)),
	]
	var line3: String = "生肉与素材：兔肉 x%d   |   鸡肉 x%d   |   毛皮 x%d   |   羽毛 x%d   |   兽牙 x%d   |   头领兽牙 x%d" % [
		int(inv.get("rabbit_meat", 0)),
		int(inv.get("chicken_meat", 0)),
		int(inv.get("fur", 0)),
		int(inv.get("feather", 0)),
		int(inv.get("fang", 0)),
		int(inv.get("boss_fang", 0)),
	]
	inv_vbox.add_child(_create_status_label("InvLine1", line1, P.TEXT, 14))
	inv_vbox.add_child(_create_status_label("InvLine2", line2, P.TEXT, 14))
	inv_vbox.add_child(_create_status_label("InvLine3", line3, P.TEXT, 14))
	_modal_content_box.add_child(inv_card)

	_add_tool_storage(stats)


func _add_tool_storage(stats: Node) -> void:
	var carried: Array[String] = stats.carried_tools()
	var card := _create_modal_row_panel()
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	card.add_child(list)
	_modal_content_box.add_child(card)
	list.add_child(_create_status_label("ToolsTitle", "随身 %d 件    /    屋内 %d 件" % [
		carried.size(), stats.stored_tools.size()], P.GOLD, 15))
	for id: String in stats.get_owned_tools():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		list.add_child(row)
		var stored := not carried.has(id)
		var equipped: bool = stats.get_equipped_tool_id() == id
		row.add_child(Mark.icon(id, P.SKY if stored else P.GOLD, 32))
		var title := _create_status_label("Tool", Config.get_tool_config(id).name, P.TEXT, 15)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		var state := "已寄存" if stored else ("手持中" if equipped else "随身")
		var label := _create_status_label("State", state, P.SKY if stored else P.MINT, 14)
		label.custom_minimum_size.x = 80
		row.add_child(label)
		var equip := _create_action_button("装备", P.SECONDARY, not stored and not equipped)
		equip.custom_minimum_size.x = 80
		equip.pressed.connect(stats.equip_tool.bind(id))
		row.add_child(equip)
		var transfer := _create_action_button("取回" if stored else "寄存", P.ACTIVE if stored else P.SECONDARY,
			stored or carried.size() > 1)
		transfer.name = "Transfer_" + id
		transfer.custom_minimum_size.x = 100
		transfer.pressed.connect(_crafting_system.toggle_storage.bind(id))
		row.add_child(transfer)


func _add_kit_recipes() -> void:
	var coat_card := _create_modal_row_panel()
	var coat_row := HBoxContainer.new()
	coat_card.add_child(coat_row)
	_modal_content_box.add_child(coat_card)
	var coat_info := VBoxContainer.new()
	coat_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coat_row.add_child(coat_info)
	coat_info.add_child(_create_status_label("CoatName", "保暖衣", P.GOLD, 16))
	coat_info.add_child(_create_status_label("CoatEffect", "永久御寒装备  ·  北境雪岭不再失温（屋内也可按 V 缝制）", P.TEXT, 14))
	var coat_costs := HBoxContainer.new()
	coat_costs.add_theme_constant_override("separation", 12)
	coat_info.add_child(coat_costs)
	_append_cost_badges(coat_costs, Config.WARM_COAT_COST)
	var coat_reason: String = _crafting_system.coat_requirement()
	var make_coat := _create_action_button("缝制并穿戴" if coat_reason.is_empty() else coat_reason, P.ACTIVE, coat_reason.is_empty())
	make_coat.name = "Craft_warm_coat"
	make_coat.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	make_coat.custom_minimum_size = Vector2(159, 38)
	make_coat.pressed.connect(_crafting_system.craft_coat)
	coat_row.add_child(make_coat)

	for id: String in Config.FIELD_KITS:
		var kit: Dictionary = Config.FIELD_KITS[id]
		var card := _create_modal_row_panel()
		var row := HBoxContainer.new()
		card.add_child(row)
		_modal_content_box.add_child(card)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(_create_status_label("Name", kit.name, P.GOLD, 16))
		info.add_child(_create_status_label("Effect", "%s %d 点  ·  可用 %d 次" % [
			kit.effect, kit.power, kit.uses], P.TEXT, 14))
		var costs := HBoxContainer.new()
		costs.add_theme_constant_override("separation", 12)
		info.add_child(costs)
		_append_cost_badges(costs, kit.cost)
		var reason: String = _crafting_system.kit_requirement(id)
		var make := _create_action_button("制作并装配" if reason.is_empty() else reason, P.ACTIVE, reason.is_empty())
		make.name = "Craft_" + id
		make.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		make.custom_minimum_size = Vector2(159, 38)
		make.pressed.connect(_crafting_system.craft_kit.bind(id))
		row.add_child(make)


func _populate_chat_history_modal() -> void:
	_modal_title_label.text = "%s 号区域聊天频道" % Config.REGION_CODE
	var alive_cnt: int = Config.REGION_TOTAL_SURVIVORS
	var total_cnt: int = Config.REGION_TOTAL_SURVIVORS
	if _chat_channel != null:
		if _chat_channel.has_method("get_alive_survivors"):
			alive_cnt = int(_chat_channel.get_alive_survivors())
		if _chat_channel.has_method("get_total_survivors"):
			total_cnt = int(_chat_channel.get_total_survivors())
	_modal_subtitle_label.text = "当前区域存活：%d / %d   |   按 [Tab] 或 [Esc] 关闭并返回" % [alive_cnt, total_cnt]

	var keys := _create_status_label("bindings",
		"WASD 移动   Shift 跑   Space 跳   左键 采集 / 攻击   E 交互   按住 E 屋内修补\nQ / 滚轮  切换装备     1  喝水     2  吃面包     3  吃烤肉     Esc  暂停菜单 / 关闭面板\n门前小径右侧按 E 装水     Lv1 工作台可寄存工具、加工狩猎材料   V  屋内做保暖衣\nF5  手动存档     F6  读取手动档     F3  读取自动档     每 30 秒和正常退出时自动保存\nT  下一时段     F7  发物资     F8  扣状态     F9  回满     F10 / F11  第 7 / 4 天黄昏", P.MUTE, 13)
	_modal_content_box.add_child(keys)
	var bar := _chat_log.get_v_scroll_bar()
	bar.value = bar.max_value


func restore_session(expired: bool, endless: bool) -> void:
	if expired:
		_on_shield_expired()
	if endless:
		_on_endless_mode_entered()
	for record: Dictionary in _chat_channel.get_message_history():
		_append_chat_record(record)


func _append_chat_record(record: Dictionary) -> void:
	if _chat_log.get_paragraph_count() >= _chat_channel.MAX_HISTORY_MESSAGES:
		_chat_log.remove_paragraph(0)
	if _chat_log.get_total_character_count() > 0:
		_chat_log.newline()
	_chat_log.push_color(P.MUTE)
	_chat_log.add_text("[D%d %s]  " % [record.day, record.clock])
	_chat_log.pop()
	_chat_log.push_color(_get_chat_message_color(record.msg_type))
	_chat_log.add_text("%s：%s" % [record.sender, record.content])
	_chat_log.pop()


func _append_cost_badges(parent: HBoxContainer, cost: Dictionary) -> void:
	var stats: Node = _crafting_system.get_survival_stats() if _crafting_system != null else null
	for key: Variant in cost.keys():
		var item_id: String = String(key)
		var req: int = int(cost[key])
		var have: int = stats.get_item_count(item_id) if stats != null else 0
		var enough: bool = have >= req
		var col: Color = P.MINT if enough else P.ALERT
		parent.add_child(_create_status_label(
			"Cost_" + item_id,
			"%s %d/%d" % [Config.get_item_name(item_id), have, req],
			col,
			13
		))


func _create_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = P.PANEL
	style.border_color = P.LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 14.0
	style.shadow_size = 4
	style.shadow_color = P.SHADOW
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


func _create_compact_panel_style(bg_col: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg_col
	style.border_color = P.LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 11.0
	style.content_margin_right = 11.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	return style


func _create_modal_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = P.SLATE
	style.border_color = P.LINE
	style.set_border_width_all(1)
	style.border_width_top = 3
	style.border_color = P.GOLD
	style.shadow_color = P.SHADOW
	style.shadow_size = 12
	style.set_corner_radius_all(13)
	style.content_margin_left = 22.0
	style.content_margin_right = 20.0
	style.content_margin_top = 16.0
	style.content_margin_bottom = 18.0
	return style


func _create_modal_row_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = P.CARD
	style.border_color = P.LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _create_action_button(label_text: String, bg_color: Color, enabled: bool) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.disabled = not enabled
	btn.focus_mode = Control.FOCUS_NONE

	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_color
	normal.set_corner_radius_all(5)
	normal.content_margin_left = 10.0
	normal.content_margin_right = 10.0
	normal.content_margin_top = 6.0
	normal.content_margin_bottom = 6.0

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg_color.lightened(0.14)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg_color.darkened(0.14)

	var disabled_style := normal.duplicate() as StyleBoxFlat
	disabled_style.bg_color = P.CARD

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled_style)
	btn.add_theme_color_override("font_color", P.TEXT)
	btn.add_theme_color_override("font_disabled_color", P.DIM)
	btn.add_theme_font_size_override("font_size", 14)
	return btn


func _create_status_label(node_name: String, text_val: String, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text_val
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	return label


# ==============================================================================
# EventBus 信号回调
# ==============================================================================
func _on_safe_zone_changed(is_in_safe_zone: bool) -> void:
	_is_in_safe_zone = is_in_safe_zone
	_refresh_safe_zone_label()


func _refresh_safe_zone_label() -> void:
	if _safe_zone_label == null:
		return
	if _is_in_safe_zone:
		_safe_zone_label.text = INDOOR_SAFE_IN_TEXT if _is_shield_expired else SAFE_ZONE_IN_TEXT
		_safe_zone_label.add_theme_color_override("font_color", SAFE_ZONE_IN_COLOR)
	else:
		_safe_zone_label.text = INDOOR_SAFE_OUT_TEXT if _is_shield_expired else SAFE_ZONE_OUT_TEXT
		_safe_zone_label.add_theme_color_override("font_color", SAFE_ZONE_OUT_COLOR)


func _on_time_updated(day: int, hour: float, phase: String) -> void:
	_current_day = day
	var hh: int = int(floorf(hour)) % 24
	var mm: int = int(floorf((hour - floorf(hour)) * 60.0)) % 60
	if _day_label != null:
		var prefix: String = "无尽模式 · " if _is_endless_mode else ""
		_day_label.text = "%s第 %d 天 · %s (%02d:%02d)" % [prefix, day, Config.get_phase_display_name(phase), hh, mm]
		var day_col: Color = P.GOLD
		if phase == "dusk":
			day_col = P.GOLD
		elif phase == "night":
			day_col = P.SKY
		elif _is_endless_mode:
			day_col = P.MINT
		_day_label.add_theme_color_override("font_color", day_col)
		_clock_mark.update_mark(phase, day_col)

	if not _is_shield_expired and _shield_label != null:
		var remain: int = maxi(0, Config.SHIELD_DURATION_DAYS - day + 1)
		if remain > 0:
			_shield_label.text = "新手保护罩：剩余 %d 天" % remain
			_shield_label.add_theme_color_override("font_color", P.SKY)


func _on_phase_changed(_day: int, new_phase: String) -> void:
	if new_phase != "night":
		if _beast_tide_panel != null:
			_beast_tide_panel.visible = false
		if _boss_hp_panel != null:
			_boss_hp_panel.visible = false


func _on_day_started(_new_day: int) -> void:
	if _beast_tide_panel != null:
		_beast_tide_panel.visible = false
	if _boss_hp_panel != null:
		_boss_hp_panel.visible = false


func _on_shield_expired() -> void:
	_is_shield_expired = true
	if _shield_label != null:
		_shield_label.text = "保护罩：已消散"
		_shield_label.add_theme_color_override("font_color", P.ALERT)
	_refresh_safe_zone_label()


func _on_shelter_upgraded(new_level: int, shelter_data: Dictionary) -> void:
	var s_name: String = String(shelter_data.get("name", Config.get_shelter_config(new_level).get("name", "破旧的小木屋")))
	var cur_hp: int = int(shelter_data.get("current_durability", shelter_data.get("max_durability", 100)))
	var max_hp: int = int(shelter_data.get("max_durability", 100))
	var def_val: int = int(shelter_data.get("defense", 0))
	_current_shelter_defense = def_val

	if _shelter_label != null:
		_shelter_label.text = "庇护所：Lv%d %s" % [new_level, s_name]
	_update_shelter_hp_display(cur_hp, max_hp)

	if _active_modal_type not in ["", "chat_history"]:
		_rebuild_modal_content()


func _on_shelter_damaged(_raw_atk: int, _actual_dmg: int, current_hp: int, max_hp: int, _blocked: bool) -> void:
	_update_shelter_hp_display(current_hp, max_hp)


func _on_shelter_repaired(_repaired_amount: int, current_hp: int, max_hp: int) -> void:
	_update_shelter_hp_display(current_hp, max_hp)


func _update_shelter_hp_display(cur_hp: int, max_hp: int) -> void:
	if _shelter_stats_label != null:
		_shelter_stats_label.text = "耐久：%d/%d  |  防御：%d" % [cur_hp, max_hp, _current_shelter_defense]
	if _shelter_hp_bar != null:
		_shelter_hp_bar.max_value = float(maxi(1, max_hp))
		_shelter_hp_bar.value = float(clampi(cur_hp, 0, max_hp))
		var ratio: float = float(cur_hp) / float(maxi(1, max_hp))
		var fill_sb: StyleBoxFlat = _shelter_hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
		if fill_sb != null:
			if ratio <= 0.30:
				fill_sb.bg_color = P.HEALTH
			elif ratio <= 0.65:
				fill_sb.bg_color = P.GOLD
			else:
				fill_sb.bg_color = P.HEAL


func _on_game_over_triggered(reason: String) -> void:
	_is_game_over = true
	_is_victory_visible = false
	_last_game_over_reason = reason
	if not _active_modal_type.is_empty():
		_active_modal_type = ""
		if _modal_backdrop != null:
			_modal_backdrop.visible = false
	if _victory_backdrop != null:
		_victory_backdrop.visible = false
	if _crosshair_container != null:
		_crosshair_container.visible = false
	if _hover_panel != null:
		_hover_panel.visible = false
	if _beast_tide_panel != null:
		_beast_tide_panel.visible = false
	if _boss_hp_panel != null:
		_boss_hp_panel.visible = false
	set_repair_progress(false, 0.0, "")
	if _game_over_reason_label != null:
		_game_over_reason_label.text = reason
	if _game_over_days_label != null:
		_game_over_days_label.text = "存活至第 %d 天" % _current_day
	if _game_over_backdrop != null:
		_game_over_backdrop.visible = true


func _fold_chat() -> void:
	_chat_preview_box.hide()
	_chat_preview_panel.size.y = 0


func _on_chat_message_received(sender: String, content: String, msg_type: String) -> void:
	if _chat_preview_box != null:
		_chat_preview_box.show()
		_chat_timeout.start()
		while _chat_preview_box.get_child_count() >= MAX_CHAT_PREVIEW_LINES:
			var oldest: Node = _chat_preview_box.get_child(0)
			_chat_preview_box.remove_child(oldest)
			oldest.queue_free()

		var line_lbl := _create_status_label(
			"ChatPreviewLine",
			"%s：%s" % [sender, content],
			_get_chat_message_color(msg_type),
			12
		)
		line_lbl.custom_minimum_size = Vector2(304.0, 0.0)
		line_lbl.add_theme_font_size_override("font_size", 13)
		line_lbl.max_lines_visible = 2
		line_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_chat_preview_box.add_child(line_lbl)
		_chat_preview_panel.size.y = 0

	if _chat_channel != null and _chat_channel.get_message_count() > 0:
		_append_chat_record(_chat_channel.get_latest_message())


func _get_chat_message_color(msg_type: String) -> Color:
	match msg_type:
		"warning":
			return P.ALERT
		"system":
			return P.GOLD
		_:
			return P.TEXT


func _on_survivor_count_updated(alive: int, total: int) -> void:
	if _survivor_count_label != null:
		_survivor_count_label.text = "%s区 存活：%d / %d" % [Config.REGION_CODE, alive, total]
		var col: Color = P.ALERT if alive <= 400 else (P.GOLD if alive <= 700 else P.MINT)
		_survivor_count_label.add_theme_color_override("font_color", col)
	if _active_modal_type == "chat_history":
		_rebuild_modal_content()


func _on_beast_tide_wave_started(day: int, wave_index: int, total_waves: int, has_boss: bool) -> void:
	if _beast_tide_panel == null or _beast_tide_label == null or _is_game_over:
		return
	var mode_tag: String = "无尽" if day > Config.MAIN_GOAL_DAYS else ""
	var boss_tag: String = "（Lv3 狂暴野狗头领现身！）" if has_boss else ""
	_beast_tide_label.text = "第 %d 晚%s兽潮 · 第 %d/%d 波%s" % [day, mode_tag, wave_index, total_waves, boss_tag]
	_beast_tide_label.add_theme_color_override("font_color", P.ALERT if has_boss else P.GOLD)
	_beast_tide_panel.visible = true
	_beast_tide_panel.reset_size()


func _on_beast_tide_break_updated(remaining_sec: float, next_wave_index: int, total_waves: int, visible_flag: bool) -> void:
	if _beast_tide_panel == null or _beast_tide_label == null or _is_game_over:
		return
	if not visible_flag:
		return
	var sec_val: int = maxi(1, int(ceilf(remaining_sec)))
	_beast_tide_label.text = "喘息修补期 · 第 %d/%d 波将在 %ds 后袭来，抓紧修补庇护所！" % [next_wave_index, total_waves, sec_val]
	_beast_tide_label.add_theme_color_override("font_color", P.MINT)
	_beast_tide_panel.visible = true
	_beast_tide_panel.reset_size()


func _on_boss_hp_changed(boss_name: String, current_hp: int, max_hp: int, visible_flag: bool) -> void:
	if _boss_hp_panel == null:
		return
	if not visible_flag or _is_game_over or _is_victory_visible or max_hp <= 0:
		_boss_hp_panel.visible = false
		return
	_last_boss_name = boss_name
	if _boss_name_label != null:
		_boss_name_label.text = boss_name
	if _boss_hp_value_label != null:
		_boss_hp_value_label.text = "%d/%d" % [maxi(0, current_hp), max_hp]
	if _boss_hp_bar != null:
		_boss_hp_bar.max_value = float(max_hp)
		_boss_hp_bar.value = float(clampi(current_hp, 0, max_hp))
	_boss_hp_panel.visible = true
	_boss_hp_panel.reset_size()


func _on_victory_triggered(stats_summary: Dictionary) -> void:
	if _is_game_over:
		return
	_is_victory_visible = true
	if not _active_modal_type.is_empty():
		close_modal()
	if _crosshair_container != null:
		_crosshair_container.visible = false
	if _hover_panel != null:
		_hover_panel.visible = false
	if _beast_tide_panel != null:
		_beast_tide_panel.visible = false
	if _boss_hp_panel != null:
		_boss_hp_panel.visible = false
	set_repair_progress(false, 0.0, "")

	var days_survived: int = int(stats_summary.get("days_survived", Config.MAIN_GOAL_DAYS))
	var shelter_lv: int = int(stats_summary.get("shelter_level", 0))
	var shelter_name: String = String(stats_summary.get("shelter_name", "破旧的小木屋"))
	var monsters_killed: int = int(stats_summary.get("monsters_killed", 0))
	var bosses_killed: int = int(stats_summary.get("bosses_killed", 0))
	var alive_surv: int = int(stats_summary.get("alive_survivors", 284))
	var total_surv: int = int(stats_summary.get("total_survivors", Config.REGION_TOTAL_SURVIVORS))

	if _victory_summary_label != null:
		_victory_summary_label.text = "存活天数：%d 天（完成七日主线大考）\n当前庇护所：Lv%d %s\n累计击杀野怪：%d 只（其中头领 %d 只）\n%s 号区域当前存活：%d / %d" % [
			days_survived,
			shelter_lv,
			shelter_name,
			monsters_killed,
			bosses_killed,
			Config.REGION_CODE,
			alive_surv,
			total_surv,
		]
	if _victory_backdrop != null:
		_victory_backdrop.visible = true


func _on_endless_mode_entered() -> void:
	_is_endless_mode = true
	_is_victory_visible = false
	if _victory_backdrop != null:
		_victory_backdrop.visible = false
	if _crosshair_container != null and not _is_game_over and _active_modal_type.is_empty():
		_crosshair_container.visible = true


func set_repair_progress(active: bool, ratio: float, label_text: String = "") -> void:
	if _repair_panel == null:
		return
	_repair_panel.visible = active and not _is_game_over and not _is_victory_visible
	if not active:
		return
	if _repair_bar != null:
		_repair_bar.value = clampf(ratio, 0.0, 1.0)
	if _repair_label != null and not label_text.is_empty():
		_repair_label.text = label_text
	_repair_panel.reset_size()


func _on_equipped_item_changed(item_id: String) -> void:
	var tool_name: String = String(Config.get_tool_config(item_id).get("name", "生锈手斧"))
	if _tool_slot_label != null:
		_tool_mark.update_mark(item_id, P.GOLD)
		_tool_slot_label.text = "[手持] %s [Q/滚轮]" % tool_name
	if _active_modal_type not in ["", "chat_history"]:
		_rebuild_modal_content()


func _on_station_interacted(station_type: String) -> void:
	open_modal(station_type)


func _on_stats_changed(health: float, hunger: float, thirst: float) -> void:
	_update_stat_bar(_health_bar, _health_value_label, health, Config.MAX_HEALTH)
	_update_stat_bar(_hunger_bar, _hunger_value_label, hunger, Config.MAX_HUNGER)
	_update_stat_bar(_thirst_bar, _thirst_value_label, thirst, Config.MAX_THIRST)


func _update_stat_bar(bar: ProgressBar, lbl: Label, value: float, max_val: float) -> void:
	if bar != null:
		bar.max_value = max_val
		bar.value = clampf(value, 0.0, max_val)
	if lbl != null:
		var display_val: int = int(ceilf(value)) if value > 0.0 and value < 1.0 else int(roundf(value))
		lbl.text = "%d/%d" % [display_val, int(max_val)]
		var text_col: Color = P.ALERT if value <= 20.0 else P.TEXT
		lbl.add_theme_color_override("font_color", text_col)


func _on_inventory_changed(inventory: Dictionary) -> void:
	var uses: Array[String] = []
	var stats: Node = _crafting_system.get_survival_stats() if _crafting_system != null else null
	if stats != null and bool(stats.coat):
		uses.append("保暖衣  ·  已穿戴")
	for id: String in Config.FIELD_KITS:
		var count := int(inventory.get(id, 0))
		if count > 0:
			uses.append("%s  ·  剩余 %d 次" % [Config.FIELD_KITS[id].name, count])
	_kit_label.visible = not uses.is_empty()
	_kit_label.text = "\n".join(uses)
	var water_cnt: int = int(inventory.get("water", 0))
	var bread_cnt: int = int(inventory.get("bread", 0))
	var cooked_cnt: int = int(inventory.get("cooked_rabbit", 0)) + int(inventory.get("cooked_chicken", 0))

	if _water_slot_label != null:
		_water_slot_label.text = "[1] 矿泉水 x%d" % water_cnt
		_water_slot_label.add_theme_color_override(
			"font_color",
			P.SKY if water_cnt > 0 else P.DIM
		)
	if _bread_slot_label != null:
		_bread_slot_label.text = "[2] 面包 x%d" % bread_cnt
		_bread_slot_label.add_theme_color_override(
			"font_color",
			P.GOLD if bread_cnt > 0 else P.DIM
		)
	if _cooked_meat_slot_label != null:
		_cooked_meat_slot_label.text = "[3] 烤肉 x%d" % cooked_cnt
		_cooked_meat_slot_label.add_theme_color_override(
			"font_color",
			P.GOLD if cooked_cnt > 0 else P.DIM
		)

	if _resource_summary_label != null:
		_resource_summary_label.text = "木材 %d    石块 %d    铁矿石 %d    兔肉 %d    鸡肉 %d    毛皮 %d    羽毛 %d    兽牙 %d    头领兽牙 %d" % [
			int(inventory.get("wood", 0)),
			int(inventory.get("stone", 0)),
			int(inventory.get("iron_ore", 0)),
			int(inventory.get("rabbit_meat", 0)),
			int(inventory.get("chicken_meat", 0)),
			int(inventory.get("fur", 0)),
			int(inventory.get("feather", 0)),
			int(inventory.get("fang", 0)),
			int(inventory.get("boss_fang", 0)),
		]

	if _active_modal_type not in ["", "chat_history"]:
		_rebuild_modal_content()


func _on_target_hovered(target_info: Dictionary) -> void:
	var valid: bool = bool(target_info.get("valid", false)) and _active_modal_type.is_empty() and not _is_game_over and not _is_victory_visible
	if _crosshair_dot != null:
		_crosshair_dot.color = CROSSHAIR_HOVER_COLOR if valid else CROSSHAIR_DEFAULT_COLOR
	if _hover_panel == null or _hover_label == null:
		return

	if not valid:
		_hover_panel.visible = false
		_hover_label.text = ""
		return

	var kind: String = String(target_info.get("kind", "gatherable"))
	var action_text: String = String(target_info.get("action", "交互"))
	var target_name: String = String(target_info.get("name", "目标"))

	if kind == "repair":
		var cost_text: String = String(target_info.get("cost_text", "消耗 1 木材"))
		_hover_label.text = "[按住 E] %s（%s）" % [action_text, cost_text]
	elif kind == "info_only":
		_hover_label.text = target_name
	elif kind == "station" or kind == "door":
		var key_text: String = String(target_info.get("prompt_key", "E"))
		_hover_label.text = "[%s] %s %s" % [key_text, action_text, target_name]
	else:
		var hp: int = int(target_info.get("hp", 0))
		var max_hp: int = int(target_info.get("max_hp", 0))
		_hover_label.text = "[左键] %s %s (%d/%d)" % [action_text, target_name, hp, max_hp]

	# 近距离瞄准时为脸部和命中特效留出空间。
	var offset := 112.0 if kind in ["animal", "enemy"] else (66.0 if kind == "gatherable" else 24.0)
	_hover_panel.offset_top = offset
	_hover_panel.offset_bottom = offset
	_hover_panel.visible = true
	_hover_panel.reset_size()


func _on_toast_requested(message: String, tone: String) -> void:
	_last_toast_text = message
	if _toast_box == null or message.is_empty():
		return

	for old: Node in _toast_box.get_children():
		if old.get_meta("message", "") == message:
			_toast_box.remove_child(old)
			old.queue_free()
	while _toast_box.get_child_count() >= MAX_ACTIVE_TOASTS:
		var oldest: Node = _toast_box.get_child(0)
		_toast_box.remove_child(oldest)
		oldest.queue_free()

	var toast_panel := PanelContainer.new()
	toast_panel.set_meta("message", message)
	toast_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.add_theme_stylebox_override("panel", _create_compact_panel_style(P.PANEL))

	var text_color: Color = P.TEXT
	match tone:
		"gain":
			text_color = P.MINT
		"heal":
			text_color = P.SKY
		"warn":
			text_color = P.GOLD
		"danger":
			text_color = P.ALERT

	var toast_label := _create_status_label("ToastLabel", message, text_color, 14)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_panel.add_child(toast_label)
	_toast_box.add_child(toast_panel)

	if is_inside_tree():
		var tween: Tween = toast_panel.create_tween()
		tween.tween_interval(1.45)
		tween.tween_property(toast_panel, "modulate:a", 0.0, 0.55)
		tween.tween_callback(toast_panel.queue_free)


func get_day_label_text() -> String:
	return _day_label.text if _day_label != null else ""


func get_shield_label_text() -> String:
	return _shield_label.text if _shield_label != null else ""


func get_safe_zone_label_text() -> String:
	return _safe_zone_label.text if _safe_zone_label != null else ""


func is_showing_safe_zone() -> bool:
	return _is_in_safe_zone


func get_shelter_label_text() -> String:
	return _shelter_label.text if _shelter_label != null else ""


func get_shelter_stats_text() -> String:
	return _shelter_stats_label.text if _shelter_stats_label != null else ""


func get_hover_prompt_text() -> String:
	return _hover_label.text if _hover_label != null else ""


func is_hover_prompt_visible() -> bool:
	return _hover_panel.visible if _hover_panel != null else false


func is_repair_bar_visible() -> bool:
	return _repair_panel.visible if _repair_panel != null else false


func is_game_over_visible() -> bool:
	return _game_over_backdrop.visible if _game_over_backdrop != null else false


func get_game_over_reason_text() -> String:
	return _last_game_over_reason


func get_last_toast_text() -> String:
	return _last_toast_text


func get_tool_slot_text() -> String:
	return _tool_slot_label.text if _tool_slot_label != null else ""


func get_water_slot_text() -> String:
	return _water_slot_label.text if _water_slot_label != null else ""


func get_bread_slot_text() -> String:
	return _bread_slot_label.text if _bread_slot_label != null else ""


func get_cooked_meat_slot_text() -> String:
	return _cooked_meat_slot_label.text if _cooked_meat_slot_label != null else ""


func get_resource_summary_text() -> String:
	return _resource_summary_label.text if _resource_summary_label != null else ""


func is_modal_open() -> bool:
	return not _active_modal_type.is_empty()


func get_active_modal_type() -> String:
	return _active_modal_type


func get_survivor_count_text() -> String:
	return _survivor_count_label.text if _survivor_count_label != null else ""


func get_chat_preview_line_count() -> int:
	return _chat_preview_box.get_child_count() if _chat_preview_box != null else 0


func is_chat_history_open() -> bool:
	return _active_modal_type == "chat_history"


func is_beast_tide_banner_visible() -> bool:
	return _beast_tide_panel.visible if _beast_tide_panel != null else false


func get_beast_tide_banner_text() -> String:
	return _beast_tide_label.text if _beast_tide_label != null else ""


func is_boss_hp_visible() -> bool:
	return _boss_hp_panel.visible if _boss_hp_panel != null else false


func get_boss_hp_text() -> String:
	return _boss_hp_value_label.text if _boss_hp_value_label != null else ""


func is_victory_visible() -> bool:
	return _is_victory_visible and _victory_backdrop != null and _victory_backdrop.visible


func get_victory_summary_text() -> String:
	return _victory_summary_label.text if _victory_summary_label != null else ""


func is_showing_endless_mode() -> bool:
	return _is_endless_mode
