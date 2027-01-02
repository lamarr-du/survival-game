extends Node3D

const P = preload("res://scripts/assets/palette_config.gd")
const Landscape = preload("res://scripts/assets/landscape.gd")
const G = preload("res://scripts/assets/geometry.gd")
var contact: MeshInstance3D
var head: MeshInstance3D
var body: MeshInstance3D
var tail: MeshInstance3D
var legs: Array[MeshInstance3D] = []
var ears: Array[MeshInstance3D] = []
var parts: Array[MeshInstance3D] = []
var kind: String
var level: int
var clock := 0.0
var stride := 0.0
var attack := 0.0
var prefix: String
var coat: Color

func build(species: String, stage: int, phase: float, wild := false) -> void:
	kind = species
	level = stage
	prefix = "%s_%d_" % [species, stage]
	clock = phase
	stride = phase
	coat = P.RABBIT if kind == "rabbit" else (P.CHICK if kind == "chick" else P.COAT[stage - 1])
	if wild:
		prefix += "wild_"
		coat = Color("a2c5df") if kind == "rabbit" else Color("c87841")
	match kind:
		"dog":
			_dog()
		"rabbit":
			_rabbit()
		"chick":
			_chick()


func _part(parent: Node3D, tag: String, pos: Vector3, build_part: Callable, glow := false) -> MeshInstance3D:
	var key := prefix + tag
	if not G.meshes.has(key):
		var g := G.new()
		build_part.call(g)
		g.bake(key, "light" if glow else "lit")
	var node := G.mount(parent, G.meshes[key], tag, pos, not glow)
	parts.append(node)
	return node


func _eyes(g: G, width: float, y: float, z: float) -> void:
	for s: float in [-1, 1]:
		var p := Vector3(s * width, y, z)
		g.oval(p, Vector3(0.047, 0.058, 0.042), P.EYE)
		g.oval(p + Vector3(s * 0.009, 0.012, -0.017), Vector3.ONE * 0.016, Color.WHITE)


func _rabbit() -> void:
	body = _part(self, "body", Vector3.ZERO, func(g: G) -> void:
		g.oval(Vector3(0, 0.253, 0.043), Vector3(0.401, 0.367, 0.567), coat, Vector3(0.16, 0, 0))
		g.oval(Vector3(0, 0.206, -0.089), Vector3(0.316, 0.28, 0.33), Color.WHITE)
	)
	head = _part(body, "head", Vector3(0, 0.387, -0.214), func(g: G) -> void:
		g.oval(Vector3.ZERO, Vector3(0.342, 0.294, 0.311), coat)
		for s: float in [-1, 1]:
			g.oval(Vector3(s * 0.05, -0.046, -0.113), Vector3(0.145, 0.11, 0.117), Color.WHITE)
		_eyes(g, 0.115, 0.018, -0.099)
		g.oval(Vector3(0, -0.013, -0.169), Vector3(0.044, 0.035, 0.03), P.EAR)
	)
	for s: float in [-1, 1]:
		ears.append(_part(head, "ear", Vector3(0.071 * s, 0.075, 0), func(g: G) -> void:
			g.oval(Vector3(0, 0.144, 0), Vector3(0.094, 0.343, 0.073), coat)
			g.oval(Vector3(0, 0.151, -0.023), Vector3(0.052, 0.251, 0.04), P.EAR)
		))
		legs.append(_part(self, "fore", Vector3(0.097 * s, 0.197, -0.139), func(g: G) -> void:
			g.oval(Vector3(0, -0.071, 0), Vector3(0.088, 0.18, 0.094), coat)
			g.oval(Vector3(0, -0.149, -0.022), Vector3(0.099, 0.099, 0.15), coat)
		))
		legs.append(_part(self, "hind", Vector3(0.116 * s, 0.221, 0.138), func(g: G) -> void:
			g.oval(Vector3(0, -0.024, 0), Vector3(0.184, 0.29, 0.286), coat.darkened(0.04))
			g.oval(Vector3(0, -0.17, -0.034), Vector3(0.135, 0.114, 0.241), coat)
		))
	tail = _part(body, "tail", Vector3(0, 0.302, 0.307), func(g: G) -> void:
		g.oval(Vector3.ZERO, Vector3.ONE * 0.153, Color.WHITE)
	)


