class_name CpuPlayer
extends RefCounted
## 一局一实例。每次 tick 前调用一次，所有观察产生的按键都经过同一个延迟队列。

const REACTION := [16, 14, 12]
const SUB_CHANCE := [15, 50, 90]
const CONTINUE_CHANCE := [60, 85, 100]
const FORWARD := Vector2(0, 1)

var _player: int
var _level: int
var _delay: int
var _rng := RandomNumberGenerator.new()
var _pending: Array[InputFrame] = []
var _next_choice := 0
var _branch := -1
var _second_tap := 0
var _hold_item := 0
var _walk := Vector2.ZERO


func _init(player: int, level: int, seed: int) -> void:
	_player = player
	_level = clampi(level, 0, 2)
	_delay = REACTION[_level]
	_rng.seed = seed


func decide(sim: MatchSim) -> InputFrame:
	_pending.append(_plan(sim))
	if _pending.size() <= _delay:
		return InputFrame.new()
	return _pending.pop_front()


func _plan(sim: MatchSim) -> InputFrame:
	var me := sim.fighters[_player]
	var foe := sim.fighters[1 - _player]
	var input := InputFrame.new()
	if _hold_item > 0:
		_hold_item -= 1
		input.item = true
		return input
	if _second_tap > 0:
		_second_tap -= 1
		if _second_tap == 0:
			input.chakra = true
			input.attack = true
		return input
	if me.action == &"getup" or me.action == &"guard_stun":
		# 等恢复行动后再决定防御，往往赶不上对手的下一击。
		input.guard = true
		return input
	if sim.winner() != -1 or me.action in MatchSim.UNTOUCHABLE:
		return input

	var distance := me.position.distance_to(foe.position)
	if me.subs > 0 and _predict_hit(foe, distance) and _chance(SUB_CHANCE[_level]):
		input.substitute = true
		return input
	if me.action == &"attack":
		# 在每一击开始时安排下一击，命中停顿中由 InputBuffer 保留按键。
		if me.action_frame == 0 and me.hitstop == 0:
			_chain(input, me, foe)
		return input
	if me.action == &"dash":
		var closing := MatchSim.DASH_SPEED * MatchSim.TICK * _delay
		if sim.frame >= _next_choice and distance <= MatchSim.DASH_ATTACK_RANGE + closing:
			input.attack = true
			_next_choice = sim.frame + _delay + 1
		return input
	if me.action not in [&"idle", &"move", &"guard", &"charge", &"jump"]:
		return input

	if _danger(sim, foe, distance) and me.guard > 0:
		input.guard = true
		return input
	if sim.frame < _next_choice:
		input.move = _walk
		return input
	# 等上次指令生效再选招，避免延迟期间重复按下同一个键。
	_next_choice = sim.frame + _delay + 1
	_walk = Vector2.ZERO
	if me.can_awaken():
		input.awaken = true
	elif (me.data.detonate != null and me.action != &"jump" and foe.seeds >= me.data.detonate.max_seeds
			and not foe.combo_over and foe.invuln == 0 and foe.action not in MatchSim.UNTOUCHABLE):
		input.guard = true
		input.item = true
	elif foe.action in [&"down", &"launched", &"awaken"]:
		# 趁对手倒地或觉醒时调整间距，避免一直贴着对手起身的位置。
		var forward := 1.0 if distance > _attack_distance(me) else -0.4
		_strafe(input, forward, sim.frame)
	elif foe.action in [&"guard", &"guard_stun"] and distance <= MatchSim.THROW_RANGE:
		input.guard = true
		input.attack = true
	elif foe.action in [&"idle", &"move"] and distance <= _attack_distance(foe) and _chance(25):
		_strafe(input, -0.5, sim.frame)
	elif distance <= _attack_distance(me):
		input.attack = true
	else:
		_approach(input, me, distance, sim.frame)
	return input


func _chance(percent: int) -> bool:
	return _rng.randi_range(0, 99) < percent


func _attack_distance(f: FighterState) -> float:
	var hit: HitData = f.data.moves["combo_1"][0]
	var tracking := MatchSim.TRACK_SPEED * MatchSim.TICK * hit.startup
	return hit.reach + MatchSim.BODY_RADIUS + tracking * _level / 2.0


