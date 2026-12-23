extends Node3D
## 修罗剑从阵中落下，海神戟蓄势后飞向目标。只用演出计时，命中停顿也同步冻结。
const Art := preload("battle_relic.gd")
const Fx := preload("battle_fx.gd")

var sea: bool
var blade: MeshInstance3D
var seal: MeshInstance3D
var rays: MeshInstance3D
var orbit := Node3D.new()


func _init(thrown: bool) -> void:
	sea = thrown
	var color := Art.SEA if sea else Art.RED
	var relic := Art.new()
	if sea:
		relic.trident()
	else:
		relic.sword()
	blade = relic.bake(self)
	var glyph := Art.new()
	glyph.seal(color, 30)
	seal = glyph.bake(self)
	Fx.arc(seal, color, 0.019).scale *= 0.82
	var splinters := Art.new()
	for i in 24:
		var dir := Vector3.BACK.rotated(Vector3.UP, TAU * i / 24)
		var point := dir * (0.84 + 0.27 * cos(i * 3.6))
		var height := Vector3.UP * (0.92 + 0.65 * sin(i * 4.1))
		splinters.shard(dir * 0.38, point + height, Vector3.UP.cross(dir) * 0.063,
			color if i % 3 else Art.GOLD, 0.27)
	rays = splinters.bake(self)
	add_child(orbit)
	for i in 3:
		var arc := Fx.arc(orbit, color if i != 1 else Art.GOLD, 0.075, 4.2, true)
		arc.rotation = Vector3(i * 0.81, i * 2.09, 0.39)
		arc.scale *= 1.05 + i * 0.17


func sync(a: Vector3, b: Vector3, t: float) -> void:
	var axis := b - a
	var yaw := atan2(axis.x, axis.z)
	var form := smoothstep(0.0, 0.34, t)
	var strike := smoothstep(0.64, 0.88, t)
	var end := smoothstep(0.84, 1, t)
	blade.scale = Vector3.ONE * maxf(0.012, form * (1.0 - end * 0.66))
	if sea:
		var flight := smoothstep(0.35, 0.85, t)
		# 戟尖沿飞行轴，绕长轴翻转，使三刃在侧面镜头中展开。
		var aim := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 1.29 + flight * 0.68)
		blade.basis = (aim * Basis(Vector3.UP, 1.42 + flight * 0.27)).scaled(blade.scale)
		blade.position = a.lerp(b, flight) + Vector3.UP * (1.7 + 0.53 * sin(PI * flight) - strike * 0.7)
		blade.position -= axis.normalized() * (1.07 * flight)
	else:
		blade.position = b + Vector3.UP * (2.91 - 1.38 * strike)
		blade.rotation = Vector3(-0.12, yaw + 1.29 + 0.34 * sin(t * TAU), 0.14)
	seal.position = b + Vector3.UP * 0.07
	seal.scale = Vector3.ONE * (0.41 + form * 0.91 + end * 0.64)
	seal.rotation.y = -t * TAU
	orbit.rotation = Vector3(0.18, t * 7.4, 0.4)
	orbit.position = blade.position
	orbit.scale = Vector3.ONE * (0.13 + 0.85 * form + 0.24 * strike)
	rays.position = b
	rays.visible = t > 0.76
	rays.scale = Vector3.ONE * (0.01 + smoothstep(0.76, 0.98, t) * 1.64)
