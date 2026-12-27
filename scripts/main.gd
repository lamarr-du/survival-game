extends Node3D
## 主场景装配脚本（薄场景、厚代码）
## Slice 1 + Slice 2 + Slice 3 + Slice 4：按顺序挂载灰盒世界（资源/白天动物/夜间野怪）、
## 昼夜循环光照雾效系统、Lv0–Lv3 庇护所（破防与修补）、前 3 天保护罩（Day 4 消散）、
## 第一人称玩家、制作与烤肉系统及 HUD/交互面板/失败结算弹窗。

const WorldBuilderScript = preload("res://scripts/world/world_builder.gd")
const DayNightCycleScript = preload("res://scripts/core/day_night_cycle.gd")
const ShelterManagerScript = preload("res://scripts/world/shelter_manager.gd")
const ShelterShieldScript = preload("res://scripts/world/shelter_shield.gd")
const PlayerControllerScript = preload("res://scripts/player/player_controller.gd")
const SurvivalStatsScript = preload("res://scripts/player/survival_stats.gd")
const CraftingSystemScript = preload("res://scripts/player/crafting_system.gd")
const HudBuilderScript = preload("res://scripts/ui/hud_builder.gd")

var world_builder: Node3D
var day_night_cycle: DayNightCycleScript
var shelter_manager: Node3D
var shelter_shield: Node3D
var player: CharacterBody3D
var survival_stats: SurvivalStatsScript
var crafting_system: CraftingSystemScript
var hud: CanvasLayer


func _ready() -> void:
	world_builder = WorldBuilderScript.new()
	world_builder.name = "WorldBuilder"
	add_child(world_builder)

	day_night_cycle = DayNightCycleScript.new()
	day_night_cycle.name = "DayNightCycle"
	add_child(day_night_cycle)
	day_night_cycle.setup(world_builder.get_world_environment(), world_builder.get_sun_light())

	shelter_manager = ShelterManagerScript.new()
	shelter_manager.name = "ShelterManager"
	add_child(shelter_manager)

	shelter_shield = ShelterShieldScript.new()
	shelter_shield.name = "ShelterShield"
	add_child(shelter_shield)

	player = PlayerControllerScript.new()
	player.name = "Player"
	# 出生在 Lv0 破旧的小木屋正中，默认面朝 -Z（门框外侧林间空地）
	player.position = shelter_manager.get_spawn_position()
	player.rotation = Vector3.ZERO
	add_child(player)
	survival_stats = player.get_survival_stats()

	crafting_system = CraftingSystemScript.new()
	crafting_system.name = "CraftingSystem"
	add_child(crafting_system)
	crafting_system.setup(survival_stats, shelter_manager, player)

	hud = HudBuilderScript.new()
	hud.name = "HUD"
	add_child(hud)
	hud.set_crafting_system(crafting_system)

	player.set_world_refs(shelter_manager, day_night_cycle, hud)

	# 同步首帧昼夜时钟、庇护所状态、安全区、生理数值、背包、手持装备与交互提示
	day_night_cycle.sync_initial_state()
	shelter_manager.sync_initial_state()
	shelter_shield.sync_initial_state(player)
	player.sync_initial_ui_state()
