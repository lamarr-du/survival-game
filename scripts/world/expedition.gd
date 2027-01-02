extends Node3D
## 野外驿站与道路。日出事件只结算一次，读档只恢复交互、碰撞和灯火。
const Land = preload("res://scripts/assets/landscape.gd")
const G = preload("res://scripts/assets/geometry.gd")
const P = preload("res://scripts/assets/palette_config.gd")
const Flame = preload("res://scripts/assets/flame.gd")
const Sites = Land.Sites
const R = Land.Regions
const NAMES := ["雪岭驿站", "赤砂驿站"]
const FARE_TIME := Land.Config.CART_FARE_TIME_SEC
var progress := {"bridge": false, "routes": [false, false], "fires": [0, 0]}
var game: Node
var clock: Node
var posts: Array[StaticBody3D] = []
var carts: Array[Node] = []
var flames: Array[Node3D] = []
var pits: Array[Node] = []
var bridge := StaticBody3D.new()
var planks := Node3D.new()
var deck_body := StaticBody3D.new()
var _warned := false
var _home_warning := false


func setup(session: Node) -> void:
	game = session
	clock = session.day_night_cycle
	for i in 2:
		_station(i)
	_bridge()
	restore(progress)
	EventBus.day_started.connect(_dawn)
	EventBus.phase_changed.connect(_warning)
	EventBus.shelter_damaged.connect(_under_attack)


func _exit_tree() -> void:
	if EventBus.day_started.is_connected(_dawn):
		EventBus.day_started.disconnect(_dawn)
	if EventBus.phase_changed.is_connected(_warning):
		EventBus.phase_changed.disconnect(_warning)
	if EventBus.shelter_damaged.is_connected(_under_attack):
		EventBus.shelter_damaged.disconnect(_under_attack)


func _base(p: Vector2) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = Vector3(p.x, Land.altitude(p.x, p.y), p.y)
	add_child(body)
	return body


func _station(i: int) -> void:
	var post := _base(R.POSTS[i])
	posts.append(post)
	var g := G.new()
	var tint := Color("c44c27") if i == 0 else Color("25828a")
	for side in [-1, 1]:
		g.box(Vector3(1.06 * side, 1.54, -1.9), Vector3(3.84, 0.14, 4.6), tint, Vector3(0, 0, -side * 0.96))
		g.box(Vector3(2.12 * side, 0.06, -1.9), Vector3(0.19, 0.28, 4.7), P.BARK)
		Sites.block(post, Vector3(1.59 * side, 0.72, -1.9), Vector3(1.12, 1.7, 4.45))
	g.rod(Vector3(0, 3, 0.1), Vector3(0, 3, -4.2), 0.1, 0.1, P.BARK)
	g.box(Vector3(-3, 5, -3), Vector3(0.16, 11, 0.16), P.BARK)
	g.box(Vector3(-1.8, 9.4, -3), Vector3(2.5, 1.5, 0.12), tint)
	for k in 10:
		var pt := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 10) * 0.67
		g.oval(pt + Vector3(0, 0.12, 1.9), Vector3(0.45, 0.34, 0.42), P.STONE[k % 4], Vector3.ZERO, 5)
	for angle in [-0.85, 0.85]:
		g.box(Vector3(0, 0.15, 1.9), Vector3(1.1, 0.18, 0.2), P.BARK, Vector3(0, angle, 0))
	G.mount(post, g.bake("outpost_%d" % i), "Tent")
	var fire := Node3D.new()
	fire.position = Vector3(0, 0.15, 1.9)
	post.add_child(fire)
	Flame.add(fire, false)
	var light := OmniLight3D.new()
	light.position.y = 0.72
	light.omni_range = 8.0
	light.light_color = Color("ff9036")
	light.light_energy = 3
	fire.add_child(light)
	flames.append(fire)
	pits.append(Sites.action(post, NAMES[i], "生火 · 木材×3", Vector3(0, 0.38, 1.9), _light.bind(i)))
	_cart(post, i, false, Vector3(3.9, 0, 1.9), tint)
	_cart(_base(R.DEPOTS[i]), i, true, Vector3.ZERO, tint)


