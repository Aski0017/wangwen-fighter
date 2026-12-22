class_name MatchSuite
extends TestSuite
## 对战测试共用的辅助函数。

const X := "res://data/fighters/xiaoyan.json"
const T := "res://data/fighters/tangsan.json"


func _match(a := X, b := T, distance := 1.5) -> MatchSim:
	var m := MatchSim.new(FighterData.load_file(a), FighterData.load_file(b))
	m.fighters[0].position = Vector3(0, 0, distance / 2)
	m.fighters[1].position = Vector3(0, 0, -distance / 2)
	return m


func _in(keys: Array = [], move := Vector2.ZERO) -> InputFrame:
	var f := InputFrame.new()
	f.move = move
	for k: String in keys:
		f.set(k, true)
	return f


## 连按攻击。branch_at 击之后改按 dir / jump。返回全部事件。
func _mash(m: MatchSim, ticks: int, branch_at := 99, keys: Array = [], dir := Vector2.ZERO) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in ticks:
		var branching := m.fighters[0].action == &"attack" and m.fighters[0].hit_index + 1 >= branch_at
		var held: Array = keys.duplicate() if branching else []
		if t % 4 < 2 and m.fighters[0].hit_index < 4:
			held.append("attack")
		out.append_array(m.tick([_in(held, dir if branching else Vector2.ZERO), _in()]))
	return out


func _hits(events: Array[Dictionary]) -> Array:
	return events.filter(func(e: Dictionary) -> bool: return e["type"] == "hit")


