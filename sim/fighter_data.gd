class_name FighterData
extends RefCounted
## 从 JSON 读取一个角色的招式数据。

class Unarmed:
	var switch_frames: int
	var speed_multiplier: float
	var startup_percent: int
	var reach_multiplier: float
	var min_reach: float


class PeriodicDamage:
	var duration: int
	var interval: int
	var damage: int


class Detonate:
	var max_seeds: int
	var seed_duration: int
	var action_frames: int
	var damage: int
	var root_frames: int
	var immunity_frames: int


class Awaken:
	var combo_damage_percent: int
	var startup_percent: int
	## 固定距离和按原距离放大二选一。
	var fixed_reach: float
	var reach_multiplier: float
	var speed_multiplier: float
	var burn: PeriodicDamage
	var clear_chakra: bool


var id: String
var trait_kind: String
var unarmed: Unarmed
var detonate: Detonate
var poison: PeriodicDamage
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
	if not d.get("specials", {}) is Dictionary:
		push_error("%s 的 specials 格式错误" % where)
		return null
	if d.get("trait") == "detonate" and not _valid_trident(d.get("specials", {}), where):
		return null
	for slot: String in d.get("specials", {}):
		if not d["specials"][slot] is Dictionary:
			push_error("%s 的 %s 格式错误" % [where, slot])
			return null
		var special := SpecialData.from_dict(d["specials"][slot], "%s %s" % [where, slot])
		if special == null:
			return null
		data.specials[slot] = special
	if not data._read_trait(d, where) or not data._read_awaken(d, where):
		return null
	if not data._valid_status_sources(where):
		return null
	return data


## 觉醒三槽必须齐全。通用招式里可选的定身、击飞和演出，在这里是必需的。
static func _valid_trident(slots: Dictionary, where: String) -> bool:
	for slot: String in ["awaken_skill_1", "awaken_skill_2", "awaken_ultimate"]:
		var label := where + " " + slot
		if not slots.get(slot) is Dictionary:
			push_error("%s 缺少招式或格式错误" % label)
			return false
		var raw: Dictionary = slots[slot]
		var ultimate := slot == "awaken_ultimate"
		var kind := "line" if ultimate else "nova"
		if raw.get("kind") != kind or not raw.get("heavy", false) is bool:
			push_error("%s 的 kind 或 heavy 无效" % label)
			return false
		var fields := ["cost", "startup", "active", "recovery", "damage"]
		if ultimate:
			fields.append("cinematic")
			if not raw.get("ends_awaken") is bool or not raw["ends_awaken"]:
				push_error("%s 的 ends_awaken 必须为 true" % label)
				return false
		elif slot == "awaken_skill_1":
			fields.append("root_frames")
		elif raw.get("effect") != "knockback":
			push_error("%s 缺少击飞效果" % label)
			return false
		if not positive_numbers(raw, label, fields, ["reach", "width"] if ultimate else ["radius"]):
			return false
	return true


## 不能让招式引用角色没有配置的状态，也要防止漏标施毒的一击。
func _valid_status_sources(where: String) -> bool:
	var uses_poison := false
	var needs_seeds := false
	for hits: Array in moves.values():
		for hit: HitData in hits:
			uses_poison = uses_poison or hit.poison
			needs_seeds = needs_seeds or hit.seeds > 0
	for s: SpecialData in specials.values():
		needs_seeds = needs_seeds or s.seeds > 0 or s.root_frames > 0
		if s.charged != null:
			needs_seeds = needs_seeds or s.charged.seeds > 0 or s.charged.root_frames > 0
	if uses_poison != (poison != null):
		push_error("%s 的 poison 配置与连招施毒标记不匹配" % where)
		return false
	if needs_seeds and detonate == null:
		push_error("%s 的种子或定身缺少 detonate 配置" % where)
		return false
	return true


## JSON 的数字可能是浮点数，帧数、伤害和百分比必须是整数。
static func positive_numbers(d: Dictionary, where: String, integers: Array, decimals: Array = []) -> bool:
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


static func nonnegative_int(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 and value == int(value)


static func _periodic(raw: Dictionary, where: String) -> PeriodicDamage:
	if not positive_numbers(raw, where, ["duration", "interval", "damage"]):
		return null
	var effect := PeriodicDamage.new()
	effect.duration = int(raw["duration"])
	effect.interval = int(raw["interval"])
	effect.damage = int(raw["damage"])
	return effect


func _read_trait(d: Dictionary, where: String) -> bool:
	if not d.has("trait"):
		push_error("%s 缺少字段 trait" % where)
		return false
	if d["trait"] not in ["unarmed", "detonate"]:
		push_error("%s 的 trait 不认识：%s" % [where, d["trait"]])
		return false
	trait_kind = d["trait"]
	if trait_kind == "detonate":
		return _read_detonate(d, where)
	if not d.get("unarmed") is Dictionary:
		push_error("%s 缺少字段 unarmed 或格式错误" % where)
		return false
	var raw: Dictionary = d["unarmed"]
	if not positive_numbers(raw, where + " unarmed", ["switch_frames", "startup_percent"],
			["speed_multiplier", "reach_multiplier", "min_reach"]):
		return false
	unarmed = Unarmed.new()
	unarmed.switch_frames = int(raw["switch_frames"])
	unarmed.speed_multiplier = float(raw["speed_multiplier"])
	unarmed.startup_percent = int(raw["startup_percent"])
	unarmed.reach_multiplier = float(raw["reach_multiplier"])
	unarmed.min_reach = float(raw["min_reach"])
	return true


func _read_detonate(d: Dictionary, where: String) -> bool:
	if not d.get("detonate") is Dictionary or not d.get("poison") is Dictionary:
		push_error("%s 缺少字段 detonate 或 poison，或格式错误" % where)
		return false
	if not specials.has_all(["item", "skill_1", "skill_2", "ultimate"]):
		push_error("%s 缺少普通招式槽" % where)
		return false
	var raw: Dictionary = d["detonate"]
	if not positive_numbers(raw, where + " detonate", ["max_seeds", "seed_duration",
			"action_frames", "damage", "root_frames", "immunity_frames"]):
		return false
	detonate = Detonate.new()
	detonate.max_seeds = int(raw["max_seeds"])
	detonate.seed_duration = int(raw["seed_duration"])
	detonate.action_frames = int(raw["action_frames"])
	detonate.damage = int(raw["damage"])
	detonate.root_frames = int(raw["root_frames"])
	detonate.immunity_frames = int(raw["immunity_frames"])
	poison = _periodic(d["poison"], where + " poison")
	return poison != null


func _read_awaken(d: Dictionary, where: String) -> bool:
	if not d.get("awaken") is Dictionary:
		push_error("%s 缺少字段 awaken 或格式错误" % where)
		return false
	var raw: Dictionary = d["awaken"]
	if raw.has("fixed_reach") == raw.has("reach_multiplier"):
		push_error("%s awaken 必须且只能指定 fixed_reach 或 reach_multiplier 之一" % where)
		return false
	var reach_key := "fixed_reach" if raw.has("fixed_reach") else "reach_multiplier"
	if not positive_numbers(raw, where + " awaken", ["combo_damage_percent", "startup_percent"],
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
		awaken.burn = _periodic(raw["burn"], where + " awaken.burn")
		if awaken.burn == null:
			return false
	return true


## 已打出 done 击后输入 command，接哪一招。没有对应分支时留在当前招式。
func next_move(current: String, done: int, command: StringName) -> String:
	if current == "combo_1":
		for b: Dictionary in branches:
			if StringName(b["command"]) == command and int(b["at"]) == done:
				return b["move"]
	return current
