extends SceneTree
## 分阶段探索回归。图形模式使用独立场景，不读取真实游戏存档。
const Land = preload("res://scripts/assets/landscape.gd")
const River = preload("res://scripts/world/river.gd")
var game: Node
var player: CharacterBody3D
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", label)


func pose(x: float, z: float, yaw := 0.0, pitch := -0.14) -> void:
	player.restore_pose(Vector3(x, Land.altitude(x, z) + 0.09, z), yaw, pitch, Vector3.ZERO)
	for i in 12:
		await physics_frame


func capture(label: String) -> void:
	if DisplayServer.get_name() != "headless" and "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://temp/wilds_%s.png" % label)


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	player = game.player
	await _water()
	await _sites()
	await _regions()
	await _travel()
	if "--trek" in OS.get_cmdline_user_args():
		await _trek()
	await _journey()
	# 先释放循环环境音，让音频线程在退出前回收播放实例。
	game.queue_free()
	await process_frame
	if DisplayServer.get_name() != "headless":
		# 固定帧率下模拟秒与声卡时钟不同，按真实时间等待混音线程退出。
		var deadline := Time.get_ticks_msec() + 600
		while Time.get_ticks_msec() < deadline:
			await process_frame
	print("Exploration ", "FAILED" if failed else "PASSED")
	quit(1 if failed else 0)


func _water() -> void:
	for z: float in [0.0, River.FORD]:
		for side: int in [-1, 1]:
			await pose(River.X + 11 * side, z, side * PI / 2)
			if side == 1:
				await capture("bridge" if z == 0 else "ford")
			Input.action_press("move_forward")
			var wet_ticks := 0
			for i in 380:
				await physics_frame
				if River.wading(player.position):
					wet_ticks += 1
				if (player.position.x - River.X) * side < -10:
					break
			Input.action_release("move_forward")
			check((player.position.x - River.X) * side < -10, "两岸通行 %s" % player.position)
			check(wet_ticks == 0 if z == 0 else wet_ticks > 90, "涉水 %s %d" % [z, wet_ticks])
	await pose(-49, -14, PI / 2)
	Input.action_press("move_forward")
	for i in 145:
		await physics_frame
	Input.action_release("move_forward")
	check(player.position.x > -57 and player.position.x < -54, "深水阻挡")
	await pose(-53, -48, 0.38)
	await capture("falls")
	await pose(-36, 50, PI / 2)
	await capture("lake")
	await pose(-71, 0)
	var dog: Node = game.world_builder.spawn_night_monster(1, Vector2(-48, -7))
	for i in 630:
		await physics_frame
		if dog.position.x < -68:
			break
	check(dog.position.x < -68, "野狗过桥 %s" % dog.position)
	dog.queue_free()


func _sites() -> void:
	var world: Node = game.world_builder
	for id: String in Land.Sites.SITES:
		var p: Vector2 = Land.Sites.SITES[id][0]
		await pose(p.x, p.y + 7, 0, 0.25 if id == "tower" else -0.06)
		await capture(id)
		await pose(p.x, p.y + 3.9, 0, -0.10 if id == "tower" else -0.53)
		if id == "tower":
			check(player.try_interact(), "登塔")
			await physics_frame
			check(player.position.y > Land.altitude(p.x, p.y) + 6, "站上塔顶")
		var stats: Node = game.survival_stats
		var goods: Dictionary = Land.Sites.SITES[id][2]
		var item: String = goods.keys()[0]
		var before: int = stats.get_item_count(item)
		check(player.try_interact() and world.discoveries.has(id), "搜寻 " + id)
		check(player.try_interact() and stats.get_item_count(item) == before + goods[item], "不可重复领取 " + id)
		check(game.chat_channel.has_message_containing(Land.Sites.SITES[id][3]), "频道线索 " + id)
		if id == "tower":
			Input.action_press("move_forward")
			for _step in 36:
				await physics_frame
			Input.action_release("move_forward")
			check(player.position.y > Land.altitude(p.x, p.y) + 6, "塔顶护栏防坠落")
			player.restore_pose(Vector3(p.x, Land.altitude(p.x, p.y) + 7.04, p.y + 1.1), PI, -0.42, Vector3.ZERO)
			await physics_frame
			check(player.try_interact() and player.position.y < Land.altitude(p.x, p.y) + 1, "下塔")
			check(is_equal_approx(absf(player.rotation.y), PI), "下塔背离木梯朝向")
		if id == "hut":
			player._process(0.016)
			check(game.hud._home_label.text.contains("最近走木桥"), "西岸渡口提示")
	var data: Dictionary = game.RunSave.capture(game)
	check(data.discoveries.size() == 3, "保存已搜寻地点")


