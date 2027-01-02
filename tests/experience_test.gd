extends SceneTree

const Config = preload("res://scripts/core/game_config.gd")
const Land = preload("res://scripts/assets/landscape.gd")
var failed := false
var prefix := "user://experience_%d_" % Time.get_ticks_usec()
var graphics := DisplayServer.get_name() != "headless"


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", message)


func escape() -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_ESCAPE
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func click(id: String) -> void:
	var button := current_scene.pause_menu.find_child(id, true, false) as Button
	if button == null or button.disabled:
		check(false, "按钮不可用 " + id)
		return
	await process_frame
	await process_frame
	for down: bool in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		mouse.position = button.get_global_rect().get_center()
		root.push_input(mouse, true)
	await process_frame


func capture(label: String) -> void:
	if graphics and "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://temp/experience_%s.png" % label)


func _run() -> void:
	set_meta("next_run", {"prefix": prefix, "fallback": false, "data": {}})
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game := current_scene
	var world: Node = game.world_builder
	var clock: Node = game.day_night_cycle
	var trees: Node = world.get_trees_root()
	# 重入同一张地图，验证不会补种已采空点位。
	var low := Vector3(7, Land.altitude(7, -158) + 0.05, -158)
	game.player.restore_pose(low, 0, 0, Vector3.ZERO)
	world.discoveries["tower"] = true
	game.expedition.restore({"bridge": true, "routes": [true, false], "fires": [1, 0]})
	game.survival_stats.coat = true
	game.survival_stats.stamina = 27
	var snapshot: Dictionary = game.RunSave.capture(game)
	snapshot.resources.pop_front()
	game.restart_run(snapshot)
	await scene_changed
	game = current_scene
	world = game.world_builder
	clock = game.day_night_cycle
	trees = world.get_trees_root()
	for tick in 12:
		await physics_frame
	check(game.expedition.flames[0].visible and game.expedition.progress.routes == [true, false]
		and world.get_ground_body().get_node("BridgeGap").disabled, "营火、车道和桥的实体恢复")
	check(world.discoveries.has("tower") and game.survival_stats.coat and game.survival_stats.stamina < 40, "搜寻和旅行状态读档")
	check(game.player.is_on_floor() and game.player.position.distance_to(low) < 0.3, "低地读档后留在原地")
	check(trees.get_child_count() == Config.WORLD_TREE_COUNT - 1, "丘陵读档保留已采集缺口")
	check(trees.get_node_or_null("Pine_01") == null and world.get_day_animals().size() == 32, "读档不恢复旧树")
	var phases := {}
	for animal: Node3D in world.get_day_animals():
		if animal.habitat == Vector2.ZERO:
			phases[snappedf(animal._rig.clock, 0.05)] = true
	check(phases.size() > 4, "读档保留普通动物独立步态相位")
	game.restart_run()
	await scene_changed
	game = current_scene
	world = game.world_builder
	clock = game.day_night_cycle
	trees = world.get_trees_root()
	if graphics:
		game.player.restore_pose(Vector3(44, Land.altitude(44, 12) + 0.2, 12), PI / 2, -0.12, Vector3.ZERO)
		for i in 10:
			await physics_frame
		check(not game.shelter_shield.is_player_in_safe_zone(), "外圈不在保护罩内")
		await capture("forest")
		game.player.restore_pose(Vector3(0, 0.05, 0), 0, 0, Vector3.ZERO)
	for i in 10:
		trees.get_child(0).free()
	clock.advance_real_seconds(61)
	check(trees.get_child_count() == Config.WORLD_TREE_COUNT - 7, "10 点补给")
	clock.advance_real_seconds(60)
	check(trees.get_child_count() == Config.WORLD_TREE_COUNT - 4, "14 点补给")
	game.hud.toggle_chat_history()
	escape()
	check(not paused and not game.player.is_modal_open(), "先关闭频道")
	clock.advance_to_next_phase()
	clock.advance_to_next_phase()
	world._process(8.1)
	for dog: Node in world.get_night_monsters():
		dog.free()
	world._process(8.0)
	check(world.get_night_monsters().size() == 2, "清场后补怪")
	for i in 3:
		world._process(16.0)
	check(world.get_night_monsters().size() == 5, "新手夜上限")
	escape()
	var time: float = clock.day_elapsed_hours
	var hunger: float = game.survival_stats.hunger
	var enemy: Node3D = world.get_night_monsters()[0]
	var pos := enemy.position
	await process_frame
	await process_frame
	check(paused and game.pause_menu.visible and time == clock.day_elapsed_hours and hunger == game.survival_stats.hunger and pos == enemy.position, "暂停")
	await click("Save")
	check(FileAccess.file_exists(prefix + "manual.sav"), "菜单存档")
	await capture("pause")
	await click("Settings")
	await click("Quality0")
	check(not world.get_sun_light().shadow_enabled, "流畅画质")
	await click("Quality2")
	check(world.get_sun_light().directional_shadow_max_distance == 48, "精细画质")
	await capture("settings")
	if graphics:
		var initial: bool = game.pause_menu._fullscreen()
		await click("Fullscreen")
		check(game.pause_menu._fullscreen() != initial, "切换全屏")
		await click("Fullscreen")
		check(game.pause_menu._fullscreen() == initial, "还原窗口")
	escape()
	check(paused and not game.pause_menu._settings, "退出设置")
	escape()
	check(not paused and not game.player.is_modal_open(), "恢复游戏")
	if graphics:
		check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "鼠标恢复")
	clock.advance_to_next_phase()
	check(trees.get_child_count() == Config.WORLD_TREE_COUNT - 1, "清晨补给")
	check(not world._is_night_spawning_active, "天亮停刷")
	escape()
	await click("manual")
	check(paused and game.pause_menu._confirm == "manual", "读档确认")
	click("Confirm")
	await scene_changed
	game = current_scene
	world = game.world_builder
	check(not paused and game.day_night_cycle.current_phase == "night", "菜单读档")
	check(world.get_trees_root().get_child_count() == Config.WORLD_TREE_COUNT - 4, "读档不重复补充")
	check(absf(world._night_elapsed - 64.1) < 0.5, "普通夜进度")
	if graphics:
		check(world.get_sun_light().directional_shadow_max_distance == 48, "画质设置独立保存")
	for dog: Node in world.get_night_monsters():
		dog.free()
	world._process(16)
	check(world.get_night_monsters().size() == 2, "读档继续补怪")
	game.day_night_cycle.advance_to_next_phase()
	for dog: Node in world.get_night_monsters():
		dog.free()
	game.day_night_cycle.jump_to_day_hour(5, 19.0)
	world._process(14.0)
	world._process(2.1)
	world._process(16.0)
	check(world.get_night_monsters().size() == 7, "第五晚上限")
	for suffix: String in ["manual.sav", "display.cfg"]:
		if FileAccess.file_exists(prefix + suffix):
			DirAccess.remove_absolute(prefix + suffix)
	print("Experience ", "FAILED" if failed else "PASSED")
	quit(1 if failed else 0)
