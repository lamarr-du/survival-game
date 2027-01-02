class_name ChatChannel
extends Node
## 9527 号区域聊天频道（Slice 5）
## 纯本地时间轴与事件驱动剧本，模拟「全民穿越」聊天氛围、区域存活人数变动、隐性玩法提示与克制微恐叙事，
## 不包含任何联机/网络架构。

const Config = preload("res://scripts/core/game_config.gd")

const MAX_HISTORY_MESSAGES: int = 120

var total_survivors: int = Config.REGION_TOTAL_SURVIVORS
var alive_survivors: int = Config.REGION_TOTAL_SURVIVORS

var _message_history: Array[Dictionary] = []
var _queued_messages: Array[Dictionary] = []
var _triggered_scripts: Dictionary = {}

var _current_day: int = Config.INITIAL_DAY
var _current_clock: String = "06:00"
var _is_endless_mode: bool = false
var _has_reacted_upgrade: bool = false
var _has_reacted_blocked: bool = false
var _has_reacted_shield_expired: bool = false
var _is_initialized: bool = false


func _ready() -> void:
	add_to_group("chat_channel")
	_connect_signals()


func _exit_tree() -> void:
	_disconnect_signals()


func _connect_signals() -> void:
	if not EventBus.time_updated.is_connected(_on_time_updated):
		EventBus.time_updated.connect(_on_time_updated)
	if not EventBus.day_started.is_connected(_on_day_started):
		EventBus.day_started.connect(_on_day_started)
	if not EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.connect(_on_phase_changed)
	if not EventBus.shield_expired.is_connected(_on_shield_expired):
		EventBus.shield_expired.connect(_on_shield_expired)
	if not EventBus.shelter_upgraded.is_connected(_on_shelter_upgraded):
		EventBus.shelter_upgraded.connect(_on_shelter_upgraded)
	if not EventBus.shelter_damaged.is_connected(_on_shelter_damaged):
		EventBus.shelter_damaged.connect(_on_shelter_damaged)
	if not EventBus.beast_tide_wave_started.is_connected(_on_beast_tide_wave_started):
		EventBus.beast_tide_wave_started.connect(_on_beast_tide_wave_started)
	if not EventBus.victory_triggered.is_connected(_on_victory_triggered):
		EventBus.victory_triggered.connect(_on_victory_triggered)
	if not EventBus.endless_mode_entered.is_connected(_on_endless_mode_entered):
		EventBus.endless_mode_entered.connect(_on_endless_mode_entered)


func _disconnect_signals() -> void:
	if EventBus.time_updated.is_connected(_on_time_updated):
		EventBus.time_updated.disconnect(_on_time_updated)
	if EventBus.day_started.is_connected(_on_day_started):
		EventBus.day_started.disconnect(_on_day_started)
	if EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.disconnect(_on_phase_changed)
	if EventBus.shield_expired.is_connected(_on_shield_expired):
		EventBus.shield_expired.disconnect(_on_shield_expired)
	if EventBus.shelter_upgraded.is_connected(_on_shelter_upgraded):
		EventBus.shelter_upgraded.disconnect(_on_shelter_upgraded)
	if EventBus.shelter_damaged.is_connected(_on_shelter_damaged):
		EventBus.shelter_damaged.disconnect(_on_shelter_damaged)
	if EventBus.beast_tide_wave_started.is_connected(_on_beast_tide_wave_started):
		EventBus.beast_tide_wave_started.disconnect(_on_beast_tide_wave_started)
	if EventBus.victory_triggered.is_connected(_on_victory_triggered):
		EventBus.victory_triggered.disconnect(_on_victory_triggered)
	if EventBus.endless_mode_entered.is_connected(_on_endless_mode_entered):
		EventBus.endless_mode_entered.disconnect(_on_endless_mode_entered)


func sync_initial_state() -> void:
	if _is_initialized:
		EventBus.survivor_count_updated.emit(alive_survivors, total_survivors)
		return
	_is_initialized = true
	alive_survivors = total_survivors
	EventBus.survivor_count_updated.emit(alive_survivors, total_survivors)
	_trigger_day1_opening_script()


func _process(delta: float) -> void:
	if _queued_messages.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for item: Dictionary in _queued_messages:
		var delay_left: float = float(item.get("delay", 0.0)) - delta
		if delay_left <= 0.0:
			_push_message_now(
				String(item.get("sender", "系统")),
				String(item.get("content", "")),
				String(item.get("msg_type", "player"))
			)
		else:
			item["delay"] = delay_left
			remaining.append(item)
	_queued_messages = remaining