## 替身窗口比反应延迟短。根据前摇预判命中，猜错时由模拟器判定替身失败。
func _predict_hit(foe: FighterState, distance: float) -> bool:
	var startup: int
	if foe.action == &"attack":
		startup = foe.hit_startup()
		if distance > foe.hit_reach() + MatchSim.BODY_RADIUS + MatchSim.TRACK_SPEED * MatchSim.TICK * startup:
			return false
	elif foe.action == &"throw" and distance <= MatchSim.THROW_RANGE:
		startup = MatchSim.THROW_STARTUP
	else:
		return false
	return foe.hitstop == 0 and foe.action_frame == maxi(0, startup + 3 - _delay)


func _danger(sim: MatchSim, foe: FighterState, distance: float) -> bool:
	if foe.action == &"special" and foe.special.kind != "blink" and foe.phase() != "recovery":
		return true
	for shot: Projectile in sim.projectiles:
		var to_me := sim.fighters[_player].position - shot.position
		if shot.owner != _player and shot.direction.dot(to_me) >= -shot.special.radius:
			return true
	if foe.action == &"attack" and foe.phase() == "startup":
		return distance <= _attack_distance(foe)
	return foe.action == &"dash" and distance < MatchSim.DASH_ATTACK_RANGE


func _chain(input: InputFrame, me: FighterState, foe: FighterState) -> void:
	if me.hit_index == 0:
		# -1 留在普通连招，其余按角色数据里的分支时机和方向输入。
		_branch = _rng.randi_range(-1, me.data.branches.size() - 1)
	var done := me.hit_index + 1
	if done >= (me.data.moves[me.move_id] as Array).size() or not _chance(CONTINUE_CHANCE[_level]):
		return
	var gap := me.position.distance_to(foe.position)
	if me.combo_hits >= 2 and foe.action == &"hit" and _can_use(me, "ultimate", gap) and _chance(65):
		# 点按灵力，松开一帧，再同时按灵力和攻击。
		input.chakra = true
		_second_tap = 2
		return
	input.attack = true
	if _branch < 0:
		return
	var branch := me.data.branches[_branch]
	if done == int(branch["at"]):
		match branch["command"]:
			"attack_forward": input.move = FORWARD
			"attack_back": input.move = -FORWARD
			"attack_up": input.jump = true


func _can_use(me: FighterState, slot: String, distance: float) -> bool:
	var key := "awaken_" + slot if me.awakened() and slot != "item" else slot
	var special: SpecialData = me.data.specials.get(key)
	if special == null or me.chakra < special.cost:
		return false
	match special.kind:
		"blink": return true # reach 表示绕背后的间距
		"cage": return true # 在目标位置预判落点
		"lunge": return distance <= special.distance + special.reach + MatchSim.BODY_RADIUS
		"nova": return distance <= special.radius
		_: return distance <= special.reach + MatchSim.BODY_RADIUS


func _approach(input: InputFrame, me: FighterState, distance: float, frame: int) -> void:
	var roll := _rng.randi_range(0, 99)
	if roll < 15 and _can_use(me, "skill_2", distance):
		input.chakra = true
		input.attack = true
		input.move = FORWARD
	elif roll < 30 and _can_use(me, "skill_1", distance):
		input.chakra = true
		input.attack = true
	elif roll < 40 and _can_use(me, "item", distance):
		input.item = true
		var item: SpecialData = me.data.specials["item"]
		if item.kind == "dart" and _chance(50):
			_hold_item = item.startup + item.charge_frames
	elif roll < 55 + 15 * _level and me.chakra >= MatchSim.DASH_COST:
		input.chakra = true
		input.jump = true
	else:
		_strafe(input, 1.0, frame)


func _strafe(input: InputFrame, forward: float, frame: int) -> void:
	var side := 0.6 if _chance(50) else -0.6
	_walk = Vector2(side, forward).normalized()
	input.move = _walk
	_next_choice = frame + _rng.randi_range(8, 18)
