class_name MatchSim
extends RefCounted
## 一局对战的纯逻辑，60 tick/秒。不引用节点。

const TICK := 1.0 / 60.0
const ARENA_HALF := 15.0
const BODY_RADIUS := 0.4
const START_DISTANCE := 8.0

const WALK_SPEED := 7.0
const AIR_SPEED := 5.0
const JUMP_SPEED := 9.0
const GRAVITY := 24.0
const JUGGLE_GRAVITY := 12.0
const STEP_FRAMES := 14
const STEP_DISTANCE := 4.0
const STEP_INVULN := 8

const DASH_COST := 10
const DASH_SPEED := 22.0
const DASH_FRAMES := 40
const DASH_STOP := 1.3
const DASH_ATTACK_RANGE := 4.0

const TRACK_SPEED := 8.0
const HIT_ANGLE_COS := 0.3
const HIT_HEIGHT := 1.6
const HITSTOP_LIGHT := 4
const HITSTOP_HEAVY := 8
const HITSTOP_ULTIMATE := 14
## 攻击方收招后仍领先这么多帧
const HIT_ADVANTAGE := 4
## 取消连招时，对手硬直至少延长到技能前摇之后这么多帧，保证接得上
const CANCEL_STUN := 18
const COMBO_CAP := 250
const CHAKRA_PER_HIT := 3

const GUARD_STUN := 12
const GUARD_BREAK_STUN := 60
const GUARD_REGEN_DELAY := 60
const THROW_STARTUP := 12
const THROW_ACTIVE := 3
const THROW_RECOVERY := 24
const THROW_RANGE := 1.8
const THROW_DAMAGE := 80

const SUB_WINDOW := 8
const SUB_DISTANCE := 1.5
const SUB_INVULN := 20
const SUB_REGEN_DELAY := 840
const SUB_REGEN_EVERY := 60
const AWAKEN_FRAMES := 40
const AWAKEN_DURATION := 1200
const ULTIMATE_COMBO_PERCENT := 65
const ULTIMATE_GUARD_DAMAGE := 50
const PROJECTILE_HIT_EVERY := 6
const PROJECTILE_MAX_AGE := 90
const DOWN_FRAMES := 30
const GETUP_FRAMES := 20

const UNTOUCHABLE: Array[StringName] = [&"down", &"getup", &"ko", &"cinematic"]

var fighters: Array[FighterState] = []
var frame := 0
var projectiles: Array[Projectile] = []
var _volleys: Array[Projectile.Volley] = []
var _buffers: Array[InputBuffer] = []
var _events: Array[Dictionary] = []
## 分出胜负后不再变化
var _result := -1
## 本帧演出结束的出招方，没有则为 -1
var _cinematic_ended := -1
## 本帧连招取消给双方的最低硬直
var _stun_floor: Array[int] = [0, 0]
## 本帧位移的起点。瞬移后改为落点，不算位移
var _previous: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


func _init(a: FighterData, b: FighterData) -> void:
	for i in 2:
		var f := FighterState.new()
		f.data = a if i == 0 else b
		f.position = Vector3(0, 0, START_DISTANCE * (0.5 if i == 0 else -0.5))
		fighters.append(f)
		_buffers.append(InputBuffer.new())
	fighters[0].face(fighters[1].position)
	fighters[1].face(fighters[0].position)


## -1 进行中，0/1 获胜方，2 平局。
func winner() -> int:
	return _result


func _judge() -> int:
	var dead_0 := fighters[0].hp <= 0
	var dead_1 := fighters[1].hp <= 0
	if dead_0 and dead_1:
		return 2
	if dead_0:
		return 1
	return 0 if dead_1 else -1


## 换人操作时调用：丢掉还没执行的指令和组合键，已经开始的动作照常进行。
func clear_input(player: int) -> void:
	_buffers[player] = InputBuffer.new()


