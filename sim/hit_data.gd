class_name HitData
extends RefCounted
## 招式中的一击。单位：帧、米。

const REQUIRED: Array[String] = ["startup", "active", "recovery", "damage", "reach", "heavy", "effect", "seeds"]
const EFFECTS: Array[String] = ["", "launch", "knockback", "slam", "pull"]

var startup: int
var active: int
var recovery: int
var damage: int
var reach: float
var heavy: bool
var effect: String
var seeds: int
var pull_distance: float
var poison: bool
## 可选：命中若干帧后再炸开的伤害（八极崩暗劲）。
var delayed_damage: int
var delayed_frames: int


## 缺字段或效果名不认识时返回 null。
static func from_dict(d: Dictionary, where: String) -> HitData:
	for key: String in REQUIRED:
		if not d.has(key):
			push_error("%s 缺少字段 %s" % [where, key])
			return null
	if not EFFECTS.has(str(d["effect"])):
		push_error("%s 的 effect 不认识：%s" % [where, d["effect"]])
		return null
	if d["effect"] == "pull" and not FighterData.positive_numbers(d, where, [], ["pull_distance"]):
		return null
	if not d.get("poison", false) is bool or not FighterData.nonnegative_int(d["seeds"]):
		push_error("%s 的 poison 或 seeds 无效" % where)
		return null
	var h := HitData.new()
	h.startup = int(d["startup"])
	h.active = int(d["active"])
	h.recovery = int(d["recovery"])
	h.damage = int(d["damage"])
	h.reach = float(d["reach"])
	h.heavy = bool(d["heavy"])
	h.effect = str(d["effect"])
	h.seeds = int(d["seeds"])
	h.pull_distance = float(d.get("pull_distance", 0.0))
	h.poison = d.get("poison", false)
	h.delayed_damage = int(d.get("delayed_damage", 0))
	h.delayed_frames = int(d.get("delayed_frames", 0))
	return h
