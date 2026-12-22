class_name FighterData
extends RefCounted
## 从 JSON 读取一个角色的招式数据。

class Unarmed:
	var switch_frames: int
	var speed_multiplier: float
	var startup_percent: int
	var reach_multiplier: float
	var min_reach: float


class Burn:
	var duration: int
	var interval: int
	var damage: int


class Awaken:
	var combo_damage_percent: int
	var startup_percent: int
	## 固定距离和按原距离放大二选一。
	var fixed_reach: float
	var reach_multiplier: float
	var speed_multiplier: float
	var burn: Burn
	var clear_chakra: bool


var id: String
var trait_kind: String
var unarmed: Unarmed
var awaken: Awaken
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
	if not data._read_trait(d, where) or not data._read_awaken(d, where):
		return null
	return data


## JSON 的数字可能是浮点数，帧数、伤害和百分比必须是整数。
static func _positive_numbers(d: Dictionary, where: String, integers: Array, decimals: Array = []) -> bool:
	for key: String in integers + decimals:
		if not d.has(key):
			push_error("%s 缺少字段 %s" % [where, key])
			return false
		var value: Variant = d[key]
		if not (value is float or value is int) or not is_finite(value) or value <= 0:
			push_error("%s 的 %s 数值无效" % [where, key])
			return false
		if key in integers and value != int(value):
			push_error("%s 的 %s 必须是整数" % [where, key])
			return false
	return true


func _read_trait(d: Dictionary, where: String) -> bool:
	if not d.has("trait"):
		push_error("%s 缺少字段 trait" % where)
		return false
	if d["trait"] not in ["unarmed", "detonate"]:
		push_error("%s 的 trait 不认识：%s" % [where, d["trait"]])
		return false
	trait_kind = d["trait"]
	if trait_kind == "detonate":
		return true
	if not d.get("unarmed") is Dictionary:
		push_error("%s 缺少字段 unarmed 或格式错误" % where)
		return false
	var raw: Dictionary = d["unarmed"]
	if not _positive_numbers(raw, where + " unarmed", ["switch_frames", "startup_percent"],
			["speed_multiplier", "reach_multiplier", "min_reach"]):
		return false
	unarmed = Unarmed.new()
	unarmed.switch_frames = int(raw["switch_frames"])
	unarmed.speed_multiplier = float(raw["speed_multiplier"])
	unarmed.startup_percent = int(raw["startup_percent"])
	unarmed.reach_multiplier = float(raw["reach_multiplier"])
	unarmed.min_reach = float(raw["min_reach"])
	return true


func _read_awaken(d: Dictionary, where: String) -> bool:
	if not d.get("awaken") is Dictionary:
		push_error("%s 缺少字段 awaken 或格式错误" % where)
		return false
	var raw: Dictionary = d["awaken"]
	if raw.has("fixed_reach") == raw.has("reach_multiplier"):
		push_error("%s awaken 必须且只能指定 fixed_reach 或 reach_multiplier 之一" % where)
		return false
	var reach_key := "fixed_reach" if raw.has("fixed_reach") else "reach_multiplier"
	if not _positive_numbers(raw, where + " awaken", ["combo_damage_percent", "startup_percent"],
			["speed_multiplier", reach_key]):
		return false
	if not raw.get("clear_chakra") is bool:
		push_error("%s awaken 缺少字段 clear_chakra 或格式错误" % where)
		return false
	if not raw.has("burn") or (raw["burn"] != null and not raw["burn"] is Dictionary):
		push_error("%s awaken 缺少字段 burn 或格式错误" % where)
		return false
	awaken = Awaken.new()
	awaken.combo_damage_percent = int(raw["combo_damage_percent"])
	awaken.startup_percent = int(raw["startup_percent"])
	awaken.fixed_reach = float(raw.get("fixed_reach", 0.0))
	awaken.reach_multiplier = float(raw.get("reach_multiplier", 0.0))
	awaken.speed_multiplier = float(raw["speed_multiplier"])
	awaken.clear_chakra = raw["clear_chakra"]
	if raw["burn"] != null:
		var burn: Dictionary = raw["burn"]
		if not _positive_numbers(burn, where + " awaken.burn", ["duration", "interval", "damage"]):
			return false
		awaken.burn = Burn.new()
		awaken.burn.duration = int(burn["duration"])
		awaken.burn.interval = int(burn["interval"])
		awaken.burn.damage = int(burn["damage"])
	return true


## 已打出 done 击后输入 command，接哪一招。没有对应分支时留在当前招式。
func next_move(current: String, done: int, command: StringName) -> String:
	if current == "combo_1":
		for b: Dictionary in branches:
			if StringName(b["command"]) == command and int(b["at"]) == done:
				return b["move"]
	return current
