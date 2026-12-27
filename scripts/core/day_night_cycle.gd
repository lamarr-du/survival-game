class_name DayNightCycle
extends Node
## 昼夜时间推进与低开销光照雾效渐变系统（Slice 4）
## 严格适配 gl_compatibility：仅插值太阳/月光方向光、ProceduralSkyMaterial 与普通深度雾（Environment.FOG_MODE_DEPTH），
## 严禁开启 Volumetric Fog、SDFGI、SSAO 或新增带阴影动态光源。

const Config = preload("res://scripts/core/game_config.gd")

var current_day: int = Config.INITIAL_DAY
## 当天自 06:00 起累计经过的游戏小时数，范围 [0.0, 24.0)：
## [0, 12) = 白天 06:00-18:00；[12, 13) = 黄昏 18:00-19:00；[13, 24) = 夜晚 19:00-次日06:00
var day_elapsed_hours: float = 0.0
var current_phase: String = "day"
var is_paused: bool = false

var _world_environment: WorldEnvironment
var _sun_light: DirectionalLight3D
var _last_emitted_minute_stamp: int = -1


func setup(world_env: WorldEnvironment, sun_light: DirectionalLight3D) -> void:
	_world_environment = world_env
	_sun_light = sun_light
	_apply_atmosphere_for_current_time()


func _ready() -> void:
	if not EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.connect(_on_game_over_triggered)


func _exit_tree() -> void:
	if EventBus.game_over_triggered.is_connected(_on_game_over_triggered):
		EventBus.game_over_triggered.disconnect(_on_game_over_triggered)


func _on_game_over_triggered(_reason: String) -> void:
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
	if real_seconds <= 0.0:
		return

	var remaining: float = real_seconds
	var safety_iters: int = 0
	while remaining > 0.0001 and safety_iters < 32:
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
		EventBus.toast_requested.emit("第 %d 天清晨到来，暗雾逐渐散去" % current_day, "info")
	elif day_elapsed_hours >= 13.0 - 0.0001 and current_phase != "night":
		day_elapsed_hours = 13.0
		current_phase = "night"
		EventBus.phase_changed.emit(current_day, "night")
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
			EventBus.toast_requested.emit("第 %d 晚已降临，暗雾中有野怪靠近…" % current_day, "warn")
		_:
			day_elapsed_hours = 0.0
			current_day += 1
			current_phase = "day"
			_apply_atmosphere_for_current_time()
			EventBus.day_started.emit(current_day)
			EventBus.phase_changed.emit(current_day, "day")
			EventBus.toast_requested.emit("第 %d 天清晨到来，暗雾逐渐散去" % current_day, "info")
	_emit_time_update(true)


