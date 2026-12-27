extends RefCounted

const P = preload("res://scripts/assets/palette_config.gd")
const G = preload("res://scripts/assets/geometry.gd")
const HELD = preload("res://scripts/assets/held.gdshader")
const MODEL_NAMES := {
	"rusty_hatchet": "RustyHatchetMesh", "stone_axe": "StoneAxeMesh",
	"iron_axe": "IronAxeMesh", "iron_dagger": "IronDaggerMesh",
	"torch": "TorchMesh", "wooden_spear": "WoodenSpearMesh"
}

static func light_level(night: float, dusk: float) -> void:
	var tint := Color.WHITE.lerp(P.LAMP, 0.36 * dusk).lerp(P.NIGHT[4].lightened(0.28), night)
	G.shader_material("held", HELD).set_shader_parameter("fill", tint)


static func torch_light(enabled: bool) -> void:
	G.shader_material("held", HELD).set_shader_parameter("torch", 1.0 if enabled else 0.0)


static func make(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = MODEL_NAMES[id]
	var key := "held_" + id
	if not G.meshes.has(key):
		var geo := G.new()
		G.shader_material("held", HELD)
		_grip(geo)
		match id:
			"iron_dagger":
				_knife(geo)
			"wooden_spear":
				_spear(geo)
			"torch":
				_shaft(geo, 0.235)
				for i in 7:
					geo.rod(Vector3.UP * (0.17 + 0.012 * i), Vector3.UP * (0.185 + 0.012 * i), 0.035 + i * 0.002, 0.038 + i * 0.002, P.LEATHER.lightened(0.029 * i))
			_:
				_axe(geo, id)
		geo.bake(key, "held")
	G.mount(root, G.meshes[key], "grip_and_tool", Vector3.ZERO, false)
	return root


static func _grip(g: G) -> void:
	g.rod(Vector3(0.26, -0.33, 0.158), Vector3(0.041, -0.044, 0.02), 0.104, 0.051, P.CUFF, 12)
	g.rod(Vector3(0.085, -0.09, 0.052), Vector3(0.054, -0.063, 0.034), 0.066, 0.06, P.LEATHER, 12)
	g.rod(Vector3(0.063, -0.07, 0.04), Vector3(0.057, -0.065, 0.035), 0.062, 0.062, P.BRASS, 12)
	g.oval(Vector3(0.029, -0.012, 0.002), Vector3(0.096, 0.138, 0.087), P.GLOVE, Vector3(0.0, 0.0, 0.28))
	for i in 4:
		var y := 0.03 - 0.026 * i
		g.oval(Vector3(-0.018, y, -0.005), Vector3(0.058, 0.031, 0.073), P.GLOVE.lightened(0.055 * i), Vector3(0.25, 0, 0.09))
		g.oval(Vector3(-0.019, y, 0.021), Vector3(0.046, 0.026, 0.033), P.GLOVE.darkened(0.19))
	g.oval(Vector3(0.011, 0.018, 0.041), Vector3(0.042, 0.10, 0.04), P.GLOVE.lightened(0.14), Vector3(0, 0, 0.88))
	g.oval(Vector3(0.031, -0.013, 0.032), Vector3(0.061, 0.085, 0.052), P.GLOVE, Vector3(0, 0, 0.65))


static func _shaft(g: G, top: float) -> void:
	g.rod(Vector3.DOWN * 0.14, Vector3.UP * top, 0.027, 0.022, P.HANDLE, 10)
	g.rod(Vector3.DOWN * 0.151, Vector3.DOWN * 0.13, 0.033, 0.03, P.LEATHER)
	for i in 7:
		var a := Vector3.UP * (0.09 - 0.025 * i)
		g.rod(a, a + Vector3.UP * 0.024, 0.029, 0.028, P.LEATHER.lightened((i % 2) * 0.045))
	for i in 4:
		var ray := Vector3.BACK.rotated(Vector3.UP, i * 0.68 - 1.67)
		g.rod(Vector3.UP * (0.11 + 0.009 * i) + ray * 0.023, Vector3.UP * (top - 0.02) + ray * 0.022, 0.0017, 0.0005, P.BARK, 4)


# Sections follow the cutting edge, transitioning from the poll to a thin bevel.
static func _axe(g: G, id: String) -> void:
	var stone := id == "stone_axe"
	var iron := id == "iron_axe"
	_shaft(g, 0.299)
	var paint := P.STEEL if iron else (P.STONE[1] if stone else P.ORE.lerp(P.RUST, 0.43))
	var sections := [
		Vector4(0.064, 0.19, 0.266, 0.022), Vector4(0.032, 0.18, 0.28, 0.033),
		Vector4(-0.035, 0.18, 0.28, 0.036), Vector4(-0.095, 0.176, 0.28, 0.028),
		Vector4(-0.159, 0.131, 0.289, 0.015), Vector4(-0.187, 0.116, 0.291, 0.002)]
	if stone:
		sections = [Vector4(0.055, 0.195, 0.26, 0.018), Vector4(0.009, 0.18, 0.287, 0.047),
			Vector4(-0.078, 0.16, 0.298, 0.046), Vector4(-0.142, 0.135, 0.274, 0.027),
			Vector4(-0.18, 0.129, 0.26, 0.003)]
	for i in range(1, sections.size()):
		var a: Vector4 = sections[i - 1]
		var b: Vector4 = sections[i]
		var edge := i == sections.size() - 1
		var tint := P.EDGE if edge else paint.lightened(0.044 * (i % 3))
		if edge and not stone:
			_bevel(g, a, b, P.EDGE if iron else P.EDGE.lerp(P.STEEL, 0.27))
			continue
		for s: float in [-1, 1]:
			var aa := Vector3(a.x, a.y, s * a.w)
			var ab := Vector3(a.x, a.z, s * a.w)
			var ba := Vector3(b.x, b.y, s * b.w)
			var bb := Vector3(b.x, b.z, s * b.w)
			g.face(aa, ab, bb, tint, Vector3.BACK * s)
			g.face(aa, bb, ba, tint.darkened(0.13 if stone else 0.05), Vector3.BACK * s)
			var off := Vector3(1, 1, -1)
			if s > 0:
				g.face(ab, bb, bb * off, tint.lightened(0.14), Vector3.UP, ab * off)
				if i == 1:
					g.face(aa, ab, ab * off, paint, Vector3.RIGHT, aa * off)
			else:
				g.face(aa, ba, ba * off, tint.darkened(0.3), Vector3.DOWN, aa * off)
				if edge:
					g.face(ba, bb, bb * off, P.EDGE, Vector3.LEFT, ba * off)
	if stone:
		for i in 5:
			g.rod(Vector3(-0.008, 0.17 + i * 0.024, 0), Vector3(-0.008, 0.188 + i * 0.024, 0), 0.057, 0.056, P.PAPER.darkened(0.08 * i))
	elif iron:
		g.rod(Vector3.UP * 0.13, Vector3.UP * 0.19, 0.026, 0.029, P.STEEL)
		g.rod(Vector3.UP * 0.135, Vector3.UP * 0.146, 0.028, 0.028, P.BRASS)
		g.rod(Vector3(0, 0.23, 0.032), Vector3(0, 0.23, 0.041), 0.015, 0.012, P.BRASS)
	else:
		# Oxide patches follow the tapered face, away from the honed strip.
		var rng := RandomNumberGenerator.new()
		rng.seed = 109
		for i in 25:
			var x := rng.randf_range(-0.14, -0.053)
			var y := rng.randf_range(0.192, 0.272)
			var depth := 0.0285 + 0.174 * (x + 0.095)
			var p := Vector3(x, y, depth)
			var w := rng.randf_range(0.003, 0.016)
			var along := Vector3(w, 0, w * 0.174)
			var up := Vector3.UP * rng.randf_range(0.002, 0.009)
			var tint := P.RUST.darkened(rng.randf_range(0.09, 0.49))
			g.face(p - along, p + up, p + along, tint, Vector3.BACK, p - up * 0.48)


# A shallow arc catches the light differently on the toe and heel.
static func _bevel(g: G, cheek: Vector4, bit: Vector4, tint: Color) -> void:
	for i in 6:
		var t := i / 6.0
		var u := (i + 1) / 6.0
		var p := Vector3(bit.x - 0.014 * sin(PI * t), lerpf(bit.y, bit.z, t), bit.w)
		var q := Vector3(bit.x - 0.014 * sin(PI * u), lerpf(bit.y, bit.z, u), bit.w)
		var a := Vector3(cheek.x, lerpf(cheek.y, cheek.z, t), cheek.w)
		var b := Vector3(cheek.x, lerpf(cheek.y, cheek.z, u), cheek.w)
		var mirror := Vector3(1, 1, -1)
		var color := tint.darkened(0.12 * (1.0 - t))
		g.face(a, b, q, color, Vector3.BACK, p)
		g.face(a * mirror, b * mirror, q * mirror, color, Vector3.FORWARD, p * mirror)
		g.face(p, q, q * mirror, P.EDGE, Vector3.LEFT, p * mirror)
		if i == 0:
			g.face(a, p, p * mirror, tint.darkened(0.25), Vector3.DOWN, a * mirror)
		if i == 5:
			g.face(b, q, q * mirror, tint, Vector3.UP, b * mirror)


static func _knife(g: G) -> void:
	_shaft(g, 0.115)
	g.rod(Vector3(-0.085, 0.103, 0), Vector3(0.068, 0.103, 0), 0.016, 0.016, P.BRASS)
	for s: float in [-1, 1]:
		var p := Vector3(0, 0.111, 0.013 * s)
		var tip := Vector3(-0.018, 0.36, 0.0)
		for d: float in [-1, 1]:
			var corner := Vector3(d * 0.034, 0.111, 0)
			g.face(p, corner, Vector3(d * 0.027 - 0.006, 0.29, 0), P.STEEL if d > 0 else P.EDGE, Vector3.BACK * s, tip)
	g.rod(Vector3.UP * 0.108, Vector3.UP * 0.13, 0.03, 0.028, P.IRON)


static func _spear(g: G) -> void:
	var dir := Vector3(-0.32, 0.83, -0.66).normalized()
	g.rod(-dir * 0.21, dir * 0.42, 0.026, 0.021, P.HANDLE)
	g.rod(dir * 0.392, dir * 0.57, 0.034, 0.001, P.PAPER, 6)
	for i in 7:
		var a := dir * (0.31 + 0.012 * i)
		g.rod(a, a + dir * 0.012, 0.028, 0.025, P.LEATHER if i % 2 else P.BARK)
