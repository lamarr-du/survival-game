class_name GameConfig
extends RefCounted
## 全局数值、物理碰撞层与平缓命名配置表。
## 严格遵守 AGENTS.md 命名克制与碰撞层规划，后续切片配置结构仅做占位预留。

# --- 物理碰撞层编号（统一搭配 set_collision_layer_value / set_collision_mask_value 使用） ---
const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_INTERACTABLE: int = 3
const LAYER_SAFE_ZONE: int = 4
const LAYER_ENEMY: int = 5
const LAYER_SHIELD_BARRIER: int = 6

# --- 玩家第一人称控制器参数 ---
const PLAYER_CAPSULE_RADIUS: float = 0.35
const PLAYER_CAPSULE_HEIGHT: float = 1.8
const PLAYER_EYE_HEIGHT: float = 1.6
const PLAYER_MOVE_SPEED: float = 5.2
const PLAYER_GROUND_ACCEL: float = 16.0
const PLAYER_AIR_ACCEL: float = 5.0
const PLAYER_JUMP_VELOCITY: float = 4.8
const PLAYER_GRAVITY: float = 13.5
const PLAYER_MOUSE_SENSITIVITY: float = 0.0022
const PLAYER_PITCH_MIN_DEG: float = -80.0
const PLAYER_PITCH_MAX_DEG: float = 80.0

# --- Slice 1/4 昼夜时长、初始天数与新手保护罩参数 ---
const INITIAL_DAY: int = 1
const INITIAL_HOUR: float = 6.0
const INITIAL_DAY_PHASE_TEXT: String = "白天"
const SHIELD_DURATION_DAYS: int = 3
const SHIELD_RADIUS: float = 4.5
# 每日 06:00 起算：白天 06:00-18:00 (180s)、黄昏 18:00-19:00 (30s)、夜晚 19:00-06:00 (120s)
const DAY_DURATION_SEC: float = 180.0
const DUSK_DURATION_SEC: float = 30.0
const NIGHT_DURATION_SEC: float = 120.0
const PHASE_DAY_START_HOUR: float = 6.0
const PHASE_DUSK_START_HOUR: float = 18.0
const PHASE_NIGHT_START_HOUR: float = 19.0
const DAWN_REGEN_RATIO := 0.65
const DAY_REGEN_RATIO := 0.30
const NIGHT_PACK_INTERVAL := 16.0

# --- 远征移动、气候环境与离家守备平衡参数 ---
const SPRINT_SPEED_MULTIPLIER: float = 1.55
const STAMINA_DRAIN_PER_SEC: float = 10.0
const STAMINA_RECOVER_PER_SEC: float = 6.0
const SPRINT_RECOVER_THRESHOLD: float = 35.0
const SNOW_COLD_GAIN_PER_SEC: float = 2.0
const WARM_COLD_RECOVER_PER_SEC: float = 6.0
const HYPOTHERMIA_HP_LOSS_PER_SEC: float = 0.8
const SAND_THIRST_EXTRA_WALK: float = 0.39
const SAND_THIRST_EXTRA_SPRINT: float = 0.68
const WARM_COAT_COST: Dictionary = {"fur": 2}
const SOUTH_BRIDGE_REPAIR_COST: Dictionary = {"wood": 6}
const CART_ROUTE_REPAIR_COST: Dictionary = {"wood": 6, "iron_ore": 2}
const OUTPOST_FIRE_COST: Dictionary = {"wood": 3}
const OUTPOST_FIRE_RADIUS: float = 7.0
const CART_FARE_TIME_SEC: float = 12.0
const REMOTE_CAMP_DIST: float = 100.0
const NIGHT_FOG_DAMAGE_PER_SEC: float = 1.1
const REMOTE_ASSAULT_COOLDOWN_MULT: float = 1.6
const REMOTE_OVERNIGHT_SAFETY_MARGIN: int = 30

# --- Slice 4 屋内修补与火把击退配置 ---
const SHELTER_REPAIR_HOLD_DURATION: float = 0.5
const SHELTER_REPAIR_WOOD_COST: int = 1
const SHELTER_REPAIR_WOOD_RESTORE: int = 25
const SHELTER_REPAIR_STONE_COST: int = 1
const SHELTER_REPAIR_STONE_RESTORE: int = 40
const TORCH_KNOCKBACK_STRENGTH: float = 9.5
const TORCH_KNOCKBACK_STEP: float = 0.85
const TORCH_STUN_DURATION: float = 0.45

