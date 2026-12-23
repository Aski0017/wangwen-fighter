extends RefCounted
## 唐门兵器与法阵。每件合为一张顶点色网格，折面、暗边和亮脊一起绘制。
const Fx := preload("battle_fx.gd")
const INK := Color("101331")
const BLUE := Color("2750c7")
const SEA := Color("39edff")
const ICE := Color("dcffff")
const GOLD := Color("ffca54")
const RED := Color("ff2452")
const VINE := Color("3cffe1")
const VENOM := Color("da54ff")

var _st := SurfaceTool.new()
static var _solid: StandardMaterial3D
static var _trail: StandardMaterial3D


func _init() -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


func bake(parent: Node3D, translucent := false) -> MeshInstance3D:
	if _solid == null:
		_solid = Fx.flat(Color.WHITE)
		_solid.vertex_color_use_as_albedo = true
		_solid.vertex_color_is_srgb = true
		_trail = _solid.duplicate()
		_solid.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	return Fx.add_mesh(parent, _st.commit(), _trail if translucent else _solid)


func face(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_st.set_color(color)
	for p: Vector3 in [a, b, c]:
		_st.add_vertex(p)


## 以 a、b 为两端的棱形，局部横向由 across 指定。
func shard(a: Vector3, b: Vector3, across: Vector3, color: Color, waist := 0.4) -> void:
	var mid := a.lerp(b, waist)
	var ridge := (b - a).cross(across).normalized() * across.length() * 0.58
	for side: float in [-1.0, 1.0]:
		var edge := mid + across * side
		var lip := mid + across * side * 0.78
		for sign_z: float in [-1.0, 1.0]:
			var core := mid + ridge * sign_z
			face(a, edge, lip, INK)
			face(b, edge, lip, INK)
			var tint := color if sign_z * side > 0 else color.darkened(0.43)
			face(a, lip, core, tint.darkened(0.19))
			face(b, lip, core.lerp(lip, 0.18), tint)
			face(b, core, core.lerp(lip, 0.18), color.lightened(0.68))


func strand(a: Vector3, b: Vector3, c: Vector3, d: Vector3, width: Vector3, color: Color) -> void:
	var edge := a
	var ridge := a
	var lip := a
	for i in range(1, 17):
		var u := i / 16.0
		var point := a.bezier_interpolate(b, c, d, u)
		var w := width * sin(PI * u)
		Fx._strip(_st, edge, ridge, point, point - w, INK, color)
		Fx._strip(_st, ridge, lip, point + w, point, ICE, color)
		edge = point - w
		ridge = point
		lip = point + w


## 点状刻度和长短交替的菱形定向标，外沿是精确的单位圆。
func seal(color: Color, count: int) -> void:
	for i in count:
		var z := Vector3.BACK.rotated(Vector3.UP, TAU * i / count)
		var x := Vector3.UP.cross(z)
		var size := 0.14 if i % 3 == 0 else 0.062
		shard(z * (0.96 - size), z, x * size * 0.36, color, 0.55)
		for j in 5:
			var a := z.rotated(Vector3.UP, (j + 0.65) * TAU / (count * 6))
			var b := z.rotated(Vector3.UP, (j + 1.65) * TAU / (count * 6))
			Fx._strip(_st, a * 0.973, a, b, b * 0.973, color, INK)


func trident() -> void:
	var up := Vector3.UP
	var x := Vector3.RIGHT
	# 海蓝戟杆、金色回钩、三枚刃尖，手握点在局部原点。
	for axis: Vector3 in [x, Vector3.BACK]:
		Fx._strip(_st, -up * 0.95 - axis * 0.044, -up * 0.95 + axis * 0.044,
			up * 0.78 + axis * 0.044, up * 0.78 - axis * 0.044, INK, SEA)
		for i in 5:
			var base := up * (-0.82 + i * 0.35)
			shard(base, base + up * 0.15, axis * 0.066, GOLD)
	shard(-up * 0.76, -up * 1.12, x * 0.105, GOLD)
	for s: float in [-1, 1]:
		var hook := x * s * 0.33 + up * 0.87
		shard(up * 0.51, hook, Vector3(-s, 1, 0) * 0.094, GOLD, 0.63)
		shard(hook - up * 0.18, hook + up * 0.59 + x * s * 0.07, x * 0.105, GOLD)
		shard(hook, hook + up * 0.33 - x * s * 0.12, x * 0.068, SEA)
	shard(up * 0.55, up * 1.77, x * 0.156, GOLD)
	shard(up * 0.88, up * 1.58, Vector3.BACK * 0.14, SEA)
	shard(up * 0.42, up * 0.94, Vector3.BACK * 0.17, SEA)
	shard(up * 0.45, up * 0.88, x * 0.14, SEA)


func sword() -> void:
	var up := Vector3.UP
	var x := Vector3.RIGHT
	shard(-up * 1.6, up * 0.72, x * 0.32, RED, 0.83)
	shard(-up * 1.58, up * 0.7, Vector3.BACK * 0.24, Color("fff0bc"), 0.88)
	shard(up * 0.5, up * 1.35, x * 0.095, GOLD)
	shard(up * 1.05, up * 1.55, x * 0.16, RED)
	for sign_x: float in [-1, 1]:
		var wing := x * sign_x
		shard(up * 0.46, up * 0.92 + wing * 0.93, up * 0.18, RED)
		shard(up * 0.7, up * 0.23 + wing * 0.66, up * 0.12, GOLD)
		shard(up * 0.45 + wing * 0.32, -up * 0.94 + wing * 0.18, x * 0.065, RED)
	shard(up * 0.18, up * 0.96, Vector3.BACK * 0.28, RED)


func dart(volley: bool) -> void:
	var z := Vector3.BACK
	var color := SEA if volley else Fx.IRIS
	for axis: Vector3 in [Vector3.RIGHT, Vector3.UP]:
		shard(-z * 0.83, z, axis * 0.78, ICE, 0.34)
		for side: float in [-1, 1]:
			shard(z * 0.38, axis * side * 0.98 - z * 0.94, axis * 0.31, color)
		Fx._strip(_st, -z * 5.5, -z * 0.5 - axis * 0.44, -z * 0.5 + axis * 0.44,
			-z * 5.5, Color(color, 0), color)


func vines(count: int, height: float) -> void:
	for i in count:
		var z := Vector3.BACK.rotated(Vector3.UP, TAU * i / count)
		var x := Vector3.UP.cross(z)
		var up := Vector3.UP * height * (0.83 + 0.17 * cos(i * 2.3))
		var tip := z * 0.57 + up
		strand(z * 0.84, z * 1.08 + x * 0.56 + up * 0.3, z + up * 0.8 - x * 0.32,
			tip, x * 0.065, SEA if i % 2 else BLUE)
		shard(z * 0.91 + up * 0.34, z * 0.82 + x * 0.29 + up * 0.73, x * 0.061, VINE)


func surf() -> void:
	for i in 32:
		var z := Vector3.BACK.rotated(Vector3.UP, TAU * i / 32)
		var x := Vector3.UP.cross(z)
		var peak := Vector3.UP * (0.96 + 0.41 * sin(i * 3.73))
		strand(z * 0.61 - x * 0.13, z * 0.89, z + peak * 0.95,
			z * 0.89 + peak + x * 0.1, x * 0.072, BLUE if i % 2 else SEA)
		shard(z * 0.87 + peak * 0.88, z * 0.85 + x * 0.1 + peak * 1.17, x * 0.027, ICE)
		shard(z * 0.72, z * 0.82 + peak * 0.74, x * 0.03, SEA)
