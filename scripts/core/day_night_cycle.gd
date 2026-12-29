class_name DayNightCycle
extends Node
## 昼夜时间推进与低开销光照雾效渐变系统（Slice 4）
## 严格适配 gl_compatibility：仅插值太阳/月光方向光、ProceduralSkyMaterial 与普通深度雾（Environment.FOG_MODE_DEPTH），
## 严禁开启 Volumetric Fog、SDFGI、SSAO 或新增带阴影动态光源。

const P = preload("res://scripts/assets/palette_config.gd")
const Config = preload("res://scripts/core/game_config.gd")

var current_day: int = Config.INITIAL_DAY
## 当天自 06:00 起累计经过的游戏小时数，范围 [0.0, 24.0)：
## [0, 12) = 白天 06:00-18:00；[12, 13) = 黄昏 18:00-19:00；[13, 24) = 夜晚 19:00-次日06:00
var day_elapsed_hours: float = 0.0
var current_phase: String = "day"
var is_paused: bool = false
var is_endless_mode: bool = false
var has_won_main_goal: bool = false

var _world_environment: WorldEnvironment
var _sun_light: DirectionalLight3D
var _last_emitted_minute_stamp: int = -1
var _is_game_over: bool = false
var _is_victory_paused: bool = false


func setup(world_env: WorldEnvironment, sun_light: DirectionalLight3D) -> void:
	_world_environment = world_env
	_sun_light = sun_light
	_apply_atmosphere_for_current_time()


func _ready() -> void:
	add_to_group("day_night_cycle")
	if not EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.connect(_on_game_over_triggered)


func _exit_tree() -> void:
	if EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.disconnect(_on_game_over_triggered)


func _on_game_over_triggered(_reason: String) -> void:
	_is_game_over = true
	is_paused = true


func sync_initial_state() -> void:
	_apply_atmosphere_for_current_time()
	_emit_time_update(true)


func _process(delta: float) -> void:
	if is_paused:
		return
	advance_real_seconds(delta)


## 按现实秒数推进游戏时间（同时支持实时运行与无头测试精确推进）
func advance_real_seconds(real_seconds: float) -> void:
	if real_seconds <= 0.0 or is_paused:
		return

	var remaining: float = real_seconds
	var safety_iters: int = 0
	while remaining > 0.0001 and safety_iters < 32 and not is_paused:
		safety_iters += 1
		var seg_end_elapsed: float = 12.0
		var hours_per_sec: float = 12.0 / Config.DAY_DURATION_SEC
		if day_elapsed_hours >= 13.0:
			seg_end_elapsed = 24.0
			hours_per_sec = 11.0 / Config.NIGHT_DURATION_SEC
		elif day_elapsed_hours >= 12.0:
			seg_end_elapsed = 13.0
			hours_per_sec = 1.0 / Config.DUSK_DURATION_SEC

		var hours_to_boundary: float = seg_end_elapsed - day_elapsed_hours
		var sec_to_boundary: float = hours_to_boundary / hours_per_sec
		if remaining >= sec_to_boundary:
			remaining -= sec_to_boundary
			day_elapsed_hours = seg_end_elapsed
			_handle_boundary_transition()
		else:
			day_elapsed_hours += remaining * hours_per_sec
			remaining = 0.0

	_apply_atmosphere_for_current_time()
	_emit_time_update(false)


func _handle_boundary_transition() -> void:
	if day_elapsed_hours >= 24.0 - 0.0001:
		day_elapsed_hours = 0.0
		current_day += 1
		current_phase = "day"
		EventBus.day_started.emit(current_day)
		EventBus.phase_changed.emit(current_day, "day")
		if _check_and_trigger_main_victory():
			return
		EventBus.toast_requested.emit("第 %d 天清晨到来，暗雾逐渐散去" % current_day, "info")
	elif day_elapsed_hours >= 13.0 - 0.0001 and current_phase != "night":
		day_elapsed_hours = 13.0
		current_phase = "night"
		EventBus.phase_changed.emit(current_day, "night")
		if Config.is_beast_tide_day(current_day, is_endless_mode):
			EventBus.toast_requested.emit("第 %d 晚迷雾兽潮爆发！守住庇护所直至天亮！" % current_day, "danger")
		else:
			EventBus.toast_requested.emit("第 %d 晚已降临，暗雾中有野怪靠近…" % current_day, "warn")
	elif day_elapsed_hours >= 12.0 - 0.0001 and current_phase == "day":
		day_elapsed_hours = 12.0
		current_phase = "dusk"
		EventBus.phase_changed.emit(current_day, "dusk")
		EventBus.toast_requested.emit("夜幕降临，请尽快返回庇护所", "warn")


