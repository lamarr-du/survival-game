extends SceneTree
## Slice 1 + Slice 2 + Slice 3 + Slice 4 + Slice 5 + Slice 6 云端无头自动化冒烟测试脚本
## 运行方式：godot --headless --path . --script res://tests/smoke_test.gd

const Config = preload("res://scripts/core/game_config.gd")

var _failed: bool = false
var _safe_zone_events: Array[bool] = []
var _toast_events: Array[String] = []
var _shield_expired_count: int = 0
var _shelter_damage_events: Array[Dictionary] = []
var _game_over_reasons: Array[String] = []
var _beast_tide_waves: Array[Dictionary] = []
var _victory_summaries: Array[Dictionary] = []
var _endless_entered_count: int = 0


func _initialize() -> void:
	call_deferred("_run_all_tests")


func _run_all_tests() -> void:
	print("=== Slice 1 + Slice 2 + Slice 3 + Slice 4 + Slice 5 + Slice 6 Headless Smoke Test Start ===")

	# 1. 基础渲染配置与输入映射校验（Slice 1-5）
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
		"use_cooked_meat",
		"switch_tool",
		"toggle_chat",
		"debug_grant_supplies",
		"debug_drain_stats",
		"debug_refill_stats",
		"debug_next_phase",
		"debug_jump_day4_dusk",
		"debug_jump_day7_dusk",
	]
	for action_name: String in required_actions:
		_assert_true(InputMap.has_action(action_name), "缺少输入映射: %s" % action_name)
		_assert_true(
			InputMap.action_get_events(action_name).size() > 0,
			"输入映射未绑定按键事件: %s" % action_name
		)

	# 2. 校验 Autoload EventBus 已注册及 Slice 1-6 信号齐全
	var event_bus: Node = root.get_node_or_null("EventBus")
	_assert_true(event_bus != null, "Autoload EventBus 未加载")
	if _failed:
		quit(1)
		return

	var required_signals: Array[String] = [
		"safe_zone_changed",
		"stats_changed",
		"inventory_changed",
		"target_hovered",
		"toast_requested",
		"items_gained",
		"shelter_upgraded",
		"equipped_item_changed",
		"station_interacted",
		"ui_modal_toggled",
		"time_updated",
		"phase_changed",
		"day_started",
		"shield_expired",
		"shelter_damaged",
		"shelter_repaired",
		"game_over_triggered",
		"chat_message_received",
		"survivor_count_updated",
		"beast_tide_wave_started",
		"beast_tide_break_updated",
		"boss_hp_changed",
		"monster_killed",
		"victory_triggered",
		"endless_mode_entered",
		"lighting_changed",
		"impact",
		"shield_contact",
		"sound_requested",
	]
	for sig_name: String in required_signals:
		_assert_true(event_bus.has_signal(sig_name), "EventBus 缺少信号: %s" % sig_name)

	# Autoload 就绪后再动态加载依赖 EventBus 的脚本，避免 SceneTree 编译阶段提前触发解析
	var gatherable_script: Script = load("res://scripts/world/gatherable_node.gd") as Script
	var day_animal_script: Script = load("res://scripts/entities/day_animal.gd") as Script
	var night_monster_script: Script = load("res://scripts/entities/night_monster.gd") as Script
	_assert_true(gatherable_script != null, "无法加载 gatherable_node.gd")
	_assert_true(day_animal_script != null, "无法加载 day_animal.gd")
	_assert_true(night_monster_script != null, "无法加载 night_monster.gd")

	# 3. 实例化主场景 res://scenes/main.tscn
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_assert_true(packed != null, "无法加载 res://scenes/main.tscn")
	if _failed:
		quit(1)
		return

	var main_scene: Node3D = packed.instantiate() as Node3D
	_assert_true(main_scene != null, "无法实例化 Main 场景")
	root.add_child(main_scene)

	# 4. 校验核心节点存在（在物理推进前先检查初始满值生理数据与 9527 号区域频道初始态）
	var world_builder: Node3D = main_scene.get_node_or_null("WorldBuilder") as Node3D
	var day_night_cycle: Node = main_scene.get_node_or_null("DayNightCycle")
	var shelter_manager: Node3D = main_scene.get_node_or_null("ShelterManager") as Node3D
	var shelter_shield: Node3D = main_scene.get_node_or_null("ShelterShield") as Node3D
	var player: CharacterBody3D = main_scene.get_node_or_null("Player") as CharacterBody3D
	var crafting_system: Node = main_scene.get_node_or_null("CraftingSystem")
	var chat_channel: Node = main_scene.get_node_or_null("ChatChannel")
	var hud: CanvasLayer = main_scene.get_node_or_null("HUD") as CanvasLayer

	_assert_true(world_builder != null, "缺少 WorldBuilder 节点")
	_assert_true(day_night_cycle != null, "缺少 DayNightCycle 节点")
	_assert_true(shelter_manager != null, "缺少 ShelterManager 节点")
	_assert_true(shelter_shield != null, "缺少 ShelterShield 节点")
	_assert_true(player != null, "缺少 Player 节点")
	_assert_true(crafting_system != null, "缺少 CraftingSystem 节点")
	_assert_true(chat_channel != null, "缺少 ChatChannel 节点")
	_assert_true(hud != null, "缺少 HUD 节点")
	if _failed:
		quit(1)
		return

	# Slice 5 初始校验：9527 区存活数初始为 1000 / 1000 且已推送开局剧本消息
	_assert_eq(chat_channel.get_alive_survivors(), 1000, "ChatChannel 初始存活人数应为 1000")
	_assert_eq(chat_channel.get_total_survivors(), 1000, "ChatChannel 区域总人数应为 1000")
	_assert_eq(hud.get_survivor_count_text(), "9527区 存活：1000 / 1000", "HUD 初始区域存活人数显示不正确")
	_assert_true(chat_channel.get_message_count() >= 3, "Day 1 开局应推送至少 3 条区域频道消息")
	_assert_true(hud.get_chat_preview_line_count() >= 3, "HUD 左侧缩略频道应显示开局消息")

	# 校验初始生理数值与初始背包（Slice 2 回归）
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
	_assert_eq(hud.get_cooked_meat_slot_text(), "[3] 烤肉 x0", "初始 HUD 烤肉快捷栏不正确")

	# 等待物理帧初始化完成
	await _step_physics_frames(3)

	# 5. 校验 Lv0 破旧的小木屋配置与玩家出生位置（Slice 1 回归）
	_assert_eq(shelter_manager.get_current_level(), 0, "初始庇护所等级应为 Lv0")
	_assert_eq(shelter_manager.get_shelter_name(), "破旧的小木屋", "Lv0 名称必须为 破旧的小木屋")
	_assert_true(
		is_equal_approx(shelter_manager.get_interior_size(), 3.0),
		"Lv0 室内尺寸应为 3.0m"
	)
	_assert_eq(shelter_manager.get_defense(), 0, "Lv0 防御应为 0")
	_assert_eq(shelter_manager.get_max_durability(), 100, "Lv0 耐久上限应为 100")
	_assert_true(
		absf(player.global_position.x) < 1.2 and absf(player.global_position.z) < 1.2,
		"玩家应出生在 Lv0 小木屋内部中心附近"
	)
	_assert_true(player.get_camera() != null, "Player 缺少 Camera3D")

	# 校验准星射线与手部生锈手斧灰盒（Slice 2 + Slice 4 回归）
	var interact_ray: RayCast3D = player.get_interact_ray()
	_assert_true(interact_ray != null, "Player 缺少 InteractRay")
	if interact_ray != null:
		_assert_true(is_equal_approx(interact_ray.target_position.z, -3.0), "InteractRay 射程应为 3.0m")
		_assert_true(interact_ray.get_collision_mask_value(Config.LAYER_INTERACTABLE), "InteractRay 必须检测 Layer 3 interactable")
		_assert_true(interact_ray.get_collision_mask_value(Config.LAYER_ENEMY), "Slice 4 InteractRay 必须同时检测 Layer 5 enemy")
		_assert_true(not interact_ray.get_collision_mask_value(Config.LAYER_WORLD), "InteractRay 不应检测 Layer 1 world")
	var hand_pivot: Node3D = player.get_hand_tool_pivot()
	_assert_true(hand_pivot != null and hand_pivot.get_node_or_null("RustyHatchetMesh") != null, "Player 相机下方缺少生锈手斧灰盒模型")

	# 6. 校验灰盒世界树木、碎石堆与铁矿石数量、位置及低开销环境参数
	var tree_count: int = world_builder.get_tree_count()
	_assert_eq(tree_count, Config.WORLD_TREE_COUNT, "林地 tree 数量不符")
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
	_assert_eq(rock_count, Config.WORLD_ROCK_COUNT, "林地 rock 数量不符")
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

	var iron_count: int = world_builder.get_iron_ore_count()
	_assert_eq(iron_count, Config.WORLD_IRON_ORE_COUNT, "林地 iron 数量不符")
	var sample_iron: StaticBody3D = null
	for iron_child: Node in world_builder.get_iron_ores_root().get_children():
		var iron_body: StaticBody3D = iron_child as StaticBody3D
		var is_gather_iron: bool = is_instance_of(iron_child, gatherable_script)
		_assert_true(is_gather_iron, "铁矿石节点应为 GatherableNode")
		if iron_body != null:
			_assert_true(iron_body.get_collision_layer_value(Config.LAYER_WORLD), "铁矿石应在 Layer 1 world")
			_assert_true(iron_body.get_collision_layer_value(Config.LAYER_INTERACTABLE), "铁矿石必须开启 Layer 3 interactable")
			var iron_dist_xz: float = Vector2(iron_body.position.x, iron_body.position.z).length()
			_assert_true(iron_dist_xz > 10.0, "铁矿石应分布在保护罩外围空地外圈")
			if sample_iron == null:
				sample_iron = iron_body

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
		_assert_true(not shelter_body.get_collision_layer_value(Config.LAYER_INTERACTABLE), "庇护所墙体不应开启 Layer 3 interactable")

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

	_check_presentation(world_builder, shelter_shield, player)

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

	# 10. Slice 2 回归：校验砍树与采石耐久扣减、节点释放与木材/石块入包
	var tool_cfg: Dictionary = stats.get_equipped_tool_config()
	var gather_dmg: int = int(tool_cfg.get("gather_damage", 10))
	var attack_dmg: int = int(tool_cfg.get("attack_damage", 8))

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

	# 11. Slice 2 回归：校验生理数值扣减、喝水/吃面包回复与满值防浪费、F8/F9 调试接口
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

	# 12. Slice 2 回归：校验白天生物（12 只 Lv1 小白兔 + 12 只 Lv2 小鸡）、Layer 3 碰撞与击杀掉落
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
		if animal.habitat != Vector2.ZERO:
			_assert_true(animal.display_name in ["Lv1 雪兔", "Lv2 沙鸡"], "区域动物名称")
			continue
		if animal.animal_level == 1:
			_assert_eq(animal.display_name, "Lv1 小白兔", "Lv1 白天生物显示名必须为 Lv1 小白兔")
			rabbits.append(animal)
		elif animal.animal_level == 2:
			_assert_eq(animal.display_name, "Lv2 小鸡", "Lv2 白天生物显示名必须为 Lv2 小鸡")
			chickens.append(animal)

	_assert_eq(rabbits.size(), Config.WORLD_RABBIT_COUNT, "场景中应存在 12 只 Lv1 小白兔")
	_assert_eq(chickens.size(), Config.WORLD_CHICKEN_COUNT, "场景中应存在 12 只 Lv2 小鸡")

	if rabbits.size() > 0:
		var target_rabbit: CharacterBody3D = rabbits[0]
		_assert_eq(target_rabbit.current_health, 20, "Lv1 小白兔初始耐久应为 20")
		target_rabbit.apply_hit(attack_dmg, player.global_position)
		_assert_eq(target_rabbit.current_health, 20 - attack_dmg, "小白兔受击 1 次后耐久应正确减少")
		_assert_eq(int(target_rabbit.state), flee_state, "小白兔受击后应进入 FLEE 逃跑状态")
		while not target_rabbit.is_dead():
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
		while not target_chicken.is_dead():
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

	# 13. Slice 2 回归：校验第一人称准星射线瞄准、挥斧命中、冷却限制与 HUD 动态交互提示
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

	# ==========================================================================
	# 14. Slice 3：校验铁矿石阶梯开采限制（生锈手斧不可开采铁矿石）
	# ==========================================================================
	_assert_true(sample_iron != null, "未找到可测试的铁矿石节点")
	if sample_iron != null:
		_assert_eq(sample_iron.current_durability, 45, "铁矿石初始耐久应为 45")
		var rusty_mining_tier: int = int(stats.get_equipped_tool_config().get("mining_tier", 0))
		var rusty_iron_eff: int = int(stats.get_equipped_tool_config().get("iron_efficiency", 0))
		var hit_with_rusty: bool = sample_iron.apply_hit(rusty_iron_eff, player.global_position, rusty_mining_tier)
		_assert_true(not hit_with_rusty, "使用生锈手斧敲击铁矿石不应成功")
		_assert_eq(sample_iron.current_durability, 45, "使用生锈手斧敲击铁矿石不应扣减耐久")
		_assert_true(
			hud.get_last_toast_text().contains("石斧"),
			"生锈手斧敲击铁矿石应弹出需要石斧的提示"
		)

	# ==========================================================================
	# 15. Slice 3：校验 Lv0 权限限制、F7 物资发放与 Lv0 -> Lv1 -> Lv2 -> Lv3 热替换升级
	# ==========================================================================
	_assert_true(shelter_manager.has_station("upgrade"), "Lv0 应存在室内庇护所升级牌")
	_assert_true(not shelter_manager.has_station("door"), "Lv0 不应存在可开关木门")
	_assert_true(not shelter_manager.has_station("workbench"), "Lv0 不应存在基础工作台")
	_assert_true(not shelter_manager.has_station("campfire"), "Lv0 不应存在简易火堆")
	_assert_true(not shelter_manager.has_station("storage"), "Lv0 不应存在简易储物箱")

	# 发放两套 F7 测试物资，确保足够覆盖 Lv0->Lv3 升级 + 全装备制作 + 烤肉
	var wood_before_f7: int = stats.get_item_count("wood")
	stats.debug_grant_test_supplies()
	_assert_eq(stats.get_item_count("wood"), wood_before_f7 + 30, "F7 调试应增加 30 木材")
	_assert_eq(stats.get_item_count("iron_ore"), 15, "F7 调试应增加 15 铁矿石")
	stats.debug_grant_test_supplies()

	# Lv0 状态下不允许越级制作石斧或烤肉
	_assert_true(not crafting_system.try_craft_tool("stone_axe"), "Lv0 庇护所不应允许制作石斧")
	_assert_true(not crafting_system.try_cook_recipe("cooked_rabbit"), "Lv0 庇护所不应允许烤肉")

	# 玩家回到室内执行 Lv0 -> Lv1 升级
	player.global_position = Vector3(0.0, 0.05, 0.0)
	var wood_pre_lv1: int = stats.get_item_count("wood")
	var stone_pre_lv1: int = stats.get_item_count("stone")
	_assert_true(crafting_system.try_upgrade_shelter(), "材料充足时 Lv0 -> Lv1 升级应成功")
	_assert_eq(stats.get_item_count("wood"), wood_pre_lv1 - 8, "升至 Lv1 应扣除 8 木材")
	_assert_eq(stats.get_item_count("stone"), stone_pre_lv1 - 4, "升至 Lv1 应扣除 4 石块")
	_assert_eq(shelter_manager.get_current_level(), 1, "升级后等级应为 Lv1")
	_assert_eq(shelter_manager.get_shelter_name(), "普通的小木屋", "Lv1 名称必须为 普通的小木屋")
	_assert_true(is_equal_approx(shelter_manager.get_interior_size(), 4.0), "Lv1 尺寸应为 4.0m")
	_assert_eq(shelter_manager.get_defense(), 5, "Lv1 防御应为 5")
	_assert_eq(shelter_manager.get_max_durability(), 250, "Lv1 耐久上限应为 250")
	_assert_true(is_equal_approx(shelter_shield.get_shield_radius(), 5.2), "Lv1 保护罩半径应扩展至 5.2m")
	_assert_true(shelter_manager.has_station("door"), "Lv1 应生成可开关木门")
	_assert_true(shelter_manager.has_station("workbench"), "Lv1 应解锁并生成基础工作台")
	_assert_true(not shelter_manager.has_station("campfire"), "Lv1 不应提前生成简易火堆")
	_assert_true(not shelter_manager.has_station("storage"), "Lv1 不应提前生成简易储物箱")
	_assert_eq(hud.get_shelter_label_text(), "庇护所：Lv1 普通的小木屋", "Lv1 HUD 庇护所名称未刷新")
	_assert_eq(hud.get_shelter_stats_text(), "耐久：250/250  |  防御：5", "Lv1 HUD 防御耐久未刷新")

	# 校验 Lv1 木门可开关交互
	var door_node: Node3D = shelter_manager.get_station_node("door")
	_assert_true(door_node != null, "未能获取 Lv1 木门节点")
	if door_node != null:
		_assert_true(not door_node.is_door_open, "木门初始应处于关闭状态")
		door_node.interact(player)
		_assert_true(door_node.is_door_open, "交互后木门应切换为开启状态")
		door_node.interact(player)
		_assert_true(not door_node.is_door_open, "再次交互后木门应关闭")

	# ==========================================================================
	# 16. Slice 3：校验 Lv1 工作台制作（石斧/木矛/火把）、防重复制作、切换装备与开采铁矿石
	# ==========================================================================
	var wood_pre_sa: int = stats.get_item_count("wood")
	var stone_pre_sa: int = stats.get_item_count("stone")
	_assert_true(crafting_system.try_craft_tool("stone_axe", true), "Lv1 应可制作石斧")
	_assert_eq(stats.get_item_count("wood"), wood_pre_sa - 4, "制作石斧应扣除 4 木材")
	_assert_eq(stats.get_item_count("stone"), stone_pre_sa - 3, "制作石斧应扣除 3 石块")
	_assert_eq(stats.get_equipped_tool_id(), "stone_axe", "制作石斧后应自动装备石斧")
	_assert_eq(player.get_active_tool_mesh_name(), "StoneAxeMesh", "装备石斧后第一人称灰盒应切换为 StoneAxeMesh")
	_assert_true(is_equal_approx(interact_ray.target_position.z, -3.2), "装备石斧后射程应更新为 3.2m")

	# 已拥有装备不可重复浪费材料打造
	var wood_dup_check: int = stats.get_item_count("wood")
	_assert_true(not crafting_system.try_craft_tool("stone_axe"), "已拥有的石斧不应允许重复制作")
	_assert_eq(stats.get_item_count("wood"), wood_dup_check, "重复制作被拒时不应扣除材料")

	# 使用石斧开采铁矿石并入包
	if sample_iron != null and is_instance_valid(sample_iron):
		var iron_before_mine: int = stats.get_item_count("iron_ore")
		var sa_cfg: Dictionary = stats.get_equipped_tool_config()
		var sa_tier: int = int(sa_cfg.get("mining_tier", 1))
		var sa_eff: int = int(sa_cfg.get("iron_efficiency", 12))
		while not sample_iron.is_depleted():
			_assert_true(sample_iron.apply_hit(sa_eff, player.global_position, sa_tier), "石斧应能正常开采铁矿石")
		_assert_eq(stats.get_item_count("iron_ore"), iron_before_mine + 2, "采完铁矿石后背包铁矿石应 +2")
		await process_frame
		_assert_true(not is_instance_valid(sample_iron), "铁矿石采空后应从场景移除")

	# Lv1 制作木矛与火把，验证射程 4.0m 与火把无阴影暖光
	_assert_true(crafting_system.try_craft_tool("wooden_spear", true), "Lv1 应可制作木矛")
	_assert_eq(player.get_active_tool_mesh_name(), "WoodenSpearMesh", "装备木矛后手持模型应为 WoodenSpearMesh")
	_assert_true(is_equal_approx(interact_ray.target_position.z, -4.0), "木矛射程应为 4.0m")

	_assert_true(crafting_system.try_craft_tool("torch", true), "Lv1 应可制作火把")
	_assert_eq(player.get_active_tool_mesh_name(), "TorchMesh", "装备火把后手持模型应为 TorchMesh")
	var torch_light: OmniLight3D = player.get_torch_light()
	_assert_true(torch_light != null and torch_light.visible, "装备火把后暖色 OmniLight3D 应点亮")
	if torch_light != null:
		_assert_true(not torch_light.shadow_enabled, "火把 OmniLight3D 必须关闭阴影以保护 4GB 显存帧率")

	# Lv1 不可越级制作 Lv3 铁斧/铁制短刀
	_assert_true(not crafting_system.try_craft_tool("iron_axe"), "Lv1 不应允许越级制作铁斧")
	_assert_true(not crafting_system.try_craft_tool("iron_dagger"), "Lv1 不应允许越级制作铁制短刀")

	# ==========================================================================
	# 17. Slice 3：校验 Lv1 -> Lv2 升级、简易火堆烤肉与食用烤肉回复饥饿+生命
	# ==========================================================================
	var wood_pre_lv2: int = stats.get_item_count("wood")
	var stone_pre_lv2: int = stats.get_item_count("stone")
	var fur_pre_lv2: int = stats.get_item_count("fur")
	_assert_true(crafting_system.try_upgrade_shelter(), "Lv1 -> Lv2 升级应成功")
	_assert_eq(stats.get_item_count("wood"), wood_pre_lv2 - 14, "升至 Lv2 应扣除 14 木材")
	_assert_eq(stats.get_item_count("stone"), stone_pre_lv2 - 10, "升至 Lv2 应扣除 10 石块")
	_assert_eq(stats.get_item_count("fur"), fur_pre_lv2 - 2, "升至 Lv2 应扣除 2 毛皮")
	_assert_eq(shelter_manager.get_current_level(), 2, "升级后等级应为 Lv2")
	_assert_eq(shelter_manager.get_shelter_name(), "坚固的小木屋", "Lv2 名称必须为 坚固的小木屋")
	_assert_true(is_equal_approx(shelter_manager.get_interior_size(), 5.0), "Lv2 尺寸应为 5.0m")
	_assert_eq(shelter_manager.get_defense(), 12, "Lv2 防御应为 12")
	_assert_eq(shelter_manager.get_max_durability(), 500, "Lv2 耐久上限应为 500")
	_assert_true(is_equal_approx(shelter_shield.get_shield_radius(), 6.0), "Lv2 保护罩半径应扩展至 6.0m")
	_assert_true(shelter_manager.has_station("campfire"), "Lv2 应解锁并生成简易火堆")
	_assert_true(not shelter_manager.has_station("storage"), "Lv2 不应提前生成简易储物箱")
	var campfire_light: OmniLight3D = shelter_manager.get_campfire_light()
	_assert_true(campfire_light != null, "Lv2 简易火堆应带有暖色点光源")
	if campfire_light != null:
		_assert_true(not campfire_light.shadow_enabled, "简易火堆 OmniLight3D 必须关闭阴影以保护 4GB 显存帧率")

	# 烤制烤兔肉与烤鸡肉
	var rm_pre: int = stats.get_item_count("rabbit_meat")
	var cm_pre: int = stats.get_item_count("chicken_meat")
	var w_pre_cook: int = stats.get_item_count("wood")
	_assert_true(crafting_system.try_cook_recipe("cooked_rabbit"), "Lv2 火堆应可烤制烤兔肉")
	_assert_true(crafting_system.try_cook_recipe("cooked_chicken"), "Lv2 火堆应可烤制烤鸡肉")
	_assert_eq(stats.get_item_count("rabbit_meat"), rm_pre - 1, "烤兔肉应消耗 1 兔肉")
	_assert_eq(stats.get_item_count("chicken_meat"), cm_pre - 1, "烤鸡肉应消耗 1 鸡肉")
	_assert_eq(stats.get_item_count("wood"), w_pre_cook - 2, "两次烤肉应共消耗 2 木材")
	_assert_eq(stats.get_item_count("cooked_rabbit"), 1, "应产出 1 份烤兔肉")
	_assert_eq(stats.get_item_count("cooked_chicken"), 1, "应产出 1 份烤鸡肉")
	_assert_eq(hud.get_cooked_meat_slot_text(), "[3] 烤肉 x2", "HUD 烤肉快捷栏应显示 x2")

	# 食用烤兔肉（饥饿 +55、生命 +10）与烤鸡肉（饥饿 +60、生命 +12）
	stats.hunger = 30.0
	stats.health = 75.0
	_assert_true(stats.consume_cooked_meat("cooked_rabbit"), "食用烤兔肉应成功")
	_assert_eq(stats.get_item_count("cooked_rabbit"), 0, "食用后烤兔肉应减 1")
	_assert_true(is_equal_approx(stats.get_hunger(), 85.0), "食用烤兔肉饥饿应回复 +55（30 -> 85）")
	_assert_true(is_equal_approx(stats.get_health(), 85.0), "食用烤兔肉生命应回复 +10（75 -> 85）")

	stats.hunger = 30.0
	stats.health = 80.0
	_assert_true(stats.consume_cooked_meat("cooked_chicken"), "食用烤鸡肉应成功")
	_assert_eq(stats.get_item_count("cooked_chicken"), 0, "食用后烤鸡肉应减 1")
	_assert_true(is_equal_approx(stats.get_hunger(), 90.0), "食用烤鸡肉饥饿应回复 +60（30 -> 90）")
	_assert_true(is_equal_approx(stats.get_health(), 92.0), "食用烤鸡肉生命应回复 +12（80 -> 92）")

	# ==========================================================================
	# 18. Slice 3：校验 Lv2 -> Lv3 升级（普通的石屋）、防卡墙、简易储物箱、铁斧与铁制短刀及模态面板
	# ==========================================================================
	# 刻意把玩家放在即将生成储物箱的东南角，验证热替换后防卡墙保护
	player.global_position = Vector3(2.35, 0.05, 2.35)
	var wood_pre_lv3: int = stats.get_item_count("wood")
	var stone_pre_lv3: int = stats.get_item_count("stone")
	var iron_pre_lv3: int = stats.get_item_count("iron_ore")
	_assert_true(crafting_system.try_upgrade_shelter(), "Lv2 -> Lv3 升级应成功")
	_assert_eq(stats.get_item_count("wood"), wood_pre_lv3 - 12, "升至 Lv3 应扣除 12 木材")
	_assert_eq(stats.get_item_count("stone"), stone_pre_lv3 - 18, "升至 Lv3 应扣除 18 石块")
	_assert_eq(stats.get_item_count("iron_ore"), iron_pre_lv3 - 6, "升至 Lv3 应扣除 6 铁矿石")
	_assert_eq(shelter_manager.get_current_level(), 3, "升级后等级应为 Lv3")
	_assert_eq(shelter_manager.get_shelter_name(), "普通的石屋", "Lv3 名称必须为 普通的石屋")
	_assert_true(is_equal_approx(shelter_manager.get_interior_size(), 6.0), "Lv3 尺寸应为 6.0m")
	_assert_eq(shelter_manager.get_defense(), 22, "Lv3 防御应为 22")
	_assert_eq(shelter_manager.get_max_durability(), 900, "Lv3 耐久上限应为 900")
	_assert_true(is_equal_approx(shelter_shield.get_shield_radius(), 6.8), "Lv3 保护罩半径应扩展至 6.8m")
	_assert_true(shelter_manager.has_station("storage"), "Lv3 应解锁并生成简易储物箱")
	_assert_true(
		absf(player.global_position.x) < 2.6 and absf(player.global_position.z) < 2.6,
		"热替换升级后玩家应处于新石屋安全空位不被卡墙"
	)
	_assert_eq(hud.get_shelter_label_text(), "庇护所：Lv3 普通的石屋", "Lv3 HUD 庇护所名称未刷新")
	_assert_eq(hud.get_shelter_stats_text(), "耐久：900/900  |  防御：22", "Lv3 HUD 防御耐久未刷新")
	_assert_true(not crafting_system.try_upgrade_shelter(), "已达 Lv3 时不应继续升级")

	# Lv3 制作铁斧与铁制短刀
	var w_pre_ia: int = stats.get_item_count("wood")
	var io_pre_ia: int = stats.get_item_count("iron_ore")
	_assert_true(crafting_system.try_craft_tool("iron_axe", true), "Lv3 应可制作铁斧")
	_assert_eq(stats.get_item_count("wood"), w_pre_ia - 4, "制作铁斧应扣除 4 木材")
	_assert_eq(stats.get_item_count("iron_ore"), io_pre_ia - 4, "制作铁斧应扣除 4 铁矿石")
	_assert_eq(player.get_active_tool_mesh_name(), "IronAxeMesh", "装备铁斧后手持模型应为 IronAxeMesh")
	_assert_true(is_equal_approx(interact_ray.target_position.z, -3.4), "铁斧射程应为 3.4m")

	var w_pre_id: int = stats.get_item_count("wood")
	var io_pre_id: int = stats.get_item_count("iron_ore")
	var f_pre_id: int = stats.get_item_count("fur")
	_assert_true(crafting_system.try_craft_tool("iron_dagger", true), "Lv3 应可制作铁制短刀")
	_assert_eq(stats.get_item_count("wood"), w_pre_id - 2, "制作铁制短刀应扣除 2 木材")
	_assert_eq(stats.get_item_count("iron_ore"), io_pre_id - 4, "制作铁制短刀应扣除 4 铁矿石")
	_assert_eq(stats.get_item_count("fur"), f_pre_id - 1, "制作铁制短刀应扣除 1 毛皮")
	_assert_eq(player.get_active_tool_mesh_name(), "IronDaggerMesh", "装备铁制短刀后手持模型应为 IronDaggerMesh")

	# 验证装备循环切换与模态面板暂停控制联动
	var before_cycle: String = stats.get_equipped_tool_id()
	var after_cycle: String = stats.cycle_equipped_tool(1)
	_assert_true(after_cycle != before_cycle, "拥有多件装备时循环切换应切换到下一件装备")
	_assert_true(hud.get_tool_slot_text().contains(stats.get_equipped_tool_name()), "HUD 手持装备栏未同步更新")

	for modal_name: String in ["upgrade", "workbench", "campfire", "storage"]:
		hud.open_modal(modal_name)
		_assert_true(hud.is_modal_open() and hud.get_active_modal_type() == modal_name, "应成功打开 %s 模态面板" % modal_name)
		_assert_true(player.is_modal_open(), "模态面板 %s 打开时玩家控制器应进入暂停视角状态" % modal_name)
	hud.close_modal()
	_assert_true(not hud.is_modal_open() and not player.is_modal_open(), "关闭模态面板后玩家应恢复操作状态")

	# ==========================================================================
	# 19. Slice 4：校验 DayNightCycle 昼夜推进、光照雾效参数与第 1-3 天保护罩保持激活
	# ==========================================================================
	event_bus.shield_expired.connect(_on_shield_expired)
	event_bus.shelter_damaged.connect(_on_shelter_damaged)
	event_bus.game_over_triggered.connect(_on_game_over_triggered)
	_shield_expired_count = 0
	_shelter_damage_events.clear()
	_game_over_reasons.clear()

	_assert_eq(day_night_cycle.get_current_day(), 1, "初始天数应为第 1 天")
	_assert_eq(day_night_cycle.get_current_phase(), "day", "初始时段应为 day")
	_assert_true(shelter_shield.is_shield_active, "第 1 天保护罩应处于激活状态")
	_assert_true(not shelter_shield.barrier_shape.disabled, "第 1 天 Layer 6 保护罩碰撞体应开启")

	# 推进 Day 1：day -> dusk -> night -> Day 2 day
	day_night_cycle.advance_to_next_phase()
	_assert_eq(day_night_cycle.get_current_phase(), "dusk", "推进一次后应进入黄昏 dusk")
	_assert_true(hud.get_day_label_text().contains("黄昏"), "黄昏时 HUD 标题应显示黄昏")

	day_night_cycle.advance_to_next_phase()
	_assert_eq(day_night_cycle.get_current_phase(), "night", "再次推进应进入夜晚 night")
	_assert_true(hud.get_day_label_text().contains("夜晚"), "夜晚时 HUD 标题应显示夜晚")

	if world_env != null and world_env.environment != null:
		var night_env: Environment = world_env.environment
		_assert_true(night_env.fog_depth_end >= 10.0 and night_env.fog_depth_end <= 15.0, "夜晚深度雾能见度应收缩至 10m-14m 区间")
		_assert_true(not night_env.volumetric_fog_enabled, "夜晚禁止开启 Volumetric Fog")
		_assert_true(not night_env.sdfgi_enabled, "夜晚禁止开启 SDFGI")
		_assert_true(not night_env.ssao_enabled, "夜晚禁止开启 SSAO")

	# Day 1 夜晚刷新 Lv1 小野狗（Layer 5 enemy）且保护罩仍激活
	var d1_monsters: Array = world_builder.get_night_monsters()
	_assert_true(d1_monsters.size() >= 2, "Day 1 夜晚应生成 Lv1 小野狗")
	for m_var: Variant in d1_monsters:
		var m: CharacterBody3D = m_var as CharacterBody3D
		_assert_true(is_instance_of(m, night_monster_script), "夜间野怪应为 NightMonster 实例")
		_assert_true(m.get_collision_layer_value(Config.LAYER_ENEMY), "夜间野怪必须开启 Layer 5 enemy")
		_assert_true(m.get_collision_mask_value(Config.LAYER_SHIELD_BARRIER), "夜间野怪必须与 Layer 6 shield_barrier 碰撞")
		_assert_eq(m.display_name, "Lv1 小野狗", "Day 1 夜间野怪应为 Lv1 小野狗")
	_assert_true(shelter_shield.is_shield_active, "Day 1 夜晚保护罩应保持激活")

	# 推进到 Day 2 清晨：天数递增，野怪进入撤离并可完整清理
	day_night_cycle.advance_to_next_phase()
	_assert_eq(day_night_cycle.get_current_day(), 2, "夜晚结束后应递增至第 2 天")
	_assert_eq(day_night_cycle.get_current_phase(), "day", "次日清晨应恢复为 day")
	for m_var: Variant in d1_monsters:
		var m: CharacterBody3D = m_var as CharacterBody3D
		if is_instance_valid(m):
			_assert_true(m.is_retreating(), "天亮后存活夜间野怪应切换至撤离状态")
			for _step: int in range(6):
				if is_instance_valid(m) and not m.is_dead():
					m._physics_process(0.5)
	await process_frame
	_assert_eq(world_builder.get_night_monsters().size(), 0, "天亮撤离完成后夜间野怪应全部清理释放")

	# 推进到 Day 3（保护罩最后 1 天仍有效）
	day_night_cycle.jump_to_day_hour(3, 19.5)
	_assert_eq(day_night_cycle.get_current_day(), 3, "应跳转至第 3 天")
	_assert_true(shelter_shield.is_shield_active, "第 3 天保护罩仍应有效")
	_assert_true(not shelter_shield.barrier_shape.disabled, "第 3 天 Layer 6 碰撞体仍应开启")
	_assert_eq(_shield_expired_count, 0, "第 3 天结束前不应提前触发 shield_expired")

	# ==========================================================================
	# 20. Slice 4：校验进入第 4 天保护罩永久消散、Layer 6 禁用与 Layer 4 室内安全区保留
	# ==========================================================================
	day_night_cycle.jump_to_day_hour(4, 18.5)
	await _step_physics_frames(2)
	_assert_eq(day_night_cycle.get_current_day(), 4, "F11 逻辑应直达第 4 天")
	_assert_eq(day_night_cycle.get_current_phase(), "dusk", "第 4 天 18:30 应处于黄昏 dusk")
	_assert_true(not shelter_shield.is_shield_active, "第 4 天保护罩必须永久消散")
	_assert_true(shelter_shield.barrier_shape.disabled, "第 4 天 Layer 6 护盾碰撞体必须禁用 (disabled == true)")
	_assert_true(not shelter_shield.barrier_body.get_collision_layer_value(Config.LAYER_SHIELD_BARRIER), "第 4 天 Layer 6 碰撞层应关闭")
	_assert_eq(_shield_expired_count, 1, "进入第 4 天应准确发射 1 次 EventBus.shield_expired")
	_assert_eq(hud.get_shield_label_text(), "保护罩：已消散", "护盾消散后 HUD 应更新为 保护罩：已消散")
	_assert_eq(chat_channel.get_alive_survivors(), 618, "Day 4 保护罩消散后 9527 区存活人数应骤降至 618")
	_assert_eq(hud.get_survivor_count_text(), "9527区 存活：618 / 1000", "护盾消散后 HUD 区域存活人数未同步更新")
	_assert_true(chat_channel.has_message_containing("保护罩"), "护盾消散后区域频道历史应包含保护罩预警与消散剧本")

	# 验证 Layer 4 室内安全区仍保留并区分室内/室外，且 Layer 5 野怪不再被 Layer 6 阻挡
	player.global_position = Vector3(0.0, 0.05, 0.0)
	await _step_physics_frames(3)
	_assert_true(shelter_shield.is_player_in_safe_zone(), "护盾消散后玩家在庇护所室内仍应判定为安全区")
	_assert_eq(hud.get_safe_zone_label_text(), "安全区：庇护所室内", "护盾消散后室内提示应为 安全区：庇护所室内")

	var dummy_enemy_d4 := CharacterBody3D.new()
	dummy_enemy_d4.collision_layer = 0
	dummy_enemy_d4.collision_mask = 0
	dummy_enemy_d4.set_collision_layer_value(Config.LAYER_ENEMY, true)
	dummy_enemy_d4.set_collision_mask_value(Config.LAYER_WORLD, true)
	dummy_enemy_d4.set_collision_mask_value(Config.LAYER_SHIELD_BARRIER, true)
	var enemy_col_d4 := CollisionShape3D.new()
	var enemy_shape_d4 := CapsuleShape3D.new()
	enemy_shape_d4.radius = 0.35
	enemy_shape_d4.height = 1.0
	enemy_col_d4.shape = enemy_shape_d4
	dummy_enemy_d4.add_child(enemy_col_d4)
	main_scene.add_child(dummy_enemy_d4)
	await _step_physics_frames(2)
	var enemy_blocked_after_expiry: bool = dummy_enemy_d4.test_move(
		Transform3D(Basis.IDENTITY, Vector3(0.0, 0.8, -7.8)),
		Vector3(0.0, 0.0, 2.2)
	)
	_assert_true(not enemy_blocked_after_expiry, "第 4 天护盾消散后 Layer 5 野怪应能穿过原保护罩边界")
	dummy_enemy_d4.queue_free()

	# 清理第 3 晚撤离中残留野怪
	for m_var: Variant in world_builder.get_night_monsters():
		var m: CharacterBody3D = m_var as CharacterBody3D
		if is_instance_valid(m):
			for _step: int in range(6):
				if is_instance_valid(m) and not m.is_dead():
					m._physics_process(0.5)
	await process_frame

	# ==========================================================================
	# 21. Slice 4：校验 Day 5 夜晚刷新 Lv2 成年野狗与次日清晨清理（含实秒推进校验）
	# ==========================================================================
	day_night_cycle.jump_to_day_hour(5, 19.2)
	var d5_monsters: Array = world_builder.get_night_monsters()
	var found_lv1_dog: bool = false
	var found_lv2_dog: bool = false
	for m_var: Variant in d5_monsters:
		var m: CharacterBody3D = m_var as CharacterBody3D
		if m.monster_level == 1 and m.display_name == "Lv1 小野狗":
			found_lv1_dog = true
		elif m.monster_level == 2 and m.display_name == "Lv2 成年野狗":
			found_lv2_dog = true
	_assert_true(found_lv1_dog, "Day 5 夜晚应刷新 Lv1 小野狗")
	_assert_true(found_lv2_dog, "Day 5 夜晚应混合刷新 Lv2 成年野狗")

	# 用真实秒数推进过夜进入 Day 6 清晨，验证实秒计时推进与野怪撤离清理
	day_night_cycle.advance_real_seconds(Config.NIGHT_DURATION_SEC + 1.0)
	_assert_eq(day_night_cycle.get_current_day(), 6, "实秒推进过夜后应递增至第 6 天")
	_assert_eq(day_night_cycle.get_current_phase(), "day", "Day 6 清晨应恢复为 day")
	for m_var: Variant in d5_monsters:
		var m: CharacterBody3D = m_var as CharacterBody3D
		if is_instance_valid(m):
			_assert_true(m.is_retreating(), "Day 6 清晨到来后 Day 5 夜间野怪应进入撤离状态")
			for _step: int in range(6):
				if is_instance_valid(m) and not m.is_dead():
					m._physics_process(0.5)
	await process_frame
	_assert_eq(world_builder.get_night_monsters().size(), 0, "Day 6 清晨撤离结束后所有夜间野怪应被清理")

	# ==========================================================================
	# 22. Slice 4：校验庇护所破防公式 max(0, atk - def) 与木屋/石屋修补逻辑
	# ==========================================================================
	var lv1_dog_atk: int = int(Config.get_night_monster_config(1)["shelter_attack"])
	var lv2_dog_atk: int = int(Config.get_night_monster_config(2)["shelter_attack"])
	_assert_eq(lv1_dog_atk, 10, "Lv1 小野狗对庇护所攻击应为 10")
	_assert_eq(lv2_dog_atk, 18, "Lv2 成年野狗对庇护所攻击应为 18")

	# (a) Lv0 破旧的小木屋（防御 0）受 Lv1 小野狗（攻击 10）撞击 -> 扣 10 耐久
	shelter_manager.build_shelter(0, player, true)
	_shelter_damage_events.clear()
	var dmg_lv0_vs_lv1: int = shelter_manager.apply_monster_attack(lv1_dog_atk, "Lv1 小野狗")
	_assert_eq(dmg_lv0_vs_lv1, 10, "Lv0（防御 0）受 Lv1 小野狗（攻击 10）撞击应扣 10 耐久")
	_assert_eq(shelter_manager.get_current_durability(), 90, "Lv0 扣血后当前耐久应为 90/100")
	_assert_true(_shelter_damage_events.size() == 1 and not bool(_shelter_damage_events[-1]["blocked"]), "Lv0 破防受击时 blocked 应为 false")

	# 校验受损后在屋内面向南墙/修补柱时显示 [按住 E] 修补庇护所 提示
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.rotation = Vector3(0.0, PI, 0.0)
	await _step_physics_frames(3)
	_assert_true(hud.is_hover_prompt_visible(), "庇护所受损时屋内面向墙体/修补柱应显示修补提示")
	_assert_true(hud.get_hover_prompt_text().contains("[按住 E] 修补庇护所"), "屋内修补提示文案应包含 [按住 E] 修补庇护所")

	# (b) Lv2 坚固的小木屋（防御 12）受 Lv1 小野狗（攻击 10）撞击 -> 扣 0 耐久且 blocked == true
	shelter_manager.build_shelter(2, player, true)
	_shelter_damage_events.clear()
	var dmg_lv2_vs_lv1: int = shelter_manager.apply_monster_attack(lv1_dog_atk, "Lv1 小野狗")
	_assert_eq(dmg_lv2_vs_lv1, 0, "Lv2（防御 12）受 Lv1 小野狗（攻击 10）撞击应为 0 伤害（未破防）")
	_assert_eq(shelter_manager.get_current_durability(), 500, "未破防时 Lv2 耐久应保持 500")
	_assert_true(_shelter_damage_events.size() == 1 and bool(_shelter_damage_events[-1]["blocked"]), "未破防时信号 blocked 必须为 true")
	_assert_true(hud.get_last_toast_text().contains("未破防"), "未破防时 HUD 应弹出未破防反馈提示")

	# (c) Lv2 坚固的小木屋（防御 12）受 Lv2 成年野狗（攻击 18）撞击 -> 扣 6 耐久
	var dmg_lv2_vs_lv2: int = shelter_manager.apply_monster_attack(lv2_dog_atk, "Lv2 成年野狗")
	_assert_eq(dmg_lv2_vs_lv2, 6, "Lv2（防御 12）受 Lv2 成年野狗（攻击 18）撞击应扣 6 耐久")
	_assert_eq(shelter_manager.get_current_durability(), 494, "Lv2 受成年野狗攻击后耐久应为 494/500")
	_assert_true(not bool(_shelter_damage_events[-1]["blocked"]), "破防扣血时 blocked 应为 false")

	# 验证木屋修补（消耗木材 1 回复 +25 且不超过 max_durability）
	shelter_manager.current_durability = 460
	var wood_before_rep: int = stats.get_item_count("wood")
	if wood_before_rep < 5:
		stats.add_item("wood", 5)
		wood_before_rep = stats.get_item_count("wood")
	_assert_true(shelter_manager.try_repair_once(stats), "Lv2 木屋受损后修补应成功")
	_assert_eq(stats.get_item_count("wood"), wood_before_rep - 1, "Lv2 木屋单次修补应消耗 1 木材")
	_assert_eq(shelter_manager.get_current_durability(), 485, "Lv2 木屋修补后耐久应 +25（460 -> 485）")
	_assert_true(shelter_manager.try_repair_once(stats), "Lv2 木屋第二次修补应成功")
	_assert_eq(shelter_manager.get_current_durability(), 500, "修补后耐久不应超过上限 500")
	_assert_true(not shelter_manager.try_repair_once(stats), "耐久已满时不应再消耗材料修补")

	# (d) Lv3 普通的石屋（防御 22）受 Lv2 成年野狗（攻击 18）撞击 -> 扣 0 耐久且 blocked == true
	shelter_manager.build_shelter(3, player, true)
	_shelter_damage_events.clear()
	var dmg_lv3_vs_lv2: int = shelter_manager.apply_monster_attack(lv2_dog_atk, "Lv2 成年野狗")
	_assert_eq(dmg_lv3_vs_lv2, 0, "Lv3（防御 22）受 Lv2 成年野狗（攻击 18）撞击应为 0 伤害（未破防）")
	_assert_eq(shelter_manager.get_current_durability(), 900, "未破防时 Lv3 石屋耐久应保持 900")
	_assert_true(_shelter_damage_events.size() == 1 and bool(_shelter_damage_events[-1]["blocked"]), "Lv3 抵挡成年野狗时 blocked 必须为 true")

	# 验证 Lv3 石屋修补（消耗石块 1 回复 +40 且不超过 max_durability）
	shelter_manager.current_durability = 870
	var stone_before_rep: int = stats.get_item_count("stone")
	if stone_before_rep < 5:
		stats.add_item("stone", 5)
		stone_before_rep = stats.get_item_count("stone")
	_assert_true(shelter_manager.try_repair_once(stats), "Lv3 石屋受损后修补应成功")
	_assert_eq(stats.get_item_count("stone"), stone_before_rep - 1, "Lv3 石屋修补应消耗 1 石块")
	_assert_eq(shelter_manager.get_current_durability(), 900, "Lv3 石屋修补后应封顶回满至 900")

	# ==========================================================================
	# 23. Slice 4：校验第一人称射线武器反击 Lv1 小野狗、火把击退位移与击杀掉落兽牙入包
	# ==========================================================================
	var test_dog: CharacterBody3D = world_builder.spawn_night_monster(1, Vector2(0.0, -14.0))
	_assert_true(test_dog != null, "应能生成测试用 Lv1 小野狗")
	if test_dog != null:
		player.global_position = Vector3(0.0, 0.05, -12.1)
		player.rotation = Vector3.ZERO
		# 略微俯视瞄准地面高度的 Lv1 小野狗，实测 Layer 5 InteractRay 命中与火把挥击击退
		var head_pivot: Node3D = player.get_node_or_null("HeadPivot") as Node3D
		if head_pivot != null:
			head_pivot.rotation.x = deg_to_rad(-28.0)
		stats.equip_tool("torch")
		player._swing_cooldown_timer = 0.0
		await _step_physics_frames(2)

		var dist_before_kb: float = Vector2(
			test_dog.global_position.x - player.global_position.x,
			test_dog.global_position.z - player.global_position.z
		).length()
		var hp_before_torch: int = test_dog.current_health
		var swung_torch: bool = player.try_primary_action()
		_assert_true(swung_torch, "装备火把时挥击应成功执行")
		_assert_eq(test_dog.current_health, hp_before_torch - 8, "通过第一人称 Layer 5 射线挥击火把命中 Lv1 小野狗应造成 8 点伤害")
		await _step_physics_frames(3)
		var dist_after_kb: float = Vector2(
			test_dog.global_position.x - player.global_position.x,
			test_dog.global_position.z - player.global_position.z
		).length()
		_assert_true(
			dist_after_kb > dist_before_kb + 0.35,
			"火把命中夜间野怪应产生明显背离玩家的击退位移 (before=%.2f, after=%.2f)" % [dist_before_kb, dist_after_kb]
		)

		# 切换铁制短刀击败 Lv1 小野狗并验证掉落兽牙与 HUD 同步
		var fang_before: int = stats.get_item_count("fang")
		var dagger_dmg: int = int(Config.get_tool_config("iron_dagger")["attack_damage"])
		stats.equip_tool("iron_dagger")
		while not test_dog.is_dead():
			test_dog.apply_hit(dagger_dmg, player.global_position, 0.0, 0.0)
		_assert_true(test_dog.is_dead(), "Lv1 小野狗生命归零后应死亡")
		_assert_eq(stats.get_item_count("fang"), fang_before + 1, "击杀 Lv1 小野狗后背包兽牙应 +1")
		_assert_true(hud.get_resource_summary_text().contains("兽牙 %d" % (fang_before + 1)), "HUD 资源条应实时同步兽牙数量")
		await process_frame
		_assert_true(not is_instance_valid(test_dog), "被击杀的 Lv1 小野狗应从场景树释放")

	# ==========================================================================
	# 24. Slice 5：校验 Tab 区域频道历史弹窗、第 7 晚 3 波兽潮调度与 Lv3 狂暴野狗头领生成
	# ==========================================================================
	event_bus.beast_tide_wave_started.connect(_on_beast_tide_wave_started)
	event_bus.victory_triggered.connect(_on_victory_triggered)
	event_bus.endless_mode_entered.connect(_on_endless_mode_entered)
	_beast_tide_waves.clear()
	_victory_summaries.clear()
	_endless_entered_count = 0

	# 玩家回到 Lv3 石屋室内并摆正视角
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.rotation = Vector3.ZERO
	var reset_head: Node3D = player.get_node_or_null("HeadPivot") as Node3D
	if reset_head != null:
		reset_head.rotation.x = 0.0

	# 校验 Tab 历史聊天面板展开/关闭与视角暂停联动
	hud.toggle_chat_history()
	_assert_true(hud.is_chat_history_open() and player.is_modal_open(), "打开区域频道历史面板时应暂停玩家视角控制")
	hud.toggle_chat_history()
	_assert_true(not hud.is_chat_history_open() and not player.is_modal_open(), "再次切换关闭区域频道历史面板后应恢复玩家控制")

	# 模拟 F10 跳至第 7 天黄昏 18:30，再进入第 7 晚 19:00 触发 3 波兽潮
	day_night_cycle.jump_to_day_hour(7, 18.5)
	_assert_eq(day_night_cycle.get_current_day(), 7, "F10 逻辑应直达第 7 天")
	_assert_eq(day_night_cycle.get_current_phase(), "dusk", "第 7 天 18:30 应处于黄昏 dusk")
	_assert_eq(chat_channel.get_alive_survivors(), 388, "第 7 天白天 9527 区存活数应为 388")
	_assert_true(chat_channel.has_message_containing("迷雾兽潮"), "第 7 天黄昏应推送兽潮通告剧本")

	day_night_cycle.advance_to_next_phase()
	_assert_eq(day_night_cycle.get_current_phase(), "night", "推进后应进入第 7 天夜晚")
	_assert_true(world_builder.is_beast_tide_active(), "第 7 晚入夜应激活兽潮波次调度器")
	_assert_eq(world_builder.get_active_beast_tide_wave(), 1, "入夜首波应为第 1 波")
	_assert_eq(_beast_tide_waves.size(), 1, "应发射第 1 波 beast_tide_wave_started 信号")
	_assert_eq(world_builder.get_night_monsters().size(), 4, "第 7 晚第 1 波应刷新 4 只 Lv1 小野狗")
	_assert_true(hud.is_beast_tide_banner_visible(), "兽潮期间 HUD 顶部波次提示条应显示")
	_assert_true(hud.get_beast_tide_banner_text().contains("第 1/3 波"), "HUD 顶部提示条应显示第 1/3 波")

	# 推进第 1 波超时进入 20s 喘息修补期
	world_builder.advance_beast_tide_seconds(Config.BEAST_TIDE_WAVE_TIMEOUT_SEC + 0.5)
	_assert_true(hud.get_beast_tide_banner_text().contains("喘息修补期"), "波次间歇应显示喘息修补期倒计时")

	# 推进 20s 喘息期结束 -> 第 2 波（含修车老周求救静默剧本）
	world_builder.advance_beast_tide_seconds(Config.BEAST_TIDE_BREAK_DURATION_SEC + 0.5)
	_assert_eq(world_builder.get_active_beast_tide_wave(), 2, "喘息结束后应推进至第 2 波")
	_assert_eq(_beast_tide_waves.size(), 2, "应累计发射 2 次 beast_tide_wave_started 信号")
	_assert_true(world_builder.get_night_monsters().size() <= Config.BEAST_TIDE_MAX_CONCURRENT_ENEMIES, "第 2 波同屏怪物总数不得超过 8 只")
	_assert_true(chat_channel.has_message_containing("修车老周") and chat_channel.has_message_containing("头像灰了"), "第 2 波应推送修车老周求救静默微恐剧本")
	_assert_true(chat_channel.get_alive_survivors() <= 332, "第 2 波爆发后 9527 区存活数应进一步下降")

	# 推进第 2 波超时 + 20s 喘息期 -> 第 3 波（压轴含 Lv3 狂暴野狗头领）
	world_builder.advance_beast_tide_seconds(Config.BEAST_TIDE_WAVE_TIMEOUT_SEC + Config.BEAST_TIDE_BREAK_DURATION_SEC + 1.0)
	await process_frame
	_assert_eq(world_builder.get_active_beast_tide_wave(), 3, "第 2 波喘息结束后应推进至第 3 波压轴")
	_assert_eq(_beast_tide_waves.size(), 3, "第 7 晚应准确触发 3 波兽潮")
	_assert_true(bool(_beast_tide_waves[-1]["has_boss"]), "第 3 波信号应标记 has_boss == true")
	_assert_true(world_builder.get_night_monsters().size() <= Config.BEAST_TIDE_MAX_CONCURRENT_ENEMIES, "第 3 波同屏怪物总数仍不得超过 8 只")

	var boss_monster: CharacterBody3D = null
	for m_var: Variant in world_builder.get_night_monsters():
		var m: CharacterBody3D = m_var as CharacterBody3D
		if m.monster_level == 3 and m.is_boss:
			boss_monster = m
			break
	_assert_true(boss_monster != null, "第 7 晚第 3 波必须生成 Lv3 狂暴野狗头领")
	if boss_monster != null:
		_assert_eq(boss_monster.display_name, "Lv3 狂暴野狗头领", "Boss 显示名必须严格为 Lv3 狂暴野狗头领")
		_assert_true(boss_monster.get_collision_layer_value(Config.LAYER_ENEMY), "Lv3 狂暴野狗头领必须开启 Layer 5 enemy")
		_assert_eq(boss_monster.max_health, 140, "第 7 晚 Lv3 狂暴野狗头领生命值应为 140")
		_assert_eq(boss_monster.shelter_attack, 28, "第 7 晚 Lv3 狂暴野狗头领对庇护所攻击应为 28")
		_assert_true(hud.is_boss_hp_visible(), "Boss 存活期间 HUD 顶部应显示 Boss 血条")
		_assert_eq(hud.get_boss_hp_text(), "140/140", "Boss 初始血条数字应为 140/140")

	# ==========================================================================
	# 25. Slice 5：校验 Boss 攻屋破防公式（Lv3 石屋防御 22 承伤 28 -> 扣 6）与击杀掉落头领兽牙
	# ==========================================================================
	_assert_eq(shelter_manager.get_current_level(), 3, "此时庇护所应为 Lv3 普通的石屋")
	_assert_eq(shelter_manager.get_defense(), 22, "Lv3 普通的石屋防御应为 22")
	shelter_manager.current_durability = shelter_manager.get_max_durability()
	_shelter_damage_events.clear()
	var boss_atk: int = boss_monster.shelter_attack if boss_monster != null else 28
	var dmg_lv3_vs_boss: int = shelter_manager.apply_monster_attack(boss_atk, "Lv3 狂暴野狗头领")
	_assert_eq(dmg_lv3_vs_boss, 6, "Lv3 普通的石屋（防御 22）承受 Lv3 狂暴野狗头领（攻击 28）撞击应精确扣 6 耐久")
	_assert_eq(shelter_manager.get_current_durability(), 894, "承伤后 Lv3 石屋耐久应为 894/900")
	_assert_true(_shelter_damage_events.size() == 1 and not bool(_shelter_damage_events[-1]["blocked"]), "Boss 破防扣血时 blocked 必须为 false")

	if boss_monster != null:
		var boss_fang_before: int = stats.get_item_count("boss_fang")
		var fur_before_boss: int = stats.get_item_count("fur")
		var bosses_killed_before: int = stats.bosses_killed
		var dagger_hit: int = int(Config.get_tool_config("iron_dagger")["attack_damage"])
		while not boss_monster.is_dead():
			boss_monster.apply_hit(dagger_hit, player.global_position, 0.0, 0.0)
		_assert_true(boss_monster.is_dead(), "Lv3 狂暴野狗头领生命归零后应死亡")
		_assert_eq(stats.get_item_count("boss_fang"), boss_fang_before + 1, "击杀 Boss 后背包头领兽牙应 +1")
		_assert_eq(stats.get_item_count("fur"), fur_before_boss + 3, "击杀 Boss 后背包毛皮应 +3")
		_assert_eq(stats.bosses_killed, bosses_killed_before + 1, "击杀 Boss 后 bosses_killed 统计应递增")
		_assert_true(hud.get_resource_summary_text().contains("头领兽牙 %d" % (boss_fang_before + 1)), "HUD 资源条应同步显示头领兽牙")
		_assert_true(not hud.is_boss_hp_visible(), "Boss 被击杀后顶部 Boss 血条应自动隐藏")
		await process_frame
		_assert_true(not is_instance_valid(boss_monster), "被击杀的 Lv3 狂暴野狗头领应从场景树释放")

	# ==========================================================================
	# 26. Slice 5：校验坚持至第 8 天清晨 06:00 触发 7 天主线通关弹窗
	# ==========================================================================
	day_night_cycle.advance_to_next_phase()
	_assert_eq(day_night_cycle.get_current_day(), 8, "第 7 晚结束后应进入第 8 天清晨")
	_assert_eq(day_night_cycle.get_current_phase(), "day", "第 8 天清晨应为 day 时段")
	_assert_eq(_victory_summaries.size(), 1, "到达第 8 天清晨应准确触发 1 次 EventBus.victory_triggered")
	_assert_true(day_night_cycle.has_won_main_goal, "触发通关后 has_won_main_goal 应为 true")
	_assert_true(day_night_cycle.is_paused, "弹出主线通关结算窗时昼夜时钟应暂停")
	_assert_true(hud.is_victory_visible(), "触发通关后 HUD 应显示七日通关结算弹窗")
	_assert_true(player.is_victory_open(), "弹出通关窗时玩家控制器应暂停操作")
	_assert_eq(chat_channel.get_alive_survivors(), 284, "第 7 晚兽潮结束后 9527 区存活数应为 284")
	_assert_true(hud.get_victory_summary_text().contains("普通的石屋"), "通关结算摘要应展示当前庇护所名称")

	# ==========================================================================
	# 27. Slice 5：校验无缝进入无尽模式、第 14 天无尽兽潮且不重复弹出主线通关
	# ==========================================================================
	day_night_cycle.enter_endless_mode()
	_assert_eq(_endless_entered_count, 1, "调用 enter_endless_mode() 应发射 1 次 EventBus.endless_mode_entered")
	_assert_true(day_night_cycle.is_endless_mode, "进入无尽模式后 is_endless_mode 应为 true")
	_assert_true(not day_night_cycle.is_paused, "进入无尽模式后昼夜时钟应恢复推进")
	_assert_true(not hud.is_victory_visible(), "进入无尽模式后通关结算窗应关闭")
	_assert_true(not player.is_victory_open(), "进入无尽模式后玩家应恢复正常控制")
	_assert_true(hud.is_showing_endless_mode(), "HUD 应切换至无尽模式标记")
	_assert_true(hud.get_day_label_text().contains("无尽模式"), "HUD 顶部天数显示应包含 无尽模式 前缀")

	# 清理第 7 晚残留撤离野怪
	for m_var: Variant in world_builder.get_night_monsters():
		var m: CharacterBody3D = m_var as CharacterBody3D
		if is_instance_valid(m):
			for _step: int in range(6):
				if is_instance_valid(m) and not m.is_dead():
					m._physics_process(0.5)
	await process_frame

	# 推进至第 14 天夜晚：应触发第 2 轮无尽兽潮（数值温和强化 +15%）
	var waves_before_d14: int = _beast_tide_waves.size()
	day_night_cycle.jump_to_day_hour(14, 19.2)
	_assert_eq(day_night_cycle.get_current_day(), 14, "无尽模式应可推进至第 14 天")
	_assert_true(world_builder.is_beast_tide_active(), "无尽模式第 14 天夜晚应再次触发无尽兽潮")
	_assert_true(
		_beast_tide_waves.size() > waves_before_d14 and int(_beast_tide_waves[-1]["day"]) == 14,
		"第 14 天夜晚应发射对应无尽兽潮波次信号"
	)
	var d14_monsters: Array = world_builder.get_night_monsters()
	_assert_true(d14_monsters.size() > 0, "第 14 天无尽兽潮应刷新夜间野怪")
	if d14_monsters.size() > 0:
		var scaled_pup: CharacterBody3D = d14_monsters[0] as CharacterBody3D
		_assert_true(scaled_pup.max_health > 30, "第 14 天第 2 轮无尽兽潮野怪生命应按 +15% 温和强化（>30）")

	# 熬过第 14 晚到达第 15 天清晨：不应重复弹出主线通关，存活数保持保底不归零
	day_night_cycle.advance_to_next_phase()
	_assert_eq(day_night_cycle.get_current_day(), 15, "第 14 晚结束后应递增至第 15 天")
	_assert_eq(_victory_summaries.size(), 1, "无尽模式推进天数不应重复触发主线通关弹窗")
	_assert_true(not hud.is_victory_visible(), "无尽模式第 15 天不应重新弹出主线通关窗")
	_assert_true(
		chat_channel.get_alive_survivors() >= Config.REGION_MIN_SURVIVORS,
		"无尽模式存活人数应平滑递减且保底不归零"
	)

	# ==========================================================================
	# 28. Slice 4 回归：校验玩家生命归零触发失败弹窗并锁定操作
	# ==========================================================================
	stats.apply_damage(999.0, "Lv2 成年野狗")
	_assert_eq(_game_over_reasons.size(), 1, "玩家生命归零应触发 EventBus.game_over_triggered")
	_assert_true(hud.is_game_over_visible(), "触发失败后 HUD 应显示失败结算弹窗")
	_assert_true(player.is_game_over(), "触发失败后玩家控制器应进入锁定停止状态")

	if _failed:
		print("=== Slice 1 + Slice 2 + Slice 3 + Slice 4 + Slice 5 + Slice 6 Headless Smoke Test FAILED ===")
		quit(1)
	else:
		print("=== Slice 1 + Slice 2 + Slice 3 + Slice 4 + Slice 5 + Slice 6 Headless Smoke Test PASSED (All assertions succeeded) ===")
		quit(0)


