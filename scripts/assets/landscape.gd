extends RefCounted

const G = preload("res://scripts/assets/geometry.gd")
const P = preload("res://scripts/assets/palette_config.gd")
const Config = preload("res://scripts/core/game_config.gd")
const GROUND = preload("res://scripts/assets/meadow.gdshader")
const WIND = preload("res://scripts/assets/breeze.gdshader")
const EXTENT := int(Config.WORLD_GROUND_SIZE / 2.0)
const SPRING_CENTER := Vector2(1.6, -7.2)
const SPRING_CLEAR_RADIUS := 1.5
const UNDERSTORY_GRID := 4
static var heights := PackedFloat32Array()

static func altitude(x: float, z: float) -> float:
	var d := Vector2(x, z).length()
	var knolls := 0.6 * sin(x * 0.28 + z * 0.17) + 0.46 * cos(z * 0.31 - x * 0.12) + 0.27 * sin(x * 0.47 - z * 0.35)
	return smoothstep(8.0, 25.0, d) * (knolls + 0.85) + smoothstep(31.0, 42.0, d) * 2.6


static func ground(body: StaticBody3D) -> void:
	var width := EXTENT * 2 + 1
	if not G.meshes.has("meadow"):
		var geo := G.new()
		for z in range(-EXTENT, EXTENT + 1):
			for x in range(-EXTENT, EXTENT + 1):
				var h := altitude(x, z)
				heights.append(h)
				var n := Vector3(altitude(x - 1, z) - altitude(x + 1, z), 2, altitude(x, z - 1) - altitude(x, z + 1)).normalized()
				geo.point(Vector3(x, h, z), n, Color.WHITE)
				if z < EXTENT and x < EXTENT:
					var k := geo.vertices.size() - 1
					geo.indices.append_array(PackedInt32Array([k, k + 1, k + width, k + 1, k + width + 1, k + width]))
		var mat := G.shader_material("meadow", GROUND)
		var noise := FastNoiseLite.new()
		noise.seed = Config.WORLD_LAYOUT_SEED
		noise.frequency = 0.038
		noise.fractal_octaves = 3
		if DisplayServer.get_name() != "headless":
			var field := noise.get_seamless_image(256, 256)
			field.generate_mipmaps()
			mat.set_shader_parameter("field", ImageTexture.create_from_image(field))
		mat.set_shader_parameter("grass", P.GRASS[1])
		mat.set_shader_parameter("shade", P.GRASS[0])
		mat.set_shader_parameter("sun", P.GRASS[2])
		mat.set_shader_parameter("clay", P.PATH[0])
		mat.set_shader_parameter("sand", P.PATH[1])
		geo.bake("meadow", "meadow")
	var shape := HeightMapShape3D.new()
	shape.map_width = width
	shape.map_depth = width
	shape.map_data = heights
	var collider := CollisionShape3D.new()
	collider.name = "GroundCollision"
	collider.shape = shape
	body.add_child(collider)
	G.mount(body, G.meshes["meadow"], "GroundMesh", Vector3.ZERO, false)


# Branch tips hang down in groups, with a lighter shoulder and dark underside.
static func pine(variant: int, distant := false) -> ArrayMesh:
	var key := "pine_%d_%d" % [variant, int(distant)]
	if G.meshes.has(key):
		return G.meshes[key]
	var geo := G.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 410 + variant
	geo.rod(Vector3.DOWN * 0.25, Vector3.UP * 4.8, 0.33, 0.11, P.BARK, 9)
	if not distant:
		for i in 7:
			var radial := Vector3.RIGHT.rotated(Vector3.UP, i * 0.91)
			geo.rod(radial * 0.71 - Vector3.UP * 0.08, radial * 0.17 + Vector3.UP * rng.randf_range(0.42, 0.87), 0.11, 0.135, P.BARK, 5)
			geo.rod(radial * 0.21 + Vector3.UP * 2.55, radial * 0.79 + Vector3.UP * 2.92, 0.11, 0.06, P.BARK, 5)
	for tier in (4 if distant else 5):
		var t := tier / 4.0
		var h := 2.62 + t * 4.15
		var radius := 1.94 - t * 1.17
		var offset := Vector3(0.23 * sin(variant * 10.0) * t, 0, 0.14 * t)
		var base: Color = P.NEEDLE[variant].lerp(P.TIPS[variant], t * 0.47)
		if distant:
			base = base.lerp(P.RIDGE, 0.38)
		var count := 12 if distant else 36
		var start := geo.vertices.size()
		for i in count:
			var a := TAU * i / count + tier * 0.67
			var ray := Vector3(cos(a), 0, sin(a))
			var lobe := (i % 3 == 1)
			var length := rng.randf_range(0.94, 1.11) if lobe else rng.randf_range(0.76, 0.95)
			var dip := -0.19 if lobe else 0.09
			var tip := h + dip + rng.randf_range(-0.18, 0.18)
			var col := base.lerp(P.TIPS[variant], rng.randf_range(0.0, 0.27))
			var normal := (ray + Vector3.UP * 0.68).normalized()
			geo.point(offset + Vector3.UP * (h + 0.11), Vector3.DOWN, base.darkened(0.54))
			geo.point(offset + ray * length * radius + Vector3.UP * tip, normal, col.darkened(0.19))
			geo.point(offset + ray * length * radius * 0.67 + Vector3.UP * (h + 0.51 + dip * 0.35), normal, col)
			geo.point(offset + ray * 0.39 * radius + Vector3.UP * (h + 1.04), normal, col.lerp(P.TIPS[variant], 0.29))
			geo.point(offset + Vector3.UP * (h + 2.03), normal, base.lightened(0.17))
		for i in count:
			for j in 4:
				var k := start + i * 5 + j
				var l := start + ((i + 1) % count) * 5 + j
				geo.indices.append_array(PackedInt32Array([k, l, k + 1, l, l + 1, k + 1]))
	return geo.bake(key)


