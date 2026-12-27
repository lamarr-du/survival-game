extends ColorRect
## 仅菜单在 SceneTree 暂停期间接收输入，世界、角色与 HUD 保持冻结。
const P = preload("res://scripts/assets/palette_config.gd")
const Save = preload("res://scripts/core/run_save.gd")
const QUALITY := ["流畅", "标准", "精细"]
const SHADOW_DISTANCE := [0.0, 31.0, 48.0]

var game: Node
var hud: CanvasLayer
var _body: VBoxContainer
var _settings := false
var _quality := 1
var _status: Label
var _confirm := ""


func setup(scene: Node) -> void:
	game = scene
	hud = game.hud
	name = "PauseMenu"
	process_mode = Node.PROCESS_MODE_ALWAYS
	color = P.VEIL
	hide()
	hud.get_node("HudRoot").add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style: StyleBoxFlat = hud._create_panel_style()
	style.bg_color = P.SLATE
	style.set_content_margin_all(24)
	style.border_color = P.LINE
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size.x = 404
	center.add_child(panel)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	panel.add_child(_body)
	if DisplayServer.get_name() != "headless" and not game.save_prefix.is_empty():
		var config := ConfigFile.new()
		if config.load(game.save_prefix + "display.cfg") == OK:
			_quality = clampi(int(config.get_value("display", "quality", 1)), 0, 2)
			_apply_quality()
			if not OS.get_cmdline_args().has("--fullscreen") and not OS.get_cmdline_args().has("--windowed"):
				_set_fullscreen(config.get_value("display", "fullscreen", false))


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if game.player.is_game_over() or game.player.is_victory_open():
		return
	if event.keycode == KEY_ESCAPE:
		if not visible:
			if game.player.is_modal_open() or get_tree().paused:
				return
			show()
			get_tree().paused = true
			EventBus.ui_modal_toggled.emit(true)
			_show_main()
		elif _settings or not _confirm.is_empty():
			_show_main()
		else:
			resume()
	elif visible and not _settings and event.keycode in [KEY_F3, KEY_F5, KEY_F6]:
		_request("save" if event.keycode == KEY_F5 else ("manual" if event.keycode == KEY_F6 else "auto"))
	else:
		return
	get_viewport().set_input_as_handled()


func resume() -> void:
	hide()
	get_tree().paused = false
	EventBus.ui_modal_toggled.emit(false)


func _heading(title: String) -> void:
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var clock: Node = game.day_night_cycle
	_body.add_child(hud._create_status_label("Region", "9527 区    /    第 %d 天    %s" % [
		clock.current_day, clock.get_formatted_clock()], P.GOLD, 14))
	_body.add_child(hud._create_status_label("Title", title, P.TEXT, 25))
	_body.add_child(HSeparator.new())


func _button(id: String, caption: String, callback: Callable, primary := false, enabled := true) -> void:
	var button: Button = hud._create_action_button(caption, P.ACTIVE if primary else P.SECONDARY, enabled)
	button.name = id
	button.custom_minimum_size.y = 40
	button.pressed.connect(callback)
	_body.add_child(button)


func _show_main(message := "") -> void:
	_settings = false
	_confirm = ""
	_heading("游戏已暂停")
	_button("Resume", "继续游戏    Esc", resume, true)
	_button("Save", "手动存档    F5", _request.bind("save"))
	for slot: String in ["manual", "auto"]:
		var title := "读取手动档    F6" if slot == "manual" else "读取自动档    F3"
		var path: String = game.save_prefix + slot + ".sav"
		var data := Save.read(path)
		var backup := data.is_empty()
		if backup:
			data = Save.read(path + ".bak")
		if data.is_empty():
			title += "     ·     无可用存档"
		else:
			var minutes := int((6.0 + data.clock.day_elapsed_hours) * 60.0) % 1440
			title += "     ·     第 %d 天  %02d:%02d" % [data.clock.current_day, int(minutes / 60.0), minutes % 60]
			if backup:
				title += "  备份"
		_button(slot, title, _request.bind(slot), false, not data.is_empty())
	_button("Settings", "游戏设置", _show_settings)
	_status = hud._create_status_label("Status", message if not message.is_empty() else "每 30 秒自动保存，暂停期间时间静止", P.MINT, 14)
	_body.add_child(_status)


func _request(action: String) -> void:
	if action == "save" and not FileAccess.file_exists(game.save_prefix + "manual.sav"):
		_execute(action)
		return
	_confirm = action
	_heading("覆盖手动存档？" if action == "save" else ("读取手动档？" if action == "manual" else "读取自动档？"))
	var hint := "上一次手动存档将转为备份。" if action == "save" else "当前未保存的进度将丢失。"
	_body.add_child(hud._create_status_label("Warning", hint, P.GOLD, 15))
	_button("Confirm", "确认覆盖" if action == "save" else "确认读取", _execute.bind(action), true)
	_button("Back", "取消    Esc", _show_main)


func _execute(action: String) -> void:
	if action == "save":
		_show_main("手动存档已保存" if game.save_run("manual") else "保存失败，请检查磁盘空间")
		return
	var data: Dictionary = game._read_slot(action)
	if data.is_empty():
		_show_main("读取失败，当前进度已保留")
		return
	resume()
	game.restart_run.call_deferred(data)


func _show_settings() -> void:
	_settings = true
	_heading("游戏设置")
	_body.add_child(hud._create_status_label("Graphics", "画质  ·  日光阴影", P.MUTE, 15))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_body.add_child(row)
	for i in QUALITY.size():
		var button: Button = hud._create_action_button(QUALITY[i], P.ACTIVE if i == _quality else P.SECONDARY, true)
		button.name = "Quality%d" % i
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 40
		button.pressed.connect(_select_quality.bind(i))
		row.add_child(button)
	_body.add_child(hud._create_status_label("Detail", ["关闭日光阴影", "显示 31 米内的阴影", "显示 48 米内的阴影"][_quality], P.MINT, 14))
	_button("Fullscreen", "全屏模式      %s" % ("开启" if _fullscreen() else "关闭"), _toggle_fullscreen)
	_button("Back", "返回菜单    Esc", _show_main)
	_status = hud._create_status_label("Status", "更改立即生效并保存在本机", P.MUTE, 14)
	_body.add_child(_status)


func _select_quality(index: int) -> void:
	_quality = index
	_apply_quality()
	_show_settings()
	_save_settings()


func _apply_quality() -> void:
	var sun: DirectionalLight3D = game.world_builder.get_sun_light()
	sun.shadow_enabled = _quality > 0
	if _quality > 0:
		sun.directional_shadow_max_distance = SHADOW_DISTANCE[_quality]


func _fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


func _set_fullscreen(enabled: bool) -> void:
	if enabled != _fullscreen():
		get_window().mode = Window.MODE_FULLSCREEN if enabled else Window.MODE_WINDOWED


func _toggle_fullscreen() -> void:
	_set_fullscreen(not _fullscreen())
	_show_settings()
	_save_settings()


func _save_settings() -> void:
	if game.save_prefix.is_empty() or DisplayServer.get_name() == "headless":
		return
	var config := ConfigFile.new()
	config.set_value("display", "quality", _quality)
	config.set_value("display", "fullscreen", _fullscreen())
	if config.save(game.save_prefix + "display.cfg") != OK:
		_status.text = "设置已生效，但无法保存到本机"
