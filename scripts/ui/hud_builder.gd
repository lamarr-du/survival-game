extends CanvasLayer
## 极简 HUD 构建器（Slice 1 + Slice 2）
## 纯代码动态构建准星及动态交互耐久提示、左上角状态、左下角生理状态条、
## 底部快捷消耗栏与资源统计条、轻量飘字区及右上角操作说明。

const Config = preload("res://scripts/core/game_config.gd")

const SAFE_ZONE_IN_TEXT: String = "安全区：保护罩内"
const SAFE_ZONE_OUT_TEXT: String = "野外区域：已离开保护罩"
const SAFE_ZONE_IN_COLOR: Color = Color(0.36, 0.94, 0.50)
const SAFE_ZONE_OUT_COLOR: Color = Color(1.0, 0.64, 0.24)

const CROSSHAIR_DEFAULT_COLOR: Color = Color(0.98, 0.99, 1.0, 0.95)
const CROSSHAIR_HOVER_COLOR: Color = Color(1.0, 0.90, 0.45, 0.98)

const MAX_ACTIVE_TOASTS: int = 4

var _root_control: Control
var _crosshair_dot: ColorRect
var _hover_panel: PanelContainer
var _hover_label: Label

var _day_label: Label
var _shelter_label: Label
var _shield_label: Label
var _safe_zone_label: Label
var _controls_label: Label

var _health_bar: ProgressBar
var _health_value_label: Label
var _hunger_bar: ProgressBar
var _hunger_value_label: Label
var _thirst_bar: ProgressBar
var _thirst_value_label: Label

var _tool_slot_label: Label
var _water_slot_label: Label
var _bread_slot_label: Label
var _resource_summary_label: Label
var _toast_box: VBoxContainer

var _is_in_safe_zone: bool = true
var _last_toast_text: String = ""


func _ready() -> void:
	_build_hud()
	EventBus.safe_zone_changed.connect(_on_safe_zone_changed)
	EventBus.stats_changed.connect(_on_stats_changed)
	EventBus.inventory_changed.connect(_on_inventory_changed)
	EventBus.target_hovered.connect(_on_target_hovered)
	EventBus.toast_requested.connect(_on_toast_requested)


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


func _build_hud() -> void:
	_root_control = Control.new()
	_root_control.name = "HudRoot"
	_root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.theme = _create_cjk_theme()
	add_child(_root_control)

	_build_crosshair(_root_control)
	_build_hover_prompt(_root_control)
	_build_top_left_panel(_root_control)
	_build_top_right_controls_hint(_root_control)
	_build_bottom_left_survival_panel(_root_control)
	_build_bottom_center_hotbar_and_resources(_root_control)
	_build_toast_area(_root_control)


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
	var center_container := Control.new()
	center_container.name = "Crosshair"
	center_container.set_anchors_preset(Control.PRESET_CENTER)
	center_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center_container)

	var outline := ColorRect.new()
	outline.name = "CrosshairOutline"
	outline.color = Color(0.0, 0.0, 0.0, 0.55)
	outline.size = Vector2(8.0, 8.0)
	outline.position = Vector2(-4.0, -4.0)
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_container.add_child(outline)

	_crosshair_dot = ColorRect.new()
	_crosshair_dot.name = "CrosshairDot"
	_crosshair_dot.color = CROSSHAIR_DEFAULT_COLOR
	_crosshair_dot.size = Vector2(4.0, 4.0)
	_crosshair_dot.position = Vector2(-2.0, -2.0)
	_crosshair_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_container.add_child(_crosshair_dot)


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
	_hover_panel.add_theme_stylebox_override("panel", _create_compact_panel_style(Color(0.06, 0.09, 0.12, 0.78)))
	_hover_panel.visible = false
	parent.add_child(_hover_panel)

	_hover_label = _create_status_label("HoverTargetLabel", "", Color(0.98, 0.96, 0.86), 15)
	_hover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hover_panel.add_child(_hover_label)


