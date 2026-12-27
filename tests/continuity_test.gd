extends SceneTree
## 使用唯一临时档，支持无头和图形运行。
const Config = preload("res://scripts/core/game_config.gd")
var failed := false
var prefix := "user://test_%d_" % Time.get_ticks_usec()


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", label)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	current_scene._input(event)


func _run() -> void:
	set_meta("next_run", {"prefix": prefix, "fallback": false, "data": {}})
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game := current_scene
	var p: CharacterBody3D = game.player
	var landscape: Script = load("res://scripts/assets/landscape.gd")
	for i in 8:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, PI * i / 4.0)
		p.position = dir * ((Config.FOREST_LIMIT - 1.5) / maxf(absf(dir.x), absf(dir.z)))
		p.position.y = landscape.altitude(p.position.x, p.position.z) + 0.15
		p.look_at(p.position + dir)
		p.velocity = Vector3.ZERO
		Input.action_press("move_forward")
		for frame in 40:
			await physics_frame
			if frame == 10:
				Input.action_press("jump")
			if frame == 12:
				Input.action_release("jump")
		Input.action_release("move_forward")
		var edge := maxf(absf(p.position.x), absf(p.position.z))
		check(edge > Config.FOREST_LIMIT - 0.6 and edge < Config.FOREST_LIMIT and p.position.y > 0, "边界 %d" % i)
		if i == 0 and "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://temp/continuity_ridge.png")
	p.position = Vector3(0, -100, 45)
	p.velocity = Vector3.DOWN * 90
	await physics_frame
	check(p.position.y > -1 and p.velocity.y > -2, "越界回退")
	var stats: Node = game.survival_stats
	stats.debug_grant_test_supplies()
	var wood: int = stats.get_item_count("wood")
	var cabin: Node = game.shelter_manager
	p.restore_pose(Vector3(-2.2, 0.05, -0.35), -PI / 2, -0.25, Vector3.ZERO)
	await physics_frame
	await physics_frame
	check(p.get_interact_ray().get_collider() == cabin.get_station_node("upgrade"), "从外墙对准升级牌")
	check(not p.try_interact() and not p.is_modal_open(), "屋外无法打开面板")
	check(not game.crafting_system.try_upgrade_shelter() and stats.get_item_count("wood") == wood and p.position.x < -2, "屋外拒绝且不扣材料")
	p.restore_pose(Vector3(0, 0.05, -0.35), PI / 2, -0.18, Vector3.ZERO)
	await physics_frame
	await physics_frame
	check(p.try_interact() and p.is_modal_open(), "屋内升级牌")
	check(game.crafting_system.try_upgrade_shelter(), "屋内升级")
	cabin.get_station_node("door").restore_door(true)
	cabin.current_durability = 177
	stats.unlock_tool("stone_axe", true)
	stats.hunger = 55.0
	var world: Node = game.world_builder
	var trees: Node = world.get_trees_root()
	trees.get_child(0).free()
	trees.get_child(0).current_durability = 7
	game.day_night_cycle.jump_to_day_hour(7, 19.5)
	world.advance_beast_tide_seconds(25.0)
	var count := trees.get_child_count()
	var enemies: Array = world.get_night_monsters()
	enemies[0].current_health = 9
	var n := enemies.size()
	var remaining: float = world._tide_break_timer
	var alive: int = game.chat_channel.alive_survivors
	check(remaining > 0, "休整期")
	_key(KEY_F5)
	check(FileAccess.file_exists(prefix + "manual.sav"), "手动存档")
	game._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(FileAccess.file_exists(prefix + "auto.sav"), "退出自动存档")
	_key(KEY_F6)
	await scene_changed
	game = current_scene
	world = game.world_builder
	cabin = game.shelter_manager
	check(cabin.current_level == 1 and cabin.current_durability == 177 and cabin.get_station_node("door").is_door_open, "屋况")
	check(game.survival_stats.equipped_tool_id == "stone_axe" and absf(game.survival_stats.hunger - 55) < 0.1 and game.survival_stats.get_item_count("wood") == wood - 8, "背包和生理")
	check(game.day_night_cycle.current_day == 7 and not game.shelter_shield.is_shield_active and game.chat_channel.alive_survivors == alive, "时间护罩和区域人数")
	check(world.get_trees_root().get_child_count() == count and world.get_trees_root().get_child(0).current_durability == 7, "资源")
	check(world.get_night_monsters().size() == n and world.get_night_monsters()[0].current_health == 9, "敌人")
	check(world._tide_in_break and absf(world._tide_break_timer - remaining) < 0.1, "兽潮计时")
	check(game.save_run("manual"), "第二次存档")
	var file := FileAccess.open(prefix + "manual.sav", FileAccess.WRITE)
	file.store_string("broken")
	file.close()
	_key(KEY_F6)
	await scene_changed
	check(current_scene.day_night_cycle.current_day == 7 and current_scene._fallback, "损坏回退")
	current_scene.restart_run()
	await scene_changed
	check(current_scene.day_night_cycle.current_day == 1 and current_scene.shelter_manager.current_level == 0, "重新开始")
	_key(KEY_F3)
	await scene_changed
	check(current_scene.day_night_cycle.current_day == 7, "自动读档")
	current_scene.day_night_cycle.advance_to_next_phase()
	check(current_scene.player.is_victory_open(), "第七晚结算")
	_key(KEY_F5)
	_key(KEY_F6)
	await scene_changed
	check(current_scene.player.is_victory_open(), "结算恢复")
	current_scene.day_night_cycle.enter_endless_mode()
	current_scene._process(31.0)
	_key(KEY_F3)
	await scene_changed
	check(current_scene.day_night_cycle.is_endless_mode and current_scene.hud.is_showing_endless_mode(), "定时保存无尽模式")
	current_scene.survival_stats.apply_damage(200.0)
	check(not current_scene.save_run("auto"), "死亡不覆盖进度")
	for suffix: String in ["manual.sav", "manual.sav.bak", "auto.sav", "auto.sav.bak"]:
		if FileAccess.file_exists(prefix + suffix):
			DirAccess.remove_absolute(prefix + suffix)
	print("Continuity ", "FAILED" if failed else "PASSED")
	quit(1 if failed else 0)