func _cart(base: StaticBody3D, i: int, home: bool, pos: Vector3, tint: Color) -> void:
	var g := G.new()
	g.box(Vector3(0, 0.57, 0), Vector3(1.52, 0.22, 1.48), P.PLANK[1])
	g.box(Vector3(0, 1, -0.57), Vector3(1.45, 0.73, 0.14), P.PLANK[2])
	g.box(Vector3(0, 1.04, -0.48), Vector3(1.18, 0.31, 0.06), tint)
	for side in [-1, 1]:
		g.box(Vector3(0.67 * side, 0.87, 0), Vector3(0.13, 0.52, 1.48), P.PLANK[0])
		g.box(Vector3(0.48 * side, 0.48, 0.9), Vector3(0.08, 0.09, 1.6), P.BARK)
		for dz in [-0.4, 0.4]:
			var hub := Vector3(0.82 * side, 0.32, dz)
			g.rod(hub - Vector3.RIGHT * 0.08, hub + Vector3.RIGHT * 0.08, 0.34, 0.34, P.BARK)
			g.rod(hub - Vector3.RIGHT * 0.11, hub + Vector3.RIGHT * 0.11, 0.12, 0.12, P.BRASS)
	G.mount(base, g.bake("cart_%d" % i), "Cart", pos)
	Sites.block(base, pos + Vector3.UP * 0.6, Vector3(1.7, 1.2, 1.48))
	var button := Sites.action(base, NAMES[i], "", pos + Vector3.UP * 0.84, _ride.bind(i, home), Vector3(1.8, 1.35, 1.6))
	carts.append(button)


func _bridge() -> void:
	add_child(bridge)
	bridge.position = Vector3(Land.River.X, 3.4, 17)
	bridge.add_child(planks)
	var g := G.new()
	for side in [-1, 1]:
		var x: float = side * 7.9
		g.box(Vector3(x, 0.65, -1.55), Vector3(0.19, 2.8, 0.19), P.BARK)
		g.box(Vector3(x, 1.28, -1.55), Vector3(1.35, 0.75, 0.14), P.PLANK[1])
		for angle in [-0.5, 0.5]:
			g.box(Vector3(x, 1.28, -1.45), Vector3(1.1, 0.11, 0.08), P.HURT, Vector3(0, 0, angle))
		g.box(Vector3(side * 6.8, -0.17, 0), Vector3(2.8, 0.3, 3.7), P.PLANK[0])
		Sites.action(bridge, "南岸断桥", "铺桥 · 木材×6", Vector3(x, 1.25, -1.55), _repair)
	G.mount(bridge, g.bake("broken"), "Ends")
	var deck := G.new()
	for j in 40:
		deck.box(Vector3(-7.8 + 0.4 * j, -0.1, 0), Vector3(0.39, 0.2, 3.8), P.PLANK[j % 3])
	for side in [-1, 1]:
		deck.box(Vector3(0, 0.86, 1.83 * side), Vector3(15.7, 0.14, 0.13), P.TRIM)
		for k in 7:
			deck.box(Vector3(k * 2.5 - 7.5, 0.25, 1.83 * side), Vector3(0.13, 1.6, 0.14), P.BARK)
	G.mount(planks, deck.bake("repaired"), "Boardwalk")
	planks.add_child(deck_body)
	Sites.block(deck_body, Vector3(0, -0.15, 0), Vector3(16, 0.3, 3.8))
	for side in [-1, 1]:
		Sites.block(deck_body, Vector3(0, 0.5, 1.83 * side), Vector3(15.7, 1, 0.14))


func restore(data: Dictionary) -> void:
	progress = data.duplicate(true)
	game.world_builder.get_ground_body().get_node("BridgeGap").disabled = progress.bridge
	planks.visible = progress.bridge
	deck_body.collision_layer = 1 if progress.bridge else 0
	for child in bridge.get_children():
		if child is Sites.Action:
			child.collision_layer = 0 if progress.bridge else 1 << (Land.Config.LAYER_INTERACTABLE - 1)
	for i in 2:
		flames[i].visible = progress.fires[i] == clock.current_day
		pits[i].verb = "查看营火" if flames[i].visible else "生火 · 木材×3"
		carts[i * 2].verb = "乘车回屋 · 12秒" if progress.routes[i] else "修车道 · 木材×6 铁矿×2"
		carts[i * 2 + 1].verb = "乘车出发 · 12秒" if progress.routes[i] else "查看路线"


