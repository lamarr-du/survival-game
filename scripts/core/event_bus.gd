extends Node
## 全局事件总线（Autoload 单例名：EventBus）
## 负责跨模块信号解耦，禁止跨层级硬编码脆弱节点路径。

# --- Slice 1：庇护所保护罩与安全区状态 ---
## 玩家进入或离开保护罩安全区时触发。
signal safe_zone_changed(is_in_safe_zone: bool)

# --- 后续切片信号预留位（按 AGENTS.md 路线按需启用） ---
# Slice 2：采集掉落、饱食度/水分变动、白天动物击杀
# Slice 3：庇护所升级热替换、工作台制作与火堆烤肉
# Slice 4：昼夜阶段与天数推进、Day 4 保护罩消散、庇护所破防/未破防与屋内修补
# Slice 5：区域聊天频道推送、存活人数变更、Day 7 通关与无尽模式切换