func _on_time_updated(day: int, hour: float, _phase: String) -> void:
	_current_day = day
	var hh: int = int(floorf(hour)) % 24
	var mm: int = int(floorf((hour - floorf(hour)) * 60.0)) % 60
	_current_clock = "%02d:%02d" % [hh, mm]


func _on_day_started(new_day: int) -> void:
	_flush_queued_messages()
	_current_day = new_day
	_current_clock = "06:00"

	match new_day:
		2:
			_set_alive_survivors(942)
			_run_script_once("day2_morning", [
				{"sender": "健身教练阿凯", "content": "昨晚保护罩外全是红眼睛太吓人了……刚把木屋升成【Lv1 普通的小木屋】，解锁了基础工作台，造了石斧和木矛顺手多了！", "type": "player", "delay": 0.0},
				{"sender": "大学生小林", "content": "木矛射程好长，白天追小白兔和小鸡省力不少，就是生肉还不能直接烤，不知道几级解锁火堆。", "type": "player", "delay": 2.4},
			])
			_trigger_mid_ring_hint(4.8)
		3:
			_set_alive_survivors(886)
			_run_script_once("day3_morning", [
				{"sender": "外卖员大强", "content": "第 3 天了，存活掉到 886 了……昨晚有几个老哥天黑了还在外面砍树没跑回来。", "type": "player", "delay": 0.0},
			])
			_trigger_outer_post_hint(2.8)
		4:
			# 若由 Day 3 正常跨入 Day 4，先落到 835，紧接着 shield_expired 骤降至 618
			if alive_survivors > 835:
				_set_alive_survivors(835)
		5:
			_set_alive_survivors(512)
			_run_script_once("day5_morning", [
				{"sender": "会计阿芳", "content": "熬过没保护罩的第一晚了，可 9527 区只剩一半人了……刚才去外圈采矿看到好几块深灰色的铁矿石。", "type": "player", "delay": 0.0},
				{"sender": "修车老周", "content": "趁白天赶紧用石斧挖铁矿石！我有种不好的预感，后面晚上的野狗会越来越凶，尽早准备升【Lv3 普通的石屋】。", "type": "player", "delay": 2.6},
			])
		6:
			_set_alive_survivors(436)
			_run_script_once("day6_morning", [
				{"sender": "大学生小林", "content": "昨晚那只深黑色的大号野狗太猛了，木屋差点被挠穿，全靠站屋里按住 E 拿木头硬顶住！", "type": "player", "delay": 0.0},
			])
		7:
			_set_alive_survivors(388)
			_run_script_once("day7_morning", [
				{"sender": "系统", "content": "【区域通告】今日是第 7 天，入夜 19:00 将迎来首轮迷雾兽潮（共 3 波），请务必在白天备足木材、石块与烤肉！", "type": "warning", "delay": 0.0},
			])
		8:
			_set_alive_survivors(284)
		_:
			if new_day > Config.MAIN_GOAL_DAYS:
				var prev_was_tide: bool = ((new_day - 1) % Config.BEAST_TIDE_INTERVAL_DAYS == 0)
				var loss: int = 24 if prev_was_tide else (8 + (new_day % 6))
				_set_alive_survivors(maxi(Config.REGION_MIN_SURVIVORS, alive_survivors - loss))
				if prev_was_tide:
					_run_script_once("endless_after_tide_%d" % new_day, [
						{"sender": "系统", "content": "【区域通告】第 %d 晚无尽兽潮已退去，9527 区当前存活 %d/%d。林间资源与小动物已局部再生。" % [new_day - 1, alive_survivors, total_survivors], "type": "system", "delay": 0.0},
					])


