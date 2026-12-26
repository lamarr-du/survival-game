extends CanvasLayer
## 极简 HUD 构建器（Slice 1）
## 纯代码动态构建准星、左上角状态信息、动态安全区标识与左下角操作提示。

const Config = preload("res://scripts/core/game_config.gd")

const SAFE_ZONE_IN_TEXT: String = "安全区：保护罩内"
const SAFE_ZONE_OUT_TEXT: String = "野外区域：已离开保护罩"
const SAFE_ZONE_IN_COLOR: Color = Color(0.36, 0.94, 0.50)
const SAFE_ZONE_OUT_COLOR: Color = Color(1.0, 0.64, 0.24)

var _root_control: Control
var _day_label: Label
var _shelter_label: Label
var _shield_label: Label
var _safe_zone_label: Label
var _controls_label: Label
var _is_in_safe_zone: bool = true


func _ready() -> void:
	_build_hud()
	EventBus.safe_zone_changed.connect(_on_safe_zone_changed)


func _build_hud() -> void:
	_root_control = Control.new()
	_root_control.name = "HudRoot"
	_root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.theme = _create_cjk_theme()
	add_child(_root_control)

	_build_crosshair(_root_control)
	_build_top_left_panel(_root_control)
	_build_bottom_left_hint(_root_control)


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

	var dot := ColorRect.new()
	dot.name = "CrosshairDot"
	dot.color = Color(0.98, 0.99, 1.0, 0.95)
	dot.size = Vector2(4.0, 4.0)
	dot.position = Vector2(-2.0, -2.0)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_container.add_child(dot)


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


func _build_bottom_left_hint(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "ControlsHintPanel"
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

	_controls_label = _create_status_label(
		"ControlsHintLabel",
		"WASD 移动 | Space 跳跃 | 鼠标 视角 | Esc 释放鼠标",
		Color(0.86, 0.89, 0.92),
		14
	)
	panel.add_child(_controls_label)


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


func get_safe_zone_label_text() -> String:
	return _safe_zone_label.text if _safe_zone_label != null else ""


func is_showing_safe_zone() -> bool:
	return _is_in_safe_zone
