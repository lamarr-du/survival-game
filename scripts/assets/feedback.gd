extends Node3D

const G = preload("res://scripts/assets/geometry.gd")
const P = preload("res://scripts/assets/palette_config.gd")
const Landscape = preload("res://scripts/assets/landscape.gd")
const Creature = preload("res://scripts/assets/creature.gd")
const Flame = preload("res://scripts/assets/flame.gd")
const Bank = preload("res://scripts/assets/sound_bank.gd")
const DEBRIS := {
	"tree": P.PAPER, "rock": P.STONE[2], "iron_ore": P.LAMP, "glance": P.VEIN,
	"animal": P.PAPER, "enemy": P.RUST, "repel": P.FIRE, "shield": P.ICE,
	"block": P.VEIN, "crack": P.BRASS, "repair": P.LAMP
}
var _voices: Array[AudioStreamPlayer] = []
var _contacts: Array[AudioStreamPlayer3D] = []
var _bursts: Array[CPUParticles3D] = []
var _next_voice := 0
var _next_burst := 0
var _next_contact := 0
var _night := 0.0
var _last_sound: Dictionary[String, int] = {}
var _rng := RandomNumberGenerator.new()
var _ambient_timer := 3.5
var _fire: AudioStreamPlayer3D
var _loops: Array[AudioStreamPlayer] = []

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	# Cache articulated meshes before the first night and the arrival of each new level.
	for level in range(1, 4):
		var model := Creature.new()
		model.build("dog", level, 0.0)
		model.free()
	_warm_materials()
	for cue: String in Bank.VOICES:
		Bank.clip(cue)
	for i in 8:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
		var particles := CPUParticles3D.new()
		particles.emitting = false
		particles.one_shot = true
		particles.explosiveness = 0.97
		particles.lifetime = 0.37
		particles.direction = Vector3.UP
		particles.spread = 73.0
		particles.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
		particles.gravity = Vector3.DOWN * 7.5
		particles.angular_velocity_min = -200.0
		particles.angular_velocity_max = 200.0
		particles.scale_amount_min = 0.45
		particles.scale_amount_max = 1.12
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(particles)
		_bursts.append(particles)
	# 屋外撞击保留方向信息，玩家可以在室内根据声音判断哪面墙受击。
	for i in 4:
		var contact := AudioStreamPlayer3D.new()
		contact.unit_size = 4.0
		contact.max_distance = 17.0
		contact.max_db = -9.0
		add_child(contact)
		_contacts.append(contact)
	for i in 2:
		var wind := AudioStreamPlayer.new()
		wind.stream = Bank.clip("wind")
		wind.volume_db = -23
		wind.pitch_scale = 0.7 + i * 0.28
		add_child(wind)
		wind.play(i * 1.7)
		_loops.append(wind)
	_fire = AudioStreamPlayer3D.new()
	_fire.stream = Bank.clip("fire")
	_fire.volume_db = -15.0
	_fire.unit_size = 1.1
	_fire.max_distance = 7.5
	add_child(_fire)
	EventBus.impact.connect(_impact)
	EventBus.sound_requested.connect(_sound)
	EventBus.shield_expired.connect(_sound.bind("fade"))
	EventBus.shelter_upgraded.connect(_on_upgrade)
	EventBus.equipped_item_changed.connect(func(_item: String) -> void: _sound("equip"))
	EventBus.lighting_changed.connect(_lighting)
	EventBus.beast_tide_wave_started.connect(_wave)


# OpenGL 在首次绘制时才编译变体。首帧用独立的小视口准备升级和击中才会用到的材质。
func _warm_materials() -> void:
	var preview := SubViewport.new()
	preview.own_world_3d = true
	preview.size = Vector2i(32, 32)
	preview.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(preview)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0.45, 2)
	preview.add_child(camera)
	var sample := Node3D.new()
	preview.add_child(sample)
	Flame.add(sample, false)
	var chip := G.mount(sample, Landscape.stones(true, 0, true), "ore", Vector3.ZERO, false)
	chip.material_overlay = G.flash("hurt", P.HURT)
	RenderingServer.frame_post_draw.connect(preview.queue_free, CONNECT_ONE_SHOT)


func _lighting(night: float, _dusk: float) -> void:
	_night = night
	for wind in _loops:
		wind.volume_db = -21 + night * 4.0


func _process(delta: float) -> void:
	_ambient_timer -= delta
	if _ambient_timer <= 0:
		_ambient_timer = _rng.randf_range(7.8, 15.2)
		_sound("call" if _night > 0.55 else "bird", -18.0 if _night > 0.55 else - 13.5)


func _wave(_day: int, _index: int, _total: int, boss: bool) -> void:
	_sound("call", -8.5 if boss else - 13.0)


func _on_upgrade(level: int, status: Dictionary) -> void:
	if level > 0:
		_sound("build")
	if level >= 2:
		var offset := float(status.interior_size) * 0.5 - 0.86
		_fire.position = Vector3(-offset, 0.41, offset)
		_fire.play()
	else:
		_fire.stop()


func _sound(cue: String, gain := -11.5, point := Vector3.INF) -> void:
	var stamp := Time.get_ticks_msec()
	if stamp - _last_sound.get(cue, -1000) < (350 if cue == "block" else 110):
		return
	_last_sound[cue] = stamp
	var quiet := cue in ["step", "block", "shield", "equip", "swing"]
	var volume := gain - (5.0 if quiet else 0.0)
	var pitch := _rng.randf_range(0.91, 1.07)
	if point.is_finite() and cue in ["block", "shield", "crack"]:
		var contact := _contacts[_next_contact]
		_next_contact = (_next_contact + 1) % _contacts.size()
		contact.global_position = point
		contact.stream = Bank.clip(cue)
		contact.volume_db = volume
		contact.pitch_scale = pitch
		contact.play()
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = Bank.clip(cue)
	voice.volume_db = volume
	voice.pitch_scale = pitch
	voice.play()


func _impact(kind: String, point: Vector3) -> void:
	if not DEBRIS.has(kind):
		return
	_sound(kind, -11.5, point)
	var key := "chip_" + kind
	var soft := kind == "tree" or kind == "rock" or kind == "crack"
	if not G.meshes.has(key):
		var g := G.new()
		var size := Vector3(0.025, 0.084, 0.021) if soft else Vector3(0.014, 0.055, 0.013)
		g.box(Vector3.ZERO, size, DEBRIS[kind])
		g.bake(key, "lit" if soft else "light")
	var burst := _bursts[_next_burst]
	_next_burst = (_next_burst + 1) % _bursts.size()
	burst.global_position = point
	burst.mesh = G.meshes[key]
	burst.amount = 6 if kind == "block" else 13
	burst.initial_velocity_min = 0.66
	burst.initial_velocity_max = 2.24
	burst.gravity = Vector3.UP * 0.52 if kind in ["repair", "repel"] else Vector3.DOWN * 7.5
	burst.restart()
	burst.emitting = true