func _repair(_player: Node) -> bool:
	if not progress.bridge and game.survival_stats.consume_items(Land.Config.SOUTH_BRIDGE_REPAIR_COST):
		progress.bridge = true
		restore(progress)
		EventBus.toast_requested.emit("南桥通了，沿南岸回屋更快", "success")
	else:
		EventBus.toast_requested.emit("铺桥需要 6 木材", "info")
	return true


func _tide() -> bool:
	return Land.Config.is_beast_tide_day(clock.current_day, clock.is_endless_mode)


## 估算当前夜晚玩家在远野过夜（无人值守）时原庇护所整晚预计承受的总耐久损失
func estimate_overnight_shelter_loss() -> int:
	if _tide():
		return 9999
	if clock.current_day <= Land.Config.SHIELD_DURATION_DAYS:
		return 0
	var cabin: Node = game.shelter_manager
	var def: int = int(cabin.defense)
	var mult: float = Land.Config.get_endless_stat_multiplier(clock.current_day) if clock.is_endless_mode else 1.0
	var pup_dmg := maxi(0, int(roundf(10.0 * mult)) - def)
	var adult_dmg := maxi(0, int(roundf(18.0 * mult)) - def) if clock.current_day >= 5 else 0
	var pup_count := 4 if clock.current_day == 4 else 3
	return pup_count * pup_dmg * 52 + adult_dmg * 60


func _emit_overnight_risk_toast(just_lit: bool) -> void:
	var loss := estimate_overnight_shelter_loss()
	var hp: int = int(game.shelter_manager.current_durability)
	var prefix := "营火已点燃 · " if just_lit else "半径 7 米内可取暖 · "
	if hp <= loss + Land.Config.REMOTE_OVERNIGHT_SAFETY_MARGIN:
		EventBus.toast_requested.emit(
			"%s警报：木屋当前耐久 %d（预计夜损约 %d），强行过夜极易失守，请趁入夜前搭车回屋！" % [prefix, hp, loss],
			"danger"
		)
	elif loss > 0:
		EventBus.toast_requested.emit(
			"%s木屋今晚预计受损约 %d（当前耐久 %d），天亮后请及时回屋修补" % [prefix, loss, hp],
			"warn"
		)
	else:
		EventBus.toast_requested.emit("%s守到天亮有补给，当前屋防可稳妥守夜" % prefix, "info")


func _light(_player: Node, i: int) -> bool:
	if _tide():
		EventBus.toast_requested.emit("兽潮会扑灭营火，今天须回屋守夜", "danger")
	elif flames[i].visible:
		_emit_overnight_risk_toast(false)
	elif clock.current_phase == "night":
		EventBus.toast_requested.emit("夜雾太浓，须在入夜前生火", "warn")
	elif game.survival_stats.consume_items(Land.Config.OUTPOST_FIRE_COST):
		progress.fires[i] = clock.current_day
		restore(progress)
		_emit_overnight_risk_toast(true)
	else:
		EventBus.toast_requested.emit("生火需要 3 木材", "info")
	return true


func _ride(player: Node3D, i: int, home: bool) -> bool:
	var stats: Node = game.survival_stats
	if not progress.routes[i]:
		if home:
			EventBus.toast_requested.emit(["向北翻过雪岭，约 400 米", "东南沿沙丘小径，约 480 米"][i] + "。到驿站修车道。", "info")
		elif stats.consume_items(Land.Config.CART_ROUTE_REPAIR_COST):
			progress.routes[i] = true
			restore(progress)
			EventBus.toast_requested.emit("车道已修通 · 两端按 E 搭车", "success")
		else:
			EventBus.toast_requested.emit("修车道需要 6 木材和 2 铁矿石", "info")
		return true
	var dusk_left: float = (13 - clock.day_elapsed_hours) * Land.Config.DUSK_DURATION_SEC
	var day_left: float = (12 - clock.day_elapsed_hours) * Land.Config.DAY_DURATION_SEC / 12
	if clock.current_phase == "night" or (home and day_left <= FARE_TIME) or (clock.current_phase == "dusk" and dusk_left <= FARE_TIME):
		EventBus.toast_requested.emit("出发须在白天，返程须在入夜前留足 12 秒", "warn")
		return true
	var p: Vector2 = R.POSTS[i] + Vector2(0, 4.4) if home else R.DEPOTS[i] + Vector2(0, 2.5)
	player.restore_pose(Vector3(p.x, Land.altitude(p.x, p.y) + 0.09, p.y), 0 if home else PI, -0.22, Vector3.ZERO)
	clock.advance_real_seconds(FARE_TIME)
	stats.advance_needs(FARE_TIME)
	EventBus.toast_requested.emit("抵达%s · 车程 12 秒" % [NAMES[i] if home else "木屋"], "info")
	return true


