extends MatchSuite


## 打出组合键：skill_1 / skill_2 / ultimate。hold 为之后继续按住攻击的帧数。
func _cast(m: MatchSim, command: String, hold := 0, foe: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for n in 2 if command == "ultimate" else 1:
		out.append_array(m.tick([_in(["chakra"]), _in(foe)]))
		out.append_array(m.tick([_in(), _in(foe)]))
	var dir := Vector2(1, 0) if command == "skill_2" else Vector2.ZERO
	for n in hold + 1:
		out.append_array(m.tick([_in(["attack"], dir), _in(foe)]))
	return out


func _run(m: MatchSim, ticks: int, foe: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in ticks:
		out.append_array(m.tick([_in(), _in(foe)]))
	return out


func _types(events: Array[Dictionary]) -> Array:
	return events.map(func(e: Dictionary) -> String: return e["type"])


func _awaken(m: MatchSim) -> void:
	m.fighters[0].hp = 399
	m.tick([_in(["awaken"]), _in()])
	_run(m, 50)


func test_skill_1_wave() -> void:
	var m := _match(X, T, 6.0)
	_cast(m, "skill_1")
	eq(m.fighters[0].chakra, 70)
	_run(m, 80)
	eq(m.fighters[1].hp, 910)
	var far := _match(X, T, 11.0)
	_cast(far, "skill_1")
	_run(far, 80)
	eq(far.fighters[1].hp, 1000, "射程外不命中")
	eq(far.projectiles.size(), 0, "飞完消失")


func test_skill_1_charge_crushes_guard() -> void:
	var m := _match(X, T, 6.0)
	_cast(m, "skill_1", 0, ["guard"])
	_run(m, 60, ["guard"])
	eq(m.fighters[1].guard, 10, "不蓄力只扣 90")
	m = _match(X, T, 6.0)
	var events := _cast(m, "skill_1", 60, ["guard"])
	events.append_array(_run(m, 30, ["guard"]))
	ok("guard_break" in _types(events), "蓄满破防")


func test_no_chakra_no_skill() -> void:
	var m := _match(X, T, 6.0)
	m.fighters[0].chakra = 29
	ok("no_chakra" in _types(_cast(m, "skill_1")), "提示灵力不足")
	eq(m.fighters[0].chakra, 29)
	ok(m.fighters[0].action != &"special", "不出招")


func test_blink_behind() -> void:
	var m := _match(X, T, 10.0)
	_cast(m, "skill_2")
	_run(m, 9)
	var f := m.fighters[0]
	var o := m.fighters[1]
	eq(f.chakra, 80)
	near(f.position.distance_to(o.position), 2.0, 0.05)
	ok(f.position.z < o.position.z, "到了对手背后")


func test_ultimate_cinematic() -> void:
	var m := _match()
	var events := _cast(m, "ultimate")
	events.append_array(_run(m, 60))
	ok("cinematic" in _types(events), "进入演出")
	eq(m.fighters[1].hp, 1000, "演出中不掉血")
	events = _run(m, 150)
	ok("cinematic_end" in _types(events), "演出结束")
	eq(m.fighters[1].hp, 760)
	eq(m.fighters[0].chakra, 50)


func test_ultimate_whiff_and_guard() -> void:
	var m := _match(X, T, 8.0)
	_cast(m, "ultimate")
	_run(m, 90)
	eq(m.fighters[1].hp, 1000)
	m = _match()
	_cast(m, "ultimate", 0, ["guard"])
	_run(m, 60, ["guard"])
	eq(m.fighters[1].hp, 1000)
	eq(m.fighters[1].guard, 50)


func test_ultimate_in_combo_is_65_percent() -> void:
	var m := _match()
	for t in 260:
		var f := m.fighters[0]
		var keys: Array = []
		if f.combo_hits == 0 and t < 3:
			keys = ["attack"]
		elif f.combo_hits == 1 and f.action == &"attack" and f.hitstop == 0:
			# 命中后依次点两下灵力，再按攻击
			var step := f.action_frame - f.hit_startup()
			keys = [["chakra"], [], ["chakra"], [], ["attack"]][step - 1] if step in range(1, 6) else []
		m.tick([_in(keys), _in()])
	eq(m.fighters[1].hp, 1000 - 30 - 156)


func test_ultimate_clash() -> void:
	var m := _match(X, X)
	var seen: Array = []
	for t in 60:
		var keys: Array = [["chakra"], [], ["chakra"], [], ["attack"]][t] if t < 5 else []
		seen.append_array(_types(m.tick([_in(keys), _in(keys)])))
	ok("clash" in seen, "互相弹开")
	eq(m.fighters[0].hp, 1000)
	eq(m.fighters[1].hp, 1000)


func test_unarmed_stance() -> void:
	var m := _match(X, T, 8.0)
	m.tick([_in(["guard"]), _in()])
	m.tick([_in(["guard", "item"]), _in()])
	_run(m, 20)
	var f := m.fighters[0]
	eq(f.unarmed, true)
	m.tick([_in(["attack"]), _in()])
	eq(f.hit_startup(), 8)
	near(f.hit_reach(), 1.69, 0.001)


func test_awaken_only_below_40_percent_once() -> void:
	var m := _match(X, T, 8.0)
	m.fighters[0].hp = 400
	m.tick([_in(["awaken"]), _in()])
	eq(m.fighters[0].awakened(), false)
	m.tick([_in(), _in()])
	_awaken(m)
	eq(m.fighters[0].awakened(), true)
	_run(m, 1200)
	eq(m.fighters[0].awakened(), false)
	eq(m.fighters[0].chakra, 0)
	_awaken(m)
	eq(m.fighters[0].awakened(), false, "每局一次")


func test_awaken_hit_and_burn() -> void:
	var m := _match()
	_awaken(m)
	m.tick([_in(["attack"]), _in()])
	_run(m, 14)
	eq(m.fighters[1].hp, 961, "30 × 1.3")
	_run(m, 200)
	eq(m.fighters[1].hp, 931, "灼烧 6 次共 30")


func test_burn_never_kills() -> void:
	var m := _match(X, T, 8.0)
	m.fighters[1].hp = 3
	m.fighters[1].burn_timer = 180
	_run(m, 200)
	eq(m.fighters[1].hp, 1)


func test_awaken_ring() -> void:
	var m := _match(X, T, 6.0)
	_awaken(m)
	_cast(m, "skill_1")
	var hits := _hits(_run(m, 100))
	eq(hits.size(), 4)
	eq(m.fighters[1].chakra, 80, "削减 20 灵力")


func test_ring_can_be_substituted() -> void:
	var m := _match(X, T, 6.0)
	_awaken(m)
	_cast(m, "skill_1")
	var hits := 0
	for t in 120:
		hits += _hits(m.tick([_in(), _in(["substitute"] if m.fighters[1].since_hit == 2 else [])])).size()
	eq(hits, 1)
	eq(m.fighters[1].subs, 3)


func test_awaken_roar() -> void:
	var m := _match(X, T, 5.0)
	_awaken(m)
	_cast(m, "skill_2")
	_run(m, 25)
	eq(m.fighters[1].hp, 920)
	m = _match(X, T, 5.0)
	_awaken(m)
	_cast(m, "skill_2", 0, ["guard"])
	_run(m, 25, ["guard"])
	eq(m.fighters[1].hp, 960, "防御也受一半伤害")
	eq(m.fighters[1].guard, 100, "不扣防御槽")


func test_awaken_ultimate_ends_awaken() -> void:
	var m := _match(X, T, 5.0)
	_awaken(m)
	_cast(m, "ultimate")
	_run(m, 250)
	eq(m.fighters[1].hp, 1000 - 260 - 5, "奥义加一次灼烧")
	eq(m.fighters[0].awakened(), false)
	eq(m.fighters[0].chakra, 0)


func test_combo_into_blink_continues() -> void:
	var m := _match()
	var best := 0
	var plan: Array = [["chakra"], [], ["attack"], []]
	var n := 0
	var blinked := false
	for t in 100:
		var f := m.fighters[0]
		var keys: Array = []
		var dir := Vector2.ZERO
		if t == 0:
			keys = ["attack"]
		elif f.combo_hits == 1 and n < plan.size():
			keys = plan[n]
			dir = Vector2(1, 0)
			n += 1
		elif blinked and t % 4 < 2:
			keys = ["attack"]
		var events := m.tick([_in(keys, dir), _in()])
		blinked = blinked or "blink" in _types(events)
		best = maxi(best, f.combo_hits)
	ok(blinked, "三千雷动确实发动")
	ok(best >= 4, "三千雷动绕背后连招不断，实际 %d" % best)


func test_random_play_with_specials() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for game in 6:
		var m := _match(X, X, 8.0)
		for t in 2500:
			var frames: Array[InputFrame] = []
			for i in 2:
				var f := _in([], Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)))
				for k: String in ["attack", "chakra", "awaken", "guard", "item", "substitute", "jump"]:
					f.set(k, rng.randf() < 0.25)
				frames.append(f)
			m.tick(frames)
			for f in m.fighters:
				if absf(f.position.x) > 15 or absf(f.position.z) > 15 or f.position.y < 0 or f.hp < 0 or f.chakra < 0 or f.chakra > 100 or not f.position.is_finite():
					ok(false, "第 %d 局第 %d 帧状态越界" % [game, t])
					return
		ok(m.projectiles.size() < 5, "飞行物没有堆积")