func _on_phase_changed(day: int, new_phase: String) -> void:
	_flush_queued_messages()
	_current_day = day

	if day == 1 and new_phase == "dusk":
		_run_script_once("day1_dusk", [
			{"sender": "护士林敏", "content": "天突然变暗起雾了！外边林子里好像有亮红眼的野狗，刚赶跑一拨又来一拨，快退回保护罩里！", "type": "warning", "delay": 0.0},
		])
	elif day == 3 and new_phase == "dusk":
		_run_script_once("day3_dusk", [
			{"sender": "系统", "content": "【区域通告】新手保护罩将于明日清晨彻底消散，请尽快提升庇护所等级！", "type": "warning", "delay": 0.0},
			{"sender": "外卖员大强", "content": "啊？！明天就没保护罩了？我还是破旧的小木屋这怎么扛啊？！", "type": "player", "delay": 1.4},
			{"sender": "修车老周", "content": "别慌！今晚抓紧凑够材料升【Lv2 坚固的小木屋】，防御到 12 以后外面的 Lv1 小野狗根本破不了防，还能解锁简易火堆烤肉！", "type": "player", "delay": 2.8},
		])
	elif day == 3 and new_phase == "night":
		_set_alive_survivors(835)
	elif day == 4 and new_phase == "night":
		_run_script_once("day4_night", [
			{"sender": "退伍兵老郑", "content": "没保护罩了野狗直接扑墙！大家别傻站着，在屋里对着内墙或者南墙修补柱【按住 E】消耗木材或石块就能实时抢修！", "type": "warning", "delay": 0.0},
		])
	elif day == 5 and new_phase == "night":
		_run_script_once("day5_night", [
			{"sender": "货车司机老孙", "content": "救命！！今晚雾里冲出一只体型大一圈的【Lv2 成年野狗】，把我坚固的小木屋咬得一直掉耐久！", "type": "warning", "delay": 0.0},
			{"sender": "修车老周", "content": "Lv2 成年野狗攻击有 18！必须升【Lv3 普通的石屋】（防御 22）才能稳扛，顺手把铁斧和铁制短刀打出来防身！", "type": "player", "delay": 2.2},
		])
	elif day == 6 and new_phase == "dusk":
		_run_script_once("day6_dusk", [
			{"sender": "系统", "content": "【区域通告】迷雾深处能量剧烈波动，明晚将迎来首轮迷雾兽潮，请做好死守准备！", "type": "warning", "delay": 0.0},
			{"sender": "护士林敏", "content": "大家明天一定要多备石块和烤肉，熬过第 7 晚天亮应该就能稳住了！", "type": "player", "delay": 2.0},
		])
	elif day == 7 and new_phase == "dusk":
		_run_script_once("day7_dusk", [
			{"sender": "系统", "content": "【区域通告】第 7 晚迷雾兽潮即将降临（共 3 波），守住庇护所直至第 8 天清晨 06:00 即可完成首阶段生存考验！", "type": "warning", "delay": 0.0},
			{"sender": "修车老周", "content": "石屋修满了，包里攒了三十多块石块，铁制短刀也磨亮了。9527 区的各位，咱们明早太阳出来再聊！", "type": "player", "delay": 1.6},
			{"sender": "会计阿芳", "content": "手心全是汗……门关紧了，大家一定要撑住啊！", "type": "player", "delay": 3.0},
		])
	elif _is_endless_mode and day > Config.MAIN_GOAL_DAYS and (day % Config.BEAST_TIDE_INTERVAL_DAYS == 0) and new_phase == "dusk":
		var round_num: int = Config.get_beast_tide_round(day)
		_run_script_once("endless_dusk_%d" % day, [
			{"sender": "系统", "content": "【无尽预警】今晚（第 %d 晚）将爆发第 %d 轮无尽迷雾兽潮，野怪攻防进一步强化，请提前修满庇护所！" % [day, round_num], "type": "warning", "delay": 0.0},
		])


func _on_shield_expired() -> void:
	if _has_reacted_shield_expired:
		return
	_has_reacted_shield_expired = true
	_set_alive_survivors(618)
	_run_script_once("day4_shield_expired", [
		{"sender": "系统", "content": "【区域通告】9527 区新手保护罩已永久消散！大量未升级木屋失守，存活人数骤降至 %d/%d！" % [alive_survivors, total_survivors], "type": "warning", "delay": 0.0},
		{"sender": "会计阿芳", "content": "天哪……频道一下灰了快两百个名字，外面破木屋根本挡不住野狗撞击！", "type": "player", "delay": 1.6},
		{"sender": "退伍兵老郑", "content": "大家冷静！屋里按住 E 键对着内墙或修补柱能一边挨打一边抢修，撑过去就抓紧升坚固的小木屋！", "type": "player", "delay": 3.0},
	])


func _on_shelter_upgraded(new_level: int, shelter_data: Dictionary) -> void:
	if new_level < 1 or _has_reacted_upgrade:
		return
	_has_reacted_upgrade = true
	var s_name: String = String(shelter_data.get("name", "普通的小木屋"))
	_schedule_message(
		"程序员小陈",
		"刚看到区域播报有人把木屋升级成【Lv%d %s】了，效率真高，我也得抓紧砍树采石了！" % [new_level, s_name],
		"player",
		0.8
	)