# --- Slice 5 9527 号区域频道、第 7 晚兽潮与无尽模式配置 ---
const MAIN_GOAL_DAYS: int = 7
const BEAST_TIDE_INTERVAL_DAYS: int = 7
const BEAST_TIDE_BREAK_DURATION_SEC: float = 20.0
const BEAST_TIDE_WAVE_TIMEOUT_SEC: float = 22.0
const BEAST_TIDE_MAX_CONCURRENT_ENEMIES: int = 8
const ENDLESS_TIDE_STAT_STEP: float = 0.15
const REGION_CODE: String = "9527"
const REGION_TOTAL_SURVIVORS: int = 1000
const REGION_MIN_SURVIVORS: int = 42

# --- 林地与旧版内圈布局 ---
const WORLD_GROUND_SIZE: float = 1024.0
const FOREST_LIMIT := WORLD_GROUND_SIZE * 0.5 - 2.0
const NEAR_WORLD_TREE_COUNT := 22
const WORLD_TREE_COUNT: int = 1140
const WORLD_TREE_MIN_DIST: float = 9.0
const WORLD_TREE_MAX_DIST: float = 34.0
const WORLD_TREE_MIN_SPACING: float = 4.5
const NEAR_WORLD_ROCK_COUNT := 12
const WORLD_ROCK_COUNT: int = 396
const WORLD_ROCK_MIN_DIST: float = 8.2
const WORLD_ROCK_MAX_DIST: float = 30.0
const WORLD_ROCK_MIN_SPACING: float = 3.5
const NEAR_WORLD_IRON_ORE_COUNT := 7
const WORLD_IRON_ORE_COUNT: int = 216
const WORLD_IRON_MIN_DIST: float = 14.0
const WORLD_IRON_MAX_DIST: float = 33.0
const WORLD_IRON_MIN_SPACING: float = 5.0
const WORLD_LAYOUT_SEED: int = 9527

# --- Slice 2/3 生理数值与消耗品配置 ---
const MAX_HEALTH: float = 100.0
const MAX_HUNGER: float = 100.0
const MAX_THIRST: float = 100.0
# 饥饿约 12 分钟自然掉空，口渴约 10 分钟自然掉空（克制节奏，确保探索体验从容）
const HUNGER_DECAY_PER_SEC: float = 100.0 / 720.0
const THIRST_DECAY_PER_SEC: float = 100.0 / 600.0
const STARVATION_HP_LOSS_PER_SEC: float = 1.5
const DEHYDRATION_HP_LOSS_PER_SEC: float = 2.0
const WATER_CAPACITY := 3
const WATER_THIRST_RESTORE: float = 35.0
const BREAD_HUNGER_RESTORE: float = 35.0
const COOKED_RABBIT_HUNGER_RESTORE: float = 55.0
const COOKED_RABBIT_HEALTH_RESTORE: float = 10.0
const COOKED_CHICKEN_HUNGER_RESTORE: float = 60.0
const COOKED_CHICKEN_HEALTH_RESTORE: float = 12.0
const DEBUG_DRAIN_AMOUNT: float = 30.0
const DEBUG_REFILL_SUPPLIES_COUNT: int = 1
const DEBUG_GRANT_SUPPLIES: Dictionary = {
	"wood": 30,
	"stone": 30,
	"iron_ore": 15,
	"rabbit_meat": 3,
	"chicken_meat": 3,
	"fur": 5,
	"feather": 5,
}

# --- Slice 2/3/4/5 初始背包与物品命名 ---
const DEFAULT_EQUIPPED_TOOL: String = "rusty_hatchet"
const INITIAL_INVENTORY: Dictionary = {
	"water": WATER_CAPACITY,
	"bread": 3,
	"wood": 0,
	"stone": 0,
	"iron_ore": 0,
	"rabbit_meat": 0,
	"chicken_meat": 0,
	"fur": 0,
	"feather": 0,
	"fang": 0,
	"boss_fang": 0,
	"cooked_rabbit": 0,
	"cooked_chicken": 0,
}

