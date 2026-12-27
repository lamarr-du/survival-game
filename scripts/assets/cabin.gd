extends RefCounted

const G = preload("res://scripts/assets/geometry.gd")
const P = preload("res://scripts/assets/palette_config.gd")
const GLASS = preload("res://scripts/assets/window.gdshader")
var wood: G
var glass: G
var lights: G
var rng := RandomNumberGenerator.new()
var tier: int
var h: float
var r: float
var thick: float
var door: float
var entrance: float
var tone: Color
var lamp_pos: Vector3
var lantern: OmniLight3D
var inside: OmniLight3D
var pane: ShaderMaterial

func prepare(cfg: Dictionary) -> void:
	tier = cfg.level
	h = cfg.wall_height
	r = cfg.interior_size * 0.5
	thick = cfg.wall_thickness
	door = cfg.door_width * 0.5
	entrance = cfg.door_height
	tone = P.PLANK[tier]
	rng.seed = 4211 + tier
	pane = G.shader_material("pane", GLASS)
	pane.set_shader_parameter("warmth", P.LAMP)
	pane.set_shader_parameter("amber", P.LIGHT)
	var key := "cabin_%d" % tier
	lamp_pos = Vector3(door + 0.12, entrance - 0.17, -r - thick - 0.19)
	if not G.meshes.has(key):
		wood = G.new()
		glass = G.new()
		lights = G.new()
		_floor()
		for i in 4:
			wood.frame = Transform3D(Basis(Vector3.UP, i * PI * 0.5), Vector3.ZERO)
			glass.frame = wood.frame
			_wall(i)
		wood.frame = Transform3D.IDENTITY
		_roof()
		_lamp(lamp_pos)
		_lamp(Vector3(0, h - 0.23, 0.44))
		wood.bake(key)
		glass.bake(key + "_glass", "pane")
		lights.bake(key + "_lamps", "light")
		wood = null
		glass = null
		lights = null


func build(root: Node3D, cfg: Dictionary) -> MeshInstance3D:
	prepare(cfg)
	var key := "cabin_%d" % tier
	root.position.y = 0.02
	var shell := G.mount(root, G.meshes[key], "joinery")
	G.mount(root, G.meshes[key + "_glass"], "windows", Vector3.ZERO, false)
	G.mount(root, G.meshes[key + "_lamps"], "lanterns", Vector3.ZERO, false)
	lantern = lamp_light(root, lamp_pos + Vector3(0, -0.18, -0.13), 3.3)
	inside = lamp_light(root, Vector3(0, h - 0.5, 0.44), r * 1.7 + 1.5)
	light_level(0.0, 0.0)
	return shell


