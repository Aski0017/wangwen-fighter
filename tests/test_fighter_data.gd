extends TestSuite


func _damages(path: String, move: String) -> Array:
	var out: Array = []
	for h: HitData in FighterData.load_file(path).moves[move]:
		out.append(h.damage)
	return out


func test_xiaoyan_combo_1() -> void:
	eq(_damages("res://data/fighters/xiaoyan.json", "combo_1"), [30, 30, 35, 40, 60])


func test_tangsan_combo_1() -> void:
	eq(_damages("res://data/fighters/tangsan.json", "combo_1"), [22, 22, 26, 30, 45])


func test_missing_field_rejected() -> void:
	var hit := {"active": 4, "recovery": 14, "damage": 30, "reach": 2.6, "heavy": false, "effect": "", "seeds": 0}
	eq(FighterData.from_dict({"id": "x", "moves": {"combo_1": [hit]}}, "测试"), null)


func test_missing_file_rejected() -> void:
	eq(FighterData.load_file("res://data/fighters/nobody.json"), null)


func test_branches() -> void:
	var x := FighterData.load_file("res://data/fighters/xiaoyan.json")
	eq(x.next_move("combo_1", 3, &"attack_forward"), "combo_2")
	eq(x.next_move("combo_1", 2, &"attack_up"), "combo_3")
	eq(x.next_move("combo_1", 1, &"attack_up"), "combo_1")
	eq(x.next_move("combo_2", 4, &"attack_up"), "combo_2")