# 制作后直接装配，剩余耐用次数与物资一同保存。
const FIELD_KITS := {
	"padding": {"name": "羽绒护垫", "cost": {"fur": 2, "feather": 4},
		"uses": 10, "power": 2, "tool": "", "effect": "被野狗咬中时减伤"},
	"spear_tip": {"name": "兽牙矛尖", "cost": {"fang": 3, "wood": 1},
		"uses": 20, "power": 4, "tool": "wooden_spear", "effect": "木矛对野狗伤害增加"},
	"dagger_edge": {"name": "头领牙刃", "cost": {"boss_fang": 1, "iron_ore": 1},
		"uses": 40, "power": 6, "tool": "iron_dagger", "effect": "铁制短刀对野狗伤害增加"},
}

const ITEM_NAMES: Dictionary = {
	"water": "矿泉水",
	"bread": "面包",
	"wood": "木材",
	"stone": "石块",
	"iron_ore": "铁矿石",
	"rabbit_meat": "兔肉",
	"chicken_meat": "鸡肉",
	"fur": "毛皮",
	"feather": "羽毛",
	"fang": "兽牙",
	"boss_fang": "头领兽牙",
	"cooked_rabbit": "烤兔肉",
	"cooked_chicken": "烤鸡肉",
}

# --- Slice 2/3 可采集节点配置 ---
const GATHERABLES: Dictionary = {
	"tree": {
		"id": "tree",
		"name": "树木",
		"action_verb": "砍伐",
		"max_durability": 30,
		"drop_item": "wood",
		"drop_amount": 3,
		"required_tool_tier": 0,
		"tier_hint": "",
	},
	"rock": {
		"id": "rock",
		"name": "碎石堆",
		"action_verb": "开采",
		"max_durability": 30,
		"drop_item": "stone",
		"drop_amount": 2,
		"required_tool_tier": 0,
		"tier_hint": "",
	},
	"iron_ore": {
		"id": "iron_ore",
		"name": "铁矿石",
		"action_verb": "开采",
		"max_durability": 45,
		"drop_item": "iron_ore",
		"drop_amount": 2,
		"required_tool_tier": 1,
		"tier_hint": "需要石斧或更高级工具才能开采铁矿石",
	},
}

# --- Slice 2 白天生物生态生成与边界配置 ---
const NEAR_WORLD_RABBIT_COUNT := 5
const WORLD_RABBIT_COUNT: int = 12
const NEAR_WORLD_CHICKEN_COUNT := 5
const WORLD_CHICKEN_COUNT: int = 12
const ANIMAL_MIN_DIST_FROM_CENTER: float = 7.8
const ANIMAL_MAX_DIST_FROM_CENTER: float = FOREST_LIMIT - 2.0
const ANIMAL_SPAWN_MIN_DIST: float = 9.0
const ANIMAL_SPAWN_MAX_DIST: float = 25.0

# --- 庇护所平缓成长线配置（Lv0 ~ Lv3 基准，Lv4+ 留给无尽模式扩展） ---
const MAX_SHELTER_LEVEL: int = 3
const SHELTER_LEVELS: Dictionary = {
	0: {
		"level": 0,
		"name": "破旧的小木屋",
		"interior_size": 3.0,
		"wall_height": 2.4,
		"wall_thickness": 0.16,
		"door_width": 1.2,
		"door_height": 2.05,
		"max_durability": 100,
		"defense": 0,
		"shield_radius": 4.5,
		"upgrade_cost": {},
		"unlock_feature": "初始破旧避风木屋（无功能台）",
	},
	1: {
		"level": 1,
		"name": "普通的小木屋",
		"interior_size": 4.0,
		"wall_height": 2.6,
		"wall_thickness": 0.18,
		"door_width": 1.25,
		"door_height": 2.1,
		"max_durability": 250,
		"defense": 5,
		"shield_radius": 5.2,
		"upgrade_cost": {"wood": 8, "stone": 4},
		"unlock_feature": "完整木墙 + 可开关木门 + 解锁基础工作台",
	},
	2: {
		"level": 2,
		"name": "坚固的小木屋",
		"interior_size": 5.0,
		"wall_height": 2.75,
		"wall_thickness": 0.22,
		"door_width": 1.3,
		"door_height": 2.1,
		"max_durability": 500,
		"defense": 12,
		"shield_radius": 6.0,
		"upgrade_cost": {"wood": 14, "stone": 10, "fur": 2},
		"unlock_feature": "原木加固墙体 + 解锁简易火堆（烤肉）",
	},
	3: {
		"level": 3,
		"name": "普通的石屋",
		"interior_size": 6.0,
		"wall_height": 2.95,
		"wall_thickness": 0.26,
		"door_width": 1.35,
		"door_height": 2.15,
		"max_durability": 900,
		"defense": 22,
		"shield_radius": 6.8,
		"upgrade_cost": {"wood": 12, "stone": 18, "iron_ore": 6},
		"unlock_feature": "石砌墙体 + 解锁简易储物箱与铁器进阶制作",
	},
	# --- 无尽模式预留扩展位（本次暂不实装实体升级） ---
	# 4: {
	# 	"level": 4,
	# 	"name": "坚固的石屋",
	# 	"interior_size": 7.0,
	# 	"wall_height": 3.1,
	# 	"wall_thickness": 0.30,
	# 	"max_durability": 1450,
	# 	"defense": 32,
	# 	"unlock_feature": "加厚石砌墙体（无尽模式后续扩展预留）",
	# },
}

