extends MatchSuite


func _hit_once(m: MatchSim) -> void:
	for t in 60:
		if not _hits(m.tick([_in(["attack"] if t == 0 else []), _in()])).is_empty():
			return
	errors.append("没有命中")


func test_dash_cost() -> void:
	var m := _match(X, T, 10.0)
	m.tick([_in(["chakra"]), _in()])
	m.tick([_in(["jump"]), _in()])
	eq(m.fighters[0].action, &"dash")
	eq(m.fighters[0].chakra, 90)
	for t in 40:
		m.tick([_in(), _in()])
	near(m.fighters[0].position.distance_to(m.fighters[1].position), 1.3, 0.05, "停在对手身前")


func test_dash_needs_chakra() -> void:
	var m := _match(X, T, 10.0)
	m.fighters[0].chakra = 5
	m.tick([_in(["chakra"]), _in()])
	m.tick([_in(["jump"]), _in()])
	eq(m.fighters[0].action, &"idle")
	eq(m.fighters[0].chakra, 5)


func test_guard_blocks() -> void:
	var m := _match()
	for t in 20:
		m.tick([_in(["attack"] if t == 1 else []), _in(["guard"])])
	eq(m.fighters[1].hp, 1000)
	eq(m.fighters[1].guard, 70)


func test_guard_break() -> void:
	var m := _match()
	m.fighters[1].guard = 20
	var broke := -1
	var stunned := 0
	for t in 120:
		var before := m.fighters[1].hitstop
		for e in m.tick([_in(["attack"] if t == 1 else []), _in(["guard"])]):
			if e["type"] == "guard_break":
				broke = t
		if broke >= 0 and t > broke and before == 0 and m.fighters[1].stun > 0:
			stunned += 1
		if broke >= 0 and m.fighters[1].action != &"guard_broken":
			break
	eq(stunned, 59, "硬直第 60 帧恢复")
	eq(m.fighters[1].guard, 100)


func test_substitute_behind() -> void:
	for delay: int in [1, 8, 9]:
		var m := _match()
		_hit_once(m)
		for t in delay - 1:
			m.tick([_in(), _in()])
		var o := m.fighters[0]
		m.tick([_in(), _in(["substitute"])])
		var f := m.fighters[1]
		if delay == 9:
			eq(f.subs, 4, "第 9 帧无效")
			continue
		eq(f.subs, 3, "第 %d 帧" % delay)
		var offset := f.position - o.position
		near(offset.length(), 1.5, 0.02, "距离")
		ok(offset.normalized().dot(o.forward()) < -0.99, "在身后")


func test_substitute_punishes_mashing() -> void:
	var m := _match()
	_hit_once(m)
	m.tick([_in(), _in(["substitute"])])
	var hp := m.fighters[1].hp
	for t in 60:
		m.tick([_in(["attack"] if t % 4 < 2 else []), _in(["attack"] if t % 4 < 2 else [])])
	eq(m.fighters[1].hp, hp, "替身方不再挨打")
	ok(m.fighters[0].hp < 1000, "替身后能反打")


func test_substitute_recovery() -> void:
	var m := _match(X, T, 8.0)
	m.fighters[1].subs = 3
	m.fighters[1].since_sub = 0
	for t in 840:
		m.tick([_in(), _in()])
	eq(m.fighters[1].subs, 3)
	for t in 59:
		m.tick([_in(), _in()])
	eq(m.fighters[1].subs, 3)
	m.tick([_in(), _in()])
	eq(m.fighters[1].subs, 4)


func test_substitute_at_wall() -> void:
	for corner: float in [0.0, 14.6]:
		var m := _match()
		m.fighters[0].position = Vector3(corner, 0, 14.6)
		m.fighters[1].position = Vector3(corner, 0, 13.1)
		_hit_once(m)
		m.tick([_in(), _in(["substitute"])])
		var f := m.fighters[1]
		eq(f.subs, 3)
		ok(absf(f.position.z) <= 15.0 and absf(f.position.x) <= 15.0, "落点在场内")
		ok(f.position.distance_to(m.fighters[0].position) >= 0.8, "不与对手重叠")


func test_throw_beats_guard() -> void:
	var m := _match()
	for t in 20:
		m.tick([_in(["guard", "attack"] if t == 1 else []), _in(["guard"])])
	eq(m.fighters[1].hp, 920)


func test_charge() -> void:
	var m := _match(X, T, 8.0)
	m.fighters[0].chakra = 0
	for t in 80:
		m.tick([_in(["chakra"]), _in()])
	near(m.fighters[0].chakra, 40, 2, "约 40 每秒")


func test_double_jump_lands() -> void:
	var m := _match(X, T, 8.0)
	var top := 0.0
	for t in 120:
		m.tick([_in(["jump"] if t in [0, 15, 30] else []), _in()])
		top = maxf(top, m.fighters[0].position.y)
	ok(top > 2.0, "二段跳高度 %f" % top)
	eq(m.fighters[0].position.y, 0.0)
	eq(m.fighters[0].action, &"idle")


func test_throw_against_wall() -> void:
	var limit := MatchSim.ARENA_HALF - MatchSim.BODY_RADIUS
	for side in 2:
		var m := _match(T, X) if side == 0 else _match(X, T)
		var f := m.fighters[side]
		var foe := m.fighters[1 - side]
		f.position = Vector3(limit, 0, 0)
		foe.position = Vector3(limit - 1.0, 0, 1.2)
		f.face(foe.position)
		foe.face(f.position)
		var landed := false
		for t in 71:
			var mine := _in(["guard", "attack"]) if t == 0 else _in()
			# 萧炎沿墙的方向走 11 帧，贴到墙上再被投
			var away := Vector3.RIGHT
			var move := Vector2(away.dot(foe.forward().cross(Vector3.UP)), away.dot(foe.forward()))
			var theirs := _in([], move) if t < 11 else _in()
			var inputs: Array[InputFrame] = [mine, theirs]
			if side == 1:
				inputs = [theirs, mine]
			for e in m.tick(inputs):
				landed = landed or e["type"] == "throw"
			if t == 13:
				eq(foe.velocity.x, 0.0, "贴墙时朝墙内外的速度都清零")
		ok(landed, "投技要命中")
		near(foe.position.x, limit, 0.001, "被投后仍沿着墙")