func test_item_fireball() -> void:
	var m := _match(X, T, 10.0)
	m.tick([_in(["item"]), _in()])
	_run(m, 60)
	eq(m.fighters[1].hp, 980)
	eq(m.fighters[0].chakra, 100, "不耗灵力")


func test_item_charged() -> void:
	var m := _match(X, T, 10.0)
	for t in 45:
		m.tick([_in(["item"]), _in()])
	_run(m, 50)
	eq(m.fighters[1].hp, 950)
	m = _match(X, T, 10.0)
	for t in 45:
		m.tick([_in(["item"]), _in(["guard"])])
	_run(m, 50, ["guard"])
	eq(m.fighters[1].guard, 50, "蓄力不破防")


func test_item_one_at_a_time() -> void:
	var m := _match(X, T, 8.0)
	m.fighters[1].invuln = 9999
	var most := 0
	for t in 300:
		m.tick([_in(["item"] if t % 4 < 2 else []), _in()])
		most = maxi(most, m.projectiles.size())
	eq(most, 1)


func test_item_does_not_replace_stance() -> void:
	var m := _match(X, T, 8.0)
	m.tick([_in(["guard"]), _in()])
	m.tick([_in(["guard", "item"]), _in()])
	eq(m.fighters[0].action, &"stance")