func _regions() -> void:
	const R = Land.Regions
	var areas := {
		"snow": [0, -230, 0, R.SNOW], "pine": [-246, 0, PI / 2, R.WOODS],
		"reed": [-158, 240, PI, R.MARSH], "dune": [170, 245, PI, R.SAND],
		"steppe": [236, 0, -PI / 2, R.FIELD],
	}
	for label: String in areas:
		var a: Array = areas[label]
		await pose(a[0], a[1], a[2], 0.10 if label == "snow" else -0.12)
		check(R.region(Vector2(a[0], a[1])) == a[3], "区域 " + label)
		check(player.is_on_floor() and absf(player.position.y - Land.altitude(a[0], a[1])) < 0.24, "地表 " + label + str(player.position))
		await capture(label)
	check(Land.road_distance(Vector2(5.4, -184)) < 0.8 and Land.road_distance(Vector2(116.1, 188)) < 0.8, "内外圈驿道衔接")
	check(Land.road_distance(Vector2(-132, 3)) < 0.8 and Land.road_distance(Vector2(96, 4)) < 0.8, "东西林道衔接")
	check(Land.road_distance(Vector2(-258, 400)) >= 6.0, "清理西南对称无终点死路")
	await pose(189, 0, -PI / 2)
	Input.action_press("move_forward")
	for i in 90:
		await physics_frame
		check(player.is_on_floor(), "跨越地块接缝")
	Input.action_release("move_forward")
	check(player.position.x > 195, "通过地块接缝")
	var forest := 0
	var veins := 0
	for tree: Node3D in game.world_builder.get_trees_root().get_children():
		if R.region(Vector2(tree.position.x, tree.position.z)) == R.WOODS:
			forest += 1
	for ore: Node3D in game.world_builder.get_iron_ores_root().get_children():
		if R.region(Vector2(ore.position.x, ore.position.z)) in [R.SNOW, R.SAND]:
			veins += 1
	print("Western trees ", forest, " remote veins ", veins)
	check(forest > 190 and veins == 140, "区域资源分布")


func _travel() -> void:
	const R = Land.Regions
	var stats: Node = game.survival_stats
	check(InputMap.has_action("sprint") and InputMap.has_action("sew_coat"), "冲刺与制衣 InputMap")
	check(stats.travel_text(Vector2(0, -171), true).contains("严寒"), "雪线预警")
	check(stats.advance_travel(10, R.HOME, true, true) > 1 and stats.exhausted, "冲刺耗尽")
	check(stats.advance_travel(6, R.HOME, true, true) == 1 and stats.stamina >= 35, "喘息恢复")
	var water: float = stats.thirst
	stats.advance_travel(10, R.SAND, false, false)
	check(stats.thirst == water, "夜间热消退")
	stats.advance_travel(10, R.SAND, true, false)
	check(stats.thirst < water - 3 and stats.consume_water(), "高温加速耗水与补水")
	await pose(40, -244, 1.5, 0.04)
	game.hud.open_modal("chat_history")
	var cold_before_modal: float = stats.cold
	for _m in 20:
		await physics_frame
	check(is_equal_approx(stats.cold, cold_before_modal), "模态面板期间冻结环境失温")
	game.hud.close_modal()
	stats.advance_travel(43, R.SNOW, true, false)
	await capture("cold")
	var hp: float = stats.health
	for i in 10:
		stats.advance_travel(1, R.SNOW, true, false)
	check(stats.health < hp and stats.cold == 100, "低温伤害")
	stats.equipped_tool_id = "torch"
	stats.advance_travel(18, R.SNOW, true, false)
	check(stats.cold == 0, "火把复温")
	stats.equipped_tool_id = Land.Config.DEFAULT_EQUIPPED_TOOL
	stats.add_item("fur", 2)
	stats.sew_coat(false)
	check(not stats.coat, "必须回屋制衣")
	game.shelter_manager.build_shelter(1)
	await pose(0, 0)
	check(game.crafting_system.craft_coat() and stats.coat, "工作台缝制保暖衣")
	check(game.hud._kit_label.visible and game.hud._kit_label.text.contains("保暖衣"), "HUD 显示保暖衣状态")
	stats.advance_travel(60, R.SNOW, true, false)
	check(stats.coat and stats.cold == 0, "保暖衣")
	var count := 0
	for animal: Node3D in game.world_builder.get_day_animals():
		if animal.habitat != Vector2.ZERO:
			count += 1
			var pos := Vector2(animal.position.x, animal.position.z)
			check(pos.distance_to(animal.habitat) <= 16.1, "动物栖息地")
			check(R.region(pos) == (R.SNOW if animal.animal_level == 1 else R.SAND), "动物区域")
	check(count == 8, "区域动物数量")


