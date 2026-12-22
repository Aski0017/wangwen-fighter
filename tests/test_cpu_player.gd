extends MatchSuite

const MATCH_LIMIT := 60 * 180


func _keys(input: InputFrame) -> Array:
	return [input.move, input.attack, input.jump, input.item, input.chakra,
			input.guard, input.substitute, input.awaken]


func test_same_seed_same_inputs() -> void:
	var a := _match(X, T, MatchSim.START_DISTANCE)
	var b := _match(X, T, MatchSim.START_DISTANCE)
	var first: Array[CpuPlayer] = [CpuPlayer.new(0, 1, 51), CpuPlayer.new(1, 2, 83)]
	var replay: Array[CpuPlayer] = [CpuPlayer.new(0, 1, 51), CpuPlayer.new(1, 2, 83)]
	for t in MATCH_LIMIT:
		var left: Array[InputFrame] = [first[0].decide(a), first[1].decide(a)]
		var right: Array[InputFrame] = [replay[0].decide(b), replay[1].decide(b)]
		for i in 2:
			eq(_keys(left[i]), _keys(right[i]), "第 %d 帧 玩家 %d" % [t, i])
		eq(a.tick(left), b.tick(right), "第 %d 帧事件" % t)
		if a.winner() != -1:
			break
	ok(a.winner() != -1, "重放完整对局")
	eq(a.winner(), b.winner())


func test_reaction_delay() -> void:
	for level in 3:
		var a := _match()
		var b := _match()
		var first := CpuPlayer.new(0, level, 7)
		var second := CpuPlayer.new(0, level, 7)
		a.fighters[0].set_action(&"getup")
		b.fighters[0].set_action(&"getup")
		a.fighters[0].action_frame = MatchSim.GETUP_FRAMES - 12
		b.fighters[0].action_frame = MatchSim.GETUP_FRAMES - 12
		for t in 12:
			var input := first.decide(a)
			eq(_keys(input), _keys(_in()), "开局不抢跑")
			a.tick([input, _in()])
			b.tick([second.decide(b), _in(["guard"] if t == 11 else [])])
		# 起身时只有第二局的对手在防御。即使要改用投技，也得等至少 12 帧。
		var changed := false
		for t in 24:
			var left := first.decide(a)
			var right := second.decide(b)
			if _keys(left) != _keys(right):
				ok(t >= 12, "观察后第 %d 帧过早反应" % t)
				changed = true
				break
			a.tick([left, _in()])
			b.tick([right, _in(["guard"])])
		ok(changed, "对手防御时调整输入")


func test_combo_branches() -> void:
	for path: String in [X, T]:
		var finished := {}
		for n in 24:
			var m := _match(path, T)
			var cpu := CpuPlayer.new(0, 2, n)
			var f := m.fighters[0]
			f.chakra = 0
			for t in 160:
				m.tick([cpu.decide(m), _in()])
				if f.action != &"attack" or not f.hit_done:
					continue
				var length := (f.data.moves[f.move_id] as Array).size()
				if f.hit_index + 1 == length and f.combo_hits == length:
					finished[f.move_id] = true
					break
			if finished.size() == 3:
				break
		for combo: String in ["combo_1", "combo_2", "combo_3"]:
			ok(finished.has(combo), path + " 打完 " + combo)


func test_throw_against_guard() -> void:
	var m := _match()
	m.tick([_in(), _in(["guard"])])
	var cpu := CpuPlayer.new(0, 2, 1)
	for t in 60:
		for e: Dictionary in m.tick([cpu.decide(m), _in(["guard"])]):
			if e["type"] == "throw":
				eq(e["attacker"], 0)
				return
	ok(false, "近身投技破防")


func test_guard_and_substitute() -> void:
	var m := _match(X, T, 6.0)
	m.tick([_in(["chakra", "attack"]), _in()])
	var cpu := CpuPlayer.new(1, 2, 17)
	for t in 60:
		m.tick([_in(), cpu.decide(m)])
	ok(m.fighters[1].guard < FighterState.MAX_GUARD, "防住飞行技能")
	eq(m.fighters[1].hp, FighterState.MAX_HP)

	for n in 8:
		m = _match()
		cpu = CpuPlayer.new(1, 2, n)
		m.tick([_in(["attack"]), _in()])
		for t in 30:
			for e: Dictionary in m.tick([_in(), cpu.decide(m)]):
				if e["type"] == "substitute":
					eq(e["attacker"], 1)
					return
	ok(false, "预判近身普攻，在窗口内完成替身")


func test_movement_and_specials() -> void:
	var expected := ["move", "dash", "item", "skill_1", "skill_2", "ultimate", "cinematic"]
	for awaken: bool in [false, true]:
		var seen := {}
		for n in 64:
			var m := _match(X, T, 5.0)
			var cpu := CpuPlayer.new(0, 2, n)
			if awaken:
				m.fighters[0].hp = 1
			for t in 240:
				var events := m.tick([cpu.decide(m), _in()])
				var f := m.fighters[0]
				if f.awakened() != awaken:
					continue
				if f.action in [&"move", &"dash"]:
					seen[String(f.action)] = true
				for e: Dictionary in events:
					if e["type"] == "special":
						seen[String(e["slot"])] = true
					elif e["type"] == "cinematic":
						seen["cinematic"] = true
			if seen.has_all(expected):
				break
		for action: String in expected:
			ok(seen.has(action), "觉醒=%s，未打出 %s" % [awaken, action])


func test_level_2_vs_level_0() -> void:
	var wins := 0
	var ticks := 0
	for n in 20:
		# 每四局交换角色与站位，双方各用萧炎和唐三打十局。
		var hard := n % 2
		var a := X if n % 4 < 2 else T
		var b := T if n % 4 < 2 else X
		var m := MatchSim.new(FighterData.load_file(a), FighterData.load_file(b))
		var p0 := CpuPlayer.new(0, 2 if hard == 0 else 0, 2 * n)
		var p1 := CpuPlayer.new(1, 2 if hard == 1 else 0, 2 * n + 1)
		for t in MATCH_LIMIT:
			m.tick([p0.decide(m), p1.decide(m)])
			if m.winner() != -1:
				break
		ticks += m.frame
		ok(m.winner() != -1, "第 %d 局超时" % (n + 1))
		if m.winner() == hard:
			wins += 1
	print("CPU level 2 vs level 0: %d/20，平均 %.1f 秒" % [wins, ticks * MatchSim.TICK / 20])
	ok(wins >= 14, "level 2 只赢了 %d/20 局" % wins)