## 调试键 T：快进到下一时段（白天 -> 黄昏 18:00 -> 夜晚 19:00 -> 次日清晨 06:00）
func advance_to_next_phase() -> void:
	if is_paused:
		return
	match current_phase:
		"day":
			day_elapsed_hours = 12.0
			current_phase = "dusk"
			_apply_atmosphere_for_current_time()
			EventBus.phase_changed.emit(current_day, "dusk")
			EventBus.toast_requested.emit("夜幕降临，请尽快返回庇护所", "warn")
		"dusk":
			day_elapsed_hours = 13.0
			current_phase = "night"
			_apply_atmosphere_for_current_time()
			EventBus.phase_changed.emit(current_day, "night")
			if Config.is_beast_tide_day(current_day, is_endless_mode):
				EventBus.toast_requested.emit("第 %d 晚迷雾兽潮爆发！守住庇护所直至天亮！" % current_day, "danger")
			else:
				EventBus.toast_requested.emit("第 %d 晚已降临，暗雾中有野怪靠近…" % current_day, "warn")
		_:
			day_elapsed_hours = 0.0
			current_day += 1
			current_phase = "day"
			_apply_atmosphere_for_current_time()
			EventBus.day_started.emit(current_day)
			EventBus.phase_changed.emit(current_day, "day")
			if not _check_and_trigger_main_victory():
				EventBus.toast_requested.emit("第 %d 天清晨到来，暗雾逐渐散去" % current_day, "info")
	_emit_time_update(true)


## 调试键 F11（第 4 天 18:30）/ F10（第 7 天 18:30）及测试用：直达指定天数与时间，逐日触发 day_started 保证事件一致
func jump_to_day_hour(target_day: int, target_hour: float) -> void:
	if is_paused:
		return
	var clamped_day: int = maxi(current_day, target_day)
	while current_day < clamped_day:
		current_day += 1
		day_elapsed_hours = 0.0
		current_phase = "day"
		EventBus.day_started.emit(current_day)
		if _check_and_trigger_main_victory():
			_apply_atmosphere_for_current_time()
			_emit_time_update(true)
			return

	day_elapsed_hours = fposmod(target_hour - Config.PHASE_DAY_START_HOUR, 24.0)
	var next_phase: String = _compute_phase_from_elapsed(day_elapsed_hours)
	current_phase = next_phase
	_apply_atmosphere_for_current_time()
	EventBus.phase_changed.emit(current_day, current_phase)
	_emit_time_update(true)

	if current_phase == "dusk":
		EventBus.toast_requested.emit("夜幕降临，请尽快返回庇护所", "warn")
	elif current_phase == "night":
		if Config.is_beast_tide_day(current_day, is_endless_mode):
			EventBus.toast_requested.emit("第 %d 晚迷雾兽潮爆发！守住庇护所直至天亮！" % current_day, "danger")
		else:
			EventBus.toast_requested.emit("第 %d 晚已降临，暗雾中有野怪靠近…" % current_day, "warn")


func _check_and_trigger_main_victory() -> bool:
	if _is_game_over or has_won_main_goal or is_endless_mode:
		return false
	if current_day < Config.MAIN_GOAL_DAYS + 1:
		return false

	has_won_main_goal = true
	_is_victory_paused = true
	is_paused = true
	var summary: Dictionary = _build_victory_summary()
	EventBus.victory_triggered.emit(summary)
	return true


func _build_victory_summary() -> Dictionary:
	var shelter_level: int = 0
	var shelter_name: String = "破旧的小木屋"
	var monsters_killed: int = 0
	var bosses_killed: int = 0
	var alive_survivors: int = 284
	var total_survivors: int = Config.REGION_TOTAL_SURVIVORS

	if is_inside_tree():
		var shelters: Array[Node] = get_tree().get_nodes_in_group("shelter_manager")
		if shelters.size() > 0:
			var sm: Node = shelters[0]
			if sm.has_method("get_current_level"):
				shelter_level = int(sm.get_current_level())
			if sm.has_method("get_shelter_name"):
				shelter_name = String(sm.get_shelter_name())

		var players: Array[Node] = get_tree().get_nodes_in_group("player")
		if players.size() > 0 and players[0].has_method("get_survival_stats"):
			var st: Node = players[0].get_survival_stats()
			if st != null:
				monsters_killed = int(st.monsters_killed)
				bosses_killed = int(st.bosses_killed)

		var chats: Array[Node] = get_tree().get_nodes_in_group("chat_channel")
		if chats.size() > 0:
			var ch: Node = chats[0]
			if ch.has_method("get_alive_survivors"):
				alive_survivors = int(ch.get_alive_survivors())
			if ch.has_method("get_total_survivors"):
				total_survivors = int(ch.get_total_survivors())

	return {
		"days_survived": Config.MAIN_GOAL_DAYS,
		"shelter_level": shelter_level,
		"shelter_name": shelter_name,
		"monsters_killed": monsters_killed,
		"bosses_killed": bosses_killed,
		"alive_survivors": alive_survivors,
		"total_survivors": total_survivors,
	}