static func stones(ore: bool, variant: int, seams := false) -> ArrayMesh:
	var key := "rock_%d_%d_%d" % [int(ore), variant, int(seams)]
	if G.meshes.has(key):
		return G.meshes[key]
	var geo := G.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 205 + variant
	if seams:
		for i in 9:
			var radial := Vector3.RIGHT.rotated(Vector3.UP, 0.70 * i)
			var foot := radial * 0.39 + Vector3.UP * 0.31
			var end := radial * 0.54 + Vector3.UP * rng.randf_range(0.59, 0.86)
			geo.rod(foot, end, 0.16, 0.073, P.VEIN if i % 3 else P.RUST, 5)
			geo.rod(end, end + Vector3.UP * 0.025, 0.074, 0.046, P.EDGE, 5)
	else:
		for i in 7:
			var big := i == 0
			var scale := (1.15 if ore else 1.0) if big else rng.randf_range(0.24, 0.55)
			var center := Vector3.UP * scale * 0.32
			if not big:
				center += Vector3.RIGHT.rotated(Vector3.UP, i * 1.05) * 0.55
			var tint: Color = P.ORE.lightened(i * 0.023) if ore else P.STONE[(variant + i) % 4]
			geo.spindle(center, Vector3(1.12, 0.96, 1.0) * scale, tint,
				[Vector4(0.43, -0.48, 0, 0), Vector4(0.54, 0, 0, 0), Vector4(0.39, 0.29, 0.05, 0),
				Vector4(0.24, 0.46, 0.02, 0), Vector4(0.001, 0.47, 0.02, 0)], 7, Vector3(0.14, i * 1.71 + variant, -0.18), 0.0)
	return geo.bake(key, "metal" if seams else "lit")


static func tuft(kind: int) -> ArrayMesh:
	var key := "tuft_%d" % kind
	if G.meshes.has(key):
		return G.meshes[key]
	var geo := G.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 143 + kind
	if kind == 2:
		geo.spindle(Vector3.ZERO, Vector3(0.16, 0.12, 0.12), P.STONE[0], G.OVAL, 5, Vector3.ZERO, 0.0)
		return geo.bake(key)
	if kind == 1:
		for i in 3:
			var end := Vector3(i * 0.121 - 0.12, rng.randf_range(0.17, 0.32), sin(i * 3.7) * 0.12)
			geo.rod(Vector3.ZERO, end, 0.007, 0.006, P.LEAF, 3)
			for j in 5:
				var d := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 5)
				geo.face(end, end + d * 0.062 + Vector3.UP * 0.023, end + d.rotated(Vector3.UP, 1.0) * 0.062 + Vector3.UP * 0.023, P.BLOOM[0 if i < 2 else 1], Vector3.UP)
		geo.bake(key, "breeze")
		return G.meshes[key]
	var bush := kind == 3
	for i in (18 if bush else 8):
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var foot := dir * rng.randf_range(0.0, 0.24) - Vector3.UP * 0.035
		var w := dir.cross(Vector3.UP) * (0.105 if bush else rng.randf_range(0.015, 0.051))
		var stem := Vector3.UP * rng.randf_range(0.12, 0.33) * (1.85 if bush else 1.0)
		var bend := dir * rng.randf_range(0.06, 0.21)
		var col: Color = (P.LEAF if bush else P.GRASS[1]).lerp(P.GRASS[2], rng.randf() * 0.52)
		var k := geo.vertices.size()
		for signum: float in [-1, 1]:
			geo.point(foot + w * signum, Vector3.UP, col.darkened(0.38))
			geo.point(foot + stem * 0.58 + bend * 0.29 + w * signum * (1.2 if bush else 0.58), Vector3.UP, col)
		geo.point(foot + bend + stem, Vector3.UP, col.lightened(0.11))
		geo.indices.append_array(PackedInt32Array([k, k + 1, k + 2, k + 1, k + 3, k + 2, k + 1, k + 4, k + 3]))
	return geo.bake(key, "breeze")


