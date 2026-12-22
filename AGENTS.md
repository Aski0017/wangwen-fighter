# 给 AI 协作者的规则

Godot 4.8，GDScript 静态类型。Claude 和 Codex 共同开发，分工见 `docs/plans/codex-collab.md`。

- 规格在 `docs/specs/`。规格有矛盾或缺内容时，在合并请求或 issue 里提出，不要自己改设计。
- `sim/` 是 60 tick 的纯逻辑：不引用 Node、Input 或场景，用整数帧计时，结果必须可重现。
- 招式数值放在 `data/fighters/*.json`，不写死在代码里。
- `view/` 只读 `sim/` 的状态和事件，不修改它们。
- 分支：Codex 用 `codex/<任务>`，Claude 用 `claude/<任务>`。不直接推 `main`，由对方审查后合并。
- 只改任务里列出的文件；需要改别处时先开 issue。
- 不要为了通过测试而删除、跳过或放宽测试。
- 提交前运行，末行必须是 `ALL PASS`：
  ```
  godot --headless --path . --import
  godot --headless --path . -s tests/run_tests.gd
  ```
  有两个测试会故意触发 `ERROR: … 缺少字段` 和 `读不到角色数据`，属于正常输出。
