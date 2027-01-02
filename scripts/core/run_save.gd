extends RefCounted
## 仅保存明确列出的逻辑状态。场景、材质、碰撞和信号由新场景重建。
const Config = preload("res://scripts/core/game_config.gd")
const VERSION := 2
const CLOCK := ["current_day", "day_elapsed_hours", "current_phase", "is_endless_mode", "has_won_main_goal"]
const STATS := ["stamina", "exhausted", "coat", "cold", "health", "hunger", "thirst", "equipped_tool_id", "owned_tools", "inventory",
	"monsters_killed", "bosses_killed", "total_wood_gathered"]
const CHAT := ["alive_survivors", "_message_history", "_queued_messages", "_triggered_scripts",
	"_is_endless_mode", "_has_reacted_upgrade", "_has_reacted_blocked", "_has_reacted_shield_expired"]
const WORLD := ["_regen_serial", "_pending_night_spawns", "_is_night_spawning_active", "_night_elapsed",
	"_monster_serial", "_is_endless_mode", "_tide_active", "_tide_day", "_tide_wave_index",
	"_tide_in_break", "_tide_break_timer", "_tide_wave_elapsed", "_tide_stat_multiplier"]
const CREATURE := ["position", "rotation", "velocity", "current_health", "state"]
const ANIMAL := CREATURE + ["habitat", "animal_level", "_move_dir", "_state_timer", "_hop_timer", "_zigzag_timer",
	"_flee_min_timer", "_current_flee_speed", "_zigzag_angle_rad", "_last_threat_pos", "_has_threat_pos"]
const MONSTER := CREATURE + ["monster_level", "max_health", "shelter_attack", "player_attack",
	"_attack_timer", "_shield_bump_timer", "_patrol_orbit_sign", "_approach_angle", "_blocked_time",
	"_detour_time", "_detour_dir", "_knockback_velocity", "_stun_timer", "_retreat_timer"]


static func _fields(node: Node, keys: Array) -> Dictionary:
	var data := {}
	for key: String in keys:
		data[key] = node.get(key)
	return data


static func _apply(node: Node, keys: Array, data: Dictionary) -> void:
	for key: String in keys:
		node.set(key, data[key])


static func capture(game: Node) -> Dictionary:
	var w: Node = game.world_builder
	var cabin: Node = game.shelter_manager
	var door: Node = cabin.get_station_node("door")
	var player: CharacterBody3D = game.player
	var data := {
		"version": VERSION, "map_size": Config.WORLD_GROUND_SIZE, "clock": _fields(game.day_night_cycle, CLOCK),
		"stored_tools": game.survival_stats.stored_tools,
		"stats": _fields(game.survival_stats, STATS), "chat": _fields(game.chat_channel, CHAT),
		"world": _fields(w, WORLD), "level": cabin.current_level, "hp": cabin.current_durability,
		"door": door != null and door.is_door_open, "position": player.position,
		"yaw": player.rotation.y, "pitch": player._pitch_rad, "velocity": player.velocity,
		"journey": game.expedition.progress, "discoveries": w.discoveries, "resources": [], "animals": [], "monsters": [],
	}
	for group: Node in [w.get_trees_root(), w.get_rocks_root(), w.get_iron_ores_root()]:
		for item: Node in group.get_children():
			if not item.is_depleted() and not item.is_queued_for_deletion():
				data.resources.append({"type": item.node_type, "pos": item.position,
					"index": String(item.name).get_slice("_", 1).to_int(),
					"state": item.get_meta("layout_state"), "hp": item.current_durability})
	for animal: Node in w.get_day_animals():
		if not animal.is_queued_for_deletion():
			data.animals.append(_creature(animal, ANIMAL))
	for monster: Node in w.get_night_monsters():
		data.monsters.append(_creature(monster, MONSTER))
	return data.duplicate(true)


static func _creature(body: Node, keys: Array) -> Dictionary:
	var data := _fields(body, keys)
	data.name = String(body.name)
	data.rng = body._rng.state
	return data


