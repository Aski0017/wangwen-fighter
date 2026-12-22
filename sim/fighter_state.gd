class_name FighterState
extends RefCounted
## 单个角色的全部状态。view 只读，不得修改。

const MAX_HP := 1000
const MAX_CHAKRA := 100
const MAX_GUARD := 100
const MAX_SUBS := 4

var data: FighterData
var hp := MAX_HP
var chakra := MAX_CHAKRA
var guard := MAX_GUARD
var subs := MAX_SUBS
var seeds := 0
var position := Vector3.ZERO
## 米/秒
var velocity := Vector3.ZERO
## 弧度，正前方为 forward()
var facing := 0.0
## idle move jump step dash charge attack throw guard guard_stun guard_broken hit launched down getup ko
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
var since_hit := 9999
var since_sub := 9999
var since_guard := 9999
var air_jumps := 0
var step_dir := Vector3.ZERO
## 待炸开的暗劲
var delayed_damage := 0
var delayed_timer := 0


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


## 当前动作的阶段："startup"、"active"、"recovery"，非攻击时为空。
func phase() -> String:
	var startup := 0
	var active := 0
	if action == &"attack":
		startup = current_hit().startup
		active = current_hit().active
	elif action == &"throw":
		startup = MatchSim.THROW_STARTUP
		active = MatchSim.THROW_ACTIVE
	else:
		return ""
	if action_frame <= startup:
		return "startup"
	return "active" if action_frame <= startup + active else "recovery"
