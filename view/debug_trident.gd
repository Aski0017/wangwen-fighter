class_name DebugTrident
extends Node3D
## 海神三叉戟的灰盒表现。招式已选定后，即使觉醒到期也要播完该招。

const SEA := Color(0.08, 0.86, 1.0)
const GOLD := Color(1.0, 0.8, 0.24)
var _weapon := make_weapon()
var _halo := Node3D.new()
var _wind := Node3D.new()
var _wave := Node3D.new()
var _cast := Node3D.new()


static func applies_to(f: FighterState) -> bool:
	return f.data.id == "tangsan"


static func _lit(color: Color) -> StandardMaterial3D:
	var mat := DebugFighter._mat(color)
	mat.emission = color * 0.65
	return mat


## 局部 +Y 为戟尖方向，手持、投掷和奥义演出共用。
static func make_weapon() -> Node3D:
	var node := Node3D.new()
	var gold := _lit(GOLD)
	var teal := _lit(SEA)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.045
	pole.bottom_radius = 0.045
	pole.height = 2.0
	DebugFighter._add(node, pole, teal, Vector3(0, -0.25, 0))
	var bar := BoxMesh.new()
	bar.size = Vector3(0.68, 0.09, 0.1)
	DebugFighter._add(node, bar, gold, Vector3(0, 0.7, 0))
	for n in [-1, 0, 1]:
		var point := CylinderMesh.new()
		point.top_radius = 0.0
		point.bottom_radius = 0.1
		point.height = 0.85 if n == 0 else 0.58
		point.radial_segments = 6
		DebugFighter._add(node, point, gold, Vector3(n * 0.3, 0.7 + point.height / 2, 0))
	return node


func _ring(parent: Node3D, radius: float, y: float, color: Color) -> MeshInstance3D:
	var ring := TorusMesh.new()
	ring.inner_radius = radius * 0.96
	ring.outer_radius = radius
	return DebugFighter._add(parent, ring, _lit(color), Vector3.UP * y)


func _init() -> void:
	for node: Node3D in [_weapon, _halo, _wind, _wave, _cast]:
		add_child(node)
	_weapon.position = Vector3(-0.68, 1.28, 0.15)
	_weapon.rotation.z = 0.18
	_ring(_halo, 0.78, 0.06, SEA)
	_ring(_halo, 0.64, 0.06, GOLD)
	# 无定风波是交错的金环，千载空悠是向外翻起的一圈蓝色浪峰。
	_ring(_wind, 1.0, 0.08, GOLD)
	for side in [-1, 1]:
		_ring(_wind, 0.88, 0.95, GOLD).rotation.x = side * 0.19
	_ring(_wave, 1.0, 0.1, SEA)
	var crest := PrismMesh.new()
	crest.size = Vector3(0.22, 1.6, 0.08)
	var foam := _lit(Color(0.25, 0.7, 1.0))
	for n in 20:
		var angle := TAU * n / 20
		var at := Vector3(sin(angle) * 0.92, 0.78, cos(angle) * 0.92)
		DebugFighter._add(_wave, crest, foam, at).rotation.y = angle
	for side in [-1, 0, 1]:
		var ray := BoxMesh.new()
		ray.size = Vector3(0.07, 0.07, 1.0)
		DebugFighter._add(_cast, ray, _lit(GOLD if side == 0 else SEA), Vector3(side * 0.43, 1.0, 0.5))


func sync(f: FighterState) -> void:
	var casting := f.action == &"special"
	var s := f.special
	var wind: bool = casting and s == f.data.specials["awaken_skill_1"]
	var wave: bool = casting and s == f.data.specials["awaken_skill_2"]
	var thrown: bool = casting and s == f.data.specials["awaken_ultimate"]
	var active := casting and f.phase() == "active"
	_halo.visible = f.awakened()
	_weapon.visible = f.awakened() and f.action != &"cinematic" and not (thrown and active)
	_wind.visible = wind and f.phase() != "recovery"
	_wave.visible = wave and f.phase() != "recovery"
	_cast.visible = thrown and active
	if _wind.visible or _wave.visible:
		var fx := _wind if wind else _wave
		var progress := clampf(float(f.action_frame) / s.startup, 0.0, 1.0)
		var radius := s.radius * lerpf(0.15, 1.0, progress)
		fx.scale = Vector3(radius, 1.0 if active else 0.12 + 0.3 * progress, radius)
		fx.rotation.y = f.action_frame * 0.12
	if _cast.visible:
		_cast.scale = Vector3(s.width, 1, s.reach)