# --- 白天普通生物（Slice 2 启用，严格保持低阶写实命名） ---
const DAY_ANIMALS: Dictionary = {
	1: {
		"id": "white_rabbit",
		"name": "小白兔",
		"display_name": "Lv1 小白兔",
		"level": 1,
		"max_health": 20,
		"wander_speed": 1.35,
		"flee_speed": 4.2,
		"flee_speed_min": 3.9,
		"flee_speed_max": 4.5,
		"hop_velocity": 3.4,
		"hop_interval": 0.55,
		"zigzag_interval": 0.9,
		"alert_radius": 5.5,
		"safe_flee_distance": 13.0,
		"drops": {"rabbit_meat": 1, "fur": 1},
	},
	2: {
		"id": "chicken",
		"name": "小鸡",
		"display_name": "Lv2 小鸡",
		"level": 2,
		"max_health": 25,
		"wander_speed": 1.55,
		"flee_speed": 3.4,
		"flee_speed_min": 2.4,
		"flee_speed_max": 3.7,
		"hop_velocity": 1.8,
		"hop_interval": 0.85,
		"zigzag_interval": 0.45,
		"alert_radius": 5.0,
		"safe_flee_distance": 11.5,
		"drops": {"chicken_meat": 1, "feather": 1},
	},
}

# --- 夜间敌对野怪配置（Slice 4 启用 Lv1/Lv2，Slice 5 启用第 7 晚 Lv3 狂暴野狗头领与三波兽潮） ---
const NIGHT_MONSTER_SPAWN_MIN_DIST: float = 18.0
const NIGHT_MONSTER_SPAWN_MAX_DIST: float = 26.0

const NIGHT_MONSTERS: Dictionary = {
	1: {
		"id": "wild_pup",
		"name": "小野狗",
		"display_name": "Lv1 小野狗",
		"level": 1,
		"is_boss": false,
		"max_health": 30,
		"attack": 10,
		"shelter_attack": 10,
		"player_attack": 8,
		"attack_cooldown": 1.4,
		"move_speed": 4.2,
		"scale": 1.0,
		"drops": {"fang": 1, "fur": 1},
	},
	2: {
		"id": "adult_wild_dog",
		"name": "成年野狗",
		"display_name": "Lv2 成年野狗",
		"level": 2,
		"is_boss": false,
		"max_health": 55,
		"attack": 18,
		"shelter_attack": 18,
		"player_attack": 14,
		"attack_cooldown": 1.2,
		"move_speed": 4.8,
		"scale": 1.35,
		"drops": {"fang": 2, "fur": 1},
	},
	3: {
		"id": "frenzied_dog_leader",
		"name": "狂暴野狗头领",
		"display_name": "Lv3 狂暴野狗头领",
		"level": 3,
		"is_boss": true,
		"max_health": 140,
		"attack": 28,
		"shelter_attack": 28,
		"player_attack": 20,
		"attack_cooldown": 1.5,
		"move_speed": 4.6,
		"scale": 1.75,
		"drops": {"boss_fang": 1, "fur": 3},
	},
}

