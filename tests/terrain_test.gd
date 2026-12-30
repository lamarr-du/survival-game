extends SceneTree
## 用角色物理实走完整环线。图形运行加 -- --capture 在 temp 下记录视线。
const Land = preload("res://scripts/assets/landscape.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Config = preload("res://scripts/core/game_config.gd")

var player: CharacterBody3D
var failed := false
var airborne := 0
var frames: Array[float] = []
var last_draw := 0
var graphics := DisplayServer.get_name() != "headless"


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", message)


func _frame() -> void:
	var now := Time.get_ticks_usec()
	if last_draw > 0:
		frames.append((now - last_draw) / 1000.0)
	last_draw = now


func _capture(label: String, yaw: float, pitch: float) -> void:
	if not graphics or "--capture" not in OS.get_cmdline_user_args():
		return
	var head := player.get_node("HeadPivot") as Node3D
	var old_pitch := head.rotation.x
	var old_yaw := player.rotation.y
	player.rotation.y = yaw
	head.rotation.x = pitch
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://temp/hills_%s.png" % label)
	player.rotation.y = old_yaw
	head.rotation.x = old_pitch
	last_draw = 0


func _walk(route: Array) -> void:
	Input.action_press("move_forward")
	for target: Vector2 in route:
		for tick in 420:
			var diff := target - Vector2(player.position.x, player.position.z)
			if diff.length() < 0.48:
				break
			player.rotation.y = atan2(-diff.x, -diff.y)
			await physics_frame
			if not player.is_on_floor():
				airborne += 1
			if tick == 419:
				check(false, "无法步行至 %s，停在 %s" % [target, player.position])
				Input.action_release("move_forward")
				return
		if target == Terrain.FORK:
			if current_scene.day_night_cycle.current_phase == "dusk":
				await _capture("return", PI, -0.06)
			else:
				await _capture("fork", 0, 0.04)
		if target == Terrain.LOOKOUT:
			await _capture("home", PI, -0.32)
			await _capture("crest", 0, -0.08)
		if target == Terrain.SADDLE:
			await _capture("basin", -0.54, -0.36)
		if target == Vector2(50, -76):
			await _capture("valley", 2.7, -0.12)
	Input.action_release("move_forward")


func _step_test() -> void:
	var obstacle := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2, 0.24, 1)
	var col := CollisionShape3D.new()
	col.shape = shape
	obstacle.add_child(col)
	obstacle.position = Vector3(0, 0.12, -5)
	current_scene.add_child(obstacle)
	player.restore_pose(Vector3(0, 0.02, -3), 0, 0, Vector3.ZERO)
	for i in 6:
		await physics_frame
	Input.action_press("move_forward")
	for i in 28:
		await physics_frame
	Input.action_release("move_forward")
	check(player.position.z < -4.6 and player.position.y >= 0.23, "自动跨步 %s" % player.position)
	obstacle.queue_free()


