extends RefCounted

# One indexed surface per rigid part. Helpers take full dimensions in metres.
static var meshes: Dictionary[String, ArrayMesh] = {}
static var materials: Dictionary[String, Material] = {}
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var frame := Transform3D.IDENTITY

func point(pos: Vector3, normal: Vector3, color: Color) -> void:
	vertices.append(frame * pos)
	normals.append(frame.basis * normal)
	colors.append(color)


func face(a: Vector3, b: Vector3, c: Vector3, tint: Color, out: Vector3, d: Vector3 = Vector3.INF) -> void:
	var n := (c - a).cross(b - a).normalized()
	var flip := n.dot(out) < 0.0
	if flip:
		n = -n
	var k := vertices.size()
	point(a, n, tint)
	point(b, n, tint)
	point(c, n, tint)
	indices.append(k)
	indices.append(k + (2 if flip else 1))
	indices.append(k + (1 if flip else 2))
	if d != Vector3.INF:
		point(d, n, tint)
		indices.append(k)
		indices.append(k + (3 if flip else 2))
		indices.append(k + (2 if flip else 3))


func box(p: Vector3, size: Vector3, tint: Color, rot := Vector3.ZERO) -> void:
	var axes := Basis.from_euler(rot).scaled_local(size * 0.5)
	for i in 3:
		var u := axes[(i + 1) % 3]
		var v := axes[(i + 2) % 3]
		for signum: float in [-1.0, 1.0]:
			var n := axes[i] * signum
			var center := p + n
			face(center - u - v, center + u - v, center + u + v, tint, n, center - u + v)


# A section is (radius, vertical offset, horizontal shift, depth shift).
func spindle(p: Vector3, size: Vector3, tint: Color, sections: Array, sides := 9,
		rot := Vector3.ZERO, smoothness := 0.55, variation := 0.0) -> void:
	var axes := Basis.from_euler(rot)
	var start := vertices.size()
	for j in sections.size():
		var ring: Vector4 = sections[j]
		var prev: Vector4 = sections[maxi(0, j - 1)]
		var next: Vector4 = sections[mini(j + 1, sections.size() - 1)]
		var slope := (prev.x - next.x) / maxf(0.001, next.y - prev.y)
		for i in sides:
			var ang := TAU * float(i) / sides
			var radial := Vector3(cos(ang), 0, sin(ang))
			var noise := sin(i * 173.8 + j * 712.3)
			var local := radial * ring.x * (1.0 + noise * variation) + Vector3(ring.z, ring.y, ring.w)
			var n := ((radial + Vector3.UP * slope) / size).normalized()
			var col := tint.darkened(clampf((0.5 - ring.y) * 0.16 + noise * variation * 0.4, 0.0, 0.5))
			if smoothness > 0.0:
				point(p + axes * (local * size), axes * n, col)
				if j > 0:
					var k := start + (j - 1) * sides + i
					var l := start + (j - 1) * sides + (i + 1) % sides
					indices.append_array(PackedInt32Array([k, l, k + sides, l, l + sides, k + sides]))
			elif j > 0:
				var a := ang + TAU / sides
				var r2 := Vector3(cos(a), 0, sin(a))
				var s := Vector3(ring.z, ring.y, ring.w)
				var t := Vector3(prev.z, prev.y, prev.w)
				var r := ring.x * (1.0 + noise * variation)
				var q := prev.x * (1.0 + noise * variation)
				face(p + axes * ((radial * q + t) * size), p + axes * ((r2 * q + t) * size),
					p + axes * ((r2 * r + s) * size), col, axes * n, p + axes * ((radial * r + s) * size))


const OVAL := [Vector4(0.001, -0.5, 0, 0), Vector4(0.32, -0.39, 0, 0), Vector4(0.475, -0.155, 0, 0),
	Vector4(0.475, 0.155, 0, 0), Vector4(0.32, 0.39, 0, 0), Vector4(0.001, 0.5, 0, 0)]

func oval(p: Vector3, size: Vector3, tint: Color, rot := Vector3.ZERO, sides := 10) -> void:
	spindle(p, size, tint, OVAL, sides, rot)


func rod(a: Vector3, b: Vector3, radius: float, tip: float, tint: Color, sides := 9) -> void:
	var y := (b - a).normalized()
	var x := (Vector3.FORWARD if absf(y.z) < 0.96 else Vector3.RIGHT).cross(y).normalized()
	var rot := Basis(x, y, x.cross(y)).get_euler()
	spindle((a + b) * 0.5, Vector3(1, (b - a).length(), 1), tint,
		[Vector4(0.001, -0.5, 0, 0), Vector4(radius, -0.499, 0, 0), Vector4(tip, 0.499, 0, 0), Vector4(0.001, 0.5, 0, 0)], sides, rot, 0.0)


func bake(key: String, style := "lit") -> ArrayMesh:
	if meshes.has(key):
		return meshes[key]
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	mesh.surface_set_material(0, material(style))
	meshes[key] = mesh
	return mesh


static func material(style: String) -> Material:
	if not materials.has(style):
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.95
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		if style == "light":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if style == "metal":
			mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			mat.metallic = 0.36
			mat.roughness = 0.28
		materials[style] = mat
	return materials[style]


static func shader_material(key: String, shader: Shader) -> ShaderMaterial:
	if not materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = shader
		materials[key] = mat
	return materials[key] as ShaderMaterial


static func mount(parent: Node3D, mesh: Mesh, label: String, pos := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.position = pos
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func flash(key: String, tint: Color) -> StandardMaterial3D:
	if not materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = tint
		materials[key] = mat
	return materials[key] as StandardMaterial3D
