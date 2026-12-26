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
const WORLD_LAYOUT_SEED: int = 9527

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

# --- 后续切片占位配置：白天普通生物（Slice 2 启用，Slice 1 不实例化） ---
const DAY_ANIMALS: Dictionary = {
	1: {
		"id": "white_rabbit",
		"name": "小白兔",
		"level": 1,
		"drops": ["rabbit_meat", "fur"],
	},
	2: {
		"id": "chicken",
		"name": "小鸡",
		"level": 2,
		"drops": ["chicken_meat", "feather"],
	},
}

# --- 后续切片占位配置：夜间敌对野怪（Slice 4/5 启用，Slice 1 不实例化） ---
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

# --- 后续切片占位配置：工具与简易武器线（Slice 2/3 启用，Slice 1 不实例化） ---
const TOOLS: Dictionary = {
	"rusty_hatchet": {"name": "生锈手斧", "tier": 0, "category": "gather"},
	"stone_axe": {"name": "石斧", "tier": 1, "category": "gather"},
	"iron_axe": {"name": "铁斧", "tier": 3, "category": "gather"},
	"torch": {"name": "火把", "tier": 1, "category": "light"},
	"wooden_spear": {"name": "简易木矛", "tier": 1, "category": "weapon"},
}


static func get_shelter_config(level: int) -> Dictionary:
	if SHELTER_LEVELS.has(level):
		return SHELTER_LEVELS[level]
	return SHELTER_LEVELS[0]
