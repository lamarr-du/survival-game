extends SceneTree
## 可选实机回归。按原速守第七晚，保留默认林木、矿石与三波野狗的真实物理移动。
## godot --path . --fullscreen --script res://tests/night_watch_test.gd
## godot --path . --headless --fixed-fps 60 --script res://tests/night_watch_test.gd

const Config = preload("res://scripts/core/game_config.gd")

var _blocked: int = 0
var _breaches: int = 0
var _repairs: int = 0
var _waves: int = 0
var _last_draw: int = 0
var _frames: Array[float] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var events: Node = root.get_node("EventBus")
	events.beast_tide_wave_started.connect(_on_wave)
	events.shelter_damaged.connect(_on_hit)
	events.shelter_repaired.connect(_on_repair)

	game.survival_stats.debug_grant_test_supplies()
	game.shelter_manager.upgrade_to_level(3, game.player)
	game.player.position = Vector3(0.0, 0.05, 0.9)
	game.player.rotation.y = PI
	game.day_night_cycle.jump_to_day_hour(7, 18.5)
	await create_timer(1.0).timeout
	if DisplayServer.get_name() != "headless":
		RenderingServer.frame_post_draw.connect(_time_frame)
	game.day_night_cycle.advance_to_next_phase()

	# 用配置中的夜晚长度限定等待时间，即使敌人卡住或结算失败也会退出。
	for i in ceili(Config.NIGHT_DURATION_SEC + 2.0):
		if game.hud.is_victory_visible() or game.hud.is_game_over_visible():
			break
		if _breaches >= 2 and _repairs == 0:
			Input.action_press("interact")
		else:
			Input.action_release("interact")
			game.player.rotation.y = PI if _waves == 3 else i * 0.31
		await create_timer(1.0).timeout
	Input.action_release("interact")

	print("第七晚  波次 %d  未破防 %d  头领破防 %d  修补 %d" % [_waves, _blocked, _breaches, _repairs])
	if not _frames.is_empty():
		_frames.sort()
		var p99: float = _frames[int(_frames.size() * 0.99)]
		print("渲染 %s  %d 帧  P99 %.2f ms  最慢 %.2f ms" % [root.size, _frames.size(), p99, _frames.back()])
	if _waves != 3 or _blocked == 0 or _breaches == 0 or _repairs == 0 or not game.hud.is_victory_visible():
		push_error("第七晚回归失败，请检查头领绕行矿石、石屋攻防、屋内修补和天亮结算。")
		quit(1)
		return
	game.day_night_cycle.enter_endless_mode()
	var passed: bool = game.day_night_cycle.is_endless_mode and not game.hud.is_victory_visible()
	if DisplayServer.get_name() != "headless":
		RenderingServer.frame_post_draw.disconnect(_time_frame)
		game.queue_free()
		await process_frame
		await create_timer(0.5, true, false, true).timeout
	quit(0 if passed else 1)


func _on_wave(_day: int, _index: int, _total: int, _boss: bool) -> void:
	_waves += 1


func _on_hit(raw: int, damage: int, _hp: int, _max_hp: int, blocked: bool) -> void:
	if blocked and damage == 0:
		_blocked += 1
	elif raw == Config.NIGHT_MONSTERS[3].shelter_attack and damage == raw - Config.get_shelter_config(3).defense:
		_breaches += 1


func _on_repair(_amount: int, _hp: int, _max_hp: int) -> void:
	_repairs += 1


func _time_frame() -> void:
	var now := Time.get_ticks_usec()
	if _last_draw > 0:
		_frames.append((now - _last_draw) / 1000.0)
	_last_draw = now