func tick(inputs: Array[InputFrame]) -> Array[Dictionary]:
	_events = []
	frame += 1
	var over := winner() != -1
	_previous = [fighters[0].position, fighters[1].position]
	var ticking_immunity: Array[bool] = []
	var lock_aim: Array[int] = []
	var frames: Array[InputFrame] = []
	for i in 2:
		var f := fighters[i]
		# 只扣除帧开始时已有的保护。定身可能在同一帧被另一枚飞行物打断。
		ticking_immunity.append(f.action != &"rooted" and f.root_immunity > 0)
		if not over and f.action != &"cinematic" and f.seed_timer > 0:
			f.seed_timer -= 1
			if f.seed_timer == 0:
				f.seeds = 0
		var input := InputFrame.new() if over else inputs[i]
		frames.append(input)
		fighters[i].since_hit += 1
		_buffers[i].push(input, fighters[i].hitstop > 0)
	for i in 2:
		if _buffers[i].peek() == &"substitute":
			_buffers[i].consume()
			_try_substitute(i)
	for i in 2:
		if fighters[i].hitstop > 0:
			fighters[i].hitstop -= 1
		else:
			_step(i, frames[i])
			var f := fighters[i]
			if f.action == &"special" and f.action_frame == f.special.startup and f.special.kind in ["cage", "line", "lunge", "dart"]:
				lock_aim.append(i)
	# 以下都等双方推进完再结算，结果才与玩家编号无关
	if _cinematic_ended != -1:
		_end_cinematic(_cinematic_ended)
		_cinematic_ended = -1
	for i in 2:
		if fighters[i].action == &"hit":
			fighters[i].stun = maxi(fighters[i].stun, _stun_floor[i])
		_stun_floor[i] = 0
	if not over:
		_resolve_hits()
		_tick_projectiles()
		_tick_delayed()
	_separate()
	for i in 2:
		_clamp(fighters[i])
		_tick_resources(i, frames[i])
		var f := fighters[i]
		if not over and ticking_immunity[i] and f.action != &"cinematic":
			f.root_immunity -= 1
	# 走路不写 velocity。双方都完成当帧移动和边界修正后再锁定，不依赖玩家编号。
	for i in lock_aim:
		var f := fighters[i]
		var target := fighters[1 - i]
		if f.action == &"special":
			f.face(target.position)
			if f.special.kind == "cage":
				var delta := target.position - _previous[1 - i]
				f.cage_center = _inside(target.position + delta * f.special.predict_frames)
	for i in 2:
		if not _in_combo(fighters[1 - i]):
			fighters[i].combo_hits = 0
			fighters[i].combo_damage = 0
	if not over:
		_result = _judge()
	if _result != -1:
		projectiles.clear()
		_volleys.clear()
	return _events


# ---- 每帧推进 ----

func _step(i: int, input: InputFrame) -> void:
	var f := fighters[i]
	f.action_frame += 1
	f.invuln = maxi(f.invuln - 1, 0)
	match f.action:
		&"idle", &"move", &"guard", &"charge":
			_neutral(i, input)
		&"jump":
			_air(i, input)
		&"step":
			f.position += f.step_dir * (STEP_DISTANCE / STEP_FRAMES)
			if f.action_frame >= STEP_FRAMES:
				_to_neutral(f)
		&"dash":
			_dash(i)
		&"attack":
			_attack(i)
		&"special":
			_special(i, input)
		&"detonate":
			if f.action_frame >= f.data.detonate.action_frames:
				_to_neutral(f)
		&"rooted":
			f.stun -= 1
			if f.stun <= 0:
				_to_neutral(f)
		&"stance":
			if f.action_frame >= f.data.unarmed.switch_frames:
				f.unarmed = not f.unarmed
				_events.append({"type": "stance", "attacker": i})
				_to_neutral(f)
		&"awaken":
			if f.action_frame >= AWAKEN_FRAMES:
				_to_neutral(f)
		&"cinematic":
			_cinematic(i)
		&"throw":
			if f.action_frame >= THROW_STARTUP + THROW_ACTIVE + THROW_RECOVERY:
				_to_neutral(f)
		&"hit", &"guard_stun", &"guard_broken":
			f.position += f.velocity * TICK
			f.velocity *= 0.85
			f.stun -= 1
			if f.stun <= 0:
				_recover(f, input, f.action == &"guard_stun")
		&"launched":
			_fall(f, JUGGLE_GRAVITY)
			if not f.airborne():
				f.velocity = Vector3.ZERO
				f.set_action(&"down")
		&"down":
			if f.hp <= 0:
				f.set_action(&"ko")
			elif f.action_frame >= DOWN_FRAMES:
				f.set_action(&"getup")
		&"getup":
			if f.action_frame >= GETUP_FRAMES:
				_recover(f, input, true)


## 恢复行动。can_guard 时，按住防御的一方当帧就在防御，中间不留空隙。
func _recover(f: FighterState, input: InputFrame, can_guard: bool) -> void:
	_to_neutral(f)
	if can_guard and input.guard and f.action == &"idle":
		f.set_action(&"guard")


func _neutral(i: int, input: InputFrame) -> void:
	var f := fighters[i]
	f.face(fighters[1 - i].position)
	if _start_command(i, input):
		return
	if input.guard:
		_keep_action(f, &"guard")
	elif _buffers[i].charging():
		_keep_action(f, &"charge")
		if f.action_frame % 3 == 0:
			f.chakra = mini(f.chakra + 2, FighterState.MAX_CHAKRA)
	elif input.move.length() > 0.2:
		_keep_action(f, &"move")
		f.position += _world_dir(i, input.move) * WALK_SPEED * f.walk_multiplier() * TICK
	else:
		_keep_action(f, &"idle")


