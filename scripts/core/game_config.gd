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

# --- Slice 1 初始天数与新手保护罩参数 ---
const INITIAL_DAY: int = 1
const INITIAL_DAY_PHASE_TEXT: String = "白天"
const SHIELD_DURATION_DAYS: int = 3
const SHIELD_RADIUS: float = 4.5

# --- 灰盒林间空地参数 ---
const WORLD_GROUND_SIZE: float = 80.0
const WORLD_TREE_COUNT: int = 22
const WORLD_TREE_MIN_DIST: float = 9.0
const WORLD_TREE_MAX_DIST: float = 34.0
const WORLD_TREE_MIN_SPACING: float = 4.5
const WORLD_ROCK_COUNT: int = 12
const WORLD_ROCK_MIN_DIST: float = 7.0
const WORLD_ROCK_MAX_DIST: float = 30.0
const WORLD_ROCK_MIN_SPACING: float = 3.5
const WORLD_LAYOUT_SEED: int = 9527

# --- Slice 2 生理数值与消耗品配置 ---
const MAX_HEALTH: float = 100.0
const MAX_HUNGER: float = 100.0
const MAX_THIRST: float = 100.0
# 饥饿约 12 分钟自然掉空，口渴约 10 分钟自然掉空（克制节奏，确保探索体验从容）
const HUNGER_DECAY_PER_SEC: float = 100.0 / 720.0
const THIRST_DECAY_PER_SEC: float = 100.0 / 600.0
const STARVATION_HP_LOSS_PER_SEC: float = 1.5
const DEHYDRATION_HP_LOSS_PER_SEC: float = 2.0
const WATER_THIRST_RESTORE: float = 35.0
const BREAD_HUNGER_RESTORE: float = 35.0
const DEBUG_DRAIN_AMOUNT: float = 30.0
const DEBUG_REFILL_SUPPLIES_COUNT: int = 1

# --- Slice 2 初始背包与物品命名 ---
const DEFAULT_EQUIPPED_TOOL: String = "rusty_hatchet"
const INITIAL_INVENTORY: Dictionary = {
	"water": 3,
	"bread": 3,
	"wood": 0,
	"stone": 0,
	"rabbit_meat": 0,
	"chicken_meat": 0,
	"fur": 0,
	"feather": 0,
}

const ITEM_NAMES: Dictionary = {
	"water": "矿泉水",
	"bread": "面包",
	"wood": "木材",
	"stone": "石块",
	"rabbit_meat": "兔肉",
	"chicken_meat": "鸡肉",
	"fur": "毛皮",
	"feather": "羽毛",
}

# --- Slice 2 可采集节点配置 ---
const GATHERABLES: Dictionary = {
	"tree": {
		"id": "tree",
		"name": "树木",
		"action_verb": "砍伐",
		"max_durability": 30,
		"drop_item": "wood",
		"drop_amount": 3,
	},
	"rock": {
		"id": "rock",
		"name": "碎石堆",
		"action_verb": "开采",
		"max_durability": 30,
		"drop_item": "stone",
		"drop_amount": 2,
	},
}

# --- Slice 2 白天生物生态生成与边界配置 ---
const WORLD_RABBIT_COUNT: int = 5
const WORLD_CHICKEN_COUNT: int = 5
const ANIMAL_MIN_DIST_FROM_CENTER: float = 6.2
const ANIMAL_MAX_DIST_FROM_CENTER: float = 34.0
const ANIMAL_SPAWN_MIN_DIST: float = 8.5
const ANIMAL_SPAWN_MAX_DIST: float = 25.0

# --- 庇护所平缓成长线配置（Lv0 ~ Lv3 基准，Lv4+ 留给无尽模式扩展） ---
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
		"unlock_feature": "初始物资占位",
	},
	1: {
		"level": 1,
		"name": "普通的小木屋",
		"interior_size": 4.0,
		"wall_height": 2.6,
		"wall_thickness": 0.18,
		"door_width": 1.25,
		"door_height": 2.1,
		"max_durability": 180,
		"defense": 4,
		"unlock_feature": "基础工作台",
	},
	2: {
		"level": 2,
		"name": "坚固的小木屋",
		"interior_size": 5.0,
		"wall_height": 2.7,
		"wall_thickness": 0.22,
		"door_width": 1.3,
		"door_height": 2.1,
		"max_durability": 300,
		"defense": 10,
		"unlock_feature": "简易火堆",
	},
	3: {
		"level": 3,
		"name": "普通的石屋",
		"interior_size": 6.0,
		"wall_height": 2.9,
		"wall_thickness": 0.26,
		"door_width": 1.35,
		"door_height": 2.15,
		"max_durability": 500,
		"defense": 18,
		"unlock_feature": "简易储物与进阶工具制作",
	},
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

# --- 后续切片占位配置：夜间敌对野怪（Slice 4/5 启用） ---
const NIGHT_MONSTERS: Dictionary = {
	1: {
		"id": "wild_pup",
		"name": "小野狗",
		"level": 1,
		"attack": 8,
	},
	2: {
		"id": "adult_wild_dog",
		"name": "成年野狗",
		"level": 2,
		"attack": 15,
	},
	3: {
		"id": "frenzied_dog_leader",
		"name": "狂暴野狗头领",
		"level": 3,
		"attack": 24,
	},
}

# --- 工具与简易武器线（Slice 2 启用生锈手斧，其余留待 Slice 3 工作台解锁） ---
const TOOLS: Dictionary = {
	"rusty_hatchet": {
		"id": "rusty_hatchet",
		"name": "生锈手斧",
		"tier": 0,
		"category": "gather",
		"range": 3.0,
		"cooldown": 0.45,
		"gather_damage": 10,
		"attack_damage": 10,
	},
	"stone_axe": {"id": "stone_axe", "name": "石斧", "tier": 1, "category": "gather"},
	"iron_axe": {"id": "iron_axe", "name": "铁斧", "tier": 3, "category": "gather"},
	"torch": {"id": "torch", "name": "火把", "tier": 1, "category": "light"},
	"wooden_spear": {"id": "wooden_spear", "name": "简易木矛", "tier": 1, "category": "weapon"},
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


static func get_item_name(item_id: String) -> String:
	return String(ITEM_NAMES.get(item_id, item_id))
