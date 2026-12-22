extends MatchSuite


func test_combo_1_connects() -> void:
	var m := _match()
	var hits := _hits(_mash(m, 130))
	eq(hits.size(), 5, "击数")
	eq(1000 - m.fighters[1].hp, 179, "总伤害")


func test_every_combo_connects_under_cap() -> void:
	var cases := [
		[X, T, 3, [], Vector2(0, 1), "combo_2", 6], [X, T, 2, ["jump"], Vector2(0, 1), "combo_3", 5],
		[T, X, 2, [], Vector2(0, -1), "combo_2", 4], [T, X, 3, ["jump"], Vector2(0, 1), "combo_3", 5],
	]
	for c: Array in cases:
		var m := _match(c[0], c[1])
		var max_combo := 0
		var hits := 0
		var used := ""
		for t in 220:
			var f := m.fighters[0]
			var branching: bool = f.action == &"attack" and f.hit_index + 1 >= int(c[2])
			var last: bool = f.action == &"attack" and f.move_id != "combo_1" and f.hit_index + 1 >= (f.data.moves[f.move_id] as Array).size()
			if last:
				used = f.move_id
			var held: Array = (c[3] as Array).duplicate() if branching else []
			if t % 4 < 2 and used == "":
				held.append("attack")
			hits += _hits(m.tick([_in(held, c[4] if branching else Vector2.ZERO), _in()])).size()
			max_combo = maxi(max_combo, f.combo_hits)
		var label := "%s %s" % [c[0], c[5]]
		eq(used, c[5], label)
		eq(hits, c[6], label + " 击数")
		eq(max_combo, c[6], label + " 连续")
		ok(m.fighters[1].hp >= 750, label + " 不超过 250")


func test_damage_cap() -> void:
	var m := _match()
	m.fighters[0].combo_damage = 240
	m.fighters[0].combo_hits = 1
	m.fighters[1].set_action(&"hit")
	m.fighters[1].stun = 60
	_mash(m, 20)
	eq(m.fighters[1].hp, 990)


func test_no_infinite_first_hit_loop() -> void:
	var m := _match()
	var worst := 0
	for t in 600:
		var f := m.fighters[0]
		m.tick([_in(["attack"] if f.action == &"idle" and t % 2 == 0 else []), _in(["guard"] if m.fighters[1].action != &"hit" else [])])
		worst = maxi(worst, f.combo_hits)
	ok(worst <= 1, "只用第一击不能无限连，实际 %d" % worst)


func test_hitstop() -> void:
	var m := _match()
	var seen := {}
	for t in 130:
		for e in m.tick([_in(["attack"] if t % 4 < 2 else []), _in()]):
			if e["type"] == "hit":
				seen[e["heavy"]] = [m.fighters[0].hitstop, m.fighters[1].hitstop]
	eq(seen[false], [4, 4])
	eq(seen[true], [8, 8])


func test_trade() -> void:
	var m := _match(X, X)
	for t in 13:
		m.tick([_in(["attack"]), _in(["attack"])])
	eq(m.fighters[0].hp, 970)
	eq(m.fighters[1].hp, 970)


func test_double_ko() -> void:
	var m := _match(X, X)
	m.fighters[0].hp = 10
	m.fighters[1].hp = 10
	eq(m.winner(), -1)
	for t in 300:
		m.tick([_in(["attack"]), _in(["attack"])])
	eq(m.winner(), 2)
	eq(m.fighters[0].action, &"ko")


func test_wall_stops_without_damage() -> void:
	var m := _match()
	m.fighters[0].position.z = -12.5
	m.fighters[1].position.z = -14.0
	_mash(m, 130)
	eq(m.fighters[1].hp, 821)
	for t in 60:
		m.tick([_in(), _in()])
		ok(absf(m.fighters[1].position.z) <= 15.0, "在场内")
	eq(m.fighters[1].hp, 821)


func test_mashing_never_drops() -> void:
	# 任意按键节奏（每 2 到 12 帧按一次）都能打满 5 击
	for period in range(2, 13):
		var m := _match()
		var best := 0
		for t in 150:
			m.tick([_in(["attack"] if t % period == 0 else []), _in()])
			best = maxi(best, m.fighters[0].combo_hits)
		eq(best, 5, "每 %d 帧按一次" % period)


func test_deterministic() -> void:
	var ends: Array = []
	for run in 2:
		var m := _match(X, T, 8.0)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for t in 3000:
			var frames: Array[InputFrame] = []
			for i in 2:
				var f := _in([], Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)))
				for k: String in ["attack", "jump", "chakra", "guard", "substitute", "item", "awaken"]:
					f.set(k, rng.randf() < 0.2)
				frames.append(f)
			m.tick(frames)
			for f in m.fighters:
				if absf(f.position.x) > 15 or absf(f.position.z) > 15 or f.position.y < 0 or f.hp < 0:
					errors.append("第 %d 帧状态越界" % t)
		ends.append([m.fighters[0].position, m.fighters[1].position, m.fighters[0].hp, m.fighters[1].hp])
	eq(ends[0], ends[1])
