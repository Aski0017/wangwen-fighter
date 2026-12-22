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
## 攻击方收招后仍领先这么多帧
const HIT_ADVANTAGE := 4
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
const DOWN_FRAMES := 30
const GETUP_FRAMES := 20

var fighters: Array[FighterState] = []
var frame := 0
var _buffers: Array[InputBuffer] = []
var _events: Array[Dictionary] = []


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
	var dead_0 := fighters[0].hp <= 0
	var dead_1 := fighters[1].hp <= 0
	if dead_0 and dead_1:
		return 2
	if dead_0:
		return 1
	return 0 if dead_1 else -1


func tick(inputs: Array[InputFrame]) -> Array[Dictionary]:
	_events = []
	frame += 1
	var over := winner() != -1
	var frames: Array[InputFrame] = []
	for i in 2:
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
	_resolve_hits()
	_tick_delayed()
	_separate()
	for i in 2:
		_clamp(fighters[i])
		_tick_resources(fighters[i], frames[i])
	for i in 2:
		if not _in_combo(fighters[1 - i]):
			fighters[i].combo_hits = 0
			fighters[i].combo_damage = 0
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
		&"throw":
			if f.action_frame >= THROW_STARTUP + THROW_ACTIVE + THROW_RECOVERY:
				_to_neutral(f)
		&"hit", &"guard_stun", &"guard_broken":
			f.position += f.velocity * TICK
			f.velocity *= 0.85
			f.stun -= 1
			if f.stun <= 0:
				if f.action == &"guard_broken":
					f.guard = FighterState.MAX_GUARD
				_to_neutral(f)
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
				_to_neutral(f)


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
		f.position += _world_dir(i, input.move) * WALK_SPEED * TICK
	else:
		_keep_action(f, &"idle")


func _start_command(i: int, input: InputFrame) -> bool:
	var f := fighters[i]
	match _buffers[i].consume():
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
	if f.action_frame <= hit.startup:
		_track(f, fighters[1 - i], hit.reach)
	var done := f.hit_index + 1
	if f.action_frame > hit.startup + hit.active and not f.chain_locked:
		var command := _buffers[i].peek()
		if command in [&"attack", &"attack_forward", &"attack_back", &"attack_up"]:
			var next := f.data.next_move(f.move_id, done, command)
			if done < (f.data.moves[next] as Array).size():
				_buffers[i].consume()
				_start_attack(i, next, done)
				return
	if f.action_frame >= hit.startup + hit.active + hit.recovery:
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
		attacks.append({"i": i, "throw": f.action == &"throw", "hit": f.current_hit(), "guarded": _is_guarding(fighters[1 - i], f)})
	for a in attacks:
		if a["throw"]:
			_apply_throw(a["i"])
		elif a["guarded"]:
			_apply_guard(a["i"], a["hit"])
		else:
			_apply_hit(a["i"], a["hit"])


func _connects(f: FighterState, target: FighterState) -> bool:
	if f.hit_done or f.phase() != "active" or f.hitstop > 0:
		return false
	if target.invuln > 0 or target.hp <= 0 or target.action in [&"down", &"getup", &"ko"]:
		return false
	var to := target.position - f.position
	var flat := Vector3(to.x, 0, to.z)
	if absf(to.y) > HIT_HEIGHT:
		return false
	if flat.length() > 0.9 and f.forward().dot(flat.normalized()) < HIT_ANGLE_COS:
		return false
	if f.action == &"throw":
		return flat.length() <= THROW_RANGE and not target.airborne() and target.action != &"hit"
	return flat.length() <= f.current_hit().reach + BODY_RADIUS


func _is_guarding(f: FighterState, attacker: FighterState) -> bool:
	if not f.action in [&"guard", &"guard_stun"]:
		return false
	var to := attacker.position - f.position
	return f.forward().dot(Vector3(to.x, 0, to.z).normalized()) > 0.0


