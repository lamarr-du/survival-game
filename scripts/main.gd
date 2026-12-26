extends Node3D
## 主场景装配脚本（薄场景、厚代码）
## Slice 1 + Slice 2：按顺序挂载灰盒世界（含可采集树木/碎石堆与白天动物）、Lv0 破旧的小木屋、
## 新手保护罩、第一人称玩家（含生锈手斧与生理背包）及 HUD。

const WorldBuilderScript = preload("res://scripts/world/world_builder.gd")
const ShelterManagerScript = preload("res://scripts/world/shelter_manager.gd")
const ShelterShieldScript = preload("res://scripts/world/shelter_shield.gd")
const PlayerControllerScript = preload("res://scripts/player/player_controller.gd")
const SurvivalStatsScript = preload("res://scripts/player/survival_stats.gd")
const HudBuilderScript = preload("res://scripts/ui/hud_builder.gd")

var world_builder: Node3D
var shelter_manager: Node3D
var shelter_shield: Node3D
var player: CharacterBody3D
var survival_stats: SurvivalStatsScript
var hud: CanvasLayer


func _ready() -> void:
	world_builder = WorldBuilderScript.new()
	world_builder.name = "WorldBuilder"
	add_child(world_builder)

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

	hud = HudBuilderScript.new()
	hud.name = "HUD"
	add_child(hud)

	# 同步首帧安全区、生理数值、背包与交互提示，使 HUD 与 EventBus 立即一致
	shelter_shield.sync_initial_state(player)
	player.sync_initial_ui_state()
