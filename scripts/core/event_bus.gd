extends Node
## 全局事件总线（Autoload 单例名：EventBus）
## 负责跨模块信号解耦，禁止跨层级硬编码脆弱节点路径。

# --- Slice 1：庇护所保护罩与安全区状态 ---
## 玩家进入或离开保护罩安全区时触发。
signal safe_zone_changed(is_in_safe_zone: bool)

# --- Slice 2：生理状态、背包、准星提示、飘字与采集/掉落 ---
## 玩家生命、饥饿或口渴变动时触发。
signal stats_changed(health: float, hunger: float, thirst: float)
## 玩家背包物品数量变化时触发，传递背包字典快照。
signal inventory_changed(inventory: Dictionary)
## 准星瞄准或离开可交互目标（树木/碎石堆/白天生物）时触发。
signal target_hovered(target_info: Dictionary)
## 请求 HUD 显示轻量反馈飘字（tone: "info" / "gain" / "heal" / "warn"）。
signal toast_requested(message: String, tone: String)
## 采集节点耗尽或白天生物被击败时触发，由 SurvivalStats 接收并入包。
signal items_gained(drops: Dictionary, source_name: String)

# --- Slice 3：庇护所升级热替换、装备切换、功能台交互与模态面板 ---
## 庇护所完成热替换升级后触发，传递新等级与状态字典（名称/尺寸/防御/耐久/保护罩半径）。
signal shelter_upgraded(new_level: int, shelter_data: Dictionary)
## 玩家当前手持装备切换时触发。
signal equipped_item_changed(item_id: String)
## 玩家与室内功能台（upgrade / workbench / campfire / storage）交互时触发。
signal station_interacted(station_type: String)
## HUD 交互模态面板打开或关闭时触发，用于暂停/恢复第一人称视角控制。
signal ui_modal_toggled(is_open: bool)

# --- Slice 4：昼夜循环、保护罩消散、庇护所破防/修补与失败结算 ---
## 昼夜时间推进时定期触发（phase: "day" / "dusk" / "night"）。
signal time_updated(day: int, hour: float, phase: String)
## 昼夜阶段切换（day -> dusk -> night -> day）时触发。
signal phase_changed(day: int, new_phase: String)
## 每日清晨 06:00 开始新一天时触发（驱动每日局部资源再生与 Day 4 护盾消散）。
signal day_started(new_day: int)
## 第 4 天清晨新手保护罩永久消散时触发。
signal shield_expired()
## 庇护所受到夜间野怪攻击并完成防御破防结算后触发。
signal shelter_damaged(raw_atk: int, actual_dmg: int, current_hp: int, max_hp: int, blocked: bool)
## 玩家在屋内按住 E 修补庇护所回复耐久时触发。
signal shelter_repaired(repaired_amount: int, current_hp: int, max_hp: int)
## 庇护所被摧毁或玩家生命值归零时触发。
signal game_over_triggered(reason: String)

# --- Slice 5：9527 号区域聊天频道、第 7 晚兽潮、Boss 血条与无尽模式 ---
## 区域聊天频道收到新消息时触发（msg_type: "system" / "warning" / "player"）。
signal chat_message_received(sender: String, content: String, msg_type: String)
## 9527 号区域存活人数变化时触发。
signal survivor_count_updated(alive: int, total: int)
## 第 7 晚及无尽兽潮新波次开始时触发。
signal beast_tide_wave_started(day: int, wave_index: int, total_waves: int, has_boss: bool)
## 兽潮波次间喘息修补倒计时刷新时触发。
signal beast_tide_break_updated(remaining_sec: float, next_wave_index: int, total_waves: int, visible: bool)
## Lv3 狂暴野狗头领出现、受击或退场时同步顶部 Boss 血条。
signal boss_hp_changed(boss_name: String, current_hp: int, max_hp: int, visible: bool)
## 任意夜间野怪被玩家击杀时触发（供统计与成就/结算使用）。
signal monster_killed(monster_level: int, monster_name: String, is_boss: bool)
## 熬过第 7 晚到达第 8 天清晨 06:00 时触发主线通关弹窗。
signal victory_triggered(stats_summary: Dictionary)
## 玩家选择从通关弹窗无缝进入无尽模式时触发。
signal endless_mode_entered()

# Presentation events. Positions are world coordinates, independent of collision ownership.
signal lighting_changed(night: float, dusk: float)
signal impact(kind: String, point: Vector3)
signal sound_requested(cue: String)
signal shield_contact(point: Vector3)