# --- 第 7 晚（及无尽模式每 7 天）三波兽潮编队（同屏总数严格控制在 8 只以内，保护 4GB 独显帧率） ---
const DAY7_BEAST_TIDE_WAVES: Array = [
	{
		"wave_index": 1,
		"spawns": [1, 1, 1, 1],
		"has_boss": false,
	},
	{
		"wave_index": 2,
		"spawns": [1, 1, 1, 2, 2],
		"has_boss": false,
	},
	{
		"wave_index": 3,
		"spawns": [2, 2, 3],
		"has_boss": true,
	},
]

# --- 工具与简易武器线（Slice 3 完整启用，平缓梯队） ---
const WORKBENCH_RECIPES_ORDER: Array[String] = [
	"stone_axe",
	"wooden_spear",
	"torch",
	"iron_axe",
	"iron_dagger",
]

const TOOLS: Dictionary = {
	"rusty_hatchet": {
		"id": "rusty_hatchet",
		"name": "生锈手斧",
		"tier": 0,
		"mining_tier": 0,
		"category": "gather",
		"unlock_shelter_level": 0,
		"craftable": false,
		"recipe": {},
		"range": 3.0,
		"cooldown": 0.45,
		"gather_damage": 10,
		"wood_efficiency": 10,
		"stone_efficiency": 10,
		"iron_efficiency": 0,
		"attack_damage": 8,
		"emits_light": false,
		"desc": "开局自带：伐木/采石 10 | 不可采铁 | 伤害 8",
	},
	"stone_axe": {
		"id": "stone_axe",
		"name": "石斧",
		"tier": 1,
		"mining_tier": 1,
		"category": "gather",
		"unlock_shelter_level": 1,
		"craftable": true,
		"recipe": {"wood": 4, "stone": 3},
		"range": 3.2,
		"cooldown": 0.42,
		"gather_damage": 18,
		"wood_efficiency": 18,
		"stone_efficiency": 18,
		"iron_efficiency": 12,
		"attack_damage": 12,
		"emits_light": false,
		"desc": "伐木/采石 18 | 可采铁矿 12 | 动物伤害 12 | 射程 3.2m",
	},
	"wooden_spear": {
		"id": "wooden_spear",
		"name": "木矛",
		"tier": 1,
		"mining_tier": 0,
		"category": "weapon",
		"unlock_shelter_level": 1,
		"craftable": true,
		"recipe": {"wood": 5, "stone": 1},
		"range": 4.0,
		"cooldown": 0.40,
		"gather_damage": 6,
		"wood_efficiency": 6,
		"stone_efficiency": 4,
		"iron_efficiency": 0,
		"attack_damage": 16,
		"emits_light": false,
		"desc": "长距防身/狩猎 | 动物伤害 16 | 射程 4.0m | 冷却 0.40s",
	},
	"torch": {
		"id": "torch",
		"name": "火把",
		"tier": 1,
		"mining_tier": 0,
		"category": "light",
		"unlock_shelter_level": 1,
		"craftable": true,
		"recipe": {"wood": 3, "fur": 1},
		"range": 3.0,
		"cooldown": 0.45,
		"gather_damage": 5,
		"wood_efficiency": 5,
		"stone_efficiency": 4,
		"iron_efficiency": 0,
		"attack_damage": 8,
		"emits_light": true,
		"desc": "手持暖色照明光 | 挥击伤害 8 | 射程 3.0m",
	},
	"iron_axe": {
		"id": "iron_axe",
		"name": "铁斧",
		"tier": 2,
		"mining_tier": 2,
		"category": "gather",
		"unlock_shelter_level": 3,
		"craftable": true,
		"recipe": {"wood": 4, "iron_ore": 4},
		"range": 3.4,
		"cooldown": 0.38,
		"gather_damage": 30,
		"wood_efficiency": 30,
		"stone_efficiency": 30,
		"iron_efficiency": 25,
		"attack_damage": 16,
		"emits_light": false,
		"desc": "伐木/采石 30 | 采铁 25 | 动物伤害 16 | 射程 3.4m",
	},
	"iron_dagger": {
		"id": "iron_dagger",
		"name": "铁制短刀",
		"tier": 2,
		"mining_tier": 0,
		"category": "weapon",
		"unlock_shelter_level": 3,
		"craftable": true,
		"recipe": {"wood": 2, "iron_ore": 4, "fur": 1},
		"range": 3.2,
		"cooldown": 0.32,
		"gather_damage": 6,
		"wood_efficiency": 6,
		"stone_efficiency": 4,
		"iron_efficiency": 0,
		"attack_damage": 26,
		"emits_light": false,
		"desc": "高攻速近战防身 | 伤害 26 | 射程 3.2m | 冷却 0.32s",
	},
}