static func dress(parent: Node3D) -> void:
	G.shader_material("breeze", WIND)
	var rng := RandomNumberGenerator.new()
	rng.seed = 78453
	var span: float = float(EXTENT * 2)
	var cell_count := UNDERSTORY_GRID * UNDERSTORY_GRID
	for kind in 4:
		var chunks: Array = []
		for _cell in cell_count:
			var bucket: Array[Transform3D] = []
			chunks.append(bucket)
		for i in [23000, 1250, 2400, 2900][kind]:
			var x := rng.randf_range(1 - EXTENT, EXTENT - 1)
			var z := rng.randf_range(1 - EXTENT, EXTENT - 1)
			var d := Vector2(x, z).length()
			var road := minf(maxf(absf(x - sin(z * 0.37) * smoothstep(3, 11, -z) * 2.6), z + 2), absf(z + 14 + sin(0.38 * x) * 1.7) + 0.43)
			var patch := sin(x * 0.84 + z * 0.28) + cos(z * 1.2 - x * 0.48)
			if d < 3.55 or (absf(x) < 3.6 and z > -4.55 and z < 3.6) or Vector2(x, z).distance_to(SPRING_CENTER) < SPRING_CLEAR_RADIUS:
				continue
			if kind != 2 and road < rng.randf_range(0.7, 1.48):
				continue
			if kind == 3 and (patch < 0.2 or d < 5.4):
				continue
			var s := rng.randf_range(0.6, 1.48)
			if kind == 0:
				s *= 0.92 + patch * 0.23
			var pos := Vector3(x, altitude(x, z), z)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)
			var cx := clampi(int(floorf((x + EXTENT) / span * UNDERSTORY_GRID)), 0, UNDERSTORY_GRID - 1)
			var cz := clampi(int(floorf((z + EXTENT) / span * UNDERSTORY_GRID)), 0, UNDERSTORY_GRID - 1)
			(chunks[cz * UNDERSTORY_GRID + cx] as Array[Transform3D]).append(Transform3D(basis, pos))
		var mesh := tuft(kind)
		for cz in UNDERSTORY_GRID:
			for cx in UNDERSTORY_GRID:
				var cell: Array[Transform3D] = chunks[cz * UNDERSTORY_GRID + cx]
				if not cell.is_empty():
					batch(parent, mesh, cell, "understory_%d_%d_%d" % [kind, cx, cz])
	_build_ridge(parent)
	for variant in 4:
		var trees: Array[Transform3D] = []
		for i in 120:
			var pos := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + rng.randf()) / 120.0)
			pos *= rng.randf_range(EXTENT + 9.0, EXTENT + 24.0) / maxf(absf(pos.x), absf(pos.z))
			pos.y = rng.randf_range(-2.0, 1.4)
			var s := rng.randf_range(1.05, 2.9)
			trees.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), pos))
		batch(parent, pine(variant, true), trees, "tree_line_%d" % variant)


static func _build_ridge(parent: Node3D) -> void:
	# 连续岩脊压住地形切口，远景松林仅露出树冠。
	if not G.meshes.has("ridge"):
		var geo := G.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = Config.WORLD_LAYOUT_SEED + 45
		for side in 4:
			var angle := side * PI * 0.5
			for i in range(-EXTENT, EXTENT + 1, 2):
				var p := Vector3(i, 0, EXTENT + 0.75).rotated(Vector3.UP, angle)
				p.y = altitude(p.x, p.z) - 0.4
				var size := Vector3(rng.randf_range(4.6, 6.2), rng.randf_range(4.8, 7.5), 4.3)
				var tint: Color = P.STONE[rng.randi_range(0, 3)]
				var rot := Vector3(0, angle + rng.randf_range(-0.16, 0.16), 0)
				geo.spindle(p, size, tint,
					[Vector4(0.56, -0.65, 0, 0), Vector4(0.53, 0.18, -0.04, 0),
					Vector4(0.45, 0.4, 0.03, 0), Vector4(0.49, 0.44, 0.03, 0),
					Vector4(0.37, 0.69, 0.04, 0), Vector4(0.01, 0.76, 0, 0)],
					8, rot, 0.0)
				var foot := p + Vector3.FORWARD.rotated(Vector3.UP, angle) * 1.85
				geo.spindle(foot, Vector3(3.1, rng.randf_range(1.5, 3.3), 1.85), tint.darkened(0.16),
					[Vector4(0.54, -0.9, 0, 0), Vector4(0.46, 0.31, 0, 0),
					Vector4(0.25, 0.48, 0.07, 0), Vector4(0.001, 0.51, 0, 0)], 7, rot, 0.0)
		geo.bake("ridge")
	G.mount(parent, G.meshes["ridge"], "Ridge", Vector3.ZERO, false)


static func batch(parent: Node3D, mesh: Mesh, instances: Array[Transform3D], label: String) -> void:
	if instances.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = instances.size()
	var mesh_aabb := mesh.get_aabb()
	var bounds := instances[0] * mesh_aabb
	for i in instances.size():
		var xform := instances[i]
		multi.set_instance_transform(i, xform)
		bounds = bounds.merge(xform * mesh_aabb)
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = multi
	node.custom_aabb = bounds.grow(0.5)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
