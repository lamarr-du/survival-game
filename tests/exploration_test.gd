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