func _on_shelter_damaged(_raw_atk: int, _actual_dmg: int, _cur_hp: int, _max_hp: int, blocked: bool) -> void:
	if not blocked or _has_reacted_blocked:
		return
	_has_reacted_blocked = true
	_schedule_message(
		"退伍兵老郑",
		"听见旁边传来闷响但墙一点没裂，看来高防御庇护所确实能让低阶野狗完全破不了防！",
		"player",
		0.8
	)


func _on_beast_tide_wave_started(day: int, wave_index: int, total_waves: int, has_boss: bool) -> void:
	if day == Config.MAIN_GOAL_DAYS:
		if wave_index == 1:
			_run_script_once("day7_wave1", [
				{"sender": "退伍兵老郑", "content": "第 1/%d 波小野狗冲出来了！稳住心态，清完波次或者趁喘息期赶紧修墙！" % total_waves, "type": "player", "delay": 0.0},
			])
		elif wave_index == 2:
			_set_alive_survivors(mini(alive_survivors, 332))
			_run_script_once("day7_wave2_laozhou", [
				{"sender": "修车老周", "content": "不对劲……我门外面一次扑上来好几只成年野狗，石块快用完了，门裂开了别进来啊——", "type": "warning", "delay": 0.0},
				{"sender": "护士林敏", "content": "老周？老周你回个话啊！！……他头像灰了……", "type": "player", "delay": 2.2},
			])
		elif wave_index >= 3 or has_boss:
			_set_alive_survivors(mini(alive_survivors, 305))
			_run_script_once("day7_wave3_boss", [
				{"sender": "系统", "content": "【区域警报】第 3/%d 波压轴袭来！【Lv3 狂暴野狗头领】已现身，普通石屋亦会被破防，请死守至清晨 06:00！" % total_waves, "type": "warning", "delay": 0.0},
			])
	else:
		var round_num: int = Config.get_beast_tide_round(day)
		if wave_index == 1:
			_push_message_now(
				"系统",
				"【无尽兽潮】第 %d 晚（第 %d 轮）兽潮第 1/%d 波来袭！" % [day, round_num, total_waves],
				"warning"
			)
		elif has_boss:
			_push_message_now(
				"系统",
				"【无尽警报】第 %d 轮强化【Lv3 狂暴野狗头领】现身，请守住庇护所！" % round_num,
				"warning"
			)


func _on_victory_triggered(_stats_summary: Dictionary) -> void:
	_set_alive_survivors(mini(alive_survivors, 284))
	_run_script_once("day8_victory", [
		{"sender": "系统", "content": "【区域贺电】黎明降临！恭喜幸存者熬过首轮七日迷雾兽潮！9527 区当前存活 %d/%d。" % [alive_survivors, total_survivors], "type": "system", "delay": 0.0},
		{"sender": "护士林敏", "content": "天亮了……外面的野狗全退进雾里了，我们还活着！", "type": "player", "delay": 1.6},
	])


func _on_endless_mode_entered() -> void:
	_is_endless_mode = true
	_run_script_once("endless_started", [
		{"sender": "系统", "content": "【无尽模式已开启】迷雾荒原并未散去，每逢 7 的倍数夜晚（第 14、21、28 晚……）将迎来新一轮渐进兽潮，林间物资每天清晨、上午十点和下午两点都有补充。", "type": "system", "delay": 0.0},
		{"sender": "退伍兵老郑", "content": "活下来的人互帮互助吧，趁这几天把石块和烤肉补满，准备迎战下一轮七日兽潮！", "type": "player", "delay": 2.0},
	])


func field_note(site: String, hint: String) -> void:
	_push_message_now(site, hint, "system")


func notify_exploration_distance(dist: float) -> void:
	if dist >= 85.0:
		_trigger_mid_ring_hint(0.4)
	if dist >= 165.0:
		_trigger_outer_post_hint(0.4)


func _trigger_mid_ring_hint(base_delay: float) -> void:
	_run_script_once("explore_mid_ring", [
		{"sender": "户外博主阿杰", "content": "木屋西边过木桥，顺着湖西岸能找着猎人小屋；双峰东侧那座木瞭望塔也能爬，靠近木梯按 E 就行。", "type": "player", "delay": base_delay},
		{"sender": "服装店小周", "content": "往北翻过山脊风一下子变冷了！攒够两张毛皮记得回屋工作台（或按 V）做件保暖衣，往东南旱谷沙丘走的话多带两瓶水。", "type": "player", "delay": base_delay + 2.6},
	])


