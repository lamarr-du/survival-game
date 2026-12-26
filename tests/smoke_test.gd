extends SceneTree
## Slice 1 + Slice 2 云端无头自动化冒烟测试脚本
## 运行方式：godot --headless --path . --script res://tests/smoke_test.gd

const Config = preload("res://scripts/core/game_config.gd")

var _failed: bool = false
var _safe_zone_events: Array[bool] = []
var _toast_events: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_all_tests")


func _run_all_tests() -> void:
	print("=== Slice 1 + Slice 2 Headless Smoke Test Start ===")

	# 1. 基础渲染配置与输入映射校验（Slice 1 + Slice 2）
	var render_method: String = String(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))
	_assert_eq(render_method, "gl_compatibility", "rendering_method 必须锁定为 gl_compatibility")

	var required_actions: Array[String] = [
		"move_forward",
		"move_back",
		"move_left",
		"move_right",
		"jump",
		"interact",
		"primary_action",
		"use_water",
		"use_bread",
		"debug_drain_stats",
		"debug_refill_stats",
	]
	for action_name: String in required_actions:
		_assert_true(InputMap.has_action(action_name), "缺少输入映射: %s" % action_name)
		_assert_true(
			InputMap.action_get_events(action_name).size() > 0,
			"输入映射未绑定按键事件: %s" % action_name
		)

	# 2. 校验 Autoload EventBus 已注册及 Slice 2 信号齐全
	var event_bus: Node = root.get_node_or_null("EventBus")
	_assert_true(event_bus != null, "Autoload EventBus 未加载")
	if _failed:
		quit(1)
		return

	for sig_name: String in ["safe_zone_changed", "stats_changed", "inventory_changed", "target_hovered", "toast_requested", "items_gained"]:
		_assert_true(event_bus.has_signal(sig_name), "EventBus 缺少信号: %s" % sig_name)

	# Autoload 就绪后再动态加载依赖 EventBus 的脚本，避免 SceneTree 编译阶段提前触发解析
	var gatherable_script: Script = load("res://scripts/world/gatherable_node.gd") as Script
	var day_animal_script: Script = load("res://scripts/entities/day_animal.gd") as Script
	_assert_true(gatherable_script != null, "无法加载 gatherable_node.gd")
	_assert_true(day_animal_script != null, "无法加载 day_animal.gd")

	# 3. 实例化主场景 res://scenes/main.tscn
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_assert_true(packed != null, "无法加载 res://scenes/main.tscn")
	if _failed:
		quit(1)
		return

	var main_scene: Node3D = packed.instantiate() as Node3D
	_assert_true(main_scene != null, "无法实例化 Main 场景")
	root.add_child(main_scene)

	# 4. 校验核心节点存在（在物理推进前先检查初始满值生理数据）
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

	# 校验初始生理数值与初始背包（Slice 2）
	var stats: Node = player.get_survival_stats()
	_assert_true(stats != null, "Player 缺少 SurvivalStats 组件")
	if _failed:
		quit(1)
		return

	_assert_true(is_equal_approx(stats.get_health(), Config.MAX_HEALTH), "初始生命值应为 100")
	_assert_true(is_equal_approx(stats.get_hunger(), Config.MAX_HUNGER), "初始饥饿值应为 100")
	_assert_true(is_equal_approx(stats.get_thirst(), Config.MAX_THIRST), "初始口渴值应为 100")
	_assert_eq(stats.get_item_count("water"), 3, "初始背包应包含 3 瓶矿泉水")
	_assert_eq(stats.get_item_count("bread"), 3, "初始背包应包含 3 个面包")
	_assert_eq(stats.get_equipped_tool_id(), "rusty_hatchet", "默认装备工具 ID 应为 rusty_hatchet")
	_assert_eq(stats.get_equipped_tool_name(), "生锈手斧", "默认装备工具名称应为 生锈手斧")
	_assert_eq(hud.get_water_slot_text(), "[1] 矿泉水 x3", "初始 HUD 矿泉水快捷栏不正确")
	_assert_eq(hud.get_bread_slot_text(), "[2] 面包 x3", "初始 HUD 面包快捷栏不正确")

	# 等待物理帧初始化完成
	await _step_physics_frames(3)

	# 5. 校验 Lv0 破旧的小木屋配置与玩家出生位置（Slice 1 回归）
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

	# 校验准星射线与手部生锈手斧灰盒（Slice 2）
	var interact_ray: RayCast3D = player.get_interact_ray()
	_assert_true(interact_ray != null, "Player 缺少 InteractRay")
	if interact_ray != null:
		_assert_true(is_equal_approx(interact_ray.target_position.z, -3.0), "InteractRay 射程应为 3.0m")
		_assert_true(interact_ray.get_collision_mask_value(Config.LAYER_INTERACTABLE), "InteractRay 必须检测 Layer 3 interactable")
		_assert_true(not interact_ray.get_collision_mask_value(Config.LAYER_WORLD), "InteractRay 不应检测 Layer 1 world")
	var hand_pivot: Node3D = player.get_hand_tool_pivot()
	_assert_true(hand_pivot != null and hand_pivot.get_node_or_null("RustyHatchetMesh") != null, "Player 相机下方缺少生锈手斧灰盒模型")

	# 6. 校验灰盒世界树木（升级为可采集）、碎石堆数量、位置及低开销环境参数
	var tree_count: int = world_builder.get_tree_count()
	_assert_true(tree_count >= 15 and tree_count <= 25, "灰盒树数量应在 15-25 之间，实际=%d" % tree_count)
	var sample_tree: StaticBody3D = null
	var hover_tree: StaticBody3D = null
	for tree_child: Node in world_builder.get_trees_root().get_children():
		var tree_body: StaticBody3D = tree_child as StaticBody3D
		_assert_true(tree_body != null, "灰盒树节点应为 StaticBody3D")
		var is_gather_tree: bool = is_instance_of(tree_child, gatherable_script)
		_assert_true(is_gather_tree, "Slice 2 树木应挂载 GatherableNode 脚本")
		if tree_body != null:
			_assert_true(tree_body.get_collision_layer_value(Config.LAYER_WORLD), "灰盒树应在 Layer 1 world")
			_assert_true(tree_body.get_collision_layer_value(Config.LAYER_INTERACTABLE), "Slice 2 树木应开启 Layer 3 interactable")
			var dist_xz: float = Vector2(tree_body.position.x, tree_body.position.z).length()
			_assert_true(dist_xz > Config.SHIELD_RADIUS + 1.0, "灰盒树应分布在保护罩外围")
		if is_gather_tree and tree_body != null:
			if sample_tree == null:
				sample_tree = tree_body
			elif hover_tree == null:
				hover_tree = tree_body

	var rock_count: int = world_builder.get_rock_count()
	_assert_true(rock_count >= 10 and rock_count <= 15, "碎石堆数量应在 10-15 之间，实际=%d" % rock_count)
	var sample_rock: StaticBody3D = null
	for rock_child: Node in world_builder.get_rocks_root().get_children():
		var rock_body: StaticBody3D = rock_child as StaticBody3D
		var is_gather_rock: bool = is_instance_of(rock_child, gatherable_script)
		_assert_true(is_gather_rock, "碎石堆节点应为 GatherableNode")
		if rock_body != null:
			_assert_true(rock_body.get_collision_layer_value(Config.LAYER_WORLD), "碎石堆应在 Layer 1 world")
			_assert_true(rock_body.get_collision_layer_value(Config.LAYER_INTERACTABLE), "碎石堆应开启 Layer 3 interactable")
			var rock_dist_xz: float = Vector2(rock_body.position.x, rock_body.position.z).length()
			_assert_true(rock_dist_xz > Config.SHIELD_RADIUS + 1.0, "碎石堆应分布在保护罩外围")
			if sample_rock == null:
				sample_rock = rock_body

	var world_env: WorldEnvironment = world_builder.get_world_environment()
	_assert_true(world_env != null and world_env.environment != null, "缺少 WorldEnvironment")
	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		_assert_true(env.fog_enabled, "白天远景薄雾应开启")
		_assert_true(not env.volumetric_fog_enabled, "禁止开启 Volumetric Fog")
		_assert_true(not env.sdfgi_enabled, "禁止开启 SDFGI")
		_assert_true(not env.ssao_enabled, "禁止开启 SSAO")

	# 7. 校验物理碰撞层严格符合 AGENTS.md（Slice 1 回归）
	var ground_body: StaticBody3D = world_builder.get_ground_body()
	_assert_true(ground_body.get_collision_layer_value(Config.LAYER_WORLD), "地面应在 Layer 1 world")
	_assert_true(not ground_body.get_collision_layer_value(Config.LAYER_PLAYER), "地面不应在 Layer 2")

	var shelter_body: StaticBody3D = shelter_manager.get_structure_root().get_node_or_null("ShelterWorldBody") as StaticBody3D
	_assert_true(shelter_body != null, "缺少 ShelterWorldBody")
	if shelter_body != null:
		_assert_true(shelter_body.get_collision_layer_value(Config.LAYER_WORLD), "庇护所墙体地板应在 Layer 1 world")
		_assert_true(not shelter_body.get_collision_layer_value(Config.LAYER_INTERACTABLE), "Slice 1/2 庇护所不应开启 Layer 3 interactable")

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

	# 8. 实测物理空间校验：门框可顺畅通行、玩家无阻挡穿越 4.5m 保护罩、Layer 5 野怪被 Layer 6 物理拦截（Slice 1 回归）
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

	# 9. 校验初始安全区状态与进出保护罩 EventBus 信号及 HUD 更新（Slice 1 回归）
	_assert_true(shelter_shield.is_player_in_safe_zone(), "玩家出生时应位于安全区内")
	_assert_eq(hud.get_safe_zone_label_text(), "安全区：保护罩内", "初始 HUD 安全区提示不正确")

	event_bus.safe_zone_changed.connect(_on_safe_zone_changed)
	event_bus.toast_requested.connect(_on_toast_requested)
	_safe_zone_events.clear()
	_toast_events.clear()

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

	# 10. Slice 2：校验砍树与采石耐久扣减、节点释放与木材/石块入包
	var tool_cfg: Dictionary = stats.get_equipped_tool_config()
	var gather_dmg: int = int(tool_cfg.get("gather_damage", 10))
	var attack_dmg: int = int(tool_cfg.get("attack_damage", 10))

	_assert_true(sample_tree != null, "未找到可测试的树木节点")
	if sample_tree != null:
		var tree_hp_before: int = sample_tree.current_durability
		_assert_eq(tree_hp_before, 30, "普通树木初始耐久应为 30")
		sample_tree.apply_hit(gather_dmg)
		_assert_eq(sample_tree.current_durability, 20, "树木受击 1 次后耐久应减少")
		_assert_true(not sample_tree.is_depleted(), "树木首次受击后不应立即耗尽")
		sample_tree.apply_hit(gather_dmg)
		sample_tree.apply_hit(gather_dmg)
		_assert_true(sample_tree.is_depleted(), "树木连续受击至耐久归零后应标记耗尽")
		_assert_true(sample_tree.is_queued_for_deletion(), "树木耐久归零后应排队释放")
		_assert_eq(stats.get_item_count("wood"), 3, "砍倒树木后背包木材应增加 3")
		await process_frame
		_assert_true(not is_instance_valid(sample_tree), "树木释放 1 帧后应从场景树移除")

	_assert_true(sample_rock != null, "未找到可测试的碎石堆节点")
	if sample_rock != null:
		_assert_eq(sample_rock.current_durability, 30, "碎石堆初始耐久应为 30")
		sample_rock.apply_hit(gather_dmg)
		sample_rock.apply_hit(gather_dmg)
		sample_rock.apply_hit(gather_dmg)
		_assert_true(sample_rock.is_depleted(), "碎石堆耐久归零后应标记耗尽")
		_assert_eq(stats.get_item_count("stone"), 2, "采完碎石堆后背包石块应增加 2")
		await process_frame
		_assert_true(not is_instance_valid(sample_rock), "碎石堆释放 1 帧后应从场景树移除")

	_assert_true(hud.get_resource_summary_text().contains("木材 3"), "HUD 资源条未同步木材数量")
	_assert_true(hud.get_resource_summary_text().contains("石块 2"), "HUD 资源条未同步石块数量")

	# 11. Slice 2：校验生理数值扣减、喝水/吃面包回复与满值防浪费、F8/F9 调试接口
	stats.decay_enabled = false
	stats.debug_refill_all()
	var water_after_refill: int = stats.get_item_count("water")
	var bread_after_refill: int = stats.get_item_count("bread")
	_assert_eq(water_after_refill, 4, "F9 调试补充后矿泉水数量应为 4")
	_assert_eq(bread_after_refill, 4, "F9 调试补充后面包数量应为 4")

	# 满值时不浪费物资
	_assert_true(not stats.consume_water(), "口渴值满时喝水不应消耗矿泉水")
	_assert_true(not stats.consume_bread(), "饥饿值满时吃面包不应消耗面包")
	_assert_eq(stats.get_item_count("water"), 4, "满口渴值尝试喝水不应扣减库存")
	_assert_eq(stats.get_item_count("bread"), 4, "满饥饿值尝试吃面包不应扣减库存")

	# 扣除 40 点饥饿与口渴后验证喝水/吃面包回复 +35 且各自减 1
	stats.debug_drain_needs(40.0)
	_assert_true(is_equal_approx(stats.get_hunger(), 60.0), "扣除 40 点后饥饿值应为 60")
	_assert_true(is_equal_approx(stats.get_thirst(), 60.0), "扣除 40 点后口渴值应为 60")

	_assert_true(stats.consume_water(), "口渴未满时喝水应成功")
	_assert_eq(stats.get_item_count("water"), 3, "喝水后矿泉水数量应减 1")
	_assert_true(is_equal_approx(stats.get_thirst(), 95.0), "喝水后口渴值应回复 +35（60 -> 95）")

	_assert_true(stats.consume_bread(), "饥饿未满时吃面包应成功")
	_assert_eq(stats.get_item_count("bread"), 3, "吃面包后面包数量应减 1")
	_assert_true(is_equal_approx(stats.get_hunger(), 95.0), "吃面包后饥饿值应回复 +35（60 -> 95）")

	# 验证饥饿/口渴归零时生命值缓慢扣减
	stats.hunger = 0.0
	stats.thirst = 0.0
	stats.decay_enabled = true
	stats._process(2.0)
	_assert_true(stats.get_health() < Config.MAX_HEALTH, "饥饿或口渴为 0 时生命值应缓慢扣减")
	stats.decay_enabled = false
	stats.debug_refill_all()
	_assert_true(is_equal_approx(stats.get_health(), Config.MAX_HEALTH), "F9 回满后生命值应为 100")

	# 12. Slice 2：校验白天生物（5 只 Lv1 小白兔 + 5 只 Lv2 小鸡）、Layer 3 碰撞与击杀掉落
	var animals: Array = world_builder.get_day_animals()
	var rabbits: Array[CharacterBody3D] = []
	var chickens: Array[CharacterBody3D] = []
	var flee_state: int = int(day_animal_script.State.FLEE)
	for animal_var: Variant in animals:
		var animal: CharacterBody3D = animal_var as CharacterBody3D
		_assert_true(animal != null and is_instance_of(animal, day_animal_script), "白天生物应为 DayAnimal 节点")
		if animal == null:
			continue
		_assert_true(animal.get_collision_layer_value(Config.LAYER_INTERACTABLE), "白天生物必须开启 Layer 3 interactable")
		_assert_true(animal.get_collision_mask_value(Config.LAYER_WORLD), "白天生物必须与 Layer 1 world 碰撞")
		var animal_dist_xz: float = Vector2(animal.global_position.x, animal.global_position.z).length()
		_assert_true(animal_dist_xz > Config.SHIELD_RADIUS + 0.5, "白天生物不应进入保护罩内部")
		if animal.animal_level == 1:
			_assert_eq(animal.display_name, "Lv1 小白兔", "Lv1 白天生物显示名必须为 Lv1 小白兔")
			rabbits.append(animal)
		elif animal.animal_level == 2:
			_assert_eq(animal.display_name, "Lv2 小鸡", "Lv2 白天生物显示名必须为 Lv2 小鸡")
			chickens.append(animal)

	_assert_eq(rabbits.size(), Config.WORLD_RABBIT_COUNT, "场景中应存在 5 只 Lv1 小白兔")
	_assert_eq(chickens.size(), Config.WORLD_CHICKEN_COUNT, "场景中应存在 5 只 Lv2 小鸡")

	if rabbits.size() > 0:
		var target_rabbit: CharacterBody3D = rabbits[0]
		_assert_eq(target_rabbit.current_health, 20, "Lv1 小白兔初始耐久应为 20")
		target_rabbit.apply_hit(attack_dmg, player.global_position)
		_assert_eq(target_rabbit.current_health, 10, "小白兔受击 1 次后耐久应为 10")
		_assert_eq(int(target_rabbit.state), flee_state, "小白兔受击后应进入 FLEE 逃跑状态")
		target_rabbit.apply_hit(attack_dmg, player.global_position)
		_assert_true(target_rabbit.is_dead(), "小白兔耐久归零后应死亡")
		_assert_eq(stats.get_item_count("rabbit_meat"), 1, "击败 Lv1 小白兔后背包兔肉应 +1")
		_assert_eq(stats.get_item_count("fur"), 1, "击败 Lv1 小白兔后背包毛皮应 +1")
		await process_frame
		_assert_true(not is_instance_valid(target_rabbit), "小白兔被击败后应从场景移除")

	if chickens.size() > 0:
		var target_chicken: CharacterBody3D = chickens[0]
		_assert_eq(target_chicken.current_health, 25, "Lv2 小鸡初始耐久应为 25")
		target_chicken.apply_hit(attack_dmg, player.global_position)
		_assert_eq(int(target_chicken.state), flee_state, "小鸡受击后应进入 FLEE 逃跑状态")
		target_chicken.apply_hit(attack_dmg, player.global_position)
		_assert_eq(target_chicken.current_health, 5, "小鸡受击 2 次后耐久应为 5")
		target_chicken.apply_hit(attack_dmg, player.global_position)
		_assert_true(target_chicken.is_dead(), "小鸡耐久归零后应死亡")
		_assert_eq(stats.get_item_count("chicken_meat"), 1, "击败 Lv2 小鸡后背包鸡肉应 +1")
		_assert_eq(stats.get_item_count("feather"), 1, "击败 Lv2 小鸡后背包羽毛应 +1")
		await process_frame
		_assert_true(not is_instance_valid(target_chicken), "小鸡被击败后应从场景移除")

	_assert_true(hud.get_resource_summary_text().contains("兔肉 1"), "HUD 资源条未同步兔肉数量")
	_assert_true(hud.get_resource_summary_text().contains("毛皮 1"), "HUD 资源条未同步毛皮数量")
	_assert_true(hud.get_resource_summary_text().contains("鸡肉 1"), "HUD 资源条未同步鸡肉数量")
	_assert_true(hud.get_resource_summary_text().contains("羽毛 1"), "HUD 资源条未同步羽毛数量")
	_assert_true(_toast_events.size() >= 4, "采集、吃喝与狩猎应通过 EventBus 触发飘字提示")

	# 13. Slice 2：校验第一人称准星射线瞄准、挥斧命中、冷却限制与 HUD 动态交互提示
	if hover_tree != null and is_instance_valid(hover_tree):
		var tree_pos: Vector3 = hover_tree.global_position
		player.global_position = Vector3(tree_pos.x, 0.05, tree_pos.z + 1.8)
		player.rotation = Vector3.ZERO
		await _step_physics_frames(3)
		_assert_true(hud.is_hover_prompt_visible(), "准星瞄准树木时应显示动态交互提示")
		_assert_eq(hud.get_hover_prompt_text(), "[左键] 砍伐 树木 (30/30)", "瞄准树木时交互提示文案不匹配")

		var swung_first: bool = player.try_primary_action()
		_assert_true(swung_first, "冷却就绪时挥斧应成功执行")
		_assert_eq(hover_tree.current_durability, 20, "通过第一人称射线挥斧命中树木后耐久应降为 20")
		_assert_eq(hud.get_hover_prompt_text(), "[左键] 砍伐 树木 (20/30)", "挥斧命中后 HUD 耐久提示应实时更新")
		var swung_during_cd: bool = player.try_primary_action()
		_assert_true(not swung_during_cd, "挥斧冷却期间不应重复触发攻击")

	if _failed:
		print("=== Slice 1 + Slice 2 Headless Smoke Test FAILED ===")
		quit(1)
	else:
		print("=== Slice 1 + Slice 2 Headless Smoke Test PASSED (All assertions succeeded) ===")
		quit(0)


func _on_safe_zone_changed(is_in_safe_zone: bool) -> void:
	_safe_zone_events.append(is_in_safe_zone)


func _on_toast_requested(message: String, _tone: String) -> void:
	_toast_events.append(message)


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
