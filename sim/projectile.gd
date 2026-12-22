class_name Projectile
extends RefCounted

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
