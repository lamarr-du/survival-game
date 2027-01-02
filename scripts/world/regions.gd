extends RefCounted
## 四片外圈共用两米采样。中央接缝锁在九米，主峰两侧各留一道山口。
const G = preload("res://scripts/assets/geometry.gd")
const Config = preload("res://scripts/core/game_config.gd")
const EDGE := int(Config.WORLD_GROUND_SIZE / 2.0)
const CORE := 192
const STEP := 2
const N := int(2 * EDGE / STEP) + 1
const HOME := "松林丘陵"
const SNOW := "北境雪岭"
const FIELD := "东部草原"
const WOODS := "西部密林"
const MARSH := "芦苇湿地"
const SAND := "赤砂丘陵"
const POSTS := [Vector2(-17, -400), Vector2(258, 400)]
const DEPOTS := [Vector2(-5, -9), Vector2(5, -9)]
static var grid := PackedFloat32Array()


static func reserve(p: Vector2) -> bool:
	for c: Vector2 in POSTS:
		if p.distance_squared_to(c) < 100:
			return true
	for c: Vector2 in DEPOTS:
		if p.distance_squared_to(c) < 12:
			return true
	return false


static func region(p: Vector2) -> String:
	if maxf(absf(p.x), absf(p.y)) < CORE:
		return HOME
	if p.y < -182 + 14 * sin(p.x / 32):
		return SNOW
	if p.y > 95 + 35 * sin(p.x / 60):
		return MARSH if p.x < 28 + 18 * sin(p.y / 36) else SAND
	return WOODS if p.x < 0 else FIELD


static func trail(p: Vector2) -> float:
	var n := maxf(absf(p.x - 19 * sin((p.y + 192) / 28)), p.y + 180.0)
	var ew := maxf(absf(p.y - 13 * sin((absf(p.x) - 192) / 26)), 180.0 - absf(p.x))
	var se := maxf(absf(p.x - (p.y * 0.68 + 15 * sin(p.y / 35))), maxf(180.0 - p.y, -p.x))
	return minf(ew, minf(n, se))


static func _raw(x: float, z: float) -> float:
	var d := maxf(absf(x), absf(z)) - CORE
	var ripple := sin(0.088 * x + 0.04 * z) + cos(z * 0.083)
	var h := 9.0 + ripple * 2.7
	if z < -CORE:
		var peak := 0.55 + 0.45 * cos(x * 0.047 + sin(z * 0.044))
		h += minf(83, (-z - CORE) * 0.51) * (0.44 + 0.56 * peak)
	if z > 42:
		var wave := 0.5 + 0.5 * sin(x * 0.105 + 2.0 * cos(z * 0.057))
		var dunes := 7 + 9 * wave + 2.4 * ripple
		var mud := 4 + ripple * 0.85 + cos(x * 0.17 - z * 0.13) * 0.44
		h = lerpf(h, lerpf(mud, dunes, smoothstep(-20, 80, x)), smoothstep(42, 165, z))
	return lerpf(9.0, h, smoothstep(0, 24, d))


static func _height(x: float, z: float) -> float:
	for c: Vector2 in POSTS:
		var d := Vector2(x, z).distance_to(c)
		if d < 20:
			return lerpf(_raw(c.x, c.y), _raw(x, z), smoothstep(8, 20, d))
	return _raw(x, z)


static func prepare() -> void:
	if not grid.is_empty():
		return
	grid.resize(N * N)
	for row in N:
		var z := row * STEP - EDGE
		for col in N:
			var x := col * STEP - EDGE
			grid[row * N + col] = 9.0 if max(abs(x), abs(z)) <= CORE else _height(x, z)
	for axis in [1, N]:
		for line in N:
			var base: int = line * (N if axis == 1 else 1)
			for i in range(1, N):
				var k: int = base + axis * i
				grid[k] = minf(grid[k], grid[k - axis] + 0.57 * STEP)
			for i in range(N - 2, -1, -1):
				var k: int = base + axis * i
				grid[k] = minf(grid[k], grid[k + axis] + 0.57 * STEP)

	# 全局限坡可能削低山峰一侧。在最终高度场上以平台边界为基准，
	# 两向约束高低差，保持每个轴上的最大坡度，车、帐篷和火堆共用地基。
	for c: Vector2 in POSTS:
		var h := sample(c.x, c.y)
		for row in N:
			var dz := maxf(0, absf(row * STEP - EDGE - c.y) - 8)
			if dz > 180:
				continue
			for col in N:
				var dx := maxf(0, absf(col * STEP - EDGE - c.x) - 8)
				var step := (dx + dz) * 0.57
				var k := row * N + col
				grid[k] = clampf(grid[k], h - step, h + step)