func _start_command(i: int, input: InputFrame) -> bool:
	var f := fighters[i]
	var command := _buffers[i].consume()
	match command:
		&"attack", &"attack_forward", &"attack_back", &"attack_up":
			_start_attack(i, "combo_1", 0)
		&"throw":
			f.set_action(&"throw")
			f.hit_done = false
		&"jump":
			f.velocity = _world_dir(i, input.move) * AIR_SPEED + Vector3(0, JUMP_SPEED, 0)
			f.air_jumps = 1
			f.set_action(&"jump")
			_fall(f, GRAVITY)
		&"step":
			f.step_dir = _world_dir(i, input.move).normalized()
			if f.step_dir == Vector3.ZERO:
				f.step_dir = -f.forward()
			f.invuln = STEP_INVULN
			f.set_action(&"step")
		&"dash":
			if f.chakra < DASH_COST:
				return false
			f.chakra -= DASH_COST
			f.set_action(&"dash")
			_events.append({"type": "dash", "attacker": i})
		&"skill_1", &"skill_2", &"ultimate", &"item":
			return _start_special(i, command)
		&"trait":
			if f.data.trait_kind == "detonate":
				if _result != -1 or fighters[1 - i].seeds < f.data.detonate.max_seeds:
					return false
				f.set_action(&"detonate")
				f.hit_done = false
			elif f.awakened():
				return false
			else:
				f.set_action(&"stance")
		&"awaken":
			if not f.can_awaken():
				return false
			f.awaken_used = true
			f.awaken_timer = AWAKEN_DURATION
			f.invuln = AWAKEN_FRAMES
			f.set_action(&"awaken")
			_events.append({"type": "awaken", "attacker": i})
		_:
			return false
	return true


func _air(i: int, input: InputFrame) -> void:
	var f := fighters[i]
	var c := _buffers[i].peek()
	if c == &"dash":
		if _start_command(i, input):
			return
	elif c in [&"jump", &"step"] and f.air_jumps > 0:
		_buffers[i].consume()
		f.air_jumps -= 1
		f.velocity = _world_dir(i, input.move) * AIR_SPEED + Vector3(0, JUMP_SPEED, 0)
	elif c in [&"attack", &"attack_forward", &"attack_back", &"attack_up"]:
		_buffers[i].consume()
		_start_attack(i, "combo_1", 0)
		return
	_fall(f, GRAVITY)
	if not f.airborne():
		_to_neutral(f)


func _dash(i: int) -> void:
	var f := fighters[i]
	var target := fighters[1 - i].position
	var to := target - f.position
	f.face(target)
	if to.length() <= DASH_ATTACK_RANGE and _buffers[i].peek() in [&"attack", &"attack_forward", &"attack_back", &"attack_up"]:
		_buffers[i].consume()
		_start_attack(i, "combo_1", 0)
		return
	var step := minf(DASH_SPEED * TICK, maxf(to.length() - DASH_STOP, 0.0))
	f.position += to.normalized() * step
	if to.length() - step <= DASH_STOP + 0.01 or f.action_frame >= DASH_FRAMES:
		_to_neutral(f)


func _attack(i: int) -> void:
	var f := fighters[i]
	var hit := f.current_hit()
	var startup := f.hit_startup()
	if f.action_frame <= startup:
		_track(f, fighters[1 - i], f.hit_reach())
	# 打中后任何时候都能用灵力取消，接技能或奥义
	var cancel := _buffers[i].peek()
	if f.hit_done and not f.chain_locked and cancel in [&"skill_1", &"skill_2", &"ultimate"]:
		_buffers[i].consume()
		if _start_special(i, cancel):
			if fighters[1 - i].action == &"hit":
				# 绕背不打人，要撑到收招后的下一击
				var busy := f.special.startup
				if f.special.kind == "blink":
					busy += f.special.active + f.special.recovery
				_stun_floor[1 - i] = busy + CANCEL_STUN
			return
	var done := f.hit_index + 1
	if f.action_frame > startup + hit.active and not f.chain_locked:
		var command := _buffers[i].peek()
		if command in [&"attack", &"attack_forward", &"attack_back", &"attack_up"]:
			# 分支只能在地面选
			var next := f.data.next_move(f.move_id, done, &"attack" if f.airborne() else command)
			if done < (f.data.moves[next] as Array).size():
				_buffers[i].consume()
				_start_attack(i, next, done)
				return
	if f.action_frame >= startup + hit.active + hit.recovery:
		_to_neutral(f)


func _start_attack(i: int, move_id: String, index: int) -> void:
	var f := fighters[i]
	f.face(fighters[1 - i].position)
	f.velocity = Vector3.ZERO
	f.move_id = move_id
	f.hit_index = index
	f.hit_done = false
	f.chain_locked = false
	f.set_action(&"attack")


## 普通攻击的小幅追踪：前摇期间靠近对手，避免打空。
func _track(f: FighterState, target: FighterState, reach: float) -> void:
	var to := target.position - f.position
	var flat := Vector3(to.x, 0, to.z)
	var gap := flat.length() - minf(maxf(1.1, reach * 0.5), 1.8)
	if gap > 0.0 and target.invuln == 0:
		f.position += flat.normalized() * minf(gap, TRACK_SPEED * TICK)
	if target.airborne() or f.airborne():
		f.position.y = move_toward(f.position.y, target.position.y, TRACK_SPEED * TICK)
	f.face(target.position)


# ---- 命中 ----

