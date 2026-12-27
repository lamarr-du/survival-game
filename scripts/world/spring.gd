extends StaticBody3D
## 门前小径旁的石砌泉池。水面与提示标记由程序生成，蓄水量由随身水瓶决定。
const Config = preload("res://scripts/core/game_config.gd")
const G = preload("res://scripts/assets/geometry.gd")
const P = preload("res://scripts/assets/palette_config.gd")

var _ripple: MeshInstance3D
var _phase := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(Config.LAYER_WORLD, true)
	set_collision_layer_value(Config.LAYER_INTERACTABLE, true)
	var shape := CylinderShape3D.new()
	shape.radius = 0.92
	shape.height = 0.62
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 0.31
	add_child(col)
	# 水柱也能瞄准，避免准星落在出水口下方时提示消失。
	var stream := CollisionShape3D.new()
	var spout := BoxShape3D.new()
	spout.size = Vector3(0.25, 0.58, 0.45)
	stream.shape = spout
	stream.position = Vector3(0, 0.89, -0.30)
	add_child(stream)
	var post := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.66, 1.28, 0.32)
	post.shape = box
	post.position = Vector3(0, 1.22, -0.65)
	add_child(post)
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	if not G.meshes.has("spring_pool"):
		_build_meshes()
	G.mount(self, G.meshes["spring_pool"], "StonePool")
	G.mount(self, G.meshes["spring_water"], "SpringWater", Vector3.ZERO, false)
	_ripple = G.mount(self, G.meshes["spring_ring"], "Ripple", Vector3(0, 0.535, -0.17), false)


func _build_meshes() -> void:
	var pool := G.new()
	for i in 14:
		var angle := TAU * i / 14.0
		var radial := Vector3.BACK.rotated(Vector3.UP, angle)
		pool.box(radial * 0.79 + Vector3.UP * 0.25, Vector3(0.38, 0.61, 0.31),
			P.STONE[i % 4], Vector3(0, angle, 0))
		pool.box(radial * 0.79 + Vector3.UP * 0.59, Vector3(0.37, 0.10, 0.34),
			P.STONE[(i + 2) % 4], Vector3(0, angle, 0))
	pool.box(Vector3(0, 0.87, -0.7), Vector3(0.24, 1.84, 0.25), P.BARK)
	pool.box(Vector3(0, 1.54, -0.67), Vector3(0.69, 0.63, 0.15), P.TRIM)
	pool.box(Vector3(0, 1.54, -0.58), Vector3(0.59, 0.54, 0.05), P.RIDGE)
	pool.box(Vector3(0, 1.12, -0.4), Vector3(0.18, 0.13, 0.56), P.PLANK[1])
	pool.box(Vector3(0, 1.12, -0.19), Vector3(0.19, 0.14, 0.06), P.BRASS)
	pool.bake("spring_pool")
	var water := G.new()
	water.oval(Vector3(0, 0.47, 0), Vector3(1.54, 0.12, 1.54), Color("38bcd3"), Vector3.ZERO, 24)
	water.rod(Vector3(0, 1.07, -0.17), Vector3(0, 0.50, -0.17), 0.046, 0.062, P.ICE)
	water.spindle(Vector3(0, 1.52, -0.54), Vector3(0.3, 0.4, 0.1), P.ICE,
		[Vector4(0.01,-0.43,0,0), Vector4(0.41,-0.26,0,0), Vector4(0.45,0,0,0), Vector4(0.01,0.55,0,0)])
	water.bake("spring_water", "light")
	var ring := G.new()
	for i in 16:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 16.0)
		ring.rod(a, b, 0.035, 0.035, P.ICE, 4)
	ring.bake("spring_ring", "light")


func _process(delta: float) -> void:
	_phase = fmod(_phase + delta, 1.0)
	_ripple.scale = Vector3.ONE * (0.08 + _phase * 0.34)


func get_interact_info() -> Dictionary:
	return {"valid": true, "kind": "station", "station_type": "spring",
		"action": "装满水瓶", "name": "林间泉眼"}


func interact(player: Node) -> bool:
	return player.get_survival_stats().refill_water()