static func lamp_light(parent: Node3D, at: Vector3, radius: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = P.LIGHT
	light.omni_range = radius
	light.omni_attenuation = 1.6
	light.shadow_enabled = false
	parent.add_child(light)
	return light


func light_level(night: float, dusk: float) -> void:
	var evening := 0.46 * dusk + 0.54 * night
	lantern.light_energy = 0.12 + 1.32 * evening
	inside.light_energy = (0.69 + 0.13 * tier) * (1.0 + 0.8 * evening)
	pane.set_shader_parameter("evening", evening)


func _floor() -> void:
	var n := 12 + 2 * tier
	var pitch := r * 2 / n
	wood.box(Vector3(0, -0.055, 0), Vector3((r + thick) * 2, 0.094, (r + thick) * 2), P.TRIM)
	for i in n:
		var x := -r + pitch * (i + 0.5)
		var tint := P.FLOOR_WOOD.lightened(rng.randf() * 0.16)
		if tier == 3:
			for j in 8:
				wood.box(Vector3(x, -0.027, (j - 3.5) * r / 4), Vector3(pitch - 0.006, 0.054, r / 4 - 0.006), P.STONE[(i + j * 3) % 4].lerp(P.STONE[1], 0.5))
		else:
			wood.box(Vector3(x, -0.027, 0), Vector3(pitch - 0.005, 0.054, 2 * r), tint)
	if tier >= 1:
		wood.box(Vector3(0, 0.003, 0.22), Vector3(1.54, 0.006, 1.85), P.CUFF)
		for side: float in [-1, 1]:
			for k in 2:
				wood.box(Vector3(0, 0.007, 0.22 + (0.78 + k * 0.06) * side), Vector3(1.54, 0.002, 0.023), P.PAPER)
			for j in 20:
				wood.box(Vector3((j - 9.5) * 0.076, 0.003, 0.22 + 0.94 * side), Vector3(0.045, 0.005, 0.06), P.PAPER)
		for i in 3:
			wood.box(Vector3((i - 1) * 0.4, 0.007, 0.22), Vector3(0.23, 0.002, 0.23), P.BRASS, Vector3(0, PI / 4, 0))


func _wall(side: int) -> void:
	var z := -r - thick * 0.5
	var count := 9 if tier != 3 else 10
	var step := h / count
	var y0 := step * 4
	var y1 := step * 7
	var ww := 0.42 + 0.068 * tier
	var wx := 0.0
	if side == 1 or side == 2:
		wx = minf(r - ww - 0.14, 1.16)
	if side == 0:
		ww = (r - door) * 0.29
		wx = (r + door) * 0.5
	var centers: Array[float] = [wx]
	if side == 0:
		centers = [-wx, wx]
	for i in count:
		var y := step * (i + 0.5)
		var spans: Array[Vector2] = [Vector2(-r, r)]
		if side == 0:
			spans = [Vector2(-r, -door), Vector2(door, r)]
		if i >= 4 and i < 7:
			spans = [Vector2(-r, centers[0] - ww), Vector2(centers[0] + ww, r)]
			if side == 0:
				spans = [Vector2(-r, -wx - ww), Vector2(-wx + ww, -door), Vector2(door, wx - ww), Vector2(wx + ww, r)]
		for span: Vector2 in spans:
			_course(span.x, span.y, y, z, step, i)
	for x in centers:
		var frame_tint := P.TRIM.darkened(0.18)
		for signum: float in [-1, 1]:
			wood.box(Vector3(x + signum * ww, (y0 + y1) * 0.5, z), Vector3(0.069, y1 - y0, thick + 0.085), frame_tint)
			wood.box(Vector3(x, (y0 + y1) * 0.5 + signum * 1.5 * step, z), Vector3(ww * 2 + 0.18, 0.083, thick + 0.15), P.TRIM)
		wood.box(Vector3(x, (y0 + y1) * 0.5, z), Vector3(0.041, y1 - y0, 0.075), frame_tint)
		wood.box(Vector3(x, (y0 + y1) * 0.5, z), Vector3(2 * ww, 0.045, 0.075), frame_tint)
		glass.face(Vector3(x - ww, y0, z), Vector3(x + ww, y0, z), Vector3(x + ww, y1, z), P.LAMP, Vector3.FORWARD, Vector3(x - ww, y1, z))
		if tier == 0:
			wood.box(Vector3(x, y0 + 0.24, z - thick * 0.5 - 0.04), Vector3(ww * 2 + 0.16, 0.10, 0.04), tone, Vector3(0, 0, 0.28))
	var post := thick + 0.064
	var corner := Vector3(-z, h * 0.5, z)
	wood.box(corner, Vector3(post, h, post), P.TRIM)
	for y: float in [0.09, h - 0.09]:
		wood.box(Vector3(-z, y, z), Vector3(post + 0.04, 0.17, post + 0.04), P.IRON if tier > 1 else P.TRIM.darkened(0.15))
	wood.box(Vector3(0, h - 0.075, z), Vector3(r * 2, 0.15, thick + 0.05), P.TRIM)
	if side == 0:
		wood.box(Vector3(0, (entrance + h) * 0.5, z), Vector3(door * 2, h - entrance, thick), P.TRIM)
		wood.box(Vector3(0, 0.009, z), Vector3(door * 2, 0.02, thick + 0.21), P.FLOOR_WOOD)
		for s: float in [-1, 1]:
			wood.box(Vector3(s * (door + 0.046), entrance * 0.5, z), Vector3(0.092, entrance, thick + 0.07), P.TRIM)
		wood.box(Vector3(0, entrance + 0.095, z), Vector3(door * 2 + 0.31, 0.18, thick + 0.09), P.BARK)


func _course(a: float, b: float, y: float, z: float, step: float, row: int) -> void:
	var width := b - a
	if width <= 0:
		return
	var p := Vector3((a + b) * 0.5, y, z)
	var col := tone.darkened(rng.randf_range(0.0, 0.18))
	if tier == 3:
		wood.box(p, Vector3(width, step, thick - 0.04), P.ORE)
		var left := a
		while left < b - 0.01:
			var right := minf(b, left + (0.41 if row % 2 and left == a else rng.randf_range(0.57, 0.96)))
			if b - right < 0.23:
				right = b
			var block := P.STONE[rng.randi() % 4] as Color
			var depth := thick + rng.randf_range(0, 0.022)
			var center := Vector3((left + right) * 0.5, y, z)
			wood.box(center, Vector3(right - left - 0.012, step - 0.014, depth), block)
			wood.box(center + Vector3.UP * (step * 0.44), Vector3(right - left - 0.036, 0.02, depth + 0.002), block.lightened(0.14))
			left = right
		return
	if tier == 2:
		wood.rod(Vector3(a, y, z), Vector3(b, y, z), step * 0.51, step * 0.51, col, 12)
		wood.box(p, Vector3(width, step, thick * 0.76), P.TRIM)
		return
	var gap := rng.randf_range(0.012, 0.035) if tier == 0 else 0.006
	var tilt := rng.randf_range(-0.018, 0.018) if tier == 0 else 0.0
	var rot := Vector3(0, 0, tilt)
	if tier == 1:
		wood.box(p, Vector3(width, step, thick - 0.05), P.TRIM)
	wood.box(p, Vector3(width, step - gap, thick), col, rot)
	wood.box(p + Vector3.UP * ((step - gap) * 0.5 - 0.01), Vector3(width, 0.014, thick + 0.002), col.lightened(0.14), rot)
	if width > 0.45:
		for i in 5:
			var center := p + Vector3(width * rng.randf_range(-0.26, 0.26), step * rng.randf_range(-0.38, 0.38), 0)
			wood.box(center, Vector3(width * rng.randf_range(0.06, 0.43), rng.randf_range(0.003, 0.012), thick + 0.003), col.darkened(0.1), rot)
		for s: float in [-1, 1]:
			wood.box(p + Vector3.RIGHT * s * (width * 0.5 - 0.085), Vector3(0.024, 0.024, thick + 0.006), P.IRON)


func _roof() -> void:
	var span := r + thick + 0.26
	var rise := 1.11 + 0.18 * tier
	var slope := rise / (r + thick)
	var angle := atan(slope)
	var ridge := h + rise
	var tiles := 12 + tier * 3
	var pitch := 2 * span / tiles
	for s: float in [-1, 1]:
		var tilt := Vector3(angle * s, 0, 0)
		var at := Vector3(0, ridge - slope * span * 0.5, s * span * 0.5)
		var length := span / cos(angle)
		wood.box(at, Vector3(2 * span, 0.096, length), P.TRIM, tilt)
		for i in tiles:
			var x := -span + pitch * (i + 0.5)
			var color: Color = P.TILE[tier].lightened(rng.randf() * 0.16)
			wood.box(at + Vector3(x, 0.07, 0), Vector3(pitch - 0.009, 0.087, length + (rng.randf() * 0.1 if tier == 0 else 0.0)), color, tilt)
			if tier >= 2:
				wood.box(at + Vector3(x - pitch * 0.46, 0.116, 0), Vector3(0.032, 0.05, length), P.TILE[tier], tilt)
		wood.box(Vector3(0, ridge - slope * span, s * span), Vector3(2 * span + 0.1, 0.15, 0.11), P.TRIM)
		for signum: float in [-1, 1]:
			wood.box(at + Vector3(signum * span, 0.017, 0), Vector3(0.14, 0.23, length + 0.18), P.TRIM, tilt)
		for idx in 16:
			var z := r * ((idx + 0.5) / 8.0 - 1.0)
			var size_y := rise - absf(z) * slope
			wood.box(Vector3(s * (r + thick * 0.5), h + size_y / 2, z), Vector3(thick, size_y + 0.06, r / 8.0), P.BARK.lightened(rng.randf() * 0.09))
		wood.box(Vector3(s * (r + thick), h + rise * 0.41, 0), Vector3(0.078, 0.36, 0.39), P.IRON)
	wood.box(Vector3(0, ridge + 0.08, 0), Vector3(span * 2 + 0.29, 0.165, 0.21), P.TRIM)
	for i in 3:
		wood.box(Vector3((i - 1) * r * 0.73, h - 0.068, 0), Vector3(0.15, 0.15, 2 * r), P.TRIM)
	wood.box(Vector3(0, h + 0.042, 0), Vector3(2 * r, 0.084, 2 * r), P.FLOOR_WOOD)
	if tier >= 1:
		var eave := Vector3(0, h - 0.14, -r - thick - 0.45)
		wood.box(eave, Vector3(2 * span, 0.094, 1.04), P.TILE[tier], Vector3(-0.22, 0, 0))
		for i in tiles:
			var stripe := eave + Vector3(-span + (i + 0.5) * pitch, 0.051, 0)
			wood.box(stripe, Vector3(pitch - 0.006, 0.041, 1.04), P.TILE[tier].lightened(rng.randf() * 0.11), Vector3(-0.22, 0, 0))
		wood.box(eave + Vector3(0, -0.13, -0.52), Vector3(2 * span, 0.12, 0.11), P.TRIM)
		for s: float in [-1, 1]:
			# 门廊的支柱贴墙，斜撑抬高到行走范围以上，保持屋外通道畅通。
			var pos := Vector3(s * (r - 0.11), 0, -r - thick - 0.095)
			wood.box(pos + Vector3.UP * (h - 0.08) * 0.5, Vector3(0.15, h - 0.08, 0.15), P.BARK)
			wood.box(pos + Vector3(0, h - 0.22, -0.41), Vector3(0.15, 0.13, 0.94), P.TRIM, Vector3(-0.22, 0, 0))
			wood.box(pos + Vector3(0, h - 0.49, -0.37), Vector3(0.1, 0.095, 0.9), P.BARK, Vector3(0.42, 0, 0))
			wood.box(pos + Vector3.UP * 0.14, Vector3(0.21, 0.28, 0.21), P.STONE[1])
		for i in 6:
			wood.box(Vector3(0, -0.005, -r - thick - (i + 0.5) * 0.178), Vector3(r * 2 + 0.28, 0.032, 0.17), P.FLOOR_WOOD.lightened(0.03 * (i % 3)))
	if tier >= 2:
		var chimney := Vector3(-r * 0.55, ridge + 0.18, 0.83)
		for i in range(-1, 7):
			wood.box(chimney + Vector3.UP * (i - 4) * 0.19, Vector3(0.4, 0.19, 0.4), P.STONE[i % 4])
		wood.box(chimney + Vector3.UP * 0.47, Vector3(0.52, 0.12, 0.52), P.ORE)


func _lamp(p: Vector3) -> void:
	wood.rod(p + Vector3.UP * 0.1, p + Vector3.UP * 0.22, 0.018, 0.018, P.IRON)
	wood.box(p + Vector3(0, 0.21, 0.103), Vector3(0.041, 0.035, 0.24), P.IRON)
	for s: float in [-1, 1]:
		wood.rod(p + Vector3.UP * s * 0.1, p + Vector3.UP * s * 0.153, 0.103, 0.054, P.IRON, 6)
		for d: float in [-1, 1]:
			wood.box(p + Vector3(0.071 * s, 0, 0.071 * d), Vector3(0.012, 0.21, 0.012), P.IRON)
	lights.box(p, Vector3(0.137, 0.2, 0.137), P.LAMP)


static func door_leaf(parent: Node3D, width: float, height: float, level: int) -> void:
	var key := "door_%d" % level
	if not G.meshes.has(key):
		var g := G.new()
		var trim := P.IRON if level == 3 else P.TRIM
		g.box(Vector3.ZERO, Vector3(width, height, 0.072), P.LEATHER)
		for i in 7:
			var x := width * (i - 3) / 7.0
			g.box(Vector3.RIGHT * x, Vector3(width / 7.0 - 0.007, height, 0.09), P.FLOOR_WOOD.lightened((i * 7 % 5) * 0.036))
		for s: float in [-1, 1]:
			var y := s * height * 0.32
			g.box(Vector3.UP * y, Vector3(width - 0.025, 0.115, 0.122), trim)
			for i in 4:
				g.box(Vector3(width * (i - 1.5) * 0.27, y, 0), Vector3(0.032, 0.032, 0.13), P.BRASS)
			g.box(Vector3(width * 0.36, -0.042, 0.056 * s), Vector3(0.096, 0.221, 0.025), P.IRON)
			g.oval(Vector3(width * 0.36, -0.035, 0.087 * s), Vector3(0.081, 0.081, 0.068), P.BRASS)
		g.box(Vector3.ZERO, Vector3(0.103, height * 0.76, 0.096), P.BARK, Vector3(0, 0, -0.59))
		g.bake(key)
	G.mount(parent, G.meshes[key], "door_leaf")


static func bench_tools(parent: Node3D, height: float, advanced: bool) -> void:
	var key := "forge_tools" if advanced else "bench_tools"
	if not G.meshes.has(key):
		var g := G.new()
		var metal := P.IRON if advanced else P.STONE[1]
		g.box(Vector3(0, 0.019, -0.25), Vector3(0.24, 0.038, 0.31), metal)
		g.box(Vector3(0, 0.072, -0.25), Vector3(0.14, 0.099, 0.21), metal)
		g.box(Vector3(0, 0.142, -0.25), Vector3(0.22, 0.055, 0.41), metal.lightened(0.14))
		g.rod(Vector3(0, 0.136, -0.425), Vector3(0, 0.17, -0.601), 0.056, 0.015, metal)
		g.box(Vector3(0.051, 0.004, 0.25), Vector3(0.4, 0.008, 0.445), P.PAPER, Vector3(0, 0.13, 0))
		g.rod(Vector3(-0.256, 0.035, 0.416), Vector3(0.093, 0.047, 0.159), 0.022, 0.017, P.BARK)
		g.box(Vector3(0.083, 0.049, 0.166), Vector3(0.078, 0.086, 0.21), P.STEEL, Vector3(0, 0.63, 0))
		for i in 4:
			var p := Vector3(-0.19 + 0.12 * i, -0.544, 0.4)
			g.rod(p, p + Vector3.FORWARD * 0.8, 0.055, 0.055, P.BARK.lightened(0.05 * i))
			g.rod(p, p + Vector3.BACK * 0.005, 0.055, 0.048, P.PAPER)
		g.bake(key)
	G.mount(parent, G.meshes[key], "tools", Vector3.UP * height)


static func plaque(parent: Node3D, level: int) -> void:
	var key := "plan_%d" % level
	if not G.meshes.has(key):
		var g := G.new()
		g.box(Vector3.ZERO, Vector3(0.065, 0.62, 0.68), P.TRIM)
		g.box(Vector3.RIGHT * 0.034, Vector3(0.044, 0.53, 0.59), P.CUFF)
		for s: float in [-1, 1]:
			g.box(Vector3(0.063, 0.089, s * 0.109), Vector3(0.02, 0.028, 0.272), P.PAPER, Vector3(0.56 * s, 0, 0))
			g.box(Vector3(0.063, -0.041, s * 0.164), Vector3(0.02, 0.193, 0.024), P.PAPER)
			g.box(Vector3(0.063, -0.055, s * 0.04), Vector3(0.02, 0.124, 0.021), P.PAPER)
			for t: float in [-1, 1]:
				g.oval(Vector3(0.055, 0.218 * t, 0.245 * s), Vector3.ONE * 0.034, P.BRASS)
		g.box(Vector3(0.062, -0.124, 0), Vector3(0.02, 0.022, 0.365), P.PAPER)
		for i in 4:
			g.box(Vector3(0.062, -0.198, (i - 1.5) * 0.089), Vector3(0.02, 0.021, 0.069), P.BRASS if i <= level else P.IRON)
		g.bake(key)
	G.mount(parent, G.meshes[key], "plan")