func _resolve_hits() -> void:
	var landed: Array[int] = []
	for i in 2:
		if _connects(fighters[i], fighters[1 - i]):
			landed.append(i)
	# 先判定完双方再结算，同帧互中时两人都受伤
	var attacks: Array[Dictionary] = []
	for i in landed:
		var f := fighters[i]
		f.hit_done = true
		attacks.append({"i": i, "throw": f.action == &"throw", "detonate": f.action == &"detonate",
				"hit": f.current_hit(), "special": f.special if f.action == &"special" else null,
				"guarded": _is_guarding(fighters[1 - i], f.position)})
	if attacks.size() == 2 and _starts_cinematic(attacks[0]) and _starts_cinematic(attacks[1]):
		_clash()
		return
	# 普通攻击或投技与奥义同帧命中：奥义优先，与玩家编号无关
	if attacks.size() == 2 and _starts_cinematic(attacks[1]):
		attacks.reverse()
	for a in attacks:
		# 同帧的另一方已进入奥义演出，这一击作废
		if fighters[a["i"]].action == &"cinematic":
			continue
		if a["detonate"]:
			_detonate(a["i"])
		elif a["special"] != null:
			_apply_special(a["i"], a["special"], fighters[a["i"]].forward(), a["guarded"], false)
		elif a["throw"]:
			_apply_throw(a["i"])
		elif a["guarded"]:
			_apply_guard(a["i"], (a["hit"] as HitData).damage, fighters[a["i"]].forward())
		else:
			_apply_hit(a["i"], a["hit"])


func _connects(f: FighterState, target: FighterState) -> bool:
	if f.action == &"detonate":
		return f.action_frame == 0 and not f.hit_done and _hittable(target)
	if f.hit_done or f.phase() != "active" or f.hitstop > 0:
		return false
	if not _hittable(target):
		return false
	var to := target.position - f.position
	var flat := Vector3(to.x, 0, to.z)
	if absf(to.y) > HIT_HEIGHT:
		return false
	if f.action == &"special":
		if f.special.kind == "nova":
			return flat.length() <= f.special.radius
		if f.special.kind == "cage":
			var offset := target.position - f.cage_center
			return Vector2(offset.x, offset.z).length() <= f.special.radius + BODY_RADIUS
		if f.special.kind == "line":
			var along := flat.dot(f.forward())
			var side := absf(flat.cross(f.forward()).y)
			return along >= 0.0 and along <= f.special.reach + BODY_RADIUS and side <= f.special.width * 0.5 + BODY_RADIUS
		if f.special.kind not in ["strike", "lunge"]:
			return false
	if flat.length() > 0.9 and f.forward().dot(flat.normalized()) < HIT_ANGLE_COS:
		return false
	if f.action == &"throw":
		return flat.length() <= THROW_RANGE and not target.airborne() and target.action not in [&"hit", &"rooted"]
	if f.action == &"special":
		return flat.length() <= f.special.reach + BODY_RADIUS
	return flat.length() <= f.hit_reach() + BODY_RADIUS


func _hittable(t: FighterState) -> bool:
	return t.invuln == 0 and t.hp > 0 and not t.combo_over and not t.action in UNTOUCHABLE


func _is_guarding(f: FighterState, from: Vector3) -> bool:
	if not f.action in [&"guard", &"guard_stun"]:
		return false
	var to := from - f.position
	return f.forward().dot(Vector3(to.x, 0, to.z).normalized()) > 0.0


## 防住时一律停 4 帧。ranged 为飞行物，只停挨打的一方。
func _apply_guard(i: int, guard_damage: int, dir: Vector3, ranged := false) -> void:
	var t := fighters[1 - i]
	_stop(i, HITSTOP_LIGHT, ranged)
	t.guard = maxi(t.guard - guard_damage, 0)
	t.velocity = dir * 3.0
	if t.guard == 0:
		t.stun = GUARD_BREAK_STUN
		t.guard_crushed = true
		t.set_action(&"guard_broken")
		_events.append({"type": "guard_break", "attacker": i})
	else:
		t.stun = GUARD_STUN
		t.set_action(&"guard_stun")
		_events.append({"type": "guard", "attacker": i})


func _apply_hit(i: int, hit: HitData) -> void:
	var f := fighters[i]
	var t := fighters[1 - i]
	var dir := f.forward()
	var dealt := _deal(i, hit.damage * f.data.awaken.combo_damage_percent / 100 if f.awakened() else hit.damage)
	_gain_chakra(f)
	_add_seeds(i, hit.seeds)
	if hit.poison:
		t.poison_timer = f.data.poison.duration
	t.since_hit = 0
	t.face(f.position)
	var stun := maxi(hit.active + hit.recovery + HIT_ADVANTAGE, hit.delayed_frames + 5 if hit.delayed_damage > 0 else 0)
	_react(i, hit.effect, stun, dir, hit.pull_distance)
	_burn(i)
	if hit.delayed_damage > 0:
		t.delayed_damage = hit.delayed_damage
		t.delayed_timer = hit.delayed_frames
	_set_hitstop(HITSTOP_HEAVY if hit.heavy else HITSTOP_LIGHT)
	_events.append({"type": "hit", "attacker": i, "damage": dealt, "heavy": hit.heavy})


