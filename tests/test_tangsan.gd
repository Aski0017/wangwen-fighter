extends MatchSuite

const TRAIT := ["guard", "item"]
const SKILL := ["chakra", "attack"]


func _game(side: int, distance: float) -> MatchSim:
	return _match(T, X, distance) if side == 0 else _match(X, T, distance)


func _tick(m: MatchSim, side: int, a: InputFrame, b: InputFrame) -> Array[Dictionary]:
	if side == 0:
		return m.tick([a, b])
	return m.tick([b, a])


func _wait(m: MatchSim, frames: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for t in frames:
		events.append_array(m.tick([_in(), _in()]))
	return events


func _ult(m: MatchSim, side: int) -> void:
	_tick(m, side, _in(["chakra"]), _in())
	_wait(m, 1)
	_tick(m, side, _in(SKILL), _in())


func _plant(target: FighterState, count := 3) -> void:
	target.seeds = count
	target.seed_timer = 600


func test_three_combos_both_sides() -> void:
	for side in 2:
		for branch in 3:
			var m := _game(side, 1.5)
			var f := m.fighters[side]
			var foe := m.fighters[1 - side]
			var total := 0
			var hits := 0
			for t in 140:
				var keys: Array = ["attack"] if t % 4 == 0 else []
				var move := Vector2.ZERO
				if f.action == &"attack" and not keys.is_empty():
					if branch == 1 and f.hit_index == 1:
						move = Vector2.UP # move.y < 0 为后
					if branch == 2 and f.hit_index == 2:
						keys.append("jump")
				for e in _hits(_tick(m, side, _in(keys, move), _in())):
					hits += 1
					total += e.damage
					eq(f.combo_hits, hits, "每一击都在同一套连招里")
					eq(f.combo_damage, total)
				if hits == [5, 4, 5][branch]:
					break
			eq(hits, [5, 4, 5][branch])
			eq(f.move_id, "combo_%d" % (branch + 1))
			eq(total, [133, 100, 146][branch])
			ok(total <= 250, "单套上限")
			eq(foe.seeds, 2 if branch == 1 else 0)
			if branch == 1:
				near(f.position.distance_to(foe.position), 1.5, 0.001)
			if branch == 2:
				eq(foe.poison_timer, 239)
				_wait(m, 28)
				eq(foe.hp, 1000 - total)
				_wait(m, 1)
				eq(foe.hp, 1000 - total - 4)
				_wait(m, 210)
				eq(foe.poison_timer, 0)
				eq(foe.hp, 1000 - total - 32)


func test_poison_refresh_and_floor() -> void:
	var m := _match(T, X)
	var foe := m.fighters[1]
	foe.poison_timer = 200
	for t in 140:
		var keys: Array = ["attack"] if t % 4 == 0 else []
		if m.fighters[0].hit_index == 2 and not keys.is_empty():
			keys.append("jump")
		m.tick([_in(keys), _in()])
		if foe.poison_timer == 239:
			break
	eq(foe.poison_timer, 239, "重复命中刷新毒")
	foe.hp = 4
	_wait(m, 260)
	eq(foe.hp, 1)
	eq(m.winner(), -1)


func test_seed_cap_expiry_and_refresh() -> void:
	var m := _match(T, X)
	var foe := m.fighters[1]
	_plant(foe, 2)
	m.tick([_in(SKILL), _in()])
	_wait(m, 27)
	eq(foe.seeds, 3)
	eq(foe.seed_timer, 600)
	_wait(m, 100)
	m.tick([_in(SKILL), _in()])
	_wait(m, 27)
	eq(foe.seeds, 3)
	eq(foe.seed_timer, 472, "满层时没有新增")
	_wait(m, 471)
	eq(foe.seeds, 3)
	_wait(m, 1)
	eq(foe.seeds, 0)


func test_detonate_conditions_and_duration() -> void:
	for side in 2:
		var m := _game(side, 27.0)
		var f := m.fighters[side]
		var foe := m.fighters[1 - side]
		f.chakra = 0
		_plant(foe, 2)
		_tick(m, side, _in(TRAIT), _in())
		eq(f.action, &"guard")
		eq(foe.hp, 1000)
		eq(foe.seeds, 2)
		_wait(m, 1)
		_plant(foe)
		_tick(m, side, _in(["item"]), _in())
		eq(foe.seeds, 3, "单按道具不引爆")
		_wait(m, 50)
		_tick(m, side, _in(TRAIT), _in(["guard"]))
		eq(f.action, &"detonate")
		eq(f.chakra, 0)
		eq(foe.hp, 960)
		eq(foe.seeds, 0)
		eq(foe.seed_timer, 0)
		eq(foe.action, &"rooted")
		eq(foe.stun, 60)
		_wait(m, MatchSim.HITSTOP_LIGHT + 17)
		eq(f.action, &"detonate")
		_wait(m, 1)
		eq(f.action, &"idle")
		_wait(m, 41)
		eq(foe.stun, 1)
		eq(f.combo_hits, 1)
		_wait(m, 1)
		eq(foe.action, &"idle")
		eq(f.combo_hits, 0)
		eq(foe.root_immunity, 120)


func test_root_blocks_actions_and_reroot() -> void:
	for gap in [0, 119, 120]:
		var m := _match(T, X, 8.0)
		var target := m.fighters[1]
		m.tick([_in(SKILL), _in()])
		_wait(m, 27)
		eq(target.stun, 45)
		var pos := target.position
		for t in MatchSim.HITSTOP_LIGHT + 44:
			# 最后留出预读窗口，避免恢复后自动闪步干扰第二次定身测试。
			var keys: Array = [["attack"], ["jump"], ["guard"], []][t % 4] if t < 36 else []
			m.tick([_in(), _in(keys, Vector2.RIGHT)])
			eq(target.action, &"rooted")
			eq(target.position, pos)
			eq(target.velocity, Vector3.ZERO)
		_wait(m, 1)
		eq(target.action, &"idle")
		_wait(m, gap)
		_plant(target)
		m.tick([_in(TRAIT), _in()])
		eq(target.action, &"hit" if gap < 120 else &"rooted", "间隔 %d" % gap)
		eq(target.seeds, 0)


func test_root_substitute_boundary_and_interruption() -> void:
	for side in 2:
		for delay in [8, 9]:
			var m := _game(side, 5.0)
			var target := m.fighters[1 - side]
			_plant(target)
			_tick(m, side, _in(TRAIT), _in())
			_wait(m, delay - 1)
			_tick(m, side, _in(), _in(["substitute"]))
			if delay == 8:
				eq(target.subs, 3)
				eq(target.action, &"idle")
				eq(target.root_immunity, 120)
				eq(target.invuln, 20)
				eq(m.fighters[side].combo_hits, 0)
			else:
				eq(target.subs, 4)
				eq(target.action, &"rooted")
	var m := _match(T, X)
	_plant(m.fighters[1])
	m.tick([_in(TRAIT), _in()])
	_wait(m, 22)
	m.tick([_in(["attack"]), _in()])
	_wait(m, 9)
	eq(m.fighters[1].action, &"hit")
	eq(m.fighters[1].root_immunity, 120)
	eq(m.fighters[0].combo_hits, 2)


func test_cage_locks_actual_movement() -> void:
	for side in 2:
		for reverse: bool in [false, true]:
			var m := _game(side, 11.0)
			var f := m.fighters[side]
			var target := m.fighters[1 - side]
			var walk := _in([], Vector2.UP)
			_tick(m, side, _in(SKILL), walk)
			for t in 26:
				_tick(m, side, _in(), walk)
			eq(f.chakra, 75)
			eq(target.velocity, Vector3.ZERO)
			near(f.cage_center.distance_to(target.position), 20.0 * MatchSim.WALK_SPEED * MatchSim.TICK, 0.0001)
			var locked := f.cage_center
			for t in 6:
				_tick(m, side, _in(), _in([], Vector2.DOWN) if reverse else walk)
			eq(f.cage_center, locked)
			eq(target.hp, 1000 if reverse else 950)
			eq(target.seeds, 0 if reverse else 1)
			eq(target.action, &"move" if reverse else &"rooted")


func test_cage_ignores_blink() -> void:
	for side in 2:
		var on_lock := false
		for start in range(10, 22):
			var m := _game(side, 11.0)
			var target := m.fighters[1 - side]
			for t in 27:
				var foe := _in()
				if t == start:
					foe = _in(["chakra"])
				elif t == start + 2:
					foe = _in(["attack"], Vector2.UP)
				for e in _tick(m, side, _in(SKILL) if t == 0 else _in(), foe):
					on_lock = on_lock or (e["type"] == "blink" and t == 26)
			near(m.fighters[side].cage_center.distance_to(target.position), 0.0, 0.0001, "第 %d 帧输入" % start)
		ok(on_lock, "要包含恰好在锁定帧瞬移的情况")


func test_cage_ignores_substitute() -> void:
	for side in 2:
		var m := _game(side, 11.0)
		var target := m.fighters[1 - side]
		_tick(m, side, _in(SKILL), _in())
		_wait(m, 25)
		target.set_action(&"hit")
		target.stun = 30
		target.since_hit = 0
		_tick(m, side, _in(), _in(["substitute"]))
		eq(target.subs, 3)
		near(m.fighters[side].cage_center.distance_to(target.position), 0.0, 0.0001)


func test_cage_stays_in_arena() -> void:
	var limit := MatchSim.ARENA_HALF - MatchSim.BODY_RADIUS
	for side in 2:
		var m := _game(side, 11.0)
		var f := m.fighters[side]
		var target := m.fighters[1 - side]
		var away := signf(target.position.z)
		target.position.z = away * (limit - 26.5 * MatchSim.WALK_SPEED * MatchSim.TICK - 0.5)
		_tick(m, side, _in(SKILL), _in([], Vector2.UP))
		for t in 26:
			_tick(m, side, _in(), _in([], Vector2.UP))
		ok(absf(target.position.z) < limit, "锁定时还没到墙边")
		near(f.cage_center.z, away * limit, 0.0001)
		for t in 6:
			_tick(m, side, _in(), _in([], Vector2.UP))
		eq(target.action, &"rooted")


func test_cage_guard_no_seed() -> void:
	var m := _match(T, X, 8.0)
	m.tick([_in(SKILL), _in(["guard"])])
	for t in 28:
		m.tick([_in(), _in(["guard"])])
	eq(m.fighters[1].guard, 50)
	eq(m.fighters[1].hp, 1000)
	eq(m.fighters[1].seeds, 0)
	eq(m.fighters[1].action, &"guard_stun")


func test_dart_breaks_root_on_same_frame() -> void:
	for side in 2:
		var m := _game(side, 10.0)
		var target := m.fighters[1 - side]
		_plant(target)
		_tick(m, side, _in(["item"]), _in())
		_wait(m, 31)
		# 暗器第 22 个弹道帧接触对手，恰好与引爆同帧。
		var hits := _hits(_tick(m, side, _in(TRAIT), _in()))
		eq(hits.size(), 2)
		eq(target.hp, 948)
		eq(target.action, &"hit")
		eq(target.root_immunity, 120)
		eq(target.seeds, 0)
		_wait(m, 120)
		eq(target.root_immunity, 0)


func test_root_never_overrides_combo_cap_or_ko() -> void:
	for via_cage: bool in [false, true]:
		for lethal: bool in [false, true]:
			var m := _match(T, X)
			var target := m.fighters[1]
			_plant(target)
			target.set_action(&"hit")
			target.stun = 120
			target.hp = 10 if lethal else 1000
			m.fighters[0].combo_hits = 2
			m.fighters[0].combo_damage = 240
			m.tick([_in(SKILL if via_cage else TRAIT), _in()])
			if via_cage:
				_wait(m, 27)
			eq(target.action, &"launched")
			eq(target.combo_over, true)
			eq(m.fighters[0].combo_damage, 250)
			eq(target.hp, 0 if lethal else 990)
			eq(m.winner(), 0 if lethal else -1)
			eq(target.root_immunity, 0)
	var capped := _match(T, X)
	var foe := capped.fighters[1]
	_plant(foe)
	foe.combo_over = true
	foe.set_action(&"launched")
	foe.position.y = 1.0
	capped.tick([_in(TRAIT), _in()])
	eq(foe.hp, 1000)
	eq(foe.seeds, 3)
	eq(foe.action, &"launched")


func test_buffered_step_after_root_expires() -> void:
	var m := _match(T, X)
	_plant(m.fighters[1])
	m.tick([_in(TRAIT), _in()])
	_wait(m, MatchSim.HITSTOP_LIGHT + 58)
	m.tick([_in(), _in(["jump"], Vector2.RIGHT)])
	eq(m.fighters[1].action, &"rooted")
	_wait(m, 2)
	eq(m.fighters[1].action, &"step")


func test_dart_damage_range_and_cost() -> void:
	for distance: float in [1.5, 14.0, 15.0]:
		var m := _match(T, X, distance)
		m.fighters[0].chakra = 0
		m.tick([_in(["item"]), _in()])
		_wait(m, 10)
		eq(m.projectiles.size(), 0)
		_wait(m, 1)
		eq(m.projectiles.size(), 1)
		near(m.projectiles[0].travelled, 26.0 / 60.0, 0.0001)
		near(m.projectiles[0].special.radius, 0.25, 0.0001)
		_wait(m, 50)
		eq(m.fighters[1].hp, 988 if distance <= 14.0 else 1000)
		eq(m.fighters[1].seeds, 0)
		eq(m.fighters[0].chakra, 3 if distance <= 14.0 else 0)
		eq(m.projectiles.size(), 0)


func test_volley_fire_rate_lock_and_once_only_rewards() -> void:
	for side in 2:
		var m := _game(side, 13.0)
		var f := m.fighters[side]
		var foe := m.fighters[1 - side]
		f.chakra = 0
		var frames: Array[int] = []
		var damage: Array[int] = []
		var casts := 0
		for t in 110:
			var input := _in(["item"] if t < 41 or t == 62 else [])
			for e in _tick(m, side, input, _in()):
				if e.type == "special":
					casts += 1
				if e.type == "hit":
					damage.append(e.damage)
			for p in m.projectiles:
				if p.age == 1:
					frames.append(m.frame)
		eq(frames, [42, 46, 50, 54, 58])
		eq(damage, [10, 10, 10, 9, 8], "每发都有独立命中和连招衰减")
		eq(casts, 1, "收招后仍有弩箭时不能再开一轮")
		eq(f.chakra, 3)
		eq(foe.seeds, 1)
		eq(m.projectiles.size(), 0)
		_tick(m, side, _in(["item"]), _in())
		eq(f.action, &"special")


func test_volley_guard_substitution_and_cap() -> void:
	for mode: String in ["guard", "partial", "sub", "cap"]:
		var m := _match(T, X, 1.5)
		var f := m.fighters[0]
		var foe := m.fighters[1]
		f.chakra = 0
		var hits := 0
		for t in 90:
			if t == 41 and mode == "cap":
				foe.set_action(&"hit")
				foe.stun = 80
				f.combo_hits = 1
				f.combo_damage = 245
			var keys: Array = []
			if mode == "guard" or (mode == "partial" and t < 43):
				keys = ["guard"]
			elif mode == "sub" and foe.since_hit == 0:
				keys = ["substitute"]
			hits += _hits(m.tick([_in(["item"] if t < 41 else []), _in(keys)])).size()
		if mode == "guard" or mode == "partial":
			eq(foe.guard, 50)
			eq(hits, 0)
			eq(f.chakra, 0)
			eq(foe.seeds, 0)
		else:
			eq(hits, 1)
			eq(f.chakra, 3)
			eq(foe.seeds, 1)
			if mode == "sub":
				eq(foe.subs, 3)
			else:
				eq(foe.hp, 995)
				eq(foe.combo_over, true)


func test_volley_missed_first_shot_does_not_spend_reward() -> void:
	var m := _match(T, X)
	m.fighters[0].chakra = 0
	# 第 45 帧首箭仍与身体重叠，第 46 帧已经穿过。
	m.fighters[1].invuln = 46
	for t in 41:
		m.tick([_in(["item"]), _in()])
	var hits := _hits(_wait(m, 45))
	eq(hits.size(), 4)
	eq(m.fighters[0].chakra, 3)
	eq(m.fighters[1].seeds, 1)


func test_spear_length_width_and_knockback() -> void:
	for side in 2:
		for offset: Vector2 in [Vector2(0, 9), Vector2(0, 9.5), Vector2(0.8, 5), Vector2(1, 5), Vector2(0, -3)]:
			var m := _game(side, 6.0)
			var f := m.fighters[side]
			var foe := m.fighters[1 - side]
			_tick(m, side, _in(SKILL, Vector2.RIGHT), _in())
			_wait(m, 18)
			eq(f.chakra, 70)
			eq(foe.hp, 1000)
			foe.position = f.position + f.forward() * offset.y + Vector3.RIGHT * offset.x
			_wait(m, 8)
			var landed := offset.x <= 0.9 and offset.y > 0 and offset.y <= 9.4
			eq(foe.hp, 920 if landed else 1000)
			eq(foe.action, &"launched" if landed else &"idle")


func test_lunge_range_guard_and_cinematic() -> void:
	for side in 2:
		for mode: String in ["miss", "guard", "hit"]:
			var m := _game(side, 8.0 if mode == "miss" else 6.0)
			var f := m.fighters[side]
			var foe := m.fighters[1 - side]
			var start := f.position
			_ult(m, side)
			_wait(m, 22)
			eq(f.chakra, 50)
			eq(start, f.position)
			for t in 8:
				_tick(m, side, _in(), _in(["guard"] if mode == "guard" else []))
			near(start.distance_to(f.position), 5.0, 0.001)
			eq(foe.hp, 1000)
			if mode == "hit":
				eq(f.cinematic_timer, 180)
				_wait(m, 14 + 179)
				eq(foe.hp, 1000)
				_tick(m, side, _in(), _in(["substitute"]))
				eq(foe.hp, 780)
				eq(foe.subs, 4)
				eq(f.hitstop, foe.hitstop)
				eq(foe.action, &"launched")
			else:
				eq(foe.guard, 50 if mode == "guard" else 100)
				_wait(m, 80)
				eq(foe.hp, 1000)
				eq(f.action, &"idle")


func test_ultimate_cancel_and_clash() -> void:
	for side in 2:
		var m := _game(side, 1.5)
		_tick(m, side, _in(["attack"]), _in())
		_wait(m, 13)
		_ult(m, side)
		_wait(m, 240)
		eq(m.fighters[1 - side].hp, 1000 - 22 - 143)
	var clash := _match(T, T, 6.0)
	clash.tick([_in(["chakra"]), _in(["chakra"])])
	_wait(clash, 1)
	clash.tick([_in(SKILL), _in(SKILL)])
	var events := _wait(clash, 40)
	eq(events, [{"type": "clash", "attacker": 0}])
	for f in clash.fighters:
		eq(f.hp, 1000)
		eq(f.action, &"launched")


func test_ko_removes_pending_volley_and_freezes_poison() -> void:
	var m := _match(T, T)
	var f := m.fighters[0]
	var foe := m.fighters[1]
	foe.hp = 10
	for t in 41:
		m.tick([_in(["item"]), _in()])
	f.poison_timer = 33
	_plant(f)
	_wait(m, 2)
	eq(m.winner(), 0)
	var hp := f.hp
	var seed_timer := f.seed_timer
	for t in 200:
		m.tick([_in(), _in(TRAIT)])
		eq(m.projectiles.size(), 0)
	eq(m.winner(), 0)
	eq(f.hp, hp)
	eq(f.seed_timer, seed_timer)
	eq(f.poison_timer, 31)
	eq(foe.hp, 0)


func test_simultaneous_detonation_draw() -> void:
	var m := _match(T, T)
	for f in m.fighters:
		_plant(f)
		f.hp = 40
	m.tick([_in(TRAIT), _in(TRAIT)])
	eq(m.winner(), 2)
	for f in m.fighters:
		eq(f.hp, 0)
		eq(f.seeds, 0)
		eq(f.action, &"launched")


func test_cpu_uses_normal_kit() -> void:
	var seen := {}
	var expected := ["dart", "volley", "cage", "line", "cinematic", "detonate"]
	for seed_value in 64:
		var side := seed_value % 2
		var m := _game(side, 6.0)
		var cpu := CpuPlayer.new(side, 2, seed_value)
		if seed_value == 0:
			_plant(m.fighters[1 - side])
		for t in 320:
			var events := _tick(m, side, cpu.decide(m), _in())
			for e in events:
				if e.type in ["cinematic", "detonate"]:
					seen[e.type] = true
				if e.type == "special":
					var special := m.fighters[side].special
					if special.kind in ["cage", "line"]:
						seen[special.kind] = true
			for p in m.projectiles:
				seen[p.special.kind] = true
		if seen.has_all(expected):
			break
	for kind: String in expected:
		ok(seen.has(kind), "CPU 使用 " + kind)


func test_required_fields_rejected() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(T))
	var fields := {
		"detonate": ["max_seeds", "seed_duration", "action_frames", "damage", "root_frames", "immunity_frames"],
		"poison": ["duration", "interval", "damage"],
		"specials.item": ["charge_frames", "charged", "radius", "speed", "reach"],
		"specials.item.charged": ["shots", "interval", "seeds"],
		"specials.skill_1": ["radius", "predict_frames", "root_frames", "seeds"],
		"specials.skill_2": ["width", "reach"],
		"specials.ultimate": ["distance", "reach", "cinematic"],
	}
	for path: String in fields:
		for key: String in fields[path]:
			var d := raw.duplicate(true)
			var part := d
			for segment in path.split("."):
				part = part[segment]
			part.erase(key)
			eq(FighterData.from_dict(d, "测试"), null, path + "." + key)
	var invalid := raw.duplicate(true)
	invalid["moves"]["combo_2"][-1].erase("pull_distance")
	eq(FighterData.from_dict(invalid, "测试"), null)
	invalid = raw.duplicate(true)
	invalid["specials"]["item"]["charged"]["interval"] = 0
	eq(FighterData.from_dict(invalid, "测试"), null)
	invalid = raw.duplicate(true)
	invalid["specials"]["skill_1"]["predict_frames"] = 1.5
	eq(FighterData.from_dict(invalid, "测试"), null)
	invalid = raw.duplicate(true)
	invalid["moves"]["combo_3"][-1].erase("poison")
	eq(FighterData.from_dict(invalid, "测试"), null)
	invalid = raw.duplicate(true)
	invalid["specials"]["skill_2"]["width"] = "1"
	eq(FighterData.from_dict(invalid, "测试"), null)
	invalid = JSON.parse_string(FileAccess.get_file_as_string(X))
	invalid["moves"]["combo_1"][0]["seeds"] = 1
	eq(FighterData.from_dict(invalid, "测试"), null)
