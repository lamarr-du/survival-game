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
	if DisplayServer.get_name() != "headless":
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
	# 先释放循环环境音，让音频线程在退出前回收播放实例。
	game.queue_free()
	await process_frame
	await create_timer(0.25, true, false, true).timeout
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
			player.rotation.y = PI
			check(player.try_interact() and player.position.y < Land.altitude(p.x, p.y) + 1, "下塔")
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
	check(forest > 190 and veins == 60, "区域资源分布")


func _travel() -> void:
	const R = Land.Regions
	var stats: Node = game.survival_stats
	check(stats.travel_text(Vector2(0, -171), true).contains("严寒"), "雪线预警")
	check(stats.advance_travel(10, R.HOME, true, true) > 1 and stats.exhausted, "冲刺耗尽")
	check(stats.advance_travel(6, R.HOME, true, true) == 1 and stats.stamina >= 35, "喘息恢复")
	var water: float = stats.thirst
	stats.advance_travel(10, R.SAND, false, false)
	check(stats.thirst == water, "夜间热消退")
	stats.advance_travel(10, R.SAND, true, false)
	check(stats.thirst < water - 3 and stats.consume_water(), "高温加速耗水与补水")
	await pose(40, -244, 1.5, 0.04)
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
	stats.sew_coat(true)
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