## 受击方的动作：硬直、挑空、击飞、砸落或拉近。
func _react(i: int, wanted: String, stun: int, dir: Vector3, pull_distance := 0.0) -> void:
	var f := fighters[i]
	var t := fighters[1 - i]
	var was_air := t.airborne()
	t.stun = stun
	var effect := wanted
	if t.hp <= 0 or t.combo_over:
		effect = "knockback"
	match effect:
		"launch":
			_launch(t, dir * 1.0 + Vector3(0, 7.0, 0))
		"knockback":
			_launch(t, dir * 10.0 + Vector3(0, 4.0, 0))
		"slam":
			_launch(t, dir * 2.0 + Vector3(0, -18.0 if was_air else 3.0, 0))
		_:
			if effect == "pull":
				var y := t.position.y
				t.position = f.position + dir * pull_distance
				t.position.y = y
			if was_air:
				_launch(t, dir * 0.5 + Vector3(0, 3.0, 0))
			else:
				t.velocity = dir * 2.0
				t.set_action(&"hit")


func _add_seeds(i: int, count: int) -> void:
	if count <= 0:
		return
	var t := fighters[1 - i]
	var cfg := fighters[i].data.detonate
	if t.seeds < cfg.max_seeds:
		t.seeds = mini(t.seeds + count, cfg.max_seeds)
		t.seed_timer = cfg.seed_duration


func _detonate(i: int) -> void:
	var f := fighters[i]
	var t := fighters[1 - i]
	var cfg := f.data.detonate
	t.seeds = 0
	t.seed_timer = 0
	var dealt := _deal(i, cfg.damage)
	t.since_hit = 0
	t.face(f.position)
	_root_or_hit(i, cfg.root_frames, cfg.action_frames + HIT_ADVANTAGE, f.forward())
	_set_hitstop(HITSTOP_LIGHT)
	_events.append({"type": "detonate", "attacker": i})
	_events.append({"type": "hit", "attacker": i, "damage": dealt, "heavy": false})


func _root_or_hit(i: int, duration: int, stun: int, dir: Vector3) -> void:
	var t := fighters[1 - i]
	if t.hp <= 0 or t.combo_over or t.root_immunity > 0 or t.action == &"rooted":
		_react(i, "", stun, dir)
		return
	t.velocity = Vector3.ZERO
	t.stun = duration
	t.root_immunity = fighters[i].data.detonate.immunity_frames
	t.set_action(&"rooted")


func _burn(i: int) -> void:
	var f := fighters[i]
	if f.awakened() and f.data.awaken.burn != null:
		fighters[1 - i].burn_timer = f.data.awaken.burn.duration


func _apply_throw(i: int) -> void:
	var t := fighters[1 - i]
	var dealt := _deal(i, THROW_DAMAGE)
	_gain_chakra(fighters[i])
	t.since_hit = 0
	_launch(t, fighters[i].forward() * 6.0 + Vector3(0, 5.0, 0))
	_set_hitstop(HITSTOP_HEAVY)
	_events.append({"type": "throw", "attacker": i, "damage": dealt})


## 按连招衰减和单套上限扣血，返回实际伤害。
func _deal(i: int, base: int) -> int:
	var f := fighters[i]
	var t := fighters[1 - i]
	f.combo_hits += 1
	var percent := clampi(100 - 10 * (f.combo_hits - 3), 40, 100)
	var dealt := clampi(base * percent / 100, 0, COMBO_CAP - f.combo_damage)
	f.combo_damage += dealt
	if f.combo_damage >= COMBO_CAP:
		t.combo_over = true
	t.hp = maxi(t.hp - dealt, 0)
	return dealt


func _tick_delayed() -> void:
	for i in 2:
		var t := fighters[i]
		if t.delayed_damage == 0 or t.hitstop > 0:
			continue
		t.delayed_timer -= 1
		if t.delayed_timer > 0:
			continue
		var base := t.delayed_damage
		t.delayed_damage = 0
		if t.hp <= 0 or t.combo_over or not _in_combo(t):
			continue
		var dealt := _deal(1 - i, base)
		_gain_chakra(fighters[1 - i])
		t.since_hit = 0
		_launch(t, fighters[1 - i].forward() * 10.0 + Vector3(0, 4.0, 0))
		_set_hitstop(HITSTOP_HEAVY)
		_events.append({"type": "hit", "attacker": 1 - i, "damage": dealt, "heavy": true})


func _gain_chakra(f: FighterState) -> void:
	f.chakra = mini(f.chakra + CHAKRA_PER_HIT, FighterState.MAX_CHAKRA)


## 飞出去的招式只让挨打的一方停顿。
func _stop(i: int, frames: int, ranged: bool) -> void:
	if ranged:
		fighters[1 - i].hitstop = maxi(fighters[1 - i].hitstop, frames)
	else:
		_set_hitstop(frames)


func _set_hitstop(frames: int) -> void:
	for f in fighters:
		f.hitstop = maxi(f.hitstop, frames)