# --- Slice 3 简易火堆烤肉配方（Lv2 坚固的小木屋解锁） ---
const COOKING_RECIPES_ORDER: Array[String] = [
	"cooked_rabbit",
	"cooked_chicken",
]

const COOKING_RECIPES: Dictionary = {
	"cooked_rabbit": {
		"id": "cooked_rabbit",
		"name": "烤兔肉",
		"output_item": "cooked_rabbit",
		"output_amount": 1,
		"unlock_shelter_level": 2,
		"cost": {"rabbit_meat": 1, "wood": 1},
		"hunger_restore": COOKED_RABBIT_HUNGER_RESTORE,
		"health_restore": COOKED_RABBIT_HEALTH_RESTORE,
		"desc": "食用回复 饥饿 +55、生命 +10",
	},
	"cooked_chicken": {
		"id": "cooked_chicken",
		"name": "烤鸡肉",
		"output_item": "cooked_chicken",
		"output_amount": 1,
		"unlock_shelter_level": 2,
		"cost": {"chicken_meat": 1, "wood": 1},
		"hunger_restore": COOKED_CHICKEN_HUNGER_RESTORE,
		"health_restore": COOKED_CHICKEN_HEALTH_RESTORE,
		"desc": "食用回复 饥饿 +60、生命 +12",
	},
}


static func get_shelter_config(level: int) -> Dictionary:
	if SHELTER_LEVELS.has(level):
		return SHELTER_LEVELS[level]
	return SHELTER_LEVELS[0]


static func get_tool_config(tool_id: String) -> Dictionary:
	if TOOLS.has(tool_id):
		return TOOLS[tool_id]
	return TOOLS[DEFAULT_EQUIPPED_TOOL]


static func get_gatherable_config(node_type: String) -> Dictionary:
	if GATHERABLES.has(node_type):
		return GATHERABLES[node_type]
	return GATHERABLES["tree"]


static func get_day_animal_config(level: int) -> Dictionary:
	if DAY_ANIMALS.has(level):
		return DAY_ANIMALS[level]
	return DAY_ANIMALS[1]


static func get_night_monster_config(level: int) -> Dictionary:
	if NIGHT_MONSTERS.has(level):
		return NIGHT_MONSTERS[level]
	return NIGHT_MONSTERS[1]


static func get_phase_display_name(phase: String) -> String:
	match phase:
		"dusk":
			return "黄昏"
		"night":
			return "夜晚"
		_:
			return "白天"


static func get_cooking_recipe(recipe_id: String) -> Dictionary:
	if COOKING_RECIPES.has(recipe_id):
		return COOKING_RECIPES[recipe_id]
	return {}


static func get_item_name(item_id: String) -> String:
	return String(ITEM_NAMES.get(item_id, item_id))


static func format_cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for key: Variant in cost.keys():
		var item_id: String = String(key)
		parts.append("%s %d" % [get_item_name(item_id), int(cost[key])])
	return " + ".join(parts)


static func is_beast_tide_day(day: int, is_endless: bool) -> bool:
	if day == MAIN_GOAL_DAYS:
		return true
	if is_endless and day > MAIN_GOAL_DAYS and (day % BEAST_TIDE_INTERVAL_DAYS) == 0:
		return true
	return false


static func get_beast_tide_round(day: int) -> int:
	return maxi(1, int(day / BEAST_TIDE_INTERVAL_DAYS))


static func get_endless_stat_multiplier(day: int) -> float:
	var round_idx: int = get_beast_tide_round(day)
	return 1.0 + float(maxi(0, round_idx - 1)) * ENDLESS_TIDE_STAT_STEP