# Slice 6：检验程序化外观复用、地表与碰撞一致，以及无声卡时的内存音效。
func _check_presentation(world: Node3D, shield: Node3D, player: CharacterBody3D) -> void:
	var landscape: Script = load("res://scripts/assets/landscape.gd")
	var bank: Script = load("res://scripts/assets/sound_bank.gd")
	var ground: StaticBody3D = world.get_ground_body()
	var surface := ground.get_node_or_null("GroundCollision") as CollisionShape3D
	_assert_true(surface != null and surface.shape is HeightMapShape3D, "林地必须使用与网格同源的高度碰撞")
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	for xz: Vector2 in [Vector2(188, 11), Vector2(-188, 22), Vector2(5, -188), Vector2(-17, -188)]:
		var p := Vector3(xz.x, landscape.altitude(xz.x, xz.y), xz.y)
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2, p + Vector3.DOWN * 2, 1)
		var hit := space.intersect_ray(ray)
		_assert_true(hit.get("collider") == ground, "林地边缘未检测到地面 %s" % xz)
		if not hit.is_empty():
			var point: Vector3 = hit.position
			_assert_true(absf(point.y - landscape.altitude(xz.x, xz.y)) < 0.015, "地表高度与碰撞不一致 %s" % xz)

	var pine: ArrayMesh = landscape.pine(0)
	_assert_true(pine == landscape.pine(0) and pine.get_surface_count() == 1, "松树应复用合并后的单表面网格")
	_assert_true(shield.visual_mesh.material_override is ShaderMaterial, "保护罩应启用波纹着色器")
	var hand: Node3D = player.get_hand_tool_pivot()
	_assert_eq(hand.get_child_count(), 6, "第一人称应准备六种手持工具")
	for key: String in bank.VOICES:
		var audio: AudioStreamWAV = bank.clip(key)
		_assert_true(not audio.data.is_empty() and audio == bank.clip(key), "内存合成音效缺失或没有复用 %s" % key)
		_assert_true(audio.data.decode_s16(0) == 0 and audio.data.decode_s16(audio.data.size() - 2) == 0,
			"音效首尾应平滑回到零点 %s" % key)


func _on_safe_zone_changed(is_in_safe_zone: bool) -> void:
	_safe_zone_events.append(is_in_safe_zone)


func _on_toast_requested(message: String, _tone: String) -> void:
	_toast_events.append(message)


func _on_shield_expired() -> void:
	_shield_expired_count += 1


func _on_shelter_damaged(raw_atk: int, actual_dmg: int, current_hp: int, max_hp: int, blocked: bool) -> void:
	_shelter_damage_events.append({
		"raw_atk": raw_atk,
		"actual_dmg": actual_dmg,
		"current_hp": current_hp,
		"max_hp": max_hp,
		"blocked": blocked,
	})


func _on_game_over_triggered(reason: String) -> void:
	_game_over_reasons.append(reason)


func _on_beast_tide_wave_started(day: int, wave_index: int, total_waves: int, has_boss: bool) -> void:
	_beast_tide_waves.append({
		"day": day,
		"wave_index": wave_index,
		"total_waves": total_waves,
		"has_boss": has_boss,
	})


func _on_victory_triggered(stats_summary: Dictionary) -> void:
	_victory_summaries.append(stats_summary)


func _on_endless_mode_entered() -> void:
	_endless_entered_count += 1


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
