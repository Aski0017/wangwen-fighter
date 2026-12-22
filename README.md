# 网文主角 3D 格斗 demo

Godot 4.8。用编辑器打开 `project.godot` 即可运行。

- 测试：`godot --headless --path . -s tests/run_tests.gd`（首次先运行 `godot --headless --path . --import`）
- 导出：`godot --headless --path . --export-release Windows build/wangwen-fighter.exe`
- 文档：[docs/README.md](docs/README.md)
- 结构：`sim/` 战斗逻辑，`view/` 画面与输入，`data/fighters/` 招式数值