func _launch(t: FighterState, v: Vector3) -> void:
	t.velocity = v
	t.position.y = maxf(t.position.y, 0.05)
	t.set_action(&"launched")


func _in_combo(f: FighterState) -> bool:
	return f.action in [&"hit", &"rooted", &"launched", &"guard_broken"]


# ---- 技能与奥义 ----

func _start_special(i: int, command: StringName) -> bool:
	var f := fighters[i]
	var special: SpecialData = f.data.specials.get(("awaken_" if f.awakened() else "") + command)
	if command == &"item":
		# 飞行道具觉醒前后相同，场上同时只能有一枚自己的
		special = f.data.specials.get("item")
		if projectiles.any(func(p: Projectile) -> bool: return p.owner == i):
			return false
		if _volleys.any(func(v: Projectile.Volley) -> bool: return v.owner == i):
			return false
	if special == null:
		return false
	if f.chakra < special.cost:
		_events.append({"type": "no_chakra", "attacker": i})
		return false
	f.chakra -= special.cost
	f.special = special
	f.charged = 0
	f.hit_done = false
	f.velocity = Vector3.ZERO
	f.face(fighters[1 - i].position)
	f.set_action(&"special")
	_events.append({"type": "special", "attacker": i, "name": special.name, "ultimate": special.cinematic > 0, "slot": command})
	return true


func _special(i: int, input: InputFrame) -> void:
	var f := fighters[i]
	var o := fighters[1 - i]
	var s := f.special
	if f.action_frame <= s.startup:
		if s.kind == "strike":
			_track(f, o, s.reach)
		else:
			f.face(o.position)
	var held := input.item if s == f.data.specials.get("item") else input.attack
	if f.action_frame == s.startup and held and f.charged < s.charge_frames:
		f.charged += 1
		f.action_frame -= 1
	if s.kind == "lunge" and f.phase() == "active" and not f.hit_done:
		f.position += f.forward() * (s.distance / s.active)
	if f.action_frame == s.startup + 1:
		f.awaken_spent = s.ends_awaken and f.awakened()
		if s.kind == "dart" and _result == -1:
			if f.charged >= s.charge_frames:
				var volley := Projectile.Volley.new()
				volley.owner = i
				volley.special = s.charged
				volley.origin = f.position
				volley.direction = f.forward()
				volley.remaining = s.charged.shots
				volley.next_frame = frame
				_volleys.append(volley)
			else:
				_fire_dart(i, s, f.position, f.forward(), null)
		elif s.kind == "projectile":
			var full := s.charge_frames > 0 and f.charged >= s.charge_frames
			var p := Projectile.new()
			p.owner = i
			p.special = s.charged if full and s.charged != null else s
			p.direction = f.forward()
			p.position = f.position + p.direction * 0.8
			p.hits_left = s.hits
			p.guard_crush = full and s.charged == null
			projectiles.append(p)
		elif s.kind == "blink":
			_place_behind(f, o, s.reach)
			_events.append({"type": "blink", "attacker": i})
	if f.action_frame >= s.startup + s.active + s.recovery:
		_to_neutral(f)


func _fire_dart(i: int, s: SpecialData, origin: Vector3, dir: Vector3, volley: Projectile.Volley) -> void:
	var p := Projectile.new()
	p.owner = i
	p.special = s
	p.position = origin
	p.direction = dir
	p.hits_left = s.hits
	p.volley = volley
	projectiles.append(p)


func _apply_special(i: int, s: SpecialData, dir: Vector3, guarded: bool, guard_crush: bool, volley: Projectile.Volley = null) -> void:
	var f := fighters[i]
	var t := fighters[1 - i]
	var ranged := s.kind in ["projectile", "dart", "volley"]
	if guarded:
		if s.guard_percent > 0:
			var chip := mini(s.damage * s.guard_percent / 100, t.hp)
			t.hp -= chip
			_apply_guard(i, 0, dir, ranged)
			if t.hp <= 0:
				_react(i, "knockback", 0, dir)
		elif guard_crush:
			_apply_guard(i, FighterState.MAX_GUARD, dir, ranged)
		else:
			_apply_guard(i, ULTIMATE_GUARD_DAMAGE if s.cinematic > 0 else s.damage, dir, ranged)
		return
	if s.cinematic > 0:
		_start_cinematic(i, s)
		return
	var dealt := _deal(i, s.damage)
	if volley == null or not volley.rewarded:
		if s.cost == 0:
			_gain_chakra(f)
		_add_seeds(i, s.seeds)
		if volley != null:
			volley.rewarded = true
	t.since_hit = 0
	t.face(f.position)
	t.chakra = maxi(t.chakra - s.chakra_burn, 0)
	if s.root_frames > 0:
		_root_or_hit(i, s.root_frames, s.active + s.recovery + HIT_ADVANTAGE, dir)
	else:
		_react(i, s.effect, s.stun if s.stun > 0 else s.recovery + HIT_ADVANTAGE, dir)
	_burn(i)
	_stop(i, HITSTOP_HEAVY if s.heavy else HITSTOP_LIGHT, ranged)
	_events.append({"type": "hit", "attacker": i, "damage": dealt, "heavy": s.heavy})


