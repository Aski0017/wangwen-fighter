extends MatchSuite
## 从实际按键进入觉醒。除计时边界测试外，不直接设置觉醒状态。

const WIND := "awaken_skill_1"
const WAVE := "awaken_skill_2"
const TRIDENT := "awaken_ultimate"


func _tick(m: MatchSim, side: int, mine: InputFrame, foe: InputFrame) -> Array[Dictionary]:
	if side == 0:
		return m.tick([mine, foe])
	return m.tick([foe, mine])


func _wait(m: MatchSim, frames: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for n in frames:
		events.append_array(m.tick([_in(), _in()]))
	return events


func _awaken(side: int, distance: float) -> MatchSim:
	var m := _match(T, X, distance) if side == 0 else _match(X, T, distance)
	m.fighters[side].hp = 399
	_tick(m, side, _in(["awaken"]), _in())
	_wait(m, 40)
	return m


func _cast(m: MatchSim, side: int, slot: String) -> void:
	if slot in [TRIDENT, "ultimate"]:
		_tick(m, side, _in(["chakra"]), _in())
		_wait(m, 1)
	var move := Vector2.RIGHT if slot == WAVE else Vector2.ZERO
	_tick(m, side, _in(["chakra", "attack"], move), _in())
	var f := m.fighters[side]
	eq(f.action, &"special", slot)
	eq(f.special, f.data.specials[slot], slot)


func _count(events: Array[Dictionary], kind: String) -> int:
	return events.filter(func(e: Dictionary) -> bool: return e.type == kind).size()


func test_awaken_threshold_invulnerability_duration_once() -> void:
	for side in 2:
		var m := _match(T, T)
		var f := m.fighters[side]
		f.hp = 400
		_tick(m, side, _in(["awaken"]), _in())
		eq(f.awakened(), false)
		_wait(m, 1)
		f.hp = 399
		f.chakra = 63
		var events := _tick(m, side, _in(["awaken"]), _in(["attack"]))
		eq(_count(events, "awaken"), 1)
		eq(f.awaken_timer, 1200)
		eq(f.invuln, 40)
		_wait(m, 39)
		eq(f.hp, 399)
		eq(f.action, &"awaken")
		eq(f.invuln, 1)
		eq(f.awaken_timer, 1200)
		_wait(m, 1)
		eq(f.action, &"idle")
		eq(f.invuln, 0)
		eq(f.awaken_timer, 1199)
		_wait(m, 1198)
		eq(f.awaken_timer, 1)
		eq(_count(_wait(m, 1), "awaken_end"), 1)
		eq(f.chakra, 63)
		_tick(m, side, _in(["awaken"]), _in())
		eq(f.awakened(), false, "同一局不能再次觉醒")


func test_awaken_reach_without_fire_bonuses() -> void:
	for side in 2:
		var m := _awaken(side, 4.2)
		var f := m.fighters[side]
		var foe := m.fighters[1 - side]
		eq(f.light(), false)
		eq(f.walk_multiplier(), 1.0)
		_tick(m, side, _in(["attack"]), _in())
		eq(f.hit_startup(), 8)
		near(f.hit_reach(), 1.8 * 1.6, 0.0001)
		_wait(m, 9)
		eq(foe.hp, 978)
		eq(foe.burn_timer, 0)
		_wait(m, 180)
		eq(foe.hp, 978)
		# 分支的长距离攻击也要按原值相乘。
		_tick(m, side, _in(["attack"]), _in())
		f.move_id = "combo_2"
		f.hit_index = 2
		near(f.hit_reach(), 6.0 * 1.6, 0.0001)


func test_nova_radius_all_directions_and_whiff() -> void:
	for side in 2:
		for slot: String in [WIND, WAVE]:
			var wind := slot == WIND
			var radius := 5.0 if wind else 7.0
			for outside: bool in [false, true]:
				var m := _awaken(side, radius)
				var f := m.fighters[side]
				var foe := m.fighters[1 - side]
				_cast(m, side, slot)
				eq(f.chakra, 70 if wind else 65)
				_wait(m, 20 if wind else 24)
				eq(foe.hp, 1000)
				# 锁定朝向后绕到背后，验证圆形判定。
				foe.position = f.position - f.forward() * (radius + (0.01 if outside else 0.0))
				var events := _wait(m, 1)
				if outside:
					_wait(m, 50)
					eq(foe.hp, 1000)
					eq(foe.root_immunity, 0)
					eq(f.action, &"idle")
				else:
					eq(_hits(events).size(), 1)
					eq(foe.hp, 960 if wind else 900)
					eq(foe.action, &"rooted" if wind else &"launched")
					eq(foe.seeds, 0)
					eq(foe.burn_timer, 0)
					if wind:
						eq(foe.stun, 90)
					else:
						ok(foe.velocity.y > 0.0, "千载空悠击飞")
				eq(f.awakened(), true)


func test_wind_root_expiry_substitution_and_protection() -> void:
	for side in 2:
		for substitute: bool in [false, true]:
			var m := _awaken(side, 4.0)
			var f := m.fighters[side]
			var foe := m.fighters[1 - side]
			_cast(m, side, WIND)
			_wait(m, 21)
			if substitute:
				_wait(m, 7)
				_tick(m, side, _in(), _in(["substitute"]))
				eq(foe.subs, 3)
				eq(foe.invuln, 20)
			else:
				_wait(m, MatchSim.HITSTOP_LIGHT + 89)
				eq(foe.stun, 1)
				eq(f.combo_hits, 1)
				_wait(m, 1)
			eq(foe.action, &"idle")
			eq(foe.root_immunity, 120)
			_wait(m, 40)
			_cast(m, side, WIND)
			_wait(m, 21)
			eq(foe.hp, 920)
			eq(foe.action, &"hit", "保护期内只产生普通受击")
			eq(foe.stun, 6 + 26 + MatchSim.HIT_ADVANTAGE)
			eq(foe.root_immunity, 120 - 40 - 1 - 21, "计入出招输入当帧，保护期不被刷新")


func test_guard_and_ultimate_spent_on_recovery() -> void:
	for side in 2:
		for slot: String in [WIND, WAVE, TRIDENT]:
			var m := _awaken(side, 4.0)
			var f := m.fighters[side]
			var foe := m.fighters[1 - side]
			_cast(m, side, slot)
			var s := f.special
			for n in s.startup + 1:
				_tick(m, side, _in(), _in(["guard"]))
			eq(foe.hp, 1000)
			eq(foe.guard, {WIND: 60, WAVE: 0, TRIDENT: 50}[slot])
			eq(foe.action, &"guard_broken" if slot == WAVE else &"guard_stun")
			eq(foe.root_immunity, 0)
			eq(f.cinematic_timer, 0)
			eq(f.awaken_spent, slot == TRIDENT)
			_wait(m, MatchSim.HITSTOP_LIGHT + s.active + s.recovery - 2)
			eq(f.awakened(), true)
			eq(f.phase(), "recovery")
			var events := _wait(m, 1)
			eq(f.action, &"idle")
			eq(f.awakened(), slot != TRIDENT)
			eq(_count(events, "awaken_end"), 1 if slot == TRIDENT else 0)
			eq(f.chakra, 100 - s.cost)


func test_interrupt_startup_keeps_awaken_and_allows_retry() -> void:
	for side in 2:
		for slot: String in [WIND, WAVE, TRIDENT]:
			var m := _awaken(side, 1.5)
			var f := m.fighters[side]
			_cast(m, side, slot)
			_tick(m, side, _in(), _in(["attack"]))
			_wait(m, 11)
			eq(f.action, &"hit")
			eq(f.awaken_spent, false)
			eq(f.awakened(), true)
			eq(f.chakra, 100 - f.special.cost)
			_wait(m, 45)
			eq(m.fighters[1 - side].hp, 1000)
			_cast(m, side, slot)
			_wait(m, f.special.startup + 1)
			eq(m.fighters[1 - side].action, {WIND: &"rooted", WAVE: &"launched", TRIDENT: &"cinematic"}[slot])


func test_trident_line_length_width_and_miss() -> void:
	for side in 2:
		for offset: Vector2 in [Vector2(0, 8.39), Vector2(0, 8.41), Vector2(1.14, 5), Vector2(1.16, 5), Vector2(0, -2)]:
			var m := _awaken(side, 5.0)
			var f := m.fighters[side]
			var foe := m.fighters[1 - side]
			var start := f.position
			_cast(m, side, TRIDENT)
			_wait(m, 28)
			eq(f.awaken_spent, false)
			foe.position = f.position + f.forward() * offset.y + Vector3.RIGHT * offset.x
			_wait(m, 1)
			eq(f.position, start, "一去不返不突进")
			eq(f.awaken_spent, true)
			eq(f.chakra, 50)
			var hit := offset.y >= 0 and offset.y <= 8.4 and offset.x <= 1.15
			if hit:
				eq(f.cinematic_timer, 180)
			else:
				_wait(m, 54)
				eq(f.phase(), "recovery")
				eq(f.awakened(), true)
				eq(_count(_wait(m, 1), "awaken_end"), 1)
				eq(f.awakened(), false)
				eq(f.awaken_spent, false)
				eq(f.chakra, 50)
				eq(foe.hp, 1000)
				eq(foe.guard, 100)
				eq(f.can_awaken(), false)


func test_trident_cinematic_freeze_damage_and_exit() -> void:
	for side in 2:
		var m := _awaken(side, 7.5)
		var f := m.fighters[side]
		var foe := m.fighters[1 - side]
		_cast(m, side, TRIDENT)
		var events := _wait(m, 29)
		eq(_count(events, "cinematic"), 1)
		eq(f.cinematic_timer, 180)
		eq(f.hitstop, 14)
		var remaining := f.awaken_timer
		for t in 14 + 179:
			_tick(m, side, _in(["attack"]), _in(["substitute"] if t % 2 == 0 else []))
			eq(f.awaken_timer, remaining)
			eq(foe.hp, 1000)
			eq(foe.action, &"cinematic")
			eq(f.action, &"cinematic")
		eq(foe.subs, 4)
		eq(f.cinematic_timer, 1)
		events = _wait(m, 1)
		eq(_count(events, "cinematic_end"), 1)
		eq(_count(events, "awaken_end"), 1)
		eq(foe.hp, 740)
		eq(foe.burn_timer, 0)
		eq(foe.action, &"launched")
		eq(f.hitstop, foe.hitstop)
		eq(f.awakened(), false)
		eq(f.awaken_spent, false)
		eq(f.can_awaken(), false)
		eq(f.chakra, 50)
		eq(_count(_wait(m, 80), "awaken_end"), 0)
		_cast(m, side, "ultimate")
		eq(f.special.name, "修罗神技·诛灭")


func test_combo_cancel_trident_uses_ultimate_scaling() -> void:
	for side in 2:
		var m := _awaken(side, 1.5)
		_tick(m, side, _in(["attack"]), _in())
		_wait(m, 13)
		eq(m.fighters[side].combo_hits, 1)
		_cast(m, side, TRIDENT)
		_wait(m, 29 + 14 + 180)
		eq(m.fighters[1 - side].hp, 1000 - 22 - 169)
		eq(m.fighters[side].awakened(), false)


func test_clash_with_awakened_lotus_both_sides() -> void:
	for side in 2:
		var m := _match(T, X, 4.5) if side == 0 else _match(X, T, 4.5)
		for f in m.fighters:
			f.hp = 399
		m.tick([_in(["awaken"]), _in(["awaken"])])
		_wait(m, 40)
		_cast(m, side, TRIDENT)
		# 毁灭火莲前摇短 8 帧。等 5 帧，再用 3 帧输入第二个奥义。
		_wait(m, 5)
		_cast(m, 1 - side, TRIDENT)
		eq(m.fighters[side].action_frame, 8)
		eq(m.fighters[1 - side].action_frame, 0)
		var events := _wait(m, 21)
		eq(_count(events, "clash"), 1)
		eq(_count(events, "cinematic"), 0)
		eq(_count(events, "awaken_end"), 2)
		for f in m.fighters:
			eq(f.hp, 399)
			eq(f.action, &"launched")
			eq(f.awakened(), false)
			eq(f.cinematic_timer, 0)
		eq(m.fighters[side].chakra, 50)
		eq(m.fighters[1 - side].chakra, 0)


func test_expiry_during_startup_keeps_selected_special() -> void:
	for slot: String in [WIND, WAVE, TRIDENT]:
		var m := _awaken(0, 4.5)
		var f := m.fighters[0]
		var foe := m.fighters[1]
		_cast(m, 0, slot)
		var selected := f.special
		f.awaken_timer = 1
		var events := _wait(m, 1)
		eq(_count(events, "awaken_end"), 1)
		eq(f.awakened(), false)
		eq(f.action, &"special")
		eq(f.special, selected)
		events = _wait(m, selected.startup)
		eq(foe.action, {WIND: &"rooted", WAVE: &"launched", TRIDENT: &"cinematic"}[slot])
		events.append_array(_wait(m, 220))
		eq(_count(events, "awaken_end"), 0)
		eq(foe.hp, 1000 - selected.damage)
		eq(f.chakra, 100 - selected.cost)
		eq(f.awaken_spent, false)
		_tick(m, 0, _in(["chakra", "attack"]), _in())
		eq(f.special.name, "蓝银囚笼")


func test_expiry_during_attack_and_ultimate_recovery() -> void:
	var m := _awaken(0, 4.2)
	var f := m.fighters[0]
	m.tick([_in(["attack"]), _in()])
	f.awaken_timer = 4
	_wait(m, 4)
	eq(f.action, &"attack")
	near(f.hit_reach(), 1.8, 0.0001)
	_wait(m, 20)
	eq(m.fighters[1].hp, 1000, "普攻判定时按当前形态计算攻击距离")
	m = _awaken(0, 10.0)
	f = m.fighters[0]
	_cast(m, 0, TRIDENT)
	_wait(m, 35)
	eq(f.phase(), "recovery")
	eq(f.awaken_spent, true)
	f.awaken_timer = 1
	eq(_count(_wait(m, 1), "awaken_end"), 1)
	eq(f.awaken_spent, false)
	eq(f.phase(), "recovery")
	eq(_count(_wait(m, 48), "awaken_end"), 0)
	eq(f.action, &"idle")
	eq(f.chakra, 50)


func test_ko_and_no_damage_after_verdict() -> void:
	for side in 2:
		for slot: String in [WIND, WAVE, TRIDENT]:
			var m := _awaken(side, 4.0)
			var f := m.fighters[side]
			var foe := m.fighters[1 - side]
			foe.hp = 1
			_cast(m, side, slot)
			_wait(m, f.special.startup + 1)
			if slot == TRIDENT:
				eq(m.winner(), -1)
				_wait(m, 14 + 180)
				eq(f.awakened(), false)
			eq(m.winner(), side)
			eq(foe.hp, 0)
			eq(foe.action, &"launched", "定身不能覆盖击败")
			for t in 120:
				var events := m.tick([_in(["attack", "chakra"]), _in(["attack", "chakra"])])
				eq(_count(events, "hit") + _count(events, "cinematic"), 0)
			eq(m.winner(), side)
			eq(f.hp, 399)
			eq(foe.hp, 0)
			eq(foe.action, &"ko")


func test_cpu_awakens_and_uses_all_slots() -> void:
	for side in 2:
		var seen := {}
		var expected := ["awaken", "无定风波", "千载空悠", "一去不返", "cinematic"]
		for n in 64:
			var m := _match(T, X, 4.8) if side == 0 else _match(X, T, 4.8)
			var cpu := CpuPlayer.new(side, 2, n)
			m.fighters[side].hp = 399
			for t in 360:
				for e in _tick(m, side, cpu.decide(m), _in()):
					if e.type == "awaken":
						seen["awaken"] = true
					elif e.type == "special" and m.fighters[side].awakened():
						seen[e.name] = true
					elif e.type == "cinematic" and e.name == "一去不返":
						seen["cinematic"] = true
			if seen.has_all(expected):
				break
		for key: String in expected:
			ok(seen.has(key), "玩家 %d 的 CPU 未触发 %s" % [side, key])


func test_trident_data_required_and_validated() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(T))
	var required := {WIND: ["radius", "root_frames"], WAVE: ["radius", "effect"],
			TRIDENT: ["reach", "width", "cinematic", "ends_awaken"]}
	for slot: String in required:
		var d := raw.duplicate(true)
		d.specials.erase(slot)
		eq(FighterData.from_dict(d, "测试"), null, slot)
		for key: String in required[slot]:
			d = raw.duplicate(true)
			d.specials[slot].erase(key)
			eq(FighterData.from_dict(d, "测试"), null, slot + "." + key)
	for entry: Array in [[WIND, "root_frames", 1.5], [WIND, "kind", "line"], [WAVE, "radius", 0],
			[WAVE, "effect", "slam"], [TRIDENT, "width", -1], [TRIDENT, "cinematic", "180"],
			[TRIDENT, "ends_awaken", false], [TRIDENT, "ends_awaken", "true"]]:
		var d := raw.duplicate(true)
		d.specials[entry[0]][entry[1]] = entry[2]
		eq(FighterData.from_dict(d, "测试"), null, "%s.%s" % [entry[0], entry[1]])
