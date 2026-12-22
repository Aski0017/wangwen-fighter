class_name InputFrame
extends RefCounted
## 一帧的按键状态。move.x 为右，move.y 为朝对手方向。

var move := Vector2.ZERO
var attack := false
var jump := false
var item := false
var chakra := false
var guard := false
var substitute := false
var awaken := false
