class_name FighterData
extends RefCounted
## 从 JSON 读取一个角色的招式数据。

var id: String
## 招式 id → Array[HitData]
var moves: Dictionary = {}
## 连招分支：{"command": 指令, "at": 从第几击之后（已打出的击数）, "move": 招式 id}
var branches: Array[Dictionary] = []
## 招式槽 → SpecialData
var specials: Dictionary = {}


static func load_file(path: String) -> FighterData:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("读不到角色数据：%s" % path)
		return null
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_error("角色数据不是合法 JSON：%s" % path)
		return null
	return from_dict(parsed as Dictionary, path)


static func from_dict(d: Dictionary, where: String) -> FighterData:
	if not d.has("id") or not d.get("moves") is Dictionary:
		push_error("%s 缺少 id 或 moves" % where)
		return null
	var data := FighterData.new()
	data.id = str(d["id"])
	for move_id: String in d["moves"]:
		var hits: Array[HitData] = []
		for raw: Dictionary in d["moves"][move_id]:
			var hit := HitData.from_dict(raw, "%s %s 第 %d 击" % [where, move_id, hits.size() + 1])
			if hit == null:
				return null
			hits.append(hit)
		if hits.is_empty():
			push_error("%s %s 没有任何一击" % [where, move_id])
			return null
		data.moves[move_id] = hits
	if not data.moves.has("combo_1"):
		push_error("%s 缺少起手连招 combo_1" % where)
		return null
	for b: Dictionary in d.get("branches", []):
		if not b.has("command") or not b.has("at"):
			push_error("%s 的分支缺少 command 或 at：%s" % [where, b])
			return null
		if not data.moves.has(b.get("move", "")):
			push_error("%s 的分支指向不存在的招式：%s" % [where, b.get("move", "")])
			return null
		data.branches.append(b)
	for slot: String in d.get("specials", {}):
		var special := SpecialData.from_dict(d["specials"][slot], "%s %s" % [where, slot])
		if special == null:
			return null
		data.specials[slot] = special
	return data


## 已打出 done 击后输入 command，接哪一招。没有对应分支时留在当前招式。
func next_move(current: String, done: int, command: StringName) -> String:
	if current == "combo_1":
		for b: Dictionary in branches:
			if StringName(b["command"]) == command and int(b["at"]) == done:
				return b["move"]
	return current