func _build_top_left_panel(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "StatusPanel"
	panel.position = Vector2(18.0, 18.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _create_panel_style())
	parent.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.name = "StatusList"
	vbox.add_theme_constant_override("separation", 5)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var lv0_cfg: Dictionary = Config.get_shelter_config(0)
	var lv0_name: String = String(lv0_cfg.get("name", "破旧的小木屋"))

	_day_label = _create_status_label(
		"DayLabel",
		"第 %d 天 · %s" % [Config.INITIAL_DAY, Config.INITIAL_DAY_PHASE_TEXT],
		Color(0.96, 0.97, 0.98),
		17
	)
	vbox.add_child(_day_label)

	_shelter_label = _create_status_label(
		"ShelterLabel",
		"庇护所：Lv0 %s" % lv0_name,
		Color(0.88, 0.91, 0.94),
		15
	)
	vbox.add_child(_shelter_label)

	_shield_label = _create_status_label(
		"ShieldLabel",
		"新手保护罩：剩余 %d 天" % Config.SHIELD_DURATION_DAYS,
		Color(0.62, 0.87, 1.0),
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


func _build_top_right_controls_hint(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "ControlsHintPanel"
	panel.anchor_left = 1.0
	panel.anchor_top = 0.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -18.0
	panel.offset_top = 18.0
	panel.offset_right = -18.0
	panel.offset_bottom = 18.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_END
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _create_panel_style())
	parent.add_child(panel)

	_controls_label = _create_status_label(
		"ControlsHintLabel",
		"WASD 移动 | Space 跳跃 | 左键 挥斧/攻击 | Esc 释放鼠标\n1 喝水 | 2 吃面包 | F8 扣饥饿/口渴 | F9 回满并补物资",
		Color(0.86, 0.90, 0.93),
		13
	)
	_controls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	panel.add_child(_controls_label)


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

	var hp_row: Dictionary = _create_stat_bar_row("生命", Color(0.86, 0.28, 0.28), Config.MAX_HEALTH)
	_health_bar = hp_row["bar"] as ProgressBar
	_health_value_label = hp_row["value"] as Label
	vbox.add_child(hp_row["row"] as Control)

	var hunger_row: Dictionary = _create_stat_bar_row("饥饿", Color(0.90, 0.62, 0.22), Config.MAX_HUNGER)
	_hunger_bar = hunger_row["bar"] as ProgressBar
	_hunger_value_label = hunger_row["value"] as Label
	vbox.add_child(hunger_row["row"] as Control)

	var thirst_row: Dictionary = _create_stat_bar_row("口渴", Color(0.26, 0.68, 0.94), Config.MAX_THIRST)
	_thirst_bar = thirst_row["bar"] as ProgressBar
	_thirst_value_label = thirst_row["value"] as Label
	vbox.add_child(thirst_row["row"] as Control)


func _create_stat_bar_row(title: String, fill_color: Color, max_val: float) -> Dictionary:
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title_lbl := _create_status_label(title + "Title", title, Color(0.92, 0.94, 0.96), 14)
	title_lbl.custom_minimum_size = Vector2(36.0, 0.0)
	hbox.add_child(title_lbl)

	var bar := ProgressBar.new()
	bar.name = title + "Bar"
	bar.min_value = 0.0
	bar.max_value = max_val
	bar.value = max_val
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(142.0, 14.0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.16, 0.19, 0.22, 0.92)
	bg_style.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg_style)

	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = fill_color
	fill_style.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill_style)
	hbox.add_child(bar)

	var val_lbl := _create_status_label(title + "Value", "%d/%d" % [int(max_val), int(max_val)], Color(0.94, 0.96, 0.98), 13)
	val_lbl.custom_minimum_size = Vector2(60.0, 0.0)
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

	# 快捷栏（当前工具 + [1] 矿泉水 + [2] 面包）
	var quickbar_panel := PanelContainer.new()
	quickbar_panel.name = "QuickConsumablesPanel"
	quickbar_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	quickbar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quickbar_panel.add_theme_stylebox_override("panel", _create_compact_panel_style(Color(0.08, 0.11, 0.14, 0.74)))
	container.add_child(quickbar_panel)

	var quick_hbox := HBoxContainer.new()
	quick_hbox.add_theme_constant_override("separation", 14)
	quick_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quickbar_panel.add_child(quick_hbox)

	var default_tool_name: String = String(Config.get_tool_config(Config.DEFAULT_EQUIPPED_TOOL).get("name", "生锈手斧"))
	_tool_slot_label = _create_status_label("ToolSlotLabel", "[手持] %s" % default_tool_name, Color(0.98, 0.86, 0.58), 14)
	quick_hbox.add_child(_tool_slot_label)

	quick_hbox.add_child(_create_status_label("Sep1", "|", Color(0.55, 0.62, 0.68, 0.6), 14))

	_water_slot_label = _create_status_label("WaterSlotLabel", "[1] 矿泉水 x3", Color(0.54, 0.86, 1.0), 14)
	quick_hbox.add_child(_water_slot_label)

	quick_hbox.add_child(_create_status_label("Sep2", "|", Color(0.55, 0.62, 0.68, 0.6), 14))

	_bread_slot_label = _create_status_label("BreadSlotLabel", "[2] 面包 x3", Color(0.98, 0.78, 0.44), 14)
	quick_hbox.add_child(_bread_slot_label)

	# 资源统计条（木材、石块、兔肉、鸡肉、毛皮、羽毛）
	var res_panel := PanelContainer.new()
	res_panel.name = "ResourceBarPanel"
	res_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	res_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	res_panel.add_theme_stylebox_override("panel", _create_compact_panel_style(Color(0.07, 0.10, 0.13, 0.72)))
	container.add_child(res_panel)

	_resource_summary_label = _create_status_label(
		"ResourceSummaryLabel",
		"木材 0  |  石块 0  |  兔肉 0  |  鸡肉 0  |  毛皮 0  |  羽毛 0",
		Color(0.88, 0.92, 0.94),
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
	_toast_box.offset_top = -112.0
	_toast_box.offset_bottom = -112.0
	_toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast_box.alignment = BoxContainer.ALIGNMENT_END
	_toast_box.add_theme_constant_override("separation", 5)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_toast_box)


