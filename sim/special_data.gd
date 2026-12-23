class_name SpecialData
extends RefCounted
## 技能或奥义的数值。单位：帧、米、米/秒。

const KINDS: Array[String] = ["projectile", "blink", "strike", "nova", "dart", "volley", "cage", "line", "lunge"]
const REQUIRED: Array[String] = ["name", "kind", "cost", "startup", "active", "recovery", "damage"]

var name: String
var kind: String
var cost: int
var startup: int
var active: int
var recovery: int
var damage: int
## projectile 的射程，strike 的攻击距离，blink 落点离对手的距离
var reach: float
var radius: float
var speed: float
var heavy: bool
var effect: String
var hits: int
var pull: bool
var chakra_burn: int
## 0 表示按收招时间计算硬直
var stun: int
## 按住攻击可多蓄这么多帧，蓄满直接打空防御槽
var charge_frames: int
## 可选：蓄满后改用这组数值，不再打空防御槽
var charged: SpecialData
## 大于 0：对手防御时扣这个百分比的血，不扣防御槽
var guard_percent: int
## 大于 0：命中后进入演出的帧数，伤害在演出结束时结算
var cinematic: int
var ends_awaken: bool
var shots: int
var interval: int
var seeds: int
var predict_frames: int
var root_frames: int
var width: float
var distance: float


static func _valid_shape(d: Dictionary, where: String) -> bool:
	for key: String in ["shots", "interval", "seeds", "predict_frames", "root_frames"]:
		if d.has(key) and not FighterData.nonnegative_int(d[key]):
			push_error("%s 的 %s 必须是非负整数" % [where, key])
			return false
	var frames := ["startup", "active", "recovery"]
	var lengths := []
	match d["kind"]:
		"dart", "volley":
			lengths = ["reach", "radius", "speed"]
			if d["kind"] == "dart":
				if not d.get("charged") is Dictionary or d["charged"].get("kind") != "volley":
					push_error("%s 缺少 charged 连射数据" % where)
					return false
				frames.append("charge_frames")
			else:
				frames.append_array(["shots", "interval", "seeds"])
		"cage":
			lengths = ["radius"]
			frames.append_array(["predict_frames", "root_frames", "seeds"])
		"line":
			lengths = ["reach", "width"]
		"lunge":
			lengths = ["distance", "reach"]
			frames.append("cinematic")
		_:
			return true
	if (not FighterData.nonnegative_int(d["cost"]) or not FighterData.nonnegative_int(d["damage"])
			or not d.get("heavy", false) is bool):
		push_error("%s 的 cost、damage 或 heavy 无效" % where)
		return false
	return FighterData.positive_numbers(d, where, frames, lengths)


static func from_dict(d: Dictionary, where: String) -> SpecialData:
	for key: String in REQUIRED:
		if not d.has(key):
			push_error("%s 缺少字段 %s" % [where, key])
			return null
	if not KINDS.has(str(d["kind"])) or not HitData.EFFECTS.has(str(d.get("effect", ""))):
		push_error("%s 的 kind 或 effect 不认识" % where)
		return null
	if not _valid_shape(d, where):
		return null
	var s := SpecialData.new()
	s.name = str(d["name"])
	s.kind = str(d["kind"])
	s.cost = int(d["cost"])
	s.startup = int(d["startup"])
	s.active = int(d["active"])
	s.recovery = int(d["recovery"])
	s.damage = int(d["damage"])
	s.reach = float(d.get("reach", 0.0))
	s.radius = float(d.get("radius", 0.0))
	s.speed = float(d.get("speed", 0.0))
	s.heavy = bool(d.get("heavy", false))
	s.effect = str(d.get("effect", ""))
	s.hits = int(d.get("hits", 1))
	s.pull = bool(d.get("pull", false))
	s.chakra_burn = int(d.get("chakra_burn", 0))
	s.stun = int(d.get("stun", 0))
	s.charge_frames = int(d.get("charge_frames", 0))
	s.guard_percent = int(d.get("guard_percent", 0))
	s.cinematic = int(d.get("cinematic", 0))
	s.ends_awaken = bool(d.get("ends_awaken", false))
	s.shots = int(d.get("shots", 0))
	s.interval = int(d.get("interval", 0))
	s.seeds = int(d.get("seeds", 0))
	s.predict_frames = int(d.get("predict_frames", 0))
	s.root_frames = int(d.get("root_frames", 0))
	s.width = float(d.get("width", 0.0))
	s.distance = float(d.get("distance", 0.0))
	if d.has("charged"):
		if not d["charged"] is Dictionary:
			push_error("%s 的 charged 格式错误" % where)
			return null
		s.charged = from_dict(d["charged"], where + " 蓄力")
		if s.charged == null:
			return null
	return s
