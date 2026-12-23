class_name Projectile
extends RefCounted

## 同一轮所有弩箭共享发射计划和首次命中奖励。
class Volley:
	var owner: int
	var special: SpecialData
	var origin: Vector3
	var direction: Vector3
	var remaining: int
	var next_frame: int
	var rewarded := false


var volley: Volley
var owner: int
var special: SpecialData
var position: Vector3
var direction: Vector3
var travelled := 0.0
var hits_left: int
var cooldown := 0
var age := 0
## 蓄满力：打空防御槽
var guard_crush := false
var done := false