func _tick_projectiles() -> void:
	if fighters[0].action == &"cinematic":
		return
	for v in _volleys:
		if frame >= v.next_frame:
			_fire_dart(v.owner, v.special, v.origin, v.direction, v)
			v.remaining -= 1
			v.next_frame += v.special.interval
	if not _volleys.is_empty():
		_volleys = _volleys.filter(func(v: Projectile.Volley) -> bool: return v.remaining > 0)
	for p in projectiles:
		var t := fighters[1 - p.owner]
		var s := p.special
		p.age += 1
		if s.kind in ["dart", "volley"]:
			var distance := minf(s.speed * TICK, s.reach - p.travelled)
			p.position += p.direction * distance
			p.travelled += distance
			var gap := t.position - p.position
			if Vector2(gap.x, gap.z).length() <= s.radius + BODY_RADIUS and absf(gap.y) <= HIT_HEIGHT and _hittable(t):
				_apply_special(p.owner, s, p.direction, _is_guarding(t, p.position - p.direction), false, p.volley)
				p.done = true
			elif p.travelled >= s.reach:
				p.done = true
			continue
		p.cooldown = maxi(p.cooldown - 1, 0)
		var to := t.position - p.position
		var flat := Vector3(to.x, 0, to.z)
		var inside := flat.length() <= s.radius + BODY_RADIUS and absf(to.y) <= 2.5 and _hittable(t)
		# 多段的火环套住对手后停在原地
		if not (inside and s.hits > 1 and p.hits_left < s.hits):
			var step := s.speed * TICK
			p.position += p.direction * step
			p.travelled += step
		if inside and s.pull and p.hits_left < s.hits:
			t.position -= flat * 0.15
		if inside and p.cooldown == 0 and p.hits_left > 0:
			p.hits_left -= 1
			p.cooldown = PROJECTILE_HIT_EVERY
			_apply_special(p.owner, s, p.direction, _is_guarding(t, p.position - p.direction * 3.0), p.guard_crush)
		p.done = p.hits_left == 0 or p.travelled >= s.reach or p.age > PROJECTILE_MAX_AGE
	projectiles = projectiles.filter(func(p: Projectile) -> bool: return not p.done)


func _starts_cinematic(a: Dictionary) -> bool:
	var s: SpecialData = a["special"]
	return s != null and s.cinematic > 0 and not a["guarded"]


## 双方奥义同帧命中：都弹开，都不掉血。
func _clash() -> void:
	for i in 2:
		_launch(fighters[i], -fighters[i].forward() * 8.0 + Vector3(0, 4.0, 0))
	_set_hitstop(HITSTOP_ULTIMATE)
	_events.append({"type": "clash", "attacker": 0})


func _start_cinematic(i: int, s: SpecialData) -> void:
	var f := fighters[i]
	var t := fighters[1 - i]
	var percent := 100 if f.combo_hits == 0 else ULTIMATE_COMBO_PERCENT
	projectiles.clear()
	_volleys.clear()
	for each in fighters:
		each.set_action(&"cinematic")
		each.velocity = Vector3.ZERO
		each.position.y = 0.0
		each.delayed_damage = 0
		each.hitstop = HITSTOP_ULTIMATE
	t.face(f.position)
	f.cinematic_timer = s.cinematic
	f.cinematic_damage = s.damage * percent / 100
	_events.append({"type": "cinematic", "attacker": i, "name": s.name, "frames": s.cinematic})


## 由出招方推进；结束后等双方都推进完再结算。
func _cinematic(i: int) -> void:
	var f := fighters[i]
	if f.cinematic_timer == 0:
		return
	f.cinematic_timer -= 1
	if f.cinematic_timer == 0:
		_cinematic_ended = i


func _end_cinematic(i: int) -> void:
	var f := fighters[i]
	var t := fighters[1 - i]
	t.hp = maxi(t.hp - f.cinematic_damage, 0)
	# 奥义单独结算，不占连招的 250 上限
	f.combo_hits += 1
	_launch(t, f.forward() * 10.0 + Vector3(0, 4.0, 0))
	_burn(i)
	_to_neutral(f)
	_set_hitstop(HITSTOP_HEAVY)
	_events.append({"type": "cinematic_end", "attacker": i, "damage": f.cinematic_damage})


func _end_awaken(i: int) -> void:
	fighters[i].awaken_timer = 0
	fighters[i].awaken_spent = false
	if fighters[i].data.awaken.clear_chakra:
		fighters[i].chakra = 0
	_events.append({"type": "awaken_end", "attacker": i})


# ---- 替身 ----

