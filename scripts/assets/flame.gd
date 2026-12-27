extends RefCounted
const G = preload("res://scripts/assets/geometry.gd")
const P = preload("res://scripts/assets/palette_config.gd")
const SHADER = preload("res://scripts/assets/flame.gdshader")

static func add(parent: Node3D, in_hand: bool) -> void:
	var key := "torch_fire" if in_hand else "camp_fire"
	if not G.meshes.has(key):
		var mat := G.shader_material(key, SHADER)
		mat.set_shader_parameter("core", P.LAMP)
		mat.set_shader_parameter("ember", P.FIRE)
		mat.set_shader_parameter("in_hand", in_hand)
		var geo := G.new()
		for i in 6:
			var ray := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 5.0)
			var p := ray * 0.123 if i < 5 else Vector3.ZERO
			var h := 0.29 + 0.11 * sin(i * 3.7) if i < 5 else 0.55
			geo.spindle(p, Vector3(0.20, h, 0.20), P.LAMP,
				[Vector4(0.01, 0, 0, 0), Vector4(0.47, 0.25, 0, 0), Vector4(0.31, 0.57, 0.07, 0), Vector4(0.001, 1.0, -0.1, 0)], 7)
		# 每粒余烬的顶点共用一个相位，随火焰同批绘制。
		for i in (5 if in_hand else 11):
			var seed := P.LAMP
			seed.a = (i + 1.0) / 13.0
			geo.box(Vector3.ZERO, Vector3(0.014, 0.036, 0.014), seed)
		geo.bake(key, key)
	var flame := G.mount(parent, G.meshes[key], "flame", Vector3.UP * (0.238 if in_hand else 0.11), false)
	flame.extra_cull_margin = 0.8
	flame.scale = Vector3.ONE * (0.265 if in_hand else 1.0)