## 调试键 F11（默认跳转第 4 天 18:30）及测试用：直达指定天数与时间，并逐日触发 day_started 确保护盾消散等事件一致
func jump_to_day_hour(target_day: int, target_hour: float) -> void:
	if is_paused:
		return
	var clamped_day: int = maxi(current_day, target_day)
	while current_day < clamped_day:
		current_day += 1
		day_elapsed_hours = 0.0
		current_phase = "day"
		EventBus.day_started.emit(current_day)

	day_elapsed_hours = fposmod(target_hour - Config.PHASE_DAY_START_HOUR, 24.0)
	var next_phase: String = _compute_phase_from_elapsed(day_elapsed_hours)
	current_phase = next_phase
	_apply_atmosphere_for_current_time()
	EventBus.phase_changed.emit(current_day, current_phase)
	_emit_time_update(true)

	if current_phase == "dusk":
		EventBus.toast_requested.emit("夜幕降临，请尽快返回庇护所", "warn")
	elif current_phase == "night":
		EventBus.toast_requested.emit("第 %d 晚已降临，暗雾中有野怪靠近…" % current_day, "warn")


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
	var sky_mat: ProceduralSkyMaterial = null
	if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		sky_mat = env.sky.sky_material as ProceduralSkyMaterial

	# 始终显式锁定低开销设置，兼容 gl_compatibility
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.volumetric_fog_enabled = false
	env.sdfgi_enabled = false
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.glow_enabled = false

	# 基础三段配色与参数
	var day_sky_top := Color(0.40, 0.67, 0.92)
	var day_sky_hor := Color(0.78, 0.84, 0.87)
	var day_gnd_bot := Color(0.33, 0.40, 0.33)
	var day_fog_col := Color(0.79, 0.83, 0.86)
	var day_sun_col := Color(1.0, 0.95, 0.85)

	var dusk_mid_sky_top := Color(0.38, 0.28, 0.44)
	var dusk_mid_sky_hor := Color(0.92, 0.48, 0.28)
	var dusk_mid_gnd_bot := Color(0.24, 0.19, 0.20)
	var dusk_mid_fog_col := Color(0.64, 0.42, 0.36)
	var dusk_mid_sun_col := Color(1.0, 0.54, 0.28)

	var night_sky_top := Color(0.03, 0.05, 0.10)
	var night_sky_hor := Color(0.06, 0.08, 0.14)
	var night_gnd_bot := Color(0.03, 0.04, 0.06)
	var night_fog_col := Color(0.05, 0.07, 0.11)
	var night_moon_col := Color(0.50, 0.62, 0.86)

	var sky_top: Color = day_sky_top
	var sky_hor: Color = day_sky_hor
	var gnd_bot: Color = day_gnd_bot
	var fog_col: Color = day_fog_col
	var fog_begin: float = 18.0
	var fog_end: float = 55.0
	var fog_density: float = 0.88
	var ambient_energy: float = 0.58
	var light_col: Color = day_sun_col
	var light_energy: float = 1.25
	var light_pitch_deg: float = -42.0
	var light_yaw_deg: float = -34.0

	if day_elapsed_hours < 12.0:
		# 白天 06:00 - 18:00：轻快通透，能见度 45-60m，太阳高角度弧线移动
		var t_day: float = clampf(day_elapsed_hours / 12.0, 0.0, 1.0)
		var arc: float = sin(t_day * PI)
		light_pitch_deg = lerpf(-22.0, -64.0, arc)
		light_yaw_deg = lerpf(-72.0, 48.0, t_day)
		light_energy = lerpf(0.95, 1.32, arc)
		ambient_energy = lerpf(0.46, 0.62, arc)
		fog_begin = lerpf(16.0, 20.0, arc)
		fog_end = lerpf(48.0, 58.0, arc)
		# 临近 18:00 前 10% 轻微暖化提示黄昏将至
		if t_day > 0.88:
			var pre_dusk: float = (t_day - 0.88) / 0.12
			sky_hor = day_sky_hor.lerp(dusk_mid_sky_hor, pre_dusk * 0.35)
			light_col = day_sun_col.lerp(dusk_mid_sun_col, pre_dusk * 0.4)
			fog_col = day_fog_col.lerp(dusk_mid_fog_col, pre_dusk * 0.25)
	elif day_elapsed_hours < 13.0:
		# 黄昏 18:00 - 19:00（30s 急促过渡）：橘红 -> 灰紫 -> 暗雾收缩
		var t_dusk: float = clampf(day_elapsed_hours - 12.0, 0.0, 1.0)
		if t_dusk < 0.5:
			var k: float = t_dusk * 2.0
			sky_top = day_sky_top.lerp(dusk_mid_sky_top, k)
			sky_hor = day_sky_hor.lerp(dusk_mid_sky_hor, k)
			gnd_bot = day_gnd_bot.lerp(dusk_mid_gnd_bot, k)
			fog_col = day_fog_col.lerp(dusk_mid_fog_col, k)
			light_col = day_sun_col.lerp(dusk_mid_sun_col, k)
			light_energy = lerpf(0.95, 0.68, k)
			ambient_energy = lerpf(0.46, 0.34, k)
			fog_begin = lerpf(16.0, 9.0, k)
			fog_end = lerpf(48.0, 26.0, k)
			light_pitch_deg = lerpf(-22.0, -10.0, k)
			light_yaw_deg = lerpf(48.0, 62.0, k)
		else:
			var k: float = (t_dusk - 0.5) * 2.0
			sky_top = dusk_mid_sky_top.lerp(night_sky_top, k)
			sky_hor = dusk_mid_sky_hor.lerp(night_sky_hor, k)
			gnd_bot = dusk_mid_gnd_bot.lerp(night_gnd_bot, k)
			fog_col = dusk_mid_fog_col.lerp(night_fog_col, k)
			light_col = dusk_mid_sun_col.lerp(night_moon_col, k)
			light_energy = lerpf(0.68, 0.22, k)
			ambient_energy = lerpf(0.34, 0.16, k)
			fog_begin = lerpf(9.0, 3.2, k)
			fog_end = lerpf(26.0, 12.5, k)
			fog_density = lerpf(0.88, 0.96, k)
			light_pitch_deg = lerpf(-10.0, -38.0, k)
			light_yaw_deg = lerpf(62.0, -25.0, k)
	else:
		# 夜晚 19:00 - 次日 06:00：微弱冷月光 + 10m-14m 暗雾微恐压迫，临近黎明微亮
		var t_night: float = clampf((day_elapsed_hours - 13.0) / 11.0, 0.0, 1.0)
		sky_top = night_sky_top
		sky_hor = night_sky_hor
		gnd_bot = night_gnd_bot
		fog_col = night_fog_col
		light_col = night_moon_col
		light_energy = 0.22
		ambient_energy = 0.16
		fog_begin = 3.2
		fog_end = 12.5
		fog_density = 0.96
		light_pitch_deg = -38.0
		light_yaw_deg = lerpf(-25.0, 20.0, t_night)

		# 黎明前最后 8% 轻微转蓝灰过渡，衔接清晨 06:00
		if t_night > 0.92:
			var dawn_k: float = (t_night - 0.92) / 0.08
			sky_top = night_sky_top.lerp(day_sky_top, dawn_k * 0.45)
			sky_hor = night_sky_hor.lerp(day_sky_hor, dawn_k * 0.45)
			fog_col = night_fog_col.lerp(day_fog_col, dawn_k * 0.45)
			fog_begin = lerpf(3.2, 12.0, dawn_k)
			fog_end = lerpf(12.5, 34.0, dawn_k)
			light_energy = lerpf(0.22, 0.65, dawn_k)
			ambient_energy = lerpf(0.16, 0.36, dawn_k)

	if sky_mat != null:
		sky_mat.sky_top_color = sky_top
		sky_mat.sky_horizon_color = sky_hor
		sky_mat.ground_bottom_color = gnd_bot
		sky_mat.ground_horizon_color = sky_hor.lerp(gnd_bot, 0.25)

	env.ambient_light_energy = ambient_energy
	env.fog_light_color = fog_col
	env.fog_depth_begin = fog_begin
	env.fog_depth_end = fog_end
	env.fog_density = fog_density

	if _sun_light != null:
		_sun_light.light_color = light_col
		_sun_light.light_energy = light_energy
		_sun_light.rotation_degrees = Vector3(light_pitch_deg, light_yaw_deg, 0.0)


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
