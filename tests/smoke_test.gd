extends SceneTree
## Slice 1 云端无头自动化冒烟测试脚本
## 运行方式：godot --headless --path . --script res://tests/smoke_test.gd

const Config = preload("res://scripts/core/game_config.gd")

var _failed: bool = false
var _safe_zone_events: Array[bool] = []


func _initialize() -> void:
	call_deferred("_run_all_tests")


func _run_all_tests() -> void:
	print("=== Slice 1 Headless Smoke Test Start ===")

	# 1. 基础渲染配置与输入映射校验
	var render_method: String = String(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))
	_assert_eq(render_method, "gl_compatibility", "rendering_method 必须锁定为 gl_compatibility")

	var required_actions: Array[String] = [
		"move_forward",
		"move_back",
		"move_left",
		"move_right",
		"jump",
		"interact",
	]
	for action_name: String in required_actions:
		_assert_true(InputMap.has_action(action_name), "缺少输入映射: %s" % action_name)
		_assert_true(
			InputMap.action_get_events(action_name).size() > 0,
			"输入映射未绑定按键事件: %s" % action_name
		)

	# 2. 校验 Autoload EventBus 已注册
	var event_bus: Node = root.get_node_or_null("EventBus")
	_assert_true(event_bus != null, "Autoload EventBus 未加载")
	if _failed:
		quit(1)
		return

	# 3. 实例化主场景 res://scenes/main.tscn
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_assert_true(packed != null, "无法加载 res://scenes/main.tscn")
	if _failed:
		quit(1)
		return

	var main_scene: Node3D = packed.instantiate() as Node3D
	_assert_true(main_scene != null, "无法实例化 Main 场景")
	root.add_child(main_scene)

	# 等待物理帧初始化完成
	await _step_physics_frames(3)

	# 4. 校验核心节点存在
	var world_builder: Node3D = main_scene.get_node_or_null("WorldBuilder") as Node3D
	var shelter_manager: Node3D = main_scene.get_node_or_null("ShelterManager") as Node3D
	var shelter_shield: Node3D = main_scene.get_node_or_null("ShelterShield") as Node3D
	var player: CharacterBody3D = main_scene.get_node_or_null("Player") as CharacterBody3D
	var hud: CanvasLayer = main_scene.get_node_or_null("HUD") as CanvasLayer

	_assert_true(world_builder != null, "缺少 WorldBuilder 节点")
	_assert_true(shelter_manager != null, "缺少 ShelterManager 节点")
	_assert_true(shelter_shield != null, "缺少 ShelterShield 节点")
	_assert_true(player != null, "缺少 Player 节点")
	_assert_true(hud != null, "缺少 HUD 节点")
	if _failed:
		quit(1)
		return

	# 5. 校验 Lv0 破旧的小木屋配置与玩家出生位置
	_assert_eq(shelter_manager.get_current_level(), 0, "初始庇护所等级应为 Lv0")
	_assert_eq(shelter_manager.get_shelter_name(), "破旧的小木屋", "Lv0 名称必须为 破旧的小木屋")
	_assert_true(
		is_equal_approx(shelter_manager.get_interior_size(), 3.0),
		"Lv0 室内尺寸应为 3.0m"
	)
	_assert_true(
		absf(player.global_position.x) < 1.2 and absf(player.global_position.z) < 1.2,
		"玩家应出生在 Lv0 小木屋内部中心附近"
	)
	_assert_true(player.get_camera() != null, "Player 缺少 Camera3D")

	# 6. 校验灰盒世界树木数量、位置及低开销环境参数
	var tree_count: int = world_builder.get_tree_count()
	_assert_true(tree_count >= 15 and tree_count <= 25, "灰盒树数量应在 15-25 之间，实际=%d" % tree_count)
	for tree_child: Node in world_builder.get_trees_root().get_children():
		var tree_body: StaticBody3D = tree_child as StaticBody3D
		_assert_true(tree_body != null, "灰盒树节点应为 StaticBody3D")
		if tree_body != null:
			_assert_true(tree_body.get_collision_layer_value(Config.LAYER_WORLD), "灰盒树应在 Layer 1 world")
			_assert_true(not tree_body.get_collision_layer_value(Config.LAYER_INTERACTABLE), "Slice 1 灰盒树不应开启 Layer 3 interactable")
			var dist_xz: float = Vector2(tree_body.position.x, tree_body.position.z).length()
			_assert_true(dist_xz > Config.SHIELD_RADIUS + 1.0, "灰盒树应分布在保护罩外围")

	var world_env: WorldEnvironment = world_builder.get_world_environment()
	_assert_true(world_env != null and world_env.environment != null, "缺少 WorldEnvironment")
	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		_assert_true(env.fog_enabled, "白天远景薄雾应开启")
		_assert_true(not env.volumetric_fog_enabled, "禁止开启 Volumetric Fog")
		_assert_true(not env.sdfgi_enabled, "禁止开启 SDFGI")
		_assert_true(not env.ssao_enabled, "禁止开启 SSAO")

	# 7. 校验物理碰撞层严格符合 AGENTS.md
	var ground_body: StaticBody3D = world_builder.get_ground_body()
	_assert_true(ground_body.get_collision_layer_value(Config.LAYER_WORLD), "地面应在 Layer 1 world")
	_assert_true(not ground_body.get_collision_layer_value(Config.LAYER_PLAYER), "地面不应在 Layer 2")

	var shelter_body: StaticBody3D = shelter_manager.get_structure_root().get_node_or_null("ShelterWorldBody") as StaticBody3D
	_assert_true(shelter_body != null, "缺少 ShelterWorldBody")
	if shelter_body != null:
		_assert_true(shelter_body.get_collision_layer_value(Config.LAYER_WORLD), "庇护所墙体地板应在 Layer 1 world")
		_assert_true(not shelter_body.get_collision_layer_value(Config.LAYER_INTERACTABLE), "Slice 1 庇护所不应开启 Layer 3 interactable")

	# Player: Layer 2, Mask Layer 1, 绝不与 Layer 6 碰撞
	_assert_true(player.get_collision_layer_value(Config.LAYER_PLAYER), "玩家应在 Layer 2 player")
	_assert_true(not player.get_collision_layer_value(Config.LAYER_WORLD), "玩家不应在 Layer 1 world")
	_assert_true(player.get_collision_mask_value(Config.LAYER_WORLD), "玩家应与 Layer 1 world 碰撞")
	_assert_true(not player.get_collision_mask_value(Config.LAYER_SHIELD_BARRIER), "玩家绝不能与 Layer 6 shield_barrier 碰撞")

	# Shield SafeZone Area3D: Layer 4, Mask Layer 2
	var safe_area: Area3D = shelter_shield.safe_zone_area
	_assert_true(safe_area != null, "缺少 SafeZoneArea")
	_assert_true(safe_area.get_collision_layer_value(Config.LAYER_SAFE_ZONE), "SafeZoneArea 应在 Layer 4 safe_zone")
	_assert_true(safe_area.get_collision_mask_value(Config.LAYER_PLAYER), "SafeZoneArea 应检测 Layer 2 player")

	# Shield Barrier StaticBody3D: Layer 6, Mask Layer 5, 绝不阻挡 Layer 2
	var barrier_body: StaticBody3D = shelter_shield.barrier_body
	_assert_true(barrier_body != null, "缺少 ShieldBarrierBody")
	_assert_true(barrier_body.get_collision_layer_value(Config.LAYER_SHIELD_BARRIER), "ShieldBarrierBody 应在 Layer 6 shield_barrier")
	_assert_true(not barrier_body.get_collision_layer_value(Config.LAYER_WORLD), "ShieldBarrierBody 不应在 Layer 1 world")
	_assert_true(barrier_body.get_collision_mask_value(Config.LAYER_ENEMY), "ShieldBarrierBody 应面向 Layer 5 enemy")
	_assert_true(not barrier_body.get_collision_mask_value(Config.LAYER_PLAYER), "ShieldBarrierBody 绝不能阻挡 Layer 2 player")

	# 8. 实测物理空间校验：门框可顺畅通行、玩家无阻挡穿越 4.5m 保护罩、Layer 5 野怪被 Layer 6 物理拦截
	var doorway_blocked: bool = player.test_move(
		Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 0.0)),
		Vector3(0.0, 0.0, -3.0)
	)
	_assert_true(not doorway_blocked, "玩家走出 Lv0 木屋门框时不应被卡住")

	var player_blocked_by_shield: bool = player.test_move(
		Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, -4.0)),
		Vector3(0.0, 0.0, -1.5)
	)
	_assert_true(not player_blocked_by_shield, "玩家穿越保护罩边界时不应被物理阻挡")

	var dummy_enemy := CharacterBody3D.new()
	dummy_enemy.collision_layer = 0
	dummy_enemy.collision_mask = 0
	dummy_enemy.set_collision_layer_value(Config.LAYER_ENEMY, true)
	dummy_enemy.set_collision_mask_value(Config.LAYER_WORLD, true)
	dummy_enemy.set_collision_mask_value(Config.LAYER_SHIELD_BARRIER, true)
	var enemy_col := CollisionShape3D.new()
	var enemy_shape := CapsuleShape3D.new()
	enemy_shape.radius = 0.35
	enemy_shape.height = 1.0
	enemy_col.shape = enemy_shape
	dummy_enemy.add_child(enemy_col)
	main_scene.add_child(dummy_enemy)
	await _step_physics_frames(2)

	var enemy_blocked_by_shield: bool = dummy_enemy.test_move(
		Transform3D(Basis.IDENTITY, Vector3(0.0, 0.8, -5.8)),
		Vector3(0.0, 0.0, 2.5)
	)
	_assert_true(enemy_blocked_by_shield, "Layer 5 野怪撞击保护罩边界时应被 Layer 6 拦截")
	dummy_enemy.queue_free()

	# 9. 校验初始安全区状态与进出保护罩 EventBus 信号及 HUD 更新
	_assert_true(shelter_shield.is_player_in_safe_zone(), "玩家出生时应位于安全区内")
	_assert_eq(hud.get_safe_zone_label_text(), "安全区：保护罩内", "初始 HUD 安全区提示不正确")

	event_bus.safe_zone_changed.connect(_on_safe_zone_changed)
	_safe_zone_events.clear()

	# 模拟玩家走出保护罩外（4.5m 之外）
	player.global_position = Vector3(0.0, 0.05, -8.0)
	await _step_physics_frames(4)

	_assert_true(not shelter_shield.is_player_in_safe_zone(), "玩家移出保护罩后应判定为野外区域")
	_assert_true(
		_safe_zone_events.size() >= 1 and _safe_zone_events[-1] == false,
		"玩家移出保护罩时 EventBus.safe_zone_changed 应发射 false"
	)
	_assert_eq(hud.get_safe_zone_label_text(), "野外区域：已离开保护罩", "出罩后 HUD 文案未更新")

	# 模拟玩家重新走回保护罩内
	player.global_position = Vector3(0.0, 0.05, -1.0)
	await _step_physics_frames(4)

	_assert_true(shelter_shield.is_player_in_safe_zone(), "玩家返回保护罩后应重新判定为安全区")
	_assert_true(
		_safe_zone_events.size() >= 2 and _safe_zone_events[-1] == true,
		"玩家返回保护罩时 EventBus.safe_zone_changed 应发射 true"
	)
	_assert_eq(hud.get_safe_zone_label_text(), "安全区：保护罩内", "回罩后 HUD 文案未更新")

	if _failed:
		print("=== Slice 1 Headless Smoke Test FAILED ===")
		quit(1)
	else:
		print("=== Slice 1 Headless Smoke Test PASSED (All assertions succeeded) ===")
		quit(0)


func _on_safe_zone_changed(is_in_safe_zone: bool) -> void:
	_safe_zone_events.append(is_in_safe_zone)


func _step_physics_frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _assert_true(condition: bool, message: String) -> void:
	if not condition:
		printerr("[ASSERT FAILED] ", message)
		_failed = true


func _assert_eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		printerr("[ASSERT FAILED] %s (expected=%s, actual=%s)" % [message, str(expected), str(actual)])
		_failed = true