func _journey() -> void:
	var trip: Node = game.expedition
	var stats: Node = game.survival_stats
	var clock: Node = game.day_night_cycle
	await pose(-52.1, 17.7, 0, -0.16)
	check(player.try_interact() and not trip.progress.bridge, "材料不足不能修桥")
	stats.add_item("wood", 30)
	stats.add_item("iron_ore", 8)
	check(player.try_interact() and trip.progress.bridge and stats.get_item_count("wood") == 24, "修桥扣料")
	await pose(-49, 17, PI / 2)
	await capture("south_bridge")
	Input.action_press("move_forward")
	for i in 280:
		await physics_frame
	Input.action_release("move_forward")
	check(player.position.x < -69, "走过南桥 " + str(player.position))
	player._process(0.016)
	check(game.hud._home_label.text.contains("最近走南桥"), "南桥修通后更新西岸渡口提示")
	for i in 2:
		var p: Vector2 = Land.Regions.POSTS[i]
		for offset: Vector2 in [Vector2(-2,-4), Vector2(3.9,1.9), Vector2(4.8,2.4)]:
			check(absf(Land.altitude(p.x + offset.x, p.y + offset.y) - trip.posts[i].position.y) < 0.015, "驿站地基")
		await pose(p.x, p.y + 8.5)
		await capture("outpost%d" % i)
		await pose(p.x + 3.9, p.y + 4.3, 0, -0.3)
		check(player.try_interact() and trip.progress.routes[i], "修车道 %d" % i)
		var before: float = clock.day_elapsed_hours
		check(player.try_interact() and player.position.length() < 14, "搭车回屋")
		check(is_equal_approx(clock.day_elapsed_hours - before, 0.8), "车程扣时")
		var depot: Vector2 = Land.Regions.DEPOTS[i]
		await pose(depot.x, depot.y + 2.5, 0, -0.3)
		check(player.try_interact() and player.position.length() > 380, "搭车出发")
		await physics_frame
		await pose(p.x, p.y + 4.2, 0, -0.5)
		check(player.try_interact() and trip.flames[i].visible, "营火点燃")
	var fur: int = stats.get_item_count("fur")
	var hp: float = stats.health
	clock.jump_to_day_hour(1, 20.0)
	for tick in 14:
		await physics_frame
	check(player.camp_warmth and stats.health == hp, "营火防夜雾")
	await capture("camp")
	trip._ride(player, 1, false)
	check(player.position.length() > 380, "不能乘车跳过夜间")
	clock.advance_to_next_phase()
	check(stats.get_item_count("fur") == fur + 2 and not trip.flames[1].visible, "日出结算")
	clock.jump_to_day_hour(4, 19.1)
	var cabin: Node = game.shelter_manager
	var durability: int = cabin.current_durability
	var dog: Node = game.world_builder.spawn_night_monster(2, Vector2(0, 2.3))
	dog._attack_timer = 0
	for i in 40:
		await physics_frame
	check(cabin.current_durability < durability and stats.health < hp, "远野夜雾和离家攻屋")
	for existing: Node in game.world_builder.get_night_monsters():
		existing.free()
	# 验证方案 B：第 5 晚满耐久 Lv2 坚固的小木屋在玩家远征营火过夜时能承受整晚夜损撑到天亮
	cabin.build_shelter(2)
	clock.jump_to_day_hour(5, 18.2)
	var post_sand: Vector2 = Land.Regions.POSTS[1]
	await pose(post_sand.x, post_sand.y + 4.2, 0, -0.5)
	stats.add_item("wood", 3)
	stats.debug_refill_all()
	check(trip.estimate_overnight_shelter_loss() >= 320 and trip.estimate_overnight_shelter_loss() <= 390, "第 5 晚离家预计夜损计算")
	check(trip._light(player, 1) and trip.flames[1].visible, "第 5 晚营火点燃")
	clock.jump_to_day_hour(5, 19.0)
	for _tick in 7260:
		await physics_frame
		if clock.current_day == 6:
			break
	check(not player.is_game_over() and clock.current_day == 6, "满血 Lv2 木屋第 5 晚离家过夜不失守")
	check(cabin.current_durability >= 90 and cabin.current_durability <= 220, "第 5 晚离家过夜剩余耐久 %d" % cabin.current_durability)
	clock.jump_to_day_hour(7, 18.1)
	trip._light(player, 1)
	check(not trip.flames[1].visible, "兽潮夜不能躲在营地")
	trip._ride(player, 1, false)
	check(player.position.length() < 14 and clock.current_phase == "dusk", "黄昏乘车回防")


# --trek 额外实走两条外圈小径，按物理帧计时。--capture 保存途中视角。
func _trek() -> void:
	for north in [true, false]:
		var route: Array[Vector2] = []
		for d in range(188, 394, 4):
			var x := 19 * sin((192.0 - d) / 28) if north else d * 0.68 + 15 * sin(d / 35.0)
			route.append(Vector2(x, -d if north else d))
		await pose(route[0].x, route[0].y)
		var start := Engine.get_physics_frames()
		var air := 0
		Input.action_press("move_forward")
		for dest in route:
			for tick in 145:
				var diff := dest - Vector2(player.position.x, player.position.z)
				if diff.length() < 0.4:
					break
				player.rotation.y = atan2(-diff.x, -diff.y)
				await physics_frame
				if not player.is_on_floor():
					air += 1
				if tick == 144:
					check(false, "驿道阻挡 %s %s" % [dest, player.position])
					Input.action_release("move_forward")
					return
			if absf(dest.y) == 376:
				await capture("snow_trail" if north else "sand_trail")
		Input.action_release("move_forward")
		print("Trek north=", north, " seconds=", (Engine.get_physics_frames() - start) / 60.0, " airborne=", air)
		check(air < 8, "驿道贴地")
	game.day_night_cycle.jump_to_day_hour(1, 8.0)