func _near(i: int) -> bool:
	return game.player.position.distance_to(flames[i].global_position) <= Land.Config.OUTPOST_FIRE_RADIUS


func _dawn(day: int) -> void:
	for i in 2:
		if progress.fires[i] > 0 and progress.fires[i] == day - 1 and _near(i):
			EventBus.items_gained.emit({"bread": 1, "iron_ore": 3} if i == 0 else {"bread": 1, "fur": 2}, NAMES[i])
		progress.fires[i] = 0
	restore(progress)


func _under_attack(_attack: int, damage: int, hp: int, _maximum: int, _blocked: bool) -> void:
	if not _home_warning and damage > 0 and game.player.position.length() > Land.Config.REMOTE_CAMP_DIST:
		_home_warning = true
		EventBus.toast_requested.emit("留守警报 · 木屋受损，剩余耐久 %d" % hp, "danger")


func _warning(_day: int, phase: String) -> void:
	_home_warning = false
	if phase == "dusk" and game.player.position.length() > Land.Config.REMOTE_CAMP_DIST:
		if _tide():
			EventBus.toast_requested.emit("兽潮将至，立即乘车回防！", "danger")
		else:
			var loss := estimate_overnight_shelter_loss()
			var hp: int = int(game.shelter_manager.current_durability)
			if hp <= loss + Land.Config.REMOTE_OVERNIGHT_SAFETY_MARGIN:
				EventBus.toast_requested.emit(
					"夜雾将至 · 木屋当前耐久 %d（预计夜损约 %d）不足以无人守夜，请尽快搭车回屋！" % [hp, loss],
					"danger"
				)
			else:
				EventBus.toast_requested.emit("夜雾将至 · 生火或搭车回屋，木屋仍会受袭", "warn")


func _physics_process(delta: float) -> void:
	var player: Node3D = game.player
	if player.is_game_over() or clock.is_paused:
		return
	player.camp_warmth = false
	player.trail_hint = ""
	var p := Vector2(player.position.x, player.position.z)
	var dist_home := p.length()
	if game.chat_channel != null and game.chat_channel.has_method("notify_exploration_distance"):
		game.chat_channel.notify_exploration_distance(dist_home)
	if dist_home < Land.Config.REMOTE_CAMP_DIST:
		_warned = false
		return
	var i := 0 if p.y < 0 else 1
	player.camp_warmth = flames[i].visible and _near(i)
	if _tide():
		player.trail_hint = "\n兽潮夜 · 回屋守备"
	elif p.y < -142 or (p.y > 125 and p.x > 0):
		var diff: Vector2 = R.POSTS[i] - p
		var local := player.to_local(posts[i].global_position)
		var sector := posmod(roundi(atan2(local.x, -local.z) * 4.0 / PI), 8)
		var dirs := ["前", "右前", "右", "右后", "后", "左后", "左", "左前"]
		player.trail_hint = "\n%s %s %d米" % [NAMES[i], dirs[sector], roundi(diff.length())]
	if clock.current_phase == "night" and not player.camp_warmth:
		if not _warned:
			EventBus.toast_requested.emit("夜雾侵袭 · 到营火旁或回屋！", "danger")
			_warned = true
		game.survival_stats.apply_damage(Land.Config.NIGHT_FOG_DAMAGE_PER_SEC * delta)
	else:
		_warned = false
