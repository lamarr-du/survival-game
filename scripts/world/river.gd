extends RefCounted

const G = preload("res://scripts/assets/geometry.gd")
const P = preload("res://scripts/assets/palette_config.gd")
const X := -60.0
const LEVEL := 3.0
const LAKE := Vector2(X, 50)
const FORD := -32.0
const APPROACH := [Vector2(-4, -4), Vector2(-19, -4), Vector2(-34, 0), Vector2(-83, 0)]
const SHORTCUT := [Vector2(-33, -49), Vector2(-44, -32), Vector2(-81, -32)]


static func shore(p: Vector2) -> float:
	var channel := absf(p.x - X) - 5.3 - 0.82 * sin(p.y * 0.23)
	return minf(maxf(channel, maxf(-66.0 - p.y, p.y - 51.0)), p.distance_to(LAKE) - 21.0)


static func carve(p: Vector2, base: float) -> float:
	var d := shore(p)
	if d > 12:
		return base
	var shallow := 1.0 - smoothstep(3, 6, absf(p.y - FORD))
	var bed := LEVEL + maxf(-1.75 + shallow * 1.4, d * 0.38)
	if minf(absf(p.y), absf(p.y - 17)) < 4 and d > 0:
		bed = minf(bed, LEVEL + 0.38 + maxf(d - 4, 0) * 0.2)
	return lerpf(bed, base, smoothstep(4, 12, d))


static func wading(pos: Vector3) -> bool:
	return pos.y < LEVEL - 0.04 and shore(Vector2(pos.x, pos.z)) < 0


# 先到同岸桥头或浅滩口，再横穿。目标在湖后时先绕开湖岸。
static func waypoint(pos: Vector3, goal: Vector3) -> Vector3:
	var a := Vector2(pos.x, pos.z)
	var b := Vector2(goal.x, goal.z)
	var side := signf(a.x - X)
	# 绕湖时先走到圆岸切线以外，沿南北岸前进，避免直指对岸。
	if a.y > 25 and b.y < 28 and absf(a.x - X) < 24:
		if a.y > 69 and absf(a.x - X) < 21:
			return Vector3(X + side * 26, pos.y, 74)
		if a.y > 30:
			return Vector3(X + side * 26, pos.y, minf(a.y, 48))
	if a.y < 74 and b.y > 70 and absf(b.x - X) < 21 and a.y > 14:
		return Vector3(X + side * 25, pos.y, 75 if absf(a.x - X) >= 23 else a.y)
	var cross_bank := (b.x - X) * side < 0
	if cross_bank and minf(a.y, b.y) < 71 and maxf(a.y, b.y) > -66:
		var crossing := FORD if a.y + b.y < FORD else 0.0
		if absf(a.y - crossing) > 1.2:
			if a.y > 27 and absf(a.x - X) < 22:
				return Vector3(X + side * 25, pos.y, a.y)
			return Vector3(X + side * 9, pos.y, crossing)
		return Vector3(X - side * 9, pos.y, crossing)
	if absf(a.x - X) < 7 and absf(b.x - X) > 7:
		for z: float in [0.0, FORD]:
			if absf(a.y - z) < 3:
				return Vector3(X + signf(b.x - X) * 9, pos.y, z)
	return goal


static func _block(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = center
	body.add_child(col)


static func build(body: StaticBody3D) -> void:
	for span: Vector2 in [Vector2(-66, FORD - 3), Vector2(FORD + 3, -1.9), Vector2(1.9, 15), Vector2(19, 43)]:
		_block(body, Vector3(X, LEVEL, (span.x + span.y) * 0.5), Vector3(7, 8, span.y - span.x))
	_block(body, Vector3(X, LEVEL, 17), Vector3(7, 8, 4))
	body.get_child(-1).name = "BridgeGap"
	var deep := CollisionShape3D.new()
	var lake := CylinderShape3D.new()
	lake.radius = 19.2
	lake.height = 8
	deep.shape = lake
	deep.position = Vector3(X, LEVEL, LAKE.y)
	body.add_child(deep)
	_block(body, Vector3(X, 3.25, 0), Vector3(16, 0.3, 3.9))
	for side: int in [-1, 1]:
		_block(body, Vector3(X, 3.88, side * 1.81), Vector3(15.6, 1.0, 0.16))
	if DisplayServer.get_name() == "headless":
		return
	if not G.meshes.has("timber_crossing"):
		_build_meshes()
	G.mount(body, G.meshes["timber_crossing"], "Footbridge")
	G.mount(body, G.meshes["river_surface"], "River", Vector3.ZERO, false)
	var falls := AudioStreamPlayer3D.new()
	falls.position = Vector3(X, 5, -65)
	falls.stream = preload("res://scripts/assets/sound_bank.gd").clip("cascade")
	falls.max_distance = 47
	falls.unit_size = 8
	falls.volume_db = -10
	falls.autoplay = true
	falls.tree_exiting.connect(falls.stop)
	body.add_child(falls)


static func _build_meshes() -> void:
	var wood := G.new()
	for i in 40:
		wood.box(Vector3(X - 7.8 + i * 0.4, 3.30, 0), Vector3(0.39, 0.2, 3.94),
			P.PLANK[i % 3].lerp(P.BARK, 0.24))
	for side: int in [-1, 1]:
		for i in 9:
			wood.box(Vector3(X - 7.8 + i * 1.95, 3.12, side * 1.81), Vector3(0.24, 2.95, 0.24), P.BARK)
			wood.box(Vector3(X - 7.8 + i * 1.95, 4.5, side * 1.81), Vector3(0.26, 0.08, 0.26), P.BRASS)
		for h: float in [3.16, 3.81, 4.32]:
			wood.box(Vector3(X, h, side * 1.81), Vector3(16, 0.16, 0.16), P.PLANK[0])
		for i in 11:
			wood.oval(Vector3(X - 5 + i, LEVEL, FORD + side * (2.6 + 0.24 * sin(i))),
				Vector3(0.72, 0.46, 0.51), P.STONE[2], Vector3.ZERO, 6)
	for i in 9:
		wood.oval(Vector3(X + i - 4, 4.0, -67), Vector3(3, 7 + cos(i), 3), P.STONE[i % 4], Vector3.ZERO, 7)
	wood.bake("timber_crossing")
	var water := G.new()
	for x in range(-83, -37):
		for z in range(-67, 73):
			if shore(Vector2(x, z)) > 1.6:
				continue
			var p := Vector3(x, LEVEL, z)
			water.face(p, p + Vector3.RIGHT, p + Vector3(1, 0, 1), Color.WHITE, Vector3.UP, p + Vector3.BACK)
	for i in 13:
		var foot := Vector3(X - 3.25 + i * 0.5, LEVEL, -63.6)
		var top := foot + Vector3(0, 4.85 + 0.22 * sin(i), -2.3)
		water.face(foot, foot + Vector3.RIGHT * 0.52, top + Vector3.RIGHT * 0.52, Color.WHITE, Vector3.BACK, top)
	G.shader_material("river", preload("res://scripts/assets/river.gdshader"))
	water.bake("river_surface", "river")