func _chick() -> void:
	body = _part(self, "body", Vector3.ZERO, func(g: G) -> void:
		g.oval(Vector3(0, 0.312, 0.02), Vector3(0.413, 0.407, 0.48), coat)
		g.oval(Vector3(0, 0.26, -0.094), Vector3(0.32, 0.276, 0.31), P.PAPER)
		for i in 3:
			g.oval(Vector3((i - 1) * 0.059, 0.406, 0.211), Vector3(0.076, 0.26, 0.093), P.BEAK.lightened(0.12 * i), Vector3(0.62, 0, 0))
	)
	head = _part(body, "head", Vector3(0, 0.503, -0.154), func(g: G) -> void:
		g.oval(Vector3.ZERO, Vector3(0.331, 0.307, 0.32), coat)
		_eyes(g, 0.116, 0.024, -0.10)
		g.rod(Vector3(0, -0.025, -0.139), Vector3(0, -0.037, -0.246), 0.054, 0.006, P.BEAK, 5)
		g.oval(Vector3(0, -0.086, -0.128), Vector3(0.056, 0.087, 0.056), P.COMB)
		for i in 3:
			g.oval(Vector3(0, 0.144, 0.052 * (i - 1)), Vector3(0.066, 0.153 - i * 0.025, 0.078), P.COMB)
	)
	for s: float in [-1, 1]:
		ears.append(_part(body, "wing", Vector3(s * 0.168, 0.368, 0.01), func(g: G) -> void:
			g.oval(Vector3(0, -0.07, 0.024), Vector3(0.153, 0.183, 0.302), P.BEAK.lightened(0.21), Vector3(0.15, 0, 0))
		))
		legs.append(_part(self, "foot", Vector3(0.079 * s, 0.191, 0), func(g: G) -> void:
			g.rod(Vector3.ZERO, Vector3.DOWN * 0.16, 0.022, 0.016, P.BEAK, 6)
			for i in 3:
				g.rod(Vector3.DOWN * 0.16, Vector3(0.043 * (i - 1), -0.176, -0.083), 0.019, 0.011, P.BEAK, 5)
		))


func _dog() -> void:
	var dark := coat.darkened(0.36)
	var mane := coat.lightened(0.15)
	body = _part(self, "body", Vector3.ZERO, func(g: G) -> void:
		g.oval(Vector3(0, 0.505, 0.046), Vector3(0.395, 0.39, 0.879), coat)
		g.oval(Vector3(0, 0.541, -0.225), Vector3(0.465, 0.52, 0.412), mane, Vector3(-0.21, 0, 0))
		g.oval(Vector3(0, 0.605, -0.317), Vector3(0.365, 0.529, 0.377), coat, Vector3(-0.53, 0, 0))
		if level >= 2:
			for i in (7 if level == 3 else 4):
				var p := Vector3(0, 0.731 - 0.014 * i, -0.312 + i * 0.074)
				g.rod(p, p + Vector3(0, 0.098 if level == 2 else 0.146, 0.115), 0.103, 0.009, mane if i % 2 else coat, 6)
	)
	head = _part(body, "head", Vector3(0, 0.69, -0.465), func(g: G) -> void:
		g.oval(Vector3.ZERO, Vector3(0.398, 0.357, 0.38), coat)
		g.oval(Vector3(0, -0.038, -0.166), Vector3(0.221, 0.153, 0.26), mane)
		g.oval(Vector3(0, -0.107, -0.173), Vector3(0.176, 0.079, 0.22), dark)
		g.oval(Vector3(0, -0.022, -0.277), Vector3(0.131, 0.082, 0.069), P.EYE)
		for s: float in [-1, 1]:
			var ear := Vector3(0.12 * s, 0.118, 0.013)
			g.rod(ear, ear + Vector3(0.053 * s, 0.195, 0.024), 0.087, 0.01, dark, 5)
			g.rod(ear + Vector3.FORWARD * 0.04, ear + Vector3(0.048 * s, 0.134, -0.019), 0.045, 0.007, P.BARK, 5)
			g.oval(Vector3(0.106 * s, 0.093, -0.137), Vector3(0.159, 0.061, 0.101), dark, Vector3(0, 0, 0.34 * s))
			g.rod(Vector3(s * 0.077, -0.079, -0.229), Vector3(s * 0.082, -0.153, -0.245), 0.023, 0.002, P.FANG, 6)
			g.rod(Vector3(s * 0.136, -0.049, 0), Vector3(s * 0.212, -0.133, 0.063), 0.075, 0.008, mane, 6)
	)
	_part(head, "eyes", Vector3.ZERO, func(g: G) -> void:
		for s: float in [-1, 1]:
			var pos := Vector3(0.102 * s, 0.039, -0.157)
			g.oval(pos, Vector3(0.072, 0.041, 0.039), P.RED, Vector3(0, -0.39 * s, 0.29 * s))
			g.oval(pos + Vector3.FORWARD * 0.016, Vector3.ONE * 0.019, P.LAMP)
	, true)
	for s: float in [-1, 1]:
		for rear in [false, true]:
			var z := 0.294 if rear else - 0.223
			legs.append(_part(self, "hind" if rear else "fore", Vector3(0.126 * s, 0.46, z), func(g: G) -> void:
				var knee := Vector3(0, -0.203, -0.073 if rear else 0.039)
				var ankle := Vector3(0, -0.337, 0.071 if rear else 0.003)
				g.oval(knee * 0.35, Vector3(0.174, 0.334, 0.21), coat, Vector3(0.28 if rear else - 0.11, 0, 0))
				g.rod(knee, ankle, 0.069, 0.042, dark, 7)
				g.rod(ankle, Vector3(0, -0.426, 0), 0.043, 0.035, mane, 7)
				g.oval(Vector3(0, -0.418, -0.021), Vector3(0.115, 0.09, 0.159), dark)
			))
	tail = _part(body, "tail", Vector3(0, 0.556, 0.37), func(g: G) -> void:
		g.rod(Vector3.ZERO, Vector3(0, -0.039, 0.213), 0.056, 0.076, coat)
		g.rod(Vector3(0, -0.039, 0.213), Vector3(0, -0.161, 0.409), 0.076, 0.009, mane)
	)