func _trigger_outer_post_hint(base_delay: float) -> void:
	_run_script_once("explore_outer_posts", [
		{"sender": "货运老赵", "content": "泉眼两旁停着旧驿车！走到北方雪岭或东南赤砂的帐篷驿站后，带 6 木材、2 铁矿就能修通车道。普通夜花 3 木材能在驿站生火过夜，不过出远门前一定检查好木屋防御和耐久！", "type": "player", "delay": base_delay},
	])


func _trigger_day1_opening_script() -> void:
	_run_script_once("day1_opening", [
		{"sender": "系统", "content": "【区域通告】欢迎进入 %s 号迷雾荒原区域，当前存活 %d/%d。前 3 天庇护所享有新手保护罩，出门沿小径走 7 米，右侧蓝色水滴标记处按 E 装水。" % [Config.REGION_CODE, alive_survivors, total_survivors], "type": "system", "delay": 0.0},
		{"sender": "程序员小陈", "content": "卧槽我刚还在工位改需求，一睁眼怎么出现在一间透风破木屋里了？！", "type": "player", "delay": 1.4},
		{"sender": "修车老周", "content": "都别慌！先拿手里那把生锈手斧砍树采石攒基础物资，白天的小白兔和小鸡能追打弄点肉，上午十点、下午两点林子里还会补一批，记得天黑前回屋！", "type": "player", "delay": 3.0},
		{"sender": "户外博主阿杰", "content": "我顺着门前小路往北看，树梢上露出半截木瞭望塔，西边还听见流水声！按住 Shift 能跑快点，大家趁天亮四处探探。", "type": "player", "delay": 7.5},
	])


func _run_script_once(script_id: String, entries: Array[Dictionary]) -> void:
	if _triggered_scripts.has(script_id):
		return
	_triggered_scripts[script_id] = true
	for entry: Dictionary in entries:
		_schedule_message(
			String(entry.get("sender", "系统")),
			String(entry.get("content", "")),
			String(entry.get("type", "player")),
			float(entry.get("delay", 0.0))
		)


func _schedule_message(sender: String, content: String, msg_type: String, delay_sec: float) -> void:
	if content.is_empty():
		return
	var effective_delay: float = 0.0 if DisplayServer.get_name() == "headless" else maxf(0.0, delay_sec)
	if effective_delay <= 0.0:
		_push_message_now(sender, content, msg_type)
	else:
		_queued_messages.append({
			"sender": sender,
			"content": content,
			"msg_type": msg_type,
			"delay": effective_delay,
		})


func _flush_queued_messages() -> void:
	if _queued_messages.is_empty():
		return
	var pending: Array[Dictionary] = _queued_messages.duplicate()
	_queued_messages.clear()
	for item: Dictionary in pending:
		_push_message_now(
			String(item.get("sender", "系统")),
			String(item.get("content", "")),
			String(item.get("msg_type", "player"))
		)


func _push_message_now(sender: String, content: String, msg_type: String) -> void:
	var record: Dictionary = {
		"sender": sender,
		"content": content,
		"msg_type": msg_type,
		"day": _current_day,
		"clock": _current_clock,
	}
	_message_history.append(record)
	while _message_history.size() > MAX_HISTORY_MESSAGES:
		_message_history.remove_at(0)
	EventBus.chat_message_received.emit(sender, content, msg_type)


func _set_alive_survivors(new_alive: int) -> void:
	var clamped: int = clampi(new_alive, Config.REGION_MIN_SURVIVORS, total_survivors)
	if clamped == alive_survivors:
		return
	alive_survivors = clamped
	EventBus.survivor_count_updated.emit(alive_survivors, total_survivors)


func get_alive_survivors() -> int:
	return alive_survivors


func get_total_survivors() -> int:
	return total_survivors


func get_message_history() -> Array[Dictionary]:
	return _message_history.duplicate(true)


func get_latest_message() -> Dictionary:
	return {} if _message_history.is_empty() else _message_history.back().duplicate()


func get_message_count() -> int:
	return _message_history.size()


func has_message_containing(needle: String) -> bool:
	for rec: Dictionary in _message_history:
		if String(rec.get("content", "")).contains(needle) or String(rec.get("sender", "")).contains(needle):
			return true
	return false
