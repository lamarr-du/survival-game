extends Node3D
const G = preload("res://scripts/assets/geometry.gd")
const P = preload("res://scripts/assets/palette_config.gd")
const Action = preload("res://scripts/world/field_action.gd")
const SITES := {
	"tower": [Vector2(13, -95), "山脊瞭望塔", {"bread": 1}, "从塔上往西南看，过木桥后沿湖西岸找红顶小屋。"],
	"hut": [Vector2(-88, 47), "猎人小屋", {"bread": 1, "fur": 1}, "贴西岸向北走，过桥头再走二十米。矿工在坡上留了棚子。"],
	"mine": [Vector2(-88, -21), "旧矿工营地", {"stone": 3}, "棚子西边有露天铁矿，记得带石斧。双峰东侧有座木塔。"],
}
const ORES := [Vector2(-97, -21), Vector2(-98, -14), Vector2(-104, -20)]
const WEST := [Vector2(-85, 43), Vector2(-85, 26), Vector2(-80, 15), Vector2(-80, 0), Vector2(-85, -17)]
const RIDGE := [Vector2(4, -96), Vector2(8, -91), Vector2(13, -91)]
var sites: Dictionary = {}


static func reserve(p: Vector2) -> bool:
	for data: Array in SITES.values():
		if p.distance_squared_to(data[0]) < 49:
			return true
	return false


static func foundation(p: Vector2, h: float, terrain: Script) -> float:
	for data: Array in SITES.values():
		var c: Vector2 = data[0]
		var d := p.distance_squared_to(c)
		if d < 64:
			return lerpf(terrain.height(c.x, c.y), h, smoothstep(4, 8, sqrt(d)))
	return h


