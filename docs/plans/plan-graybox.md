# 灰盒手感 Implementation Plan

> **For agentic workers:** 按任务逐个执行，用 `- [ ]` 勾选进度。每个任务只改自己「Files」里列出的文件。

**Goal:** 两个无贴图人偶能移动、冲刺、连招、防御、替身，供用户试玩并判断手感。

**Architecture:** `sim/` 是 60 tick 的纯逻辑，不依赖节点；`view/` 只读取状态并显示；数值来自 `data/`。

**Tech Stack:** Godot 4.8，GDScript（静态类型），无第三方插件。

**Spec:** `docs/specs/demo-spec.md`

## Global Constraints
- 60 tick/秒，整数帧计时；招式数值不得写死在代码里。
- `sim/` 不得引用 Node、Input 或任何场景。
- 测试命令：`godot --headless --path . -s tests/run_tests.gd`，全部通过时退出码为 0，末行为 `ALL PASS`。
- 一个任务一个分支：`claude/<任务号>` 或 `codex/<任务号>`。对方审查后才合并。

## Review Focus
- 双方同一帧互相命中：两人都受伤，不能只结算先手（任务 3 测）。
- 被逼到墙角还触发替身：落点必须在场内（任务 4 测）。
- 命中停顿期间按键：预读不能丢（任务 2 测）。
- 双方同一帧血量归零：判平局，不能崩溃（任务 3 测）。
- 对局中手柄断开：游戏暂停并提示（任务 6 手动验证）。

## 文件与负责方
| 文件 | 职责 | 负责 |
| --- | --- | --- |
| `sim/fighter_state.gd` | 单个角色的全部状态 | Claude |
| `sim/input_buffer.gd` | 预读与组合键识别 | Claude |
| `sim/match_sim.gd` | 每帧推进、命中、胜负 | Claude |
| `sim/fighter_data.gd` | 读取并校验 JSON | Claude |
| `data/fighters/xiaoyan.json`、`tangsan.json` | 招式数值 | Codex |
| `view/arena.tscn`、`view/fighter_view.gd` | 场地与人偶显示 | Codex |
| `view/match_camera.gd` | 双人同框镜头 | Codex |
| `view/hud.tscn`、`view/hud.gd` | 血条、灵力、替身 | Codex |
| `view/match_runner.gd` | 接输入、驱动 sim、通知 view | Claude |
| `tests/` | 测试，谁写逻辑谁写测试 | 双方 |

## 进度（2026-12-22）
- 任务 1 到 4、任务 6 已完成，测试 `ALL PASS`。任务 1 的招式数据由 Claude 先填，因为测试需要。
- 画面用 `view/debug_*.gd` 顶替。任务 5 未做，留给 Codex；接口以本文为准，完成后替换 debug 文件。
- `FighterData` 多了 `branches` 字段，写明连招从第几击、按什么方向接到哪一招。

---

### Task 1: 工程与招式数据（Claude 建工程和读取，Codex 填数据）

**Files:** Create `project.godot`、`sim/fighter_data.gd`、`tests/run_tests.gd`、`tests/test_fighter_data.gd`、`data/fighters/*.json`

**Interfaces — Produces:**
- `FighterData.load_file(path: String) -> FighterData`，失败返回 `null` 并 `push_error`
- 字段：`id: String`、`moves: Dictionary`（招式 id → `Array[HitData]`）
- `HitData`：`startup, active, recovery, damage: int`；`reach: float`；`heavy: bool`；`effect: String`（空、`launch`、`knockback`、`slam`、`pull`）；`seeds: int`

JSON 样例：
```json
{"id":"xiaoyan","moves":{"combo_1":[{"startup":10,"active":4,"recovery":14,"damage":30,"reach":2.6,"heavy":false,"effect":"","seeds":0}]}}
```

- [ ] 写测试：
  - `test_xiaoyan_combo_1`：`moves["combo_1"].size() == 5`，各击伤害为 `[30,30,35,40,60]`
  - `test_tangsan_combo_1`：各击伤害为 `[22,22,26,30,45]`
  - `test_missing_field_rejected`：缺 `startup` 时返回 `null`
- [ ] 运行测试，预期失败
- [ ] 实现 `load_file`；`combo_1`、`combo_2`、`combo_3` 按规格第 5 节填入两份 JSON。`reach` 起始值：持尺 2.6，徒手 1.8，规格写明距离的以规格为准
- [ ] 运行测试，预期 `ALL PASS`，提交

### Task 2: 输入预读（Claude）

**Files:** Create `sim/input_buffer.gd`、`tests/test_input_buffer.gd`

**Interfaces — Produces:**
- `InputFrame`：`move: Vector2`（x 为右，y 为朝对手方向）；`attack, jump, item, chakra, guard, substitute, awaken: bool`
- `InputBuffer.push(frame: InputFrame) -> void`，每 tick 调用一次，停顿期间也调用
- `InputBuffer.consume() -> StringName`，返回并清除最近的有效指令：`&"attack"`、`&"attack_forward"`、`&"attack_back"`、`&"attack_up"`、`&"jump"`、`&"step"`、`&"dash"`、`&"skill_1"`、`&"skill_2"`、`&"ultimate"`、`&"throw"`、`&"trait"`、`&"substitute"`、`&"awaken"`，没有则为 `&""`