static func sample(x: float, z: float) -> float:
	var u := clampf((x + EDGE) / STEP, 0, N - 1)
	var v := clampf((z + EDGE) / STEP, 0, N - 1)
	var i := mini(int(u), N - 2)
	var j := mini(int(v), N - 2)
	u -= i
	v -= j
	var k := j * N + i
	if u + v <= 1:
		return grid[k] * (1 - u - v) + grid[k + 1] * u + grid[k + N] * v
	return grid[k + N + 1] * (u + v - 1) + grid[k + N] * (1 - u) + grid[k + 1] * (1 - v)


static func build(body: StaticBody3D) -> void:
	_strip(body, -EDGE, -EDGE, EDGE, -CORE)
	_strip(body, -EDGE, CORE, EDGE, EDGE)
	_strip(body, -EDGE, -CORE, -CORE, CORE)
	_strip(body, CORE, -CORE, EDGE, CORE)


static func _strip(body: StaticBody3D, x0: int, z0: int, x1: int, z1: int) -> void:
	var key := "belt_%d_%d" % [x0, z0]
	var geo := G.new()
	var w := int((x1 - x0) / STEP) + 1
	var data := PackedFloat32Array()
	var draw := not G.meshes.has(key) and DisplayServer.get_name() != "headless"
	for z in range(z0, z1 + 1, STEP):
		for x in range(x0, x1 + 1, STEP):
			var h := sample(x, z)
			data.append(h / STEP)
			if not draw:
				continue
			var k := geo.vertices.size()
			var dx := sample(x - STEP, z) - sample(x + STEP, z)
			var dz := sample(x, z - STEP) - sample(x, z + STEP)
			var n := Vector3(dx, 2 * STEP, dz).normalized()
			geo.point(Vector3(x, h, z), n, Color(minf(trail(Vector2(x,z)) / 6, 1), 0, 0))
			if x < x1 and z < z1:
				geo.indices.append_array(PackedInt32Array([k,k+1,k+w,k+1,k+w+1,k+w]))
	var shape := HeightMapShape3D.new()
	shape.map_width = w
	shape.map_depth = int((z1 - z0) / STEP) + 1
	shape.map_data = data
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.scale = Vector3.ONE * STEP
	collision.position = Vector3(x0 + x1, 0, z0 + z1) * 0.5
	body.add_child(collision)
	if draw:
		geo.bake(key, "meadow")
	if G.meshes.has(key):
		G.mount(body, G.meshes[key], key, Vector3.ZERO, false)


static func _plant(zone: String) -> ArrayMesh:
	var key := "plant_" + zone
	if G.meshes.has(key):
		return G.meshes[key]
	var g := G.new()
	if zone == SAND:
		g.rod(Vector3.DOWN * 0.12, Vector3.UP * 1.55, 0.16, 0.12, Color("508458"), 7)
		for dir in [-1, 1]:
			var a := Vector3(0, 0.65 + 0.17 * dir, 0)
			var b := a + Vector3(0.36 * dir, 0.08, 0)
			g.rod(a, b, 0.09, 0.09, Color("43784c"), 6)
			g.rod(b, b + Vector3.UP * 0.39, 0.1, 0.07, Color("67904a"), 6)
			g.rod(b + Vector3.UP * 0.39, b + Vector3.UP * 0.47, 0.07, 0.04, Color("ed704a"), 5)
	else:
		for i in 8:
			var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
			var base := dir * i * 0.053
			var tip := base + dir * 0.17 + Vector3.UP * (0.32 + 0.15 * sin(i))
			var tint := Color("d3ae51") if zone == FIELD else Color("537c37")
			if zone == MARSH and i % 3 == 0:
				tip.y += 0.7
				g.rod(tip, tip + Vector3.UP * 0.27, 0.045, 0.04, Color("8a4529"), 4)
			g.face(base - Vector3.DOWN.cross(dir) * 0.08, tip, base + Vector3.DOWN.cross(dir) * 0.08, tint, dir)
	return g.bake(key)


static func dress(parent: Node3D, land: Script) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41417
	for x in range(-EDGE, EDGE, 32):
		for z in range(-EDGE, EDGE, 32):
			var center := Vector2(x+16, z+16)
			var zone := region(center)
			if zone == HOME or zone == SNOW:
				continue
			var plants: Array[Transform3D] = []
			for i in (10 if zone == SAND else 220):
				var p := Vector2(x + rng.randf() * 32, z + rng.randf() * 32)
				if reserve(p) or trail(p) < 2.4 or region(p) != zone:
					continue
				var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 1.5))
				plants.append(Transform3D(basis, Vector3(p.x, sample(p.x, p.y), p.y)))
			land.batch(parent, _plant(zone), plants, "flora_%d_%d" % [x, z])
