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

# --- 后续切片信号预留位（按 AGENTS.md 路线按需启用） ---
# Slice 4：昼夜阶段与天数推进、Day 4 保护罩消散、庇护所破防/未破防与屋内修补
# Slice 5：区域聊天频道推送、存活人数变更、Day 7 通关与无尽模式切换