func _run() -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	player = game.player
	for tick in 12:
		await physics_frame
	var world: Node = game.world_builder
	for group: Node in [world.get_trees_root(), world.get_rocks_root(), world.get_iron_ores_root()]:
		for item: Node3D in group.get_children():
			var p := Vector2(item.position.x, item.position.z)
			check(Land.road_distance(p) >= 2.6, "采集点压路 %s" % p)
			check(absf(item.position.y - Land.altitude(p.x, p.y)) < 0.01, "采集点离地 %s" % p)
	for point: Vector2 in [Vector2(-9.25, -54.6), Vector2(0.3, -86.4), Vector2(13.7, -133.5), Vector2(53, -90)]:
		var top := Vector3(point.x, 50, point.y)
		var ray := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 70, 1)
		var surface := player.get_world_3d().direct_space_state.intersect_ray(ray)
		check(not surface.is_empty() and absf(surface.position.y - Land.altitude(point.x, point.y)) < 0.015,
			"山坡碰撞与网格高度一致 %s" % point)
	var summit := Terrain.LOOKOUT
	var eye := Vector3(summit.x, Land.altitude(summit.x, summit.y) + Config.PLAYER_EYE_HEIGHT, summit.y)
	var space := player.get_world_3d().direct_space_state
	var view := PhysicsRayQueryParameters3D.create(eye, Vector3(0, 2.1, -2.0), 1)
	var hit := space.intersect_ray(view)
	check(hit.is_empty(), "屋顶视线被遮挡 %s" % hit)
	check(eye.y > 25 and Land.altitude(53, -90) < 6, "山脊与谷底形成高差")
	print("Lookout ", eye, " valley ", Land.altitude(53, -90))
	if graphics:
		RenderingServer.frame_post_draw.connect(_frame)
		print("Display ", root.size, " vsync ", DisplayServer.window_get_vsync_mode(), " cap ", Engine.max_fps)
	var start := Engine.get_physics_frames()
	await _walk(Terrain.TRAIL + Terrain.CLIMB.slice(1))
	var top := Engine.get_physics_frames()
	if graphics:
		# 从下午自然走入黄昏，保留足够时间沿山谷返程。
		game.day_night_cycle.jump_to_day_hour(1, 16.5)
	var back := Terrain.VALLEY.duplicate()
	back.reverse()
	await _walk(back + [Vector2(0, -14), Vector2(0, -5), Vector2.ZERO])
	print("Route %.1f + %.1f s, airborne %d" % [(top - start) / 60.0, (Engine.get_physics_frames() - top) / 60.0, airborne])
	check(airborne < 10, "上下坡反复离地")
	check(player.position.length() < 1.0, "回到木屋")
	if graphics:
		check(game.day_night_cycle.current_phase == "dusk", "黄昏回屋")
	if not graphics and not failed:
		var reverse := Terrain.CLIMB.duplicate()
		reverse.reverse()
		await _walk(Terrain.TRAIL + Terrain.VALLEY.slice(1) + reverse.slice(1))
		check(airborne < 10, "反向爬坡离地")
	if not frames.is_empty():
		frames.sort()
		print("Render %s frames P50 %.2f P99 %.2f max %.2f ms" % [frames.size(), frames[frames.size() / 2], frames[int(frames.size() * 0.99)], frames.back()])
		RenderingServer.frame_post_draw.disconnect(_frame)
	await _step_test()
	# 谷底在旧的固定跌落阈值以下，合法落点可恢复，真正跌穿会退回。
	var low := Vector3(7, Land.altitude(7, -158) + 0.05, -158)
	player.restore_pose(low, 0, 0, Vector3.ZERO)
	for tick in 16:
		await physics_frame
	check(player.is_on_floor() and player.position.y < -3, "低地正常落脚")
	player.position.y -= 3
	await physics_frame
	check(player.position.distance_to(low) < 0.3, "跌穿回到低地")
	var path := "user://hills_test_%d.sav" % Time.get_ticks_usec()
	var save: Dictionary = game.RunSave.capture(game)
	check(game.RunSave.write(path, save), "保存谷底进度")
	var data: Dictionary = game.RunSave.read(path)
	DirAccess.remove_absolute(path)
	check(not data.is_empty() and data.position.distance_to(low) < 0.3, "低地位置读档")
	var dog: Node = world.spawn_night_monster(1, Vector2(0, -64))
	var hp: int = game.survival_stats.health
	player.restore_pose(dog.position + Vector3.UP * 3, 0, 0, Vector3.ZERO)
	dog._attack_timer = 0.0
	dog._process_chase_player(0.016, player)
	check(game.survival_stats.health == hp, "高度差阻止隔层咬伤")
	player.restore_pose(Vector3(0, Land.altitude(0, -77) + 0.05, -77), 0, 0, Vector3.ZERO)
	for i in 360:
		await physics_frame
		if game.survival_stats.health < hp:
			break
	check(game.survival_stats.health < hp, "野狗能沿坡追击并近身攻击")
	if graphics:
		game.queue_free()
		await process_frame
		await create_timer(0.5, true, false, true).timeout
	print("Terrain ", "FAILED" if failed else "PASSED")
	quit(1 if failed else 0)
