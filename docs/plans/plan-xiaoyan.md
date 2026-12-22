# 萧炎完整可玩 Implementation Plan

**Goal:** 萧炎的两个技能、奥义、卸尺、毁灭火体觉醒全部能打出来，画面用占位特效。
**Spec:** `docs/specs/demo-spec.md` 第 3、4、5 节。
**分工:** Claude 做逻辑和占位特效；Codex 以后替换正式模型、三渲二材质和火焰特效。

## 接口
- `data/fighters/*.json` 新增 `specials`：招式槽 → 数值。槽为 `skill_1`、`skill_2`、`ultimate`、`awaken_skill_1`、`awaken_skill_2`、`awaken_ultimate`。
- `SpecialData.kind`：`projectile`（飞出）、`blink`（瞬步）、`strike`（近身）、`nova`（自身周围）。
- `MatchSim.projectiles: Array[Projectile]`，view 只读。
- 新事件：`special`、`blink`、`awaken`、`awaken_end`、`cinematic`、`cinematic_end`、`clash`、`stance`、`no_chakra`。

## 任务
- [x] 1. 读取 `specials` 并校验；灵力不足时不出招
- [x] 2. 焰分噬浪尺（含蓄力破防）、三千雷动、连招取消接技能
- [x] 3. 佛怒火莲：命中进入演出，演出结束结算伤害；连招中按 65% 计；双方同帧命中则互相弹开
- [x] 4. 卸尺；觉醒的条件、时长、灼烧和结束；觉醒三招
- [x] 5. 占位特效、奥义镜头、招式名、觉醒提示

终结画面、出场和胜利演出属于「演出与打包」里程碑，不在这里做。
