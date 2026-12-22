# Claude 与 Codex 协作方案

仓库：[Aski0017/wangwen-fighter](https://github.com/Aski0017/wangwen-fighter)（私有）。用户已选定「Codex 多做一些」（2026-12-22）。

## 1. 已完成的内容里，哪些原本属于 Codex
| 内容 | 文件 | 建议处理 |
| --- | --- | --- |
| 招式数据 | `data/fighters/*.json` | 移交 Codex，由它对照规格逐项核对 |
| 场地、人偶、镜头、界面 | `view/debug_*.gd` | 只当临时画面，Codex 做完正式版后删除 |
| 火焰和火莲特效 | `view/lotus.gd`、`view/debug_view.gd` | 同上 |
| 陪练 | `view/match_runner.gd` 里的 `_dummy_attack` | Codex 做完电脑对手后删除 |

另外，之前的代码由 Claude 直接推到 `main`，没有经过 Codex 审查。第一批任务里补上这次审查。

原本就属于 Claude 的：`sim/`、`view/match_runner.gd` 的输入和推进、`sim/` 的测试、技术规格。

## 2. 接下来双方各做什么
| | Codex | Claude |
| --- | --- | --- |
| 第一批 | 审查战斗核心并核对数据；唐三整个角色（逻辑、数据、特效、测试）；正式画面；电脑对手 | 写规格；修审查发现的问题；审查 Codex 的合并请求；把画面和电脑对手接进 `match_runner.gd` |
| 第二批 | 训练模式、选人界面、字幕、音效、云岚宗场景 | 写第二批规格；出场、胜利、终结的演出流程；审查 |

Codex 做唐三期间，`sim/` 由 Codex 改，Claude 不动它。用户负责试玩和拍板，每一批试玩通过才开始下一批。

## 3. 给 Codex 的第一批任务
每段可以整段复制给 Codex。先做 A，合并后再做 B。C、D 不依赖 A，可以同时做。

### 任务 A：审查战斗核心，核对招式数据
> 仓库 wangwen-fighter，Godot 4.8。先读 `AGENTS.md` 和 `docs/specs/demo-spec.md`。
> 1. 审查 `sim/` 和 `tests/`：逻辑是否符合规格，有没有漏测的情况，有没有能卡死或无限连的漏洞。这一步不改 `sim/`，每个问题开一个 issue，写明文件、行号、复现步骤和期望结果。
> 2. 在分支 `codex/data-check` 上，把 `data/fighters/*.json` 与规格第 5、8 节逐项核对，不一致就改 JSON。规格本身有矛盾时不要自己定，写进合并请求说明。
> 测试全部通过后提合并请求。

### 任务 B：唐三整个角色
> 先读 `AGENTS.md`、`docs/specs/demo-spec.md` 第 5 节和 `docs/specs/tangsan.md`。在分支 `codex/tangsan` 上实现唐三的暗器、两个技能、种子与引爆、毒、奥义、海神三叉戟觉醒和觉醒三招，包括 `sim/` 逻辑、JSON 数据、占位特效和测试。
> - 先做 `tangsan.md` 里「先改的公共部分」，单独提交一次，确认萧炎的测试照旧通过。
> - 招式数值全部放在 JSON，代码里不写死。
> - 「必须有的测试」每条都要有。
> - 建议分两个合并请求：先做平时的招式，再做觉醒。

### 任务 C：正式画面
> 在分支 `codex/battle-view` 上新建 `view/battle_view.gd`、`view/battle_hud.gd` 及所需的场景、材质文件，替换 `view/debug_view.gd` 和 `view/debug_hud.gd`。
> - `BattleView` 继承 `Node3D`，提供 `camera: Camera3D`、`debug: bool`、`reset(sim: MatchSim)`、`sync(sim: MatchSim, events: Array[Dictionary])`。
> - `BattleHud` 继承 `CanvasLayer`，提供 `debug: bool`、`reset(dummy_name: String)`、`set_dummy(dummy_name: String)`、`sync(sim: MatchSim, events: Array[Dictionary])`、`show_pause(text: String)`。
> - 只读 `MatchSim`、`FighterState`、`Projectile`，不得修改。事件格式参考 `view/debug_view.gd` 的 `_on_event`。
> - 三渲二、粗描边。人物先用占位模型，但前摇、判定、收招要一眼能分清。萧炎青焰色，唐三蓝紫色。
> - 两人相距 2 米和 28 米时都在画面内。
> - 不改 `match_runner.gd`，也不删 debug 文件。合并请求附近身、远距、奥义三张截图。

### 任务 D：电脑对手
> 在分支 `codex/cpu-player` 上新建 `ai/cpu_player.gd` 和 `tests/test_cpu_player.gd`。
> - `CpuPlayer.new(player: int, level: int, seed: int)`，`decide(sim: MatchSim) -> InputFrame`，每 tick 调用一次。
> - `level` 为 0 到 2。只能通过 `InputFrame` 操作，不得直接改状态；反应延迟不少于 12 帧。
> - 会走位、冲刺、三套连招、防御、替身、投技，以及角色已有的技能和奥义。
> - 测试：同一 seed 结果一致；level 2 对 level 0 打 20 局至少赢 14 局。
> - 不改 `match_runner.gd`。

## 4. 交接和互相检查
1. 分支：Codex 用 `codex/<任务>`，Claude 用 `claude/<任务>`。双方都不再直接推 `main`。
2. 只改自己负责的文件。需要对方改时开 issue，不直接动手。
3. 合并请求写明做了什么、怎么测的、哪里没把握。画面改动附截图。
4. Claude 审查 Codex 的合并请求，Codex 审查 Claude 的。没有未解决的意见，且测试 `ALL PASS`，才能合并。合并由用户点，或由用户授权一方代点。
5. 数值或设计有变，先改方案文档和规格，再改代码。
6. 每批合并后，Claude 出一个 Windows 试玩包给用户。

测试命令：`godot --headless --path . --import`，然后 `godot --headless --path . -s tests/run_tests.gd`。
