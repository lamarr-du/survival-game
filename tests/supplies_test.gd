extends SceneTree
## 实际射线、按钮、存读档与狩猎材料回归。使用独立测试档。
var failed := false
var prefix := "user://supplies_%d_" % Time.get_ticks_usec()


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", label)


func click(id: String) -> void:
	var button := current_scene.hud.find_child(id, true, false) as Button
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
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless" and "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://temp/supplies_%s.png" % label)


func _run() -> void:
	set_meta("next_run", {"prefix": prefix, "fallback": false, "data": {}})
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game := current_scene
	var p: CharacterBody3D = game.player
	var stats: Node = game.survival_stats
	var craft: Node = game.crafting_system
	stats.inventory.water = 0
	stats.thirst = 42.0
	stats.emit_all_states()
	check(not stats.consume_water(), "缺水指引")
	p.restore_pose(Vector3(1.6, 0.05, -5.1), 0, -0.43, Vector3.ZERO)
	for i in 5:
		await physics_frame
	await capture("spring")
	check(p.try_interact() and stats.inventory.water == 3, "泉眼装满")
	check(not p.try_interact() and stats.inventory.water == 3, "装水不超上限")
	check(stats.consume_water() and stats.inventory.water == 2 and stats.thirst > 76, "泉水可饮用")
	check(p.try_interact() and stats.inventory.water == 3, "重复补充")
	p.restore_pose(Vector3(0, 0.05, -0.45), -PI / 2, -0.52, Vector3.ZERO)
	stats.debug_grant_test_supplies()
	stats.debug_grant_test_supplies()
	check(not craft.craft_kit("padding"), "未解锁工作台")
	check(craft.try_upgrade_shelter() and craft.try_craft_tool("stone_axe"), "一级工作台")
	for i in 4:
		await physics_frame
	check(p.try_interact() and game.hud.get_active_modal_type() == "workbench", "工作台射线")
	await capture("bench")
	await click("BenchPage1")
	await click("Transfer_rusty_hatchet")
	check(stats.stored_tools.has("rusty_hatchet") and stats.cycle_equipped_tool() == "stone_axe", "寄存后跳过")
	check(not stats.equip_tool("rusty_hatchet") and not craft.toggle_storage("stone_axe"), "防止隔空装备及存空")
	await click("Transfer_rusty_hatchet")
	check(stats.cycle_equipped_tool(-1) == "rusty_hatchet", "取回后反向切换")
	await click("Transfer_rusty_hatchet")
	check(stats.equipped_tool_id == "stone_axe", "寄存手持自动切换")
	game.hud.close_modal()
	stats.add_item("fang", 6)
	stats.add_item("boss_fang", 1)
	check(not craft.craft_kit("spear_tip") and stats.inventory.fang == 6, "未制作木矛")
	check(craft.try_craft_tool("wooden_spear") and craft.try_craft_tool("torch"), "木矛火把")
	check(craft.try_upgrade_shelter() and craft.try_upgrade_shelter(), "扩建")
	check(craft.try_craft_tool("iron_axe") and craft.try_craft_tool("iron_dagger"), "铁制工具")
	game.hud.open_modal("storage")
	await click("Transfer_stone_axe")
	await capture("storage")
	check(stats.stored_tools.size() == 2 and not craft.try_craft_tool("stone_axe"), "共享寄存与防重复制作")
	game.hud.open_modal("workbench")
	await click("BenchPage2")
	await capture("recipes")
	await click("Craft_padding")
	await click("Craft_spear_tip")
	await click("Craft_dagger_edge")
	check(stats.get_item_count("padding") == 10 and stats.inventory.feather == 6, "护垫制作")
	check(not craft.craft_kit("spear_tip") and stats.inventory.fang == 3, "不可重复扣费")
	check(stats.inventory.boss_fang == 0 and stats.get_item_count("dagger_edge") == 40, "牙刃制作")
	game.hud.close_modal()
	p.apply_monster_damage(8, "测试野狗")
	check(stats.health == 94 and stats.get_item_count("padding") == 9, "护垫减伤")
	stats.equip_tool("wooden_spear")
	p.restore_pose(Vector3(0, 0.05, -12.1), 0, deg_to_rad(-28), Vector3.ZERO)
	check(not craft.toggle_storage("stone_axe"), "野外不可取回")
	p._swing_cooldown_timer = 0.0
	p.try_primary_action()
	check(stats.get_item_count("spear_tip") == 20, "空挥不消耗")
	for tool: String in ["wooden_spear", "iron_dagger"]:
		var dog: Node = game.world_builder.spawn_night_monster(1, Vector2(0, -14))
		dog.set_physics_process(false)
		stats.equip_tool(tool)
		await physics_frame
		await physics_frame
		p._swing_cooldown_timer = 0.0
		p.try_primary_action()
		var bonus := 4 if tool == "wooden_spear" else 6
		check(dog.current_health == maxi(0, dog.max_health - stats.get_equipped_tool_config().attack_damage - bonus), "伤害 " + tool)
		if not dog.is_queued_for_deletion():
			dog.free()
		await physics_frame
	check(game.save_run("manual"), "保存")
	game.restart_run(game._read_slot("manual"))
	await scene_changed
	stats = current_scene.survival_stats
	check(stats.stored_tools.size() == 2 and stats.carried_tools().size() == 4, "寄存读档")
	check(stats.get_item_count("spear_tip") == 19 and stats.get_item_count("dagger_edge") == 39 and stats.get_item_count("padding") == 9, "耐用次数读档")
	check(stats.inventory.water == 3 and current_scene.world_builder.has_node("Spring"), "泉眼读档")
	for i in 9:
		current_scene.player.apply_monster_damage(3)
	check(stats.get_item_count("padding") == 0 and stats.health == 85, "护垫耗尽")
	current_scene.player.apply_monster_damage(3)
	check(stats.health == 82, "耗尽恢复基础伤害")
	current_scene.player.restore_pose(Vector3(0, 0.05, 0), 0, 0, Vector3.ZERO)
	check(current_scene.crafting_system.craft_kit("padding"), "护垫可重新制作")
	var old_data: Dictionary = current_scene._read_slot("manual")
	old_data.erase("stored_tools")
	for id: String in ["padding", "spear_tip", "dagger_edge"]:
		old_data.stats.inventory.erase(id)
	current_scene.restart_run(old_data)
	await scene_changed
	stats = current_scene.survival_stats
	check(stats.carried_tools().size() == 6 and stats.active_weapon_kit().is_empty(), "旧档默认全部随身且未装配")
	DirAccess.remove_absolute(prefix + "manual.sav")
	print("Supplies ", "FAILED" if failed else "PASSED")
	quit(1 if failed else 0)