func _create_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.11, 0.14, 0.68)
	style.border_color = Color(0.72, 0.84, 0.94, 0.20)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


func _create_compact_panel_style(bg_col: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg_col
	style.border_color = Color(0.76, 0.86, 0.95, 0.22)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 11.0
	style.content_margin_right = 11.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	return style


func _create_status_label(node_name: String, text_val: String, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text_val
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _on_safe_zone_changed(is_in_safe_zone: bool) -> void:
	_is_in_safe_zone = is_in_safe_zone
	if _safe_zone_label == null:
		return
	if is_in_safe_zone:
		_safe_zone_label.text = SAFE_ZONE_IN_TEXT
		_safe_zone_label.add_theme_color_override("font_color", SAFE_ZONE_IN_COLOR)
	else:
		_safe_zone_label.text = SAFE_ZONE_OUT_TEXT
		_safe_zone_label.add_theme_color_override("font_color", SAFE_ZONE_OUT_COLOR)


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
		var text_col: Color = Color(1.0, 0.42, 0.40) if value <= 20.0 else Color(0.94, 0.96, 0.98)
		lbl.add_theme_color_override("font_color", text_col)


func _on_inventory_changed(inventory: Dictionary) -> void:
	var water_cnt: int = int(inventory.get("water", 0))
	var bread_cnt: int = int(inventory.get("bread", 0))
	if _water_slot_label != null:
		_water_slot_label.text = "[1] 矿泉水 x%d" % water_cnt
		_water_slot_label.add_theme_color_override(
			"font_color",
			Color(0.54, 0.86, 1.0) if water_cnt > 0 else Color(0.58, 0.62, 0.66)
		)
	if _bread_slot_label != null:
		_bread_slot_label.text = "[2] 面包 x%d" % bread_cnt
		_bread_slot_label.add_theme_color_override(
			"font_color",
			Color(0.98, 0.78, 0.44) if bread_cnt > 0 else Color(0.58, 0.62, 0.66)
		)

	if _resource_summary_label != null:
		_resource_summary_label.text = "木材 %d  |  石块 %d  |  兔肉 %d  |  鸡肉 %d  |  毛皮 %d  |  羽毛 %d" % [
			int(inventory.get("wood", 0)),
			int(inventory.get("stone", 0)),
			int(inventory.get("rabbit_meat", 0)),
			int(inventory.get("chicken_meat", 0)),
			int(inventory.get("fur", 0)),
			int(inventory.get("feather", 0)),
		]


func _on_target_hovered(target_info: Dictionary) -> void:
	var valid: bool = bool(target_info.get("valid", false))
	if _crosshair_dot != null:
		_crosshair_dot.color = CROSSHAIR_HOVER_COLOR if valid else CROSSHAIR_DEFAULT_COLOR
	if _hover_panel == null or _hover_label == null:
		return

	if not valid:
		_hover_panel.visible = false
		_hover_label.text = ""
		return

	var action_text: String = String(target_info.get("action", "交互"))
	var target_name: String = String(target_info.get("name", "目标"))
	var hp: int = int(target_info.get("hp", 0))
	var max_hp: int = int(target_info.get("max_hp", 0))
	_hover_label.text = "[左键] %s %s (%d/%d)" % [action_text, target_name, hp, max_hp]
	_hover_panel.visible = true
	_hover_panel.reset_size()


func _on_toast_requested(message: String, tone: String) -> void:
	_last_toast_text = message
	if _toast_box == null or message.is_empty():
		return

	while _toast_box.get_child_count() >= MAX_ACTIVE_TOASTS:
		var oldest: Node = _toast_box.get_child(0)
		_toast_box.remove_child(oldest)
		oldest.queue_free()

	var toast_panel := PanelContainer.new()
	toast_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.add_theme_stylebox_override("panel", _create_compact_panel_style(Color(0.06, 0.09, 0.12, 0.80)))

	var text_color: Color = Color(0.93, 0.96, 0.98)
	match tone:
		"gain":
			text_color = Color(0.48, 0.96, 0.62)
		"heal":
			text_color = Color(0.46, 0.88, 1.0)
		"warn":
			text_color = Color(1.0, 0.72, 0.34)

	var toast_label := _create_status_label("ToastLabel", message, text_color, 14)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_panel.add_child(toast_label)
	_toast_box.add_child(toast_panel)

	if is_inside_tree():
		var tween: Tween = toast_panel.create_tween()
		tween.tween_interval(1.45)
		tween.tween_property(toast_panel, "modulate:a", 0.0, 0.55)
		tween.tween_callback(toast_panel.queue_free)


func get_safe_zone_label_text() -> String:
	return _safe_zone_label.text if _safe_zone_label != null else ""


func is_showing_safe_zone() -> bool:
	return _is_in_safe_zone


func get_hover_prompt_text() -> String:
	return _hover_label.text if _hover_label != null else ""


func is_hover_prompt_visible() -> bool:
	return _hover_panel.visible if _hover_panel != null else false


func get_last_toast_text() -> String:
	return _last_toast_text


func get_water_slot_text() -> String:
	return _water_slot_label.text if _water_slot_label != null else ""


func get_bread_slot_text() -> String:
	return _bread_slot_label.text if _bread_slot_label != null else ""


func get_resource_summary_text() -> String:
	return _resource_summary_label.text if _resource_summary_label != null else ""