static func restore(game: Node, data: Dictionary) -> void:
	# 在首次 UI 同步前恢复，不发送 day_started / phase_changed，避免再生和重复刷怪。
	_apply(game.day_night_cycle, CLOCK, data.clock)
	_apply(game.survival_stats, STATS, data.stats)
	game.survival_stats.stored_tools.assign(data.get("stored_tools", []))
	_apply(game.chat_channel, CHAT, data.chat)
	game.chat_channel._is_initialized = true
	var cabin: Node = game.shelter_manager
	cabin.build_shelter(data.level)
	cabin.current_durability = data.hp
	if data.door:
		cabin.get_station_node("door").restore_door(true)
	var shield: Node = game.shelter_shield
	shield.remaining_days = maxi(0, Config.SHIELD_DURATION_DAYS + 1 - data.clock.current_day)
	shield.set_shield_active(shield.remaining_days > 0)
	game.player.restore_pose(data.position, data.yaw, data.pitch, data.velocity)
	game.hud.restore_session(not shield.is_shield_active, data.clock.is_endless_mode)
	_restore_world(game.world_builder, data)
	game.expedition.restore(data.journey)


static func _restore_world(w: Node, data: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	w.discoveries = data.get("discoveries", {}).duplicate()
	for item: Dictionary in data.resources:
		rng.state = item.state
		var p := Vector3(item.pos.x, 0, item.pos.z)
		var body: Node
		match item.type:
			"tree":
				body = w._create_gatherable_tree(item.index, p, rng)
				w.get_trees_root().add_child(body)
			"rock":
				body = w._create_gatherable_rock(item.index, p, rng)
				w.get_rocks_root().add_child(body)
			"iron_ore":
				body = w._create_gatherable_iron_ore(item.index, p, rng)
				w.get_iron_ores_root().add_child(body)
		body.current_durability = item.hp
	w._spawned_tree_count = w.get_trees_root().get_child_count()
	w._spawned_rock_count = w.get_rocks_root().get_child_count()
	w._spawned_iron_ore_count = w.get_iron_ores_root().get_child_count()
	for entry: Dictionary in data.animals:
		var pos3: Vector3 = entry.position
		var spawn_xz: Vector2 = entry.habitat if entry.habitat != Vector2.ZERO else Vector2(pos3.x, pos3.z)
		var animal: Node = w._create_day_animal(entry.animal_level, entry.name, spawn_xz, 1)
		animal.position = pos3
		w.get_animals_root().add_child(animal)
		_apply(animal, ANIMAL, entry)
		animal._rng.state = entry.rng
	for entry: Dictionary in data.monsters:
		var monster: Node = w.spawn_night_monster(entry.monster_level, Vector2.ZERO)
		_apply(monster, MONSTER, entry)
		monster._rng.state = entry.rng
		if monster.is_boss:
			EventBus.boss_hp_changed.emit(monster.display_name, monster.current_health, monster.max_health, true)
	_apply(w, WORLD, data.world)
	if w._tide_in_break:
		EventBus.beast_tide_break_updated.emit(w._tide_break_timer, w._tide_wave_index + 1, w._tide_total_waves, true)
	elif w._tide_active:
		w.get_parent().hud._on_beast_tide_wave_started(w._tide_day, w._tide_wave_index, w._tide_total_waves, w._tide_wave_index == w._tide_total_waves)


static func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish()


static func write(path: String, data: Dictionary) -> bool:
	var bytes := var_to_bytes(data)
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(_digest(bytes))
	file.store_buffer(bytes)
	file.flush()
	var ok := file.get_error() == OK and file.get_position() == bytes.size() + 32
	file.close()
	if not ok:
		return false
	if FileAccess.file_exists(path) and not read(path).is_empty():
		if DirAccess.rename_absolute(path, path + ".bak") != OK:
			return false
	return DirAccess.rename_absolute(path + ".tmp", path) == OK


static func read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() <= 32 or file.get_length() > 4194304:
		return {}
	var digest := file.get_buffer(32)
	var bytes := file.get_buffer(file.get_length() - 32)
	if digest != _digest(bytes):
		return {}
	var data: Variant = bytes_to_var(bytes)
	if not data is Dictionary or data.get("version") != VERSION or data.get("map_size") != Config.WORLD_GROUND_SIZE:
		return {}
	if not data.has_all(["journey", "level", "hp", "door", "position", "yaw", "pitch", "velocity",
			"resources", "animals", "monsters", "clock", "stats", "chat", "world"]):
		return {}
	if not (data.clock.has_all(CLOCK) and data.stats.has_all(STATS)
			and data.chat.has_all(CHAT) and data.world.has_all(WORLD)):
		return {}
	return data
