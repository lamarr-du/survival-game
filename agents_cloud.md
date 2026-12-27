# 云端开发指南 · Linux

公共约束见 [AGENTS.md](AGENTS.md)。本指南按 [GitHub Actions](.github/workflows/godot_ci.yml) 的 Ubuntu 24.04 x86_64 环境编写。若在其他平台缺少本机指南，先核实系统和引擎路径，使用等效命令，保留相同的检查标准。

## 准备环境

从仓库根目录使用 Bash。用 `command -v godot godot4` 定位已有引擎，检查 `--version`，优先与 CI 的 Godot 4.7.2 标准版一致。缺少引擎时，可按工作流的安装步骤在仓库外的临时目录下载官方 Linux 包，核对 SHA-256 后再解压执行。将下方 `GODOT` 设为实际可执行文件路径或命令名。

Linux 路径区分大小写。遇到资源加载失败时先核对 Git 中的真实路径、引用和大小写，确保干净检出也能运行。无显示服务时避免依赖窗口、焦点、鼠标捕获或音频设备。

## 复现 CI 的运行检查

```bash
set -euo pipefail
GODOT="${GODOT:-godot}"
"$GODOT" --version
logs=$(mktemp -d)
echo "Godot logs: $logs"
"$GODOT" --headless --path . --quit 2>&1 | tee "$logs/load.log"
"$GODOT" --headless --path . --script res://tests/smoke_test.gd 2>&1 | tee "$logs/smoke.log"
"$GODOT" --headless --path . --fixed-fps 60 --script res://tests/night_watch_test.gd 2>&1 | tee "$logs/night.log"
"$GODOT" --headless --path . --script res://tests/continuity_test.gd 2>&1 | tee "$logs/continuity.log"
"$GODOT" --headless --path . --script res://tests/experience_test.gd 2>&1 | tee "$logs/experience.log"
"$GODOT" --headless --path . --script res://tests/supplies_test.gd 2>&1 | tee "$logs/supplies.log"
awk '/SCRIPT ERROR|Parse Error|Failed to load resource|^ERROR:/ {
  print FILENAME ":" FNR ": " $0
  failed = 1
} END {exit failed}' "$logs"/{load,smoke,night,continuity,experience,supplies}.log
```

提交前另按工作流中的纯文本检查步骤，用 Python 3 检查 Git 索引里的文件类型、UTF-8 解码和控制字符。工作流更新后以实际配置为准。

无头验证覆盖项目加载与自动化逻辑。固定帧率模拟无法验证显卡性能。涉及画面、声音或手感时，列出需要桌面复测的场景、操作和预期结果，明确哪些尚未实测。
