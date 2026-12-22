extends MatchSuite
## 战斗核心审查（issue 5 到 19）的回归测试。


## 按 script 出招：{帧号: [按键, 方向]}，帧号从 1 开始。
func _play(m: MatchSim, ticks: int, mine: Dictionary, foe: Dictionary = {}, foe_held: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in range(1, ticks + 1):
		var a: Array = mine.get(t, [[], Vector2.ZERO])
		var b: Array = foe.get(t, [foe_held, Vector2.ZERO])
		for e in m.tick([_in(a[0], a[1]), _in(b[0], b[1])]):
			e["t"] = t
			out.append(e)
	return out


func _key(keys: Array, dir := Vector2.ZERO) -> Array:
	return [keys, dir]


func _ultimate(from: int) -> Dictionary:
	return {from: _key(["chakra"]), from + 2: _key(["chakra"]), from + 4: _key(["attack"])}


func _of(events: Array[Dictionary], type: String) -> Array:
	return events.filter(func(e: Dictionary) -> bool: return e["type"] == type)


func _awakened(distance: float) -> MatchSim:
	var m := _match(X, T, distance)
	m.fighters[0].hp = 399
	_play(m, 50, {1: _key(["awaken"])})
	return m


# ---- issue 5 ----

func test_cap_ends_wall_juggle() -> void:
	var m := _match()
	m.fighters[0].position = Vector3(0, 0, 13.1)
	m.fighters[1].position = Vector3(0, 0, 14.6)
	m.fighters[1].subs = 0
	m.fighters[1].since_sub = 0
	var capped := false
	var recovered := false
	var after_cap := 0
	var top := 0.0
	for t in range(1, 1201):
		var keys: Array = []
		if t in [1, 20]:
			keys = ["attack"]
		elif t == 38:
			keys = ["jump", "attack"]
		elif t > 50 and m.fighters[0].action in [&"idle", &"jump"]:
			keys = ["attack"]
		var hits := _hits(m.tick([_in(keys), _in(["guard"] if t > 50 else [])]))
		if capped and not recovered:
			after_cap += hits.size()
		capped = capped or m.fighters[0].combo_damage >= 250
		if capped and m.fighters[1].action in [&"idle", &"guard"]:
			recovered = true
			break
		top = maxf(top, m.fighters[1].position.y)
	ok(capped, "连招打满 250")
	ok(recovered, "打满后能落地起身")
	eq(after_cap, 0, "打满后到起身前不再挨打")
	ok(top < 15.0, "没有越打越高，最高 %.1f 米" % top)


func test_hittable_again_after_cap() -> void:
	var m := _match()
	m.fighters[0].combo_damage = 240
	m.fighters[0].combo_hits = 1
	m.fighters[1].set_action(&"hit")
	m.fighters[1].stun = 60
	_play(m, 160, {1: _key(["attack"])})
	eq(m.fighters[1].hp, 990)
	eq(m.fighters[1].action, &"idle")
	m.fighters[1].position = m.fighters[0].position + m.fighters[0].forward() * 1.5
	_play(m, 20, {1: _key(["attack"])})
	eq(m.fighters[1].hp, 960, "起身后新的一套从头算")


func test_cap_by_delayed_hit_ends_combo() -> void:
	var m := _match()
	m.fighters[0].position = Vector3(0, 0, 13.1)
	m.fighters[1].position = Vector3(0, 0, 14.6)
	m.fighters[0].hp = 399
	_play(m, 50, {1: _key(["awaken"])})
	var mine := {51: _key(["attack"], Vector2(0, 1)), 66: _key(["attack"], Vector2(0, 1))}
	for t: int in [1, 18, 34, 103, 120]:
		mine[t] = _key(["attack"])
	var hits := _hits(_play(m, 160, mine))
	eq(hits.size(), 7)
	eq(m.fighters[0].combo_damage, 250)
	eq(m.fighters[1].combo_over, true, "连招已结束")
	eq(hits[-1]["t"], 127, "暗劲打满后不再命中")


func test_cap_by_throw_ends_combo() -> void:
	var m := _match()
	m.fighters[0].combo_damage = 240
	m.fighters[0].combo_hits = 5
	m.fighters[1].set_action(&"guard_broken")
	m.fighters[1].stun = 60
	var events := _play(m, 14, {1: _key(["guard", "attack"])})
	eq(_of(events, "throw").size(), 1)
	eq(m.fighters[1].combo_over, true)


# ---- issue 6 ----

func test_followup_after_ultimate_never_heals() -> void:
	var m := _match()
	m.fighters[0].position = Vector3(0, 0, 13.1)
	m.fighters[1].position = Vector3(0, 0, 14.6)
	m.fighters[0].hp = 399
	_play(m, 50, {1: _key(["awaken"])})
	var ended := false
	var followed := false
	var script := _ultimate(1)
	for t in range(1, 400):
		var keys: Array = script.get(t, _key([]))[0]
		if ended and not followed and m.fighters[0].hitstop == 0:
			keys = ["attack"]
			followed = true
		for e in m.tick([_in(keys), _in()]):
			ended = ended or e["type"] == "cinematic_end"
			if e["type"] == "hit":
				ok(e["damage"] > 0, "追击伤害应为正数，实际 %d" % e["damage"])
	ok(ended and followed, "放出奥义并追击")
	ok(m.fighters[1].hp < 740, "追击扣血，实际剩 %d" % m.fighters[1].hp)


# ---- issue 7 ----

func test_held_guard_blocks_whole_string() -> void:
	var m := _match(T, X)
	_play(m, 40, {1: _key(["attack"]), 17: _key(["attack"])}, {}, ["guard"])
	eq(m.fighters[1].hp, 1000)
	eq(m.fighters[1].guard, 56)


func test_held_guard_on_wakeup() -> void:
	var m := _match()
	m.fighters[1].set_action(&"getup")
	for t in 20:
		m.tick([_in(), _in(["guard"])])
	eq(m.fighters[1].action, &"guard", "起身第一帧就在防御")


# ---- issue 8 ----

func test_guard_refills_when_break_is_punished() -> void:
	var m := _match()
	m.fighters[1].guard = 20
	var events := _play(m, 110, {1: _key(["attack"]), 20: _key(["attack"])}, {}, ["guard"])
	eq(_of(events, "guard_break").size(), 1)
	eq(_hits(events).size(), 1, "破防后追击命中")
	eq(m.fighters[1].guard, 100)


func test_guard_refills_after_long_punish_without_guarding() -> void:
	var m := _match()
	m.fighters[0].position = Vector3(0, 0, 13.1)
	m.fighters[1].position = Vector3(0, 0, 14.6)
	m.fighters[1].guard = 20
	var foe := {}
	for t in range(1, 13):
		foe[t] = _key(["guard"])
	var mine := {}
	for t: int in [1, 20, 38, 58, 80]:
		mine[t] = _key(["attack"])
	_play(m, 190, mine, foe)
	eq(m.fighters[1].action, &"getup")
	eq(m.fighters[1].guard, 0, "恢复行动前不会先涨一截")
	_play(m, 8, {})
	eq(m.fighters[1].action, &"idle")
	eq(m.fighters[1].guard, 100)


# ---- issue 9 ----

func test_result_is_final() -> void:
	var m := _match(X, X, 6.0)
	m.fighters[0].hp = 20
	m.fighters[1].hp = 20
	_play(m, 50, {1: _key(["item"])}, {5: _key(["item"])})
	eq(m.winner(), 0)
	eq(m.fighters[0].hp, 20, "判胜后不再挨打")


func test_melee_after_ko_does_not_trade() -> void:
	var m := _match(X, X)
	m.fighters[0].hp = 10
	m.fighters[1].hp = 10
	_play(m, 60, {1: _key(["attack"])}, {3: _key(["attack"])})
	eq(m.winner(), 0)
	eq(m.fighters[0].hp, 10)


func test_burn_stops_after_ko() -> void:
	var m := _match(X, T, 8.0)
	m.fighters[0].burn_timer = 100
	m.fighters[1].hp = 0
	_play(m, 1, {})
	eq(m.winner(), 0)
	var hp := m.fighters[0].hp
	_play(m, 200, {})
	eq(m.fighters[0].hp, hp)


func test_no_new_projectile_after_ko() -> void:
	var m := _match(X, T, 8.0)
	_play(m, 5, {1: _key(["item"])})
	eq(m.fighters[0].action, &"special")
	m.fighters[1].hp = 0
	for t in 60:
		m.tick([_in(), _in()])
		if not m.projectiles.is_empty():
			ok(false, "判胜后第 %d 帧出现飞行物" % (t + 1))
			return
	eq(m.projectiles.size(), 0)


# ---- issue 10 ----

func test_ultimate_beats_normal_on_same_frame() -> void:
	for caster in 2:
		var m := _match(X, X)
		var ult := _ultimate(1)
		var normal := {15: _key(["attack"])}
		var events := _play(m, 220, ult if caster == 0 else normal, normal if caster == 0 else ult)
		eq(_of(events, "cinematic").map(func(e: Dictionary) -> int: return e["t"]), [26], "奥义方 %d" % caster)
		eq(m.fighters[caster].hp, 1000, "奥义方 %d 不受伤" % caster)
		eq(m.fighters[1 - caster].hp, 760, "奥义方 %d" % caster)


# ---- issue 21 ----

func test_ultimate_end_ignores_player_number() -> void:
	var stops: Array = []
	var ups: Array = []
	for caster in 2:
		var m := _match(X, X)
		var ult := _ultimate(1)
		var up := 0
		for t in range(1, 400):
			var mine := _in((ult.get(t, _key([])) as Array)[0])
			var frames: Array[InputFrame] = [mine, _in()]
			if caster == 1:
				frames.reverse()
			var events := m.tick(frames)
			if not _of(events, "cinematic_end").is_empty():
				stops.append([m.fighters[caster].hitstop, m.fighters[1 - caster].hitstop])
			if up == 0 and not stops.is_empty() and stops.size() == caster + 1 and m.fighters[1 - caster].action == &"idle":
				up = t
		ups.append(up)
	eq(stops, [[8, 8], [8, 8]], "演出结束双方同时停 8 帧")
	ok(ups[0] > 0, "能起身")
	eq(ups[0], ups[1], "起身时间相同")


# ---- issue 11 ----

func test_blink_cancel_keeps_combo() -> void:
	var m := _match()
	var mine := {1: _key(["attack"]), 13: _key(["chakra"]), 15: _key(["attack"], Vector2(1, 0)), 33: _key(["attack"])}
	var events := _play(m, 45, mine, {}, [])
	eq(_of(events, "blink").size(), 1, "三千雷动确实发动")
	eq(_hits(events).size(), 2)
	eq(m.fighters[0].combo_hits, 2, "绕背后仍是同一套")
	m = _match()
	var guard := {}
	for t in range(13, 46):
		guard[t] = _key(["guard"])
	events = _play(m, 45, mine, guard)
	eq(_of(events, "guard").size(), 0, "对手按住防御也挡不住")
	eq(m.fighters[0].combo_hits, 2)


## 收招后第 18 帧命中仍接得上，再晚一帧就断；与玩家编号无关。
func test_blink_cancel_window_ignores_player_number() -> void:
	for caster in 2:
		for press: int in [39, 40]:
			var m := _match(X, T) if caster == 0 else _match(T, X)
			var mine := {1: _key(["attack"]), 13: _key(["chakra"]), 15: _key(["attack"], Vector2(1, 0)), press: _key(["attack"])}
			var guard := {}
			for t in range(13, 56):
				guard[t] = _key(["guard"])
			var events := _play(m, 55, mine if caster == 0 else guard, guard if caster == 0 else mine)
			var label := "玩家 %d 第 %d 帧按攻击" % [caster, press]
			eq(_hits(events).size(), 2 if press == 39 else 1, label)
			eq(_of(events, "guard").size(), 0 if press == 39 else 1, label)


# ---- issue 12 ----

func test_chakra_per_hit() -> void:
	var m := _match()
	m.fighters[0].chakra = 50
	_play(m, 30, {1: _key(["guard", "attack"])})
	eq(m.fighters[0].chakra, 53, "投技")
	m = _match()
	m.fighters[0].chakra = 50
	_play(m, 40, {1: _key(["item"])})
	eq(m.fighters[0].chakra, 53, "异火弹")
	m = _match()
	m.fighters[0].chakra = 50
	_play(m, 60, {1: _key(["chakra"]), 3: _key(["attack"])})
	eq(m.fighters[0].chakra, 20, "耗灵力的技能不回")


func test_chakra_from_delayed_hit() -> void:
	var m := _match()
	m.fighters[0].chakra = 50
	var hits := _hits(_mash(m, 200, 3, [], Vector2(0, 1)))
	eq(hits.size(), 6)
	eq(m.fighters[0].chakra, 68, "暗劲也算一击")


# ---- issue 13 ----

func test_blocked_projectile_only_stops_defender() -> void:
	var m := _match()
	for t in range(1, 40):
		for e in m.tick([_in(["item"] if t == 1 else []), _in(["guard"])]):
			if e["type"] == "guard":
				eq([m.fighters[0].hitstop, m.fighters[1].hitstop], [0, 4])
	eq(m.fighters[1].guard, 80)


# ---- issue 14 ----

func test_awaken_ultimate_once_even_if_missed() -> void:
	for held: Array in [[], ["guard"]]:
		var m := _awakened(8.0 if held.is_empty() else 1.5)
		var events := _play(m, 90, _ultimate(1), {}, held)
		eq(_of(events, "awaken_end").size(), 1, "放完就结束 %s" % [held])
		eq(m.fighters[0].awakened(), false)
		eq(m.fighters[0].chakra, 0)


func test_awaken_ultimate_interrupted_in_startup_keeps_awaken() -> void:
	var m := _awakened(1.5)
	var events := _play(m, 30, _ultimate(8), {14: _key(["attack"])})
	eq(_of(events, "special").size(), 1, "奥义已起手")
	eq(m.fighters[0].chakra, 50, "灵力已花掉")
	eq(_hits(events).size(), 1, "前摇中被打断")
	eq(m.fighters[0].awakened(), true, "没放出来不算用掉")


# ---- issue 15 ----

func test_substitute_invulnerable_20_frames() -> void:
	for probe: int in [20, 21]:
		var m := _match()
		_play(m, 12, {1: _key(["attack"])})
		eq(m.fighters[1].hp, 970)
		for n in range(1, probe + 1):
			if n == probe:
				var p := Projectile.new()
				p.owner = 0
				p.special = m.fighters[0].data.specials["item"]
				p.position = m.fighters[1].position
				p.direction = Vector3.BACK
				p.hits_left = 1
				m.projectiles.append(p)
			m.tick([_in(), _in(["substitute"] if n == 1 else [])])
		eq(m.fighters[1].hp, 970 if probe == 20 else 950, "第 %d 帧" % probe)


# ---- issue 16 ----

func test_air_attack_stays_on_combo_1() -> void:
	var up := {1: _key(["jump"]), 3: _key(["attack"]), 22: _key(["attack"]), 40: _key(["jump", "attack"])}
	var forward := {1: _key(["jump"]), 3: _key(["attack"]), 22: _key(["attack"]), 40: _key(["attack"]), 60: _key(["attack"], Vector2(0, 1))}
	for c: Array in [[up, 41], [forward, 61]]:
		var m := _match(X, X)
		_play(m, c[1], c[0], {1: _key(["jump"])})
		ok(m.fighters[0].airborne(), "还在空中")
		eq(m.fighters[0].action, &"attack")
		eq(m.fighters[0].move_id, "combo_1")


# ---- issue 17 ----

func test_delayed_hit_stays_in_combo() -> void:
	var m := _match()
	var fifth_stun := 0
	var n := 0
	for t in 200:
		var branching: bool = m.fighters[0].action == &"attack" and m.fighters[0].hit_index >= 2
		var keys: Array = ["attack"] if t % 4 < 2 and m.fighters[0].hit_index < 4 else []
		for e in m.tick([_in(keys, Vector2(0, 1) if branching else Vector2.ZERO), _in()]):
			if e["type"] == "hit":
				n += 1
				if n == 5:
					fifth_stun = m.fighters[1].stun
					eq(e["heavy"], false, "第五击是轻击")
				if n == 6:
					eq(e["heavy"], true, "暗劲是重击")
					eq(m.fighters[0].combo_hits, 6)
	eq(n, 6)
	eq(fifth_stun, 50, "硬直撑到暗劲炸开后 5 帧")


# ---- issue 19 ----

func test_bad_moves_and_branches_rejected() -> void:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(X))
	ok(FighterData.from_dict(good, "测试") != null, "原数据可用")
	for moves: Dictionary in [{}, {"combo_1": []}, {"combo_1": good["moves"]["combo_1"], "combo_2": []}]:
		eq(FighterData.from_dict({"id": "x", "moves": moves}, "测试"), null, "空连招")
	for branch: Dictionary in [{"move": "combo_2"}, {"move": "combo_2", "command": "attack_up"}, {"move": "combo_2", "at": 2}]:
		var d := good.duplicate(true)
		d["branches"] = [branch]
		eq(FighterData.from_dict(d, "测试"), null, "分支缺字段")