- [ ] 写测试：
  - `test_buffer_holds_8_frames`：按下攻击，空 8 帧后 `consume() == &"attack"`；空 9 帧则为 `&""`
  - `test_chakra_combos`：灵力后 20 帧内按跳得 `&"dash"`，按攻得 `&"skill_1"`；灵力两次后按攻得 `&"ultimate"`
  - `test_guard_attack_is_throw`：按住防御再按攻得 `&"throw"`
  - `test_input_kept_during_hitstop`：停顿 4 帧内按下的攻击，停顿后仍可取出
- [ ] 运行测试确认失败，实现，再次运行至 `ALL PASS`，提交

### Task 3: 命中、连招与胜负（Claude）

**Files:** Create `sim/fighter_state.gd`、`sim/match_sim.gd`、`tests/test_match_sim.gd`

**Interfaces — Consumes:** Task 1 的 `FighterData`，Task 2 的 `InputFrame`、`InputBuffer`
**Produces:**
- `FighterState`：`hp, chakra, guard, subs, seeds: int`；`position, velocity: Vector3`；`facing: float`；`action: StringName`；`action_frame, hitstop: int`；`combo_hits, combo_damage: int`
- `MatchSim.new(a: FighterData, b: FighterData)`；`fighters: Array[FighterState]`
- `MatchSim.tick(inputs: Array[InputFrame]) -> Array[Dictionary]`，返回事件，如 `{"type":"hit","attacker":0,"damage":30,"heavy":false}`
- `MatchSim.winner() -> int`：`-1` 进行中，`0`/`1` 获胜方，`2` 平局

- [ ] 写测试：
  - `test_combo_1_connects`：贴身连按 5 次攻击，命中 5 次；按衰减，总伤害为 `30+30+35+36+48 == 179`
  - `test_damage_cap`：任意连招（不含奥义）对手失血不超过 250
  - `test_hitstop`：轻击后双方 `hitstop == 4`，重击后为 8
  - `test_trade`：同一帧互中，双方都掉血
  - `test_double_ko`：双方同帧归零，`winner() == 2`
  - `test_wall_stops_without_damage`：被击飞撞墙，位置在 ±15 米内，血量不再减少
- [ ] 运行测试确认失败，实现，再次运行至 `ALL PASS`，提交

### Task 4: 冲刺、防御、替身、投技（Claude）

**Files:** Modify `sim/match_sim.gd`、`sim/fighter_state.gd`；Create `tests/test_defense.gd`

**Interfaces — Produces:** 事件新增 `"guard_break"`、`"substitute"`、`"throw"`、`"dash"`

- [ ] 写测试：
  - `test_dash_cost`：冲刺后灵力由 100 变为 90
  - `test_guard_break`：防御槽归零后硬直 60 帧，然后槽为 100
  - `test_substitute_behind`：命中后 8 帧内按替身，`subs` 由 4 变 3，位于对手身后 1.5 米；第 9 帧按则无效
  - `test_substitute_recovery`：最后一次使用后第 840 帧仍不恢复，第 900 帧恢复 1 格
  - `test_substitute_at_wall`：对手背靠墙时，落点仍在 ±15 米内
  - `test_throw_beats_guard`：对防御中的对手投技命中，伤害 80
- [ ] 运行测试确认失败，实现，再次运行至 `ALL PASS`，提交

### Task 5: 场地、人偶、镜头、界面（Codex）

**Files:** Create `view/arena.tscn`、`view/fighter_view.gd`、`view/match_camera.gd`、`view/hud.tscn`、`view/hud.gd`

**Interfaces — Consumes:** `FighterState` 的字段（只读），`MatchSim.tick` 的事件
**Produces:**
- `FighterView.sync(state: FighterState) -> void`
- `MatchCamera.track(a: Vector3, b: Vector3, delta: float) -> void`
- `Hud.sync(fighters: Array[FighterState]) -> void`
- 三者都有 `on_event(event: Dictionary) -> void`

- [ ] 30 × 30 米平台加四面墙；人偶用胶囊体加长方体手臂，萧炎青色，唐三蓝紫色
- [ ] 人偶按 `action` 和 `action_frame` 摆出前摇、判定、收招三种姿势，判定帧要一眼能看出来
- [ ] 镜头在两人相距 2 米和 28 米时，双方都在画面内
- [ ] 重击时震屏 8 帧；血条、灵力条、4 格替身随状态更新
- [ ] 截图附在合并请求里，提交

### Task 6: 接通并出试玩版（Claude）

**Files:** Create `view/match_runner.gd`、`main.tscn`、`export_presets.cfg`

**Interfaces — Consumes:** Task 2 到 Task 5 的全部接口

- [ ] 按规格第 4 节接键盘和两只手柄；手柄断开时暂停并提示
- [ ] `_physics_process` 每次只调用一次 `tick`，物理帧率设为 60
- [ ] 加调试显示：F1 开关判定范围和当前帧数，F2 重开
- [ ] 全部测试 `ALL PASS`，导出 Windows 版，交用户试玩

---

## 灰盒通过之后
每个里程碑单独写计划，因为数值和接口要按试玩结果调整：
1. **萧炎完整可玩**：Claude 做技能、奥义、卸尺、灼烧的逻辑；Codex 做占位模型动作、三渲二材质和火焰特效。
2. **唐三加入**：Claude 做种子、定身、毒、三叉戟觉醒；Codex 做特效、电脑对手和训练模式。
3. **演出与打包**：Claude 做演出流程和镜头脚本；Codex 做选人界面、字幕、音效和云岚宗场景。