static func block(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var col := CollisionShape3D.new()
	col.shape = box
	col.position = center
	body.add_child(col)


static func action(body: Node3D, title: String, verb: String, pos: Vector3, fn: Callable,
		size := Vector3(1.35, 1.0, 0.9)) -> StaticBody3D:
	var target := Action.new(title, verb, fn, size)
	target.position = pos
	body.add_child(target)
	return target


func build(land: Script) -> void:
	for id: String in SITES:
		var p: Vector2 = SITES[id][0]
		var body := StaticBody3D.new()
		body.name = id
		body.position = Vector3(p.x, land.altitude(p.x, p.y), p.y)
		add_child(body)
		sites[id] = body
		var geo := G.new()
		var chest := Vector3(0, 0.46, 2.2)
		if id == "tower":
			_tower(geo, body)
			chest = Vector3(0, 7.46, -0.7)
		else:
			_shed(geo, body, id == "hut")
		geo.box(chest, Vector3(1.3, 0.86, 0.82), P.PLANK[0])
		geo.box(chest + Vector3.UP * 0.32, Vector3(1.38, 0.15, 0.89), P.TRIM)
		for side: int in [-1, 1]:
			geo.box(chest + Vector3.RIGHT * 0.44 * side, Vector3(0.09, 0.9, 0.9), P.BRASS)
		geo.box(chest + Vector3(0, 0.12, 0.45), Vector3(0.23, 0.24, 0.06), P.BRASS)
		block(body, chest, Vector3(1.3, 0.86, 0.82))
		var target := action(body, SITES[id][1], "搜寻", chest, _search.bind(id))
		target.name = "Cache"
		G.mount(body, geo.bake("site_" + id), "Model")


func _tower(g: RefCounted, body: StaticBody3D) -> void:
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			var pos := Vector3(x * 1.7, 3.6, z * 1.7)
			g.box(pos, Vector3(0.31, 9.2, 0.31), P.BARK)
			block(body, pos, Vector3(0.31, 9.2, 0.31))
		for side: int in [-1, 1]:
			g.rod(Vector3(1.7 * x, 0, side * 1.7), Vector3(1.7 * x, 6.7, -side * 1.7), 0.1, 0.13, P.PLANK[0])
		g.box(Vector3(x * 1.8, 7.92, 0), Vector3(0.15, 0.18, 4), P.TRIM)
		g.box(Vector3(x * 1.8, 7.46, 0), Vector3(0.13, 0.14, 3.8), P.PLANK[1])
		block(body, Vector3(x * 1.8, 7.52, 0), Vector3(0.18, 1.08, 4.0))
		g.box(Vector3(x * 1.25, 7.92, 1.8), Vector3(1.2, 0.18, 0.15), P.TRIM)
		g.box(Vector3(x * 1.25, 7.46, 1.8), Vector3(1.2, 0.14, 0.13), P.PLANK[1])
		block(body, Vector3(x * 1.25, 7.52, 1.8), Vector3(1.2, 1.08, 0.18))
		g.box(Vector3(x * 0.46, 3.8, 2.01), Vector3(0.12, 8.4, 0.16), P.PLANK[1])
	g.box(Vector3(0, 7.92, -1.8), Vector3(3.75, 0.18, 0.15), P.TRIM)
	g.box(Vector3(0, 7.46, -1.8), Vector3(3.55, 0.14, 0.13), P.PLANK[1])
	block(body, Vector3(0, 7.52, -1.8), Vector3(3.8, 1.08, 0.18))
	for i in 19:
		g.box(Vector3(0, 0.25 + i * 0.38, 2.06), Vector3(1, 0.1, 0.14), P.PLANK[2])
	g.box(Vector3(0, 6.85, 0), Vector3(4, 0.3, 4), P.PLANK[0])
	block(body, Vector3(0, 6.85, 0), Vector3(4, 0.3, 4))
	g.box(Vector3(-1.7, 9, -1.7), Vector3(0.1, 3.5, 0.1), P.TRIM)
	g.box(Vector3(-0.79, 10.1, -1.7), Vector3(1.8, 1.1, 0.07), P.HURT)
	action(body, "木梯", "登塔", Vector3(0, 1.4, 2.1), _climb.bind(body, true), Vector3(1.2, 2.7, 0.5))
	action(body, "木梯", "下塔", Vector3(0, 7.6, 2.0), _climb.bind(body, false), Vector3(1.2, 1.5, 0.6))


func _climb(player: Node3D, body: StaticBody3D, up: bool) -> bool:
	var offset := Vector3(0, 7.04, 1.1) if up else Vector3(0, 0.12, 3.1)
	var yaw := 0.0 if up else PI
	var pitch := -0.42 if up else -0.12
	player.restore_pose(body.position + offset, yaw, pitch, Vector3.ZERO)
	return true


func _shed(g: RefCounted, body: StaticBody3D, hut: bool) -> void:
	for side: int in [-1, 1]:
		for z: int in [-1, 1]:
			var post := Vector3(side * 2.3, 1.2, z * 1.65)
			g.box(post, Vector3(0.25, 3.6, 0.25), P.BARK)
			block(body, post, Vector3(0.25, 3.6, 0.25))
		g.box(Vector3(side * 1.36, 3.38, 0), Vector3(3.1, 0.2, 4.6),
			Color("b14e35") if hut else P.RIDGE, Vector3(0, 0, -side * 0.37))
		if hut:
			block(body, Vector3(side * 2.3, 1.3, 0), Vector3(0.2, 3, 3.5))
			for i in 10:
				g.box(Vector3(side * 2.3, 0.12 + i * 0.29, 0), Vector3(0.23, 0.27, 3.5), P.PLANK[i % 3])
	for i in 10:
		g.box(Vector3(0, 0.1 + i * 0.29, -1.7), Vector3(4.8, 0.27, 0.23), P.PLANK[i % 3])
	block(body, Vector3(0, 1.3, -1.7), Vector3(4.8, 3, 0.23))
	if not hut:
		g.box(Vector3(0, 1, -1.54), Vector3(2.5, 2.2, 0.12), P.ORE)
		for i in 3:
			g.box(Vector3(0, 0.45 + i * 0.7, -1.42), Vector3(3, 0.27, 0.1), P.BARK, Vector3(0, 0, 0.19 * (i - 1)))


func _search(_player: Node, id: String) -> bool:
	var world := get_parent()
	var info: Array = SITES[id]
	if not world.discoveries.has(id):
		world.discoveries[id] = true
		get_node("/root/EventBus").items_gained.emit(info[2], info[1])
		world.get_parent().chat_channel.field_note(info[1], info[3])
	else:
		get_node("/root/EventBus").toast_requested.emit(info[3], "info")
	return true