# 贴地阴影独立于受击形变与扑咬，跳起后留在地面。使用与地形相同的高度函数。
func add_contact(actor: CharacterBody3D, size := 1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	const KEY := "ground_contact"
	if not G.meshes.has(KEY):
		var g := G.new()
		var ink := P.SHADOW
		g.point(Vector3.ZERO, Vector3.UP, ink)
		ink.a = 0.0
		for i in 16:
			g.point(Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16.0), Vector3.UP, ink)
			g.indices.append_array(PackedInt32Array([0, i + 1, (i + 1) % 16 + 1]))
		var mat := G.material(KEY) as StandardMaterial3D
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		g.bake(KEY, KEY)
	contact = G.mount(actor, G.meshes[KEY], KEY, Vector3.UP * 0.023, false)
	contact.scale = Vector3(0.47, 1, 0.81) * size if kind == "dog" else Vector3(0.35, 1, 0.42)


func animate(delta: float, actor: CharacterBody3D, alert: bool) -> void:
	var velocity := actor.get_real_velocity()
	var floor_contact := actor.is_on_floor()
	if contact != null:
		var p := actor.global_position
		var normal := actor.global_basis.inverse() * actor.get_floor_normal() if floor_contact else Vector3.UP
		contact.quaternion = Quaternion(Vector3.UP, normal.normalized())
		contact.position.y = 0.023 if floor_contact else 0.023 + Landscape.altitude(p.x, p.z) - p.y
	var speed := Vector2(velocity.x, velocity.z).length()
	var run := clampf(speed * 0.45, 0.0, 1.0)
	clock += delta
	stride += delta * (5.0 + speed * (3.7 if kind == "dog" else 6.1))
	attack = maxf(0.0, attack - delta * 3.2)
	var bite := sin(attack * PI)
	var bob := absf(sin(stride)) * run
	body.position.y = 0.007 * sin(clock * 3.0) + 0.032 * bob
	head.rotation.x = sin(clock * 2.9) * 0.069 + bob * 0.09 - bite * 0.57
	head.rotation.y = sin(clock * 1.9) * 0.22 * (1.0 - run) if not alert else 0.0
	if kind == "chick":
		var peck := pow(maxf(0.0, sin(clock * 3.0)), 8) * (1.0 - smoothstep(0.0, 0.5, speed))
		head.rotation.x -= peck
		head.position.y = 0.503 - 0.158 * peck
	for i in legs.size():
		var phase := stride + PI * (i % 2)
		if kind == "dog" and i >= 2:
			phase += PI
		# 支撑脚向后蹬地时延长腿部，摆动脚前抬。关节只改变外观。
		var reach := sin(phase) * run
		var lift := maxf(0.0, cos(phase)) * run if floor_contact else 0.0
		legs[i].rotation.x = reach * 0.61
		legs[i].scale.y = 1.0 + 0.12 * reach * reach - 0.19 * lift
		if not floor_contact:
			legs[i].rotation.x = 0.77 if i % 2 == 0 else - 0.85
	for i in ears.size():
		var side := -1.0 if i == 0 else 1.0
		ears[i].rotation.z = -side * (0.19 + sin(clock * 4.1 + i) * 0.12)
		if kind == "chick":
			ears[i].rotation.z = side * (0.23 + run * (0.68 + 0.52 * sin(stride)))
		else:
			ears[i].rotation.x = 0.18 + run * 0.45 + 0.15 * sin(clock * 5.0 + i)
	if tail != null:
		tail.rotation.y = sin(clock * 6.6) * (0.2 + run * 0.32)
		tail.rotation.x = -0.22 * run + 0.25 * bite
