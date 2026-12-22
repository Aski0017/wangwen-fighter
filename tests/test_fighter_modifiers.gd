extends MatchSuite


func _raw(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _wait(m: MatchSim, frames: int) -> void:
	for n in frames:
		m.tick([_in(), _in()])


func test_trait_uses_data_instead_of_id() -> void:
	var raw := _raw(X)
	raw["id"] = "other"
	raw["unarmed"]["switch_frames"] = 3
	raw["unarmed"]["speed_multiplier"] = 1.5
	raw["unarmed"]["startup_percent"] = 70
	raw["unarmed"]["reach_multiplier"] = 0.5
	raw["unarmed"]["min_reach"] = 1.2
	var m := MatchSim.new(FighterData.from_dict(raw, "测试"), FighterData.load_file(T))
	var f := m.fighters[0]
	m.tick([_in(["guard", "item"]), _in(["guard", "item"])])
	eq(f.action, &"stance")
	eq(m.fighters[1].action, &"guard", "唐三没有可引爆的种子，仍可防御")
	_wait(m, 2)
	eq(f.unarmed, false)
	_wait(m, 1)
	eq(f.unarmed, true)
	eq(m.fighters[1].unarmed, false)
	var start := f.position
	m.tick([_in([], Vector2.RIGHT), _in()])
	near(start.distance_to(f.position), MatchSim.WALK_SPEED * 1.5 * MatchSim.TICK, 0.0001)
	m.tick([_in(["attack"]), _in()])
	eq(f.hit_startup(), 7)
	near(f.hit_reach(), 1.3, 0.0001)
	f.move_id = "combo_2"
	f.hit_index = 3
	near(f.hit_reach(), 1.2, 0.0001, "短距离攻击保留下限")


func test_awaken_overrides_unarmed_until_expiry() -> void:
	var m := _match()
	var f := m.fighters[0]
	f.unarmed = true
	f.awaken_timer = 3
	m.tick([_in(["guard", "item"]), _in()])
	eq(f.action, &"guard", "觉醒时不能背尺")
	m.tick([_in(["attack"]), _in()])
	f.move_id = "combo_2"
	f.hit_index = 3
	eq(f.hit_startup(), 6)
	near(f.hit_reach(), 2.6, 0.0001, "觉醒固定距离，不叠加卸尺倍率")
	_wait(m, 1)
	eq(f.awakened(), false)
	eq(f.unarmed, true)
	near(f.hit_reach(), 1.6, 0.0001)
	eq(f.chakra, 0)


func test_awaken_and_burn_use_attacker_data() -> void:
	var raw := _raw(X)
	raw["awaken"]["speed_multiplier"] = 1.75
	raw["awaken"]["combo_damage_percent"] = 150
	raw["awaken"]["startup_percent"] = 60
	raw["awaken"]["fixed_reach"] = 3.5
	raw["awaken"]["burn"] = {"duration": 8, "interval": 3, "damage": 7}
	var m := MatchSim.new(FighterData.load_file(T), FighterData.from_dict(raw, "测试"))
	var f := m.fighters[1]
	var target := m.fighters[0]
	target.position = f.position + f.forward() * 1.5
	f.awaken_timer = 9
	var start := f.position
	m.tick([_in(), _in([], Vector2.RIGHT)])
	near(start.distance_to(f.position), MatchSim.WALK_SPEED * 1.75 * MatchSim.TICK, 0.0001)
	m.tick([_in(), _in(["attack"])])
	eq(f.hit_startup(), 6)
	near(f.hit_reach(), 3.5, 0.0001)
	_wait(m, 7)
	eq(target.hp, 955)
	eq(target.burn_timer, 7, "命中当帧计入持续时间")
	eq(f.awakened(), false)
	_wait(m, 1)
	eq(target.hp, 955)
	_wait(m, 1)
	eq(target.hp, 948, "施加者觉醒结束后继续灼烧")
	_wait(m, 6)
	eq(target.burn_timer, 0)
	eq(target.hp, 941)


func test_tangsan_awaken_modifiers() -> void:
	# 计入前摇追踪和身体半径后，原来的固定 2.6 米仍够不到。
	var m := _match(T, X, 4.2)
	var f := m.fighters[0]
	eq(f.data.trait_kind, "detonate")
	# 只验证公共加成，不依赖觉醒招式是否已经接入。
	f.awaken_timer = 12
	f.chakra = 41
	var start := f.position
	m.tick([_in([], Vector2.RIGHT), _in()])
	near(start.distance_to(f.position), MatchSim.WALK_SPEED * MatchSim.TICK, 0.0001)
	m.tick([_in(["attack"]), _in()])
	eq(f.hit_startup(), 8)
	near(f.hit_reach(), 1.8 * 1.6, 0.0001)
	_wait(m, 9)
	eq(m.fighters[1].hp, 978, "连招伤害不变")
	eq(m.fighters[1].burn_timer, 0)
	eq(f.awakened(), true)
	_wait(m, 1)
	eq(f.awakened(), false)
	eq(f.chakra, 44, "保留原灵力和命中回复")


func test_missing_modifier_fields_rejected() -> void:
	var raw := _raw(X)
	for key: String in ["trait", "unarmed", "awaken"]:
		var d := raw.duplicate(true)
		d.erase(key)
		eq(FighterData.from_dict(d, "测试"), null, key)
	for section: String in ["unarmed", "awaken"]:
		for key: String in raw[section]:
			var d := raw.duplicate(true)
			d[section].erase(key)
			eq(FighterData.from_dict(d, "测试"), null, section + "." + key)
	for key: String in raw["awaken"]["burn"]:
		var d := raw.duplicate(true)
		d["awaken"]["burn"].erase(key)
		eq(FighterData.from_dict(d, "测试"), null, "burn." + key)
	var tangsan := _raw(T)
	tangsan["awaken"].erase("reach_multiplier")
	eq(FighterData.from_dict(tangsan, "测试"), null)


func test_invalid_modifier_fields_rejected() -> void:
	var raw := _raw(X)
	raw["trait"] = "unknown"
	eq(FighterData.from_dict(raw, "测试"), null)
	raw = _raw(X)
	raw["unarmed"]["switch_frames"] = 1.5
	eq(FighterData.from_dict(raw, "测试"), null)
	raw = _raw(X)
	raw["awaken"]["burn"]["interval"] = 0
	eq(FighterData.from_dict(raw, "测试"), null)
	raw = _raw(T)
	raw["awaken"]["fixed_reach"] = 2.6
	eq(FighterData.from_dict(raw, "测试"), null, "不能同时指定固定距离和倍率")
	raw = _raw(T)
	raw["awaken"]["clear_chakra"] = "false"
	eq(FighterData.from_dict(raw, "测试"), null)
