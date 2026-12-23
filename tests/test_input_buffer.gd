extends TestSuite


func _press(keys: Array = [], move := Vector2.ZERO) -> InputFrame:
	var f := InputFrame.new()
	f.move = move
	for k: String in keys:
		f.set(k, true)
	return f


func _idle(b: InputBuffer, n: int) -> void:
	for i in n:
		b.push(_press())


func test_buffer_holds_8_frames() -> void:
	var b := InputBuffer.new()
	b.push(_press(["attack"]))
	_idle(b, 8)
	eq(b.consume(), &"attack")
	b.push(_press(["attack"]))
	_idle(b, 9)
	eq(b.consume(), &"")


func test_consume_clears() -> void:
	var b := InputBuffer.new()
	b.push(_press(["attack"]))
	b.consume()
	eq(b.consume(), &"")


func test_holding_does_not_repeat() -> void:
	var b := InputBuffer.new()
	b.push(_press(["attack"]))
	b.consume()
	b.push(_press(["attack"]))
	eq(b.consume(), &"")


func test_directions() -> void:
	var b := InputBuffer.new()
	b.push(_press(["attack"], Vector2(0, 1)))
	eq(b.consume(), &"attack_forward")
	b.push(_press())
	b.push(_press(["attack"], Vector2(0, -1)))
	eq(b.consume(), &"attack_back")
	b.push(_press(["jump"], Vector2(0, 1)))
	b.push(_press(["jump", "attack"], Vector2(0, 1)))
	eq(b.consume(), &"attack_up")
	b.push(_press())
	b.push(_press(["jump"], Vector2(1, 0)))
	eq(b.consume(), &"step")
	b.push(_press())
	b.push(_press(["jump"]))
	eq(b.consume(), &"jump")


func test_chakra_combos() -> void:
	for case: Array in [["jump", 1, &"dash"], ["attack", 1, &"skill_1"], ["attack", 2, &"ultimate"]]:
		var b := InputBuffer.new()
		for i: int in case[1]:
			b.push(_press(["chakra"]))
			_idle(b, 3)
		b.push(_press([case[0]]))
		eq(b.consume(), case[2])
	var c := InputBuffer.new()
	c.push(_press(["chakra"]))
	_idle(c, 2)
	c.push(_press(["attack"], Vector2(1, 0)))
	eq(c.consume(), &"skill_2")


func test_chakra_expires_after_20() -> void:
	var b := InputBuffer.new()
	b.push(_press(["chakra"]))
	_idle(b, 20)
	b.push(_press(["attack"]))
	eq(b.consume(), &"attack")


func test_chakra_hold_is_charge() -> void:
	var b := InputBuffer.new()
	for i in 20:
		b.push(_press(["chakra"]))
	eq(b.charging(), false)
	b.push(_press(["chakra"]))
	eq(b.charging(), true)


func test_guard_attack_is_throw() -> void:
	var b := InputBuffer.new()
	b.push(_press(["guard"]))
	b.push(_press(["guard", "attack"]))
	eq(b.consume(), &"throw")


func test_input_kept_during_hitstop() -> void:
	var b := InputBuffer.new()
	b.push(_press(["attack"]), true)
	for i in 13:
		b.push(_press(), true)
	_idle(b, 8)
	eq(b.consume(), &"attack")


func test_clear_input_drops_pending_commands() -> void:
	var data := FighterData.load_file("res://data/fighters/xiaoyan.json")
	var m := MatchSim.new(data, data)
	var press := InputFrame.new()
	press.attack = true
	var chakra := InputFrame.new()
	chakra.chakra = true
	var idle := InputFrame.new()
	m.fighters[1].hitstop = 3
	var first: Array[InputFrame] = [idle, chakra]
	m.tick(first)
	var second: Array[InputFrame] = [idle, press]
	m.tick(second)
	m.clear_input(1)
	for t in 10:
		var none: Array[InputFrame] = [idle, idle]
		m.tick(none)
	eq(m.fighters[1].action, &"idle", "旧指令不再执行")
	eq(m.fighters[1].chakra, FighterState.MAX_CHAKRA)
