class_name FighterState
extends RefCounted
## 单个角色的全部状态。view 只读，不得修改。

const MAX_HP := 1000
const MAX_CHAKRA := 100
const MAX_GUARD := 100
const MAX_SUBS := 4
const AWAKEN_PERCENT := 40

var data: FighterData
var hp := MAX_HP
var chakra := MAX_CHAKRA
var guard := MAX_GUARD
var subs := MAX_SUBS
var seeds := 0
var seed_timer := 0
var poison_timer := 0
## 定身时保存保护时长，脱离后才开始倒计时。
var root_immunity := 0
var cage_center := Vector3.ZERO
var position := Vector3.ZERO
## 米/秒
var velocity := Vector3.ZERO
## 弧度，正前方为 forward()
var facing := 0.0
## idle move jump special stance awaken cinematic rooted detonate
##  step dash charge attack throw guard guard_stun guard_broken hit launched down getup ko
var action: StringName = &"idle"
## 当前动作进行到第几帧，从 1 开始
var action_frame := 0
var hitstop := 0
## 作为攻击方，当前这套连招的击数和伤害
var combo_hits := 0
var combo_damage := 0

## 攻击中：招式、第几击（从 0 起）
var move_id := ""
var hit_index := 0
var hit_done := false
## 对手替身后，本次攻击不能再接招
var chain_locked := false

## 受击与防御计时
var stun := 0
var invuln := 0
## 这套连招已打满伤害上限，起身前不再挨打
var combo_over := false
## 破防后还没恢复行动
var guard_crushed := false
var since_hit := 9999
var since_sub := 9999
var since_guard := 9999
var air_jumps := 0
var step_dir := Vector3.ZERO
## 待炸开的暗劲
var delayed_damage := 0
var delayed_timer := 0

## 正在使用的技能或奥义；蓄力已进行的帧数
var special: SpecialData
var charged := 0
## 卸下玄重尺
var unarmed := false
## 觉醒剩余帧数，0 为未觉醒；每局只能觉醒一次
var awaken_timer := 0
var awaken_used := false
## 觉醒奥义已放出，收招后结束觉醒
var awaken_spent := false
var burn_timer := 0
var cinematic_timer := 0
var cinematic_damage := 0


func forward() -> Vector3:
	return Vector3(sin(facing), 0.0, cos(facing))


func face(target: Vector3) -> void:
	var d := target - position
	if Vector2(d.x, d.z).length() > 0.01:
		facing = atan2(d.x, d.z)


func set_action(name: StringName) -> void:
	action = name
	action_frame = 0


func airborne() -> bool:
	return position.y > 0.001


func current_hit() -> HitData:
	if action != &"attack":
		return null
	return data.moves[move_id][hit_index]


func awakened() -> bool:
	return awaken_timer > 0


func can_awaken() -> bool:
	return data.specials.has("awaken_ultimate") and not awaken_used and hp > 0 and hp * 100 < MAX_HP * AWAKEN_PERCENT


func light() -> bool:
	return unarmed or (awakened() and data.trait_kind == "unarmed")


func walk_multiplier() -> float:
	if awakened():
		return data.awaken.speed_multiplier
	return data.unarmed.speed_multiplier if unarmed else 1.0


func hit_startup() -> int:
	var startup := current_hit().startup
	if awakened():
		return startup * data.awaken.startup_percent / 100
	return startup * data.unarmed.startup_percent / 100 if unarmed else startup


func hit_reach() -> float:
	if awakened():
		if data.awaken.fixed_reach > 0.0:
			return data.awaken.fixed_reach
		return current_hit().reach * data.awaken.reach_multiplier
	if unarmed:
		return maxf(current_hit().reach * data.unarmed.reach_multiplier, data.unarmed.min_reach)
	return current_hit().reach


## 当前动作的阶段："startup"、"active"、"recovery"，非攻击时为空。
func phase() -> String:
	var startup := 0
	var active := 0
	if action == &"attack":
		startup = hit_startup()
		active = current_hit().active
	elif action == &"throw":
		startup = MatchSim.THROW_STARTUP
		active = MatchSim.THROW_ACTIVE
	elif action == &"special":
		startup = special.startup
		active = special.active
	else:
		return ""
	if action_frame <= startup:
		return "startup"
	return "active" if action_frame <= startup + active else "recovery"