func _try_substitute(i: int) -> void:
	var f := fighters[i]
	var o := fighters[1 - i]
	if f.subs <= 0 or f.hp <= 0 or f.since_hit > SUB_WINDOW or not f.action in [&"hit", &"rooted", &"launched"]:
		return
	f.subs -= 1
	f.since_sub = 0
	f.since_hit = 9999
	f.hitstop = 0
	f.delayed_damage = 0
	f.velocity = Vector3.ZERO
	# 当帧稍后的 _step 会减掉 1，补上才有完整的 20 个判定帧
	f.invuln = SUB_INVULN + 1
	_place_behind(f, o, SUB_DISTANCE)
	_to_neutral(f)
	o.chain_locked = true
	_buffers[i].clear()
	_events.append({"type": "substitute", "attacker": i})


# ---- 位置与资源 ----

func _place_behind(f: FighterState, o: FighterState, distance: float) -> void:
	var base := Vector3(o.position.x, 0, o.position.z)
	f.position = base - o.forward() * distance
	_clamp(f)
	# 对手背靠墙时身后没有空间，改到侧面靠场内的一边
	var gap := f.position - base
	if gap.length() < 1.0:
		var side := Vector3(o.forward().z, 0, -o.forward().x)
		if side.dot(base) > 0.0:
			side = -side
		f.position = base + side * distance
		_clamp(f)
	_previous[fighters.find(f)] = f.position
	f.face(o.position)


func _fall(f: FighterState, gravity: float) -> void:
	f.velocity.y -= gravity * TICK
	f.position += f.velocity * TICK
	if f.position.y <= 0.0:
		f.position.y = 0.0


func _separate() -> void:
	var a := fighters[0]
	var b := fighters[1]
	if a.action == &"down" or b.action == &"down" or absf(a.position.y - b.position.y) > 1.6:
		return
	var d := Vector3(b.position.x - a.position.x, 0, b.position.z - a.position.z)
	var overlap := BODY_RADIUS * 2.0 - d.length()
	if overlap <= 0.0:
		return
	var n := d.normalized() if d.length() > 0.001 else a.forward()
	a.position -= n * overlap * 0.5
	b.position += n * overlap * 0.5


## 角色中心能站到的最近位置。
func _inside(point: Vector3) -> Vector3:
	var limit := ARENA_HALF - BODY_RADIUS
	return Vector3(clampf(point.x, -limit, limit), point.y, clampf(point.z, -limit, limit))


func _clamp(f: FighterState) -> void:
	var limit := ARENA_HALF - BODY_RADIUS
	for axis: int in [0, 2]:
		if absf(f.position[axis]) > limit:
			f.position[axis] = clampf(f.position[axis], -limit, limit)
			f.velocity[axis] = 0.0


func _tick_resources(i: int, input: InputFrame) -> void:
	var f := fighters[i]
	if f.action == &"cinematic" or f.hp <= 0:
		return
	if f.awaken_timer > 0 and f.action != &"awaken":
		f.awaken_timer -= 1
		if f.awaken_timer == 0:
			_end_awaken(i)
	# 觉醒奥义只要放出来，无论打没打中，收招后觉醒结束
	if f.awaken_spent and f.action != &"special":
		_end_awaken(i)
	if _result == -1:
		var source := fighters[1 - i].data
		if f.burn_timer > 0:
			f.burn_timer -= 1
			_tick_damage(f, source.awaken.burn, f.burn_timer)
		if f.poison_timer > 0:
			f.poison_timer -= 1
			_tick_damage(f, source.poison, f.poison_timer)
	f.since_sub += 1
	if f.subs < FighterState.MAX_SUBS and f.since_sub > SUB_REGEN_DELAY and (f.since_sub - SUB_REGEN_DELAY) % SUB_REGEN_EVERY == 0:
		f.subs += 1
	if input.guard or f.action in [&"guard", &"guard_stun", &"guard_broken"]:
		f.since_guard = 0
	else:
		f.since_guard += 1
		if not f.guard_crushed and f.since_guard > GUARD_REGEN_DELAY and f.since_guard % 3 == 0:
			f.guard = mini(f.guard + 1, FighterState.MAX_GUARD)


## 用施加者的配置，觉醒结束后仍继续结算。持续伤害不能结束对局。
func _tick_damage(f: FighterState, effect: FighterData.PeriodicDamage, remaining: int) -> void:
	if effect != null and (effect.duration - remaining) % effect.interval == 0:
		f.hp = maxi(f.hp - effect.damage, 1)


func _to_neutral(f: FighterState) -> void:
	f.stun = 0
	f.combo_over = false
	# 破防后恢复行动时回满，期间被追打也一样
	if f.guard_crushed:
		f.guard_crushed = false
		f.guard = FighterState.MAX_GUARD
	if f.airborne():
		f.air_jumps = 0
		f.velocity = Vector3.ZERO
		f.set_action(&"jump")
	else:
		f.velocity = Vector3.ZERO
		f.set_action(&"idle")


func _keep_action(f: FighterState, name: StringName) -> void:
	if f.action != name:
		f.set_action(name)


## 把「右、朝对手」坐标系的摇杆方向换成世界方向。
func _world_dir(i: int, move: Vector2) -> Vector3:
	var fwd := fighters[i].forward()
	var right := Vector3(-fwd.z, 0, fwd.x)
	return (right * move.x + fwd * move.y).limit_length(1.0)