## 从主线第 7 天通关弹窗无缝进入无尽模式（从第 8 天清晨 06:00 继续游玩）
func enter_endless_mode() -> void:
	if _is_game_over or is_endless_mode:
		return
	is_endless_mode = true
	has_won_main_goal = true
	_is_victory_paused = false
	is_paused = false
	EventBus.endless_mode_entered.emit()
	_emit_time_update(true)
	EventBus.toast_requested.emit("已进入无尽模式！每 7 天将迎来新一轮无尽兽潮", "gain")


func _compute_phase_from_elapsed(elapsed: float) -> String:
	if elapsed >= 13.0:
		return "night"
	if elapsed >= 12.0:
		return "dusk"
	return "day"


func _emit_time_update(force: bool) -> void:
	var hour_val: float = get_current_hour()
	var total_minutes: int = current_day * 1440 + int(floorf(day_elapsed_hours * 60.0))
	if force or total_minutes != _last_emitted_minute_stamp:
		_last_emitted_minute_stamp = total_minutes
		EventBus.time_updated.emit(current_day, hour_val, current_phase)


func _apply_atmosphere_for_current_time() -> void:
	if _world_environment == null or _world_environment.environment == null:
		return
	var env: Environment = _world_environment.environment
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	var h := day_elapsed_hours
	var day_arc := sin(PI * clampf(h / 12.0, 0.0, 1.0))
	var sunset := smoothstep(10.5, 12.38, h)
	var dawn := smoothstep(23.0, 24.0, h)
	var night := smoothstep(12.46, 13.0, h)
	var ramp: Array[Color] = []
	for i in 5:
		var tint: Color = P.DAY[i].lerp(P.DUSK[i], sunset).lerp(P.NIGHT[i], night)
		ramp.append(tint.lerp(P.DAY[i], dawn))
	sky.sky_top_color = ramp[0]
	sky.sky_horizon_color = ramp[1]
	sky.ground_horizon_color = ramp[1]
	sky.ground_bottom_color = ramp[2].darkened(0.45)
	env.fog_light_color = ramp[2]
	var dark := night * (1.0 - dawn)
	var late := sunset * (1.0 - dawn)
	env.fog_depth_begin = lerpf(5.5, 2.8, dark)
	env.fog_depth_end = lerpf(lerpf(211.0, 58.0, late), 14.5, dark)
	env.fog_sky_affect = 0.06 + 0.38 * dark
	env.fog_density = 0.95
	env.ambient_light_color = ramp[4]
	env.ambient_light_energy = lerpf(0.63 - 0.15 * late, 0.25, dark)
	if _sun_light != null:
		_sun_light.light_color = ramp[3]
		_sun_light.light_energy = lerpf(0.72 - day_arc * 0.105, 0.18, dark)
		var pitch := lerpf(-29.0 - 32.0 * day_arc, -12.0, sunset)
		var yaw := lerpf(-141.0, -219.0, minf(1.0, h / 12.0))
		_sun_light.rotation_degrees = Vector3(lerpf(lerpf(pitch, -42.0, night), -29.0, dawn), lerpf(yaw, -141.0, dawn), 0.0)
	EventBus.lighting_changed.emit(dark, late)


func get_current_day() -> int:
	return current_day


func get_current_hour() -> float:
	return fposmod(Config.PHASE_DAY_START_HOUR + day_elapsed_hours, 24.0)


func get_current_phase() -> String:
	return current_phase


func get_formatted_clock() -> String:
	var h_float: float = get_current_hour()
	var hh: int = int(floorf(h_float)) % 24
	var mm: int = int(floorf((h_float - floorf(h_float)) * 60.0)) % 60
	return "%02d:%02d" % [hh, mm]