func _apply_guard(i: int, hit: HitData) -> void:
	var f := fighters[i]
	var t := fighters[1 - i]
	_set_hitstop(HITSTOP_LIGHT)
	t.guard = maxi(t.guard - hit.damage, 0)
	t.velocity = f.forward() * 3.0
	if t.guard == 0:
		t.stun = GUARD_BREAK_STUN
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
	var dealt := _deal(i, hit.damage)
	f.chakra = mini(f.chakra + CHAKRA_PER_HIT, FighterState.MAX_CHAKRA)
	t.seeds = mini(t.seeds + hit.seeds, 3)
	t.since_hit = 0
	t.face(f.position)
	var was_air := t.airborne()
	t.stun = maxi(hit.active + hit.recovery + HIT_ADVANTAGE, hit.delayed_frames + 5 if hit.delayed_damage > 0 else 0)
	var effect := hit.effect
	if t.hp <= 0 or f.combo_damage >= COMBO_CAP:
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
				t.position = f.position + dir * 1.5
				t.position.y = y
			if was_air:
				_launch(t, dir * 0.5 + Vector3(0, 3.0, 0))
			else:
				t.velocity = dir * 2.0
				t.set_action(&"hit")
	if hit.delayed_damage > 0:
		t.delayed_damage = hit.delayed_damage
		t.delayed_timer = hit.delayed_frames
	_set_hitstop(HITSTOP_HEAVY if hit.heavy else HITSTOP_LIGHT)
	_events.append({"type": "hit", "attacker": i, "damage": dealt, "heavy": hit.heavy})


func _apply_throw(i: int) -> void:
	var t := fighters[1 - i]
	var dealt := _deal(i, THROW_DAMAGE)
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
	var dealt := mini(base * percent / 100, COMBO_CAP - f.combo_damage)
	f.combo_damage += dealt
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
		if t.hp <= 0 or not _in_combo(t):
			continue
		var dealt := _deal(1 - i, base)
		t.since_hit = 0
		_launch(t, fighters[1 - i].forward() * 10.0 + Vector3(0, 4.0, 0))
		_set_hitstop(HITSTOP_HEAVY)
		_events.append({"type": "hit", "attacker": 1 - i, "damage": dealt, "heavy": true})


func _set_hitstop(frames: int) -> void:
	for f in fighters:
		f.hitstop = maxi(f.hitstop, frames)


func _launch(t: FighterState, v: Vector3) -> void:
	t.velocity = v
	t.position.y = maxf(t.position.y, 0.05)
	t.set_action(&"launched")


func _in_combo(f: FighterState) -> bool:
	return f.action in [&"hit", &"launched", &"guard_broken"]


# ---- 替身 ----

func _try_substitute(i: int) -> void:
	var f := fighters[i]
	var o := fighters[1 - i]
	if f.subs <= 0 or f.hp <= 0 or f.since_hit > SUB_WINDOW or not f.action in [&"hit", &"launched"]:
		return
	f.subs -= 1
	f.since_sub = 0
	f.since_hit = 9999
	f.hitstop = 0
	f.delayed_damage = 0
	f.velocity = Vector3.ZERO
	f.invuln = SUB_INVULN
	f.position = Vector3(o.position.x, 0, o.position.z) - o.forward() * SUB_DISTANCE
	_clamp(f)
	# 对手背靠墙时身后没有空间，改到侧面靠场内的一边
	var gap := f.position - o.position
	if Vector2(gap.x, gap.z).length() < 1.0:
		var side := Vector3(o.forward().z, 0, -o.forward().x)
		if side.dot(o.position) > 0.0:
			side = -side
		f.position = Vector3(o.position.x, 0, o.position.z) + side * SUB_DISTANCE
		_clamp(f)
	f.face(o.position)
	_to_neutral(f)
	o.chain_locked = true
	_buffers[i].clear()
	_events.append({"type": "substitute", "attacker": i})


# ---- 位置与资源 ----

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


func _clamp(f: FighterState) -> void:
	var limit := ARENA_HALF - BODY_RADIUS
	for axis: int in [0, 2]:
		if absf(f.position[axis]) > limit:
			f.position[axis] = clampf(f.position[axis], -limit, limit)
			f.velocity[axis] = 0.0


func _tick_resources(f: FighterState, input: InputFrame) -> void:
	f.since_sub += 1
	if f.subs < FighterState.MAX_SUBS and f.since_sub > SUB_REGEN_DELAY and (f.since_sub - SUB_REGEN_DELAY) % SUB_REGEN_EVERY == 0:
		f.subs += 1
	if input.guard or f.action in [&"guard", &"guard_stun", &"guard_broken"]:
		f.since_guard = 0
	else:
		f.since_guard += 1
		if f.since_guard > GUARD_REGEN_DELAY and f.since_guard % 3 == 0:
			f.guard = mini(f.guard + 1, FighterState.MAX_GUARD)


func _to_neutral(f: FighterState) -> void:
	f.stun = 0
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
