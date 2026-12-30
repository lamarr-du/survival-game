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
