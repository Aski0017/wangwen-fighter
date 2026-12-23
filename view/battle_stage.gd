extends Node3D
## 临时山台。群山共用一个网格，旗帜和楼阁按所在边分组。

const HALF := MatchSim.ARENA_HALF
var _materials: Array[ShaderMaterial] = []
var _geometry := SurfaceTool.new()
var _sides: Array[MeshInstance3D] = []


func _init() -> void:
	var sky := SphereMesh.new()
	sky.radius = 220.0
	sky.height = 440.0
	_surface(sky, preload("battle_sky.gdshader"))
	var stone := PlaneMesh.new()
	stone.size = Vector2.ONE * HALF * 2.0
	_surface(stone, preload("battle_stone.gdshader")).set_shader_parameter("boundary", HALF)

	_geometry.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 818
	for layer in 3:
		var count := 50 - layer * 9
		for i in count:
			var angle := (i + rng.randf()) * TAU / count
			var center := Vector3(sin(angle), 0, cos(angle)) * (125.0 - layer * 35.0)
			var height := rng.randf_range(0.025, 0.19 - layer * 0.03) * center.length()
			var color := Color("c3dbdf").lerp(Color("6082a0"), layer * 0.47)
			_peak(center, height, center.length() * rng.randf_range(0.08, 0.19), color, rng)
	var scenery := _surface(_geometry.commit(), preload("battle_scenery.gdshader"))
	for i in 4:
		_geometry.begin(Mesh.PRIMITIVE_TRIANGLES)
		var angle := i * PI / 2.0
		for side: float in [-1.0, 1.0]:
			var tower := Vector3(15 * side, -4, -29).rotated(Vector3.UP, angle)
			_pagoda(tower, 3 if side < 0 else 4)
			for offset: float in [8.8, 13.3]:
				_banner(Vector3(side * offset, 0, -HALF - 1.5).rotated(Vector3.UP, angle), angle)
		var group := MeshInstance3D.new()
		group.mesh = _geometry.commit()
		group.material_override = scenery
		add_child(group)
		_sides.append(group)
	_geometry.clear()


func update_visibility(eye: Vector3) -> void:
	# 两人始终在台内。镜头越过哪条边，就整组隐藏该边外的布景，角落可同时隐藏两组。
	for i in _sides.size():
		var outward := Vector3.FORWARD.rotated(Vector3.UP, i * PI / 2.0)
		_sides[i].visible = eye.dot(outward) < HALF


func set_eclipse(value: float) -> void:
	for mat in _materials:
		mat.set_shader_parameter("eclipse", value)


func _surface(mesh: Mesh, shader: Shader) -> ShaderMaterial:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = shader
	node.material_override = mat
	add_child(node)
	_materials.append(mat)
	return mat


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_geometry.set_color(color)
	for point: Vector3 in [a, b, c, a, c, d]:
		_geometry.add_vertex(point)


func _peak(center: Vector3, height: float, width: float, color: Color, rng: RandomNumberGenerator) -> void:
	var top := center + Vector3.UP * height
	var last := Vector3.RIGHT * width
	var ledge := top + last * 0.23
	for j in range(1, 9):
		var edge := Vector3.RIGHT.rotated(Vector3.UP, PI * j / 4.0) * width
		var next := top + edge * rng.randf_range(0.08, 0.32) - Vector3.UP * height * rng.randf_range(0.0, 0.22)
		if j == 8:
			next = top + Vector3.RIGHT * width * 0.23
		var base := center - Vector3.UP * 14.0
		_quad(base + last, base + edge, next, ledge, color.darkened(0.065 * (1 + sin(j * 0.8))))
		_quad(ledge, next, top, top, color.lightened(0.12))
		ledge = next
		last = edge


func _tier(base: Vector3, bottom: float, height: float, top: float, color: Color, lift := 0.0) -> void:
	for j in 4:
		var basis := Basis(Vector3.UP, PI * j / 2.0)
		var tint := color.darkened(0.09 * (j % 3))
		var crown := base + Vector3.UP * height
		for k: float in [-1.0, 1.0]:
			_quad(base + basis * Vector3(0, 0, bottom),
				base + basis * Vector3(k * bottom, lift, bottom),
				crown + basis * Vector3(k * top, 0, top),
				crown + basis * Vector3(0, 0, top), tint)


func _pagoda(pos: Vector3, floors: int) -> void:
	var dark := Color("354e69")
	_tier(pos - Vector3.UP * 12, 5, 12, 2.3, dark)
	for i in floors:
		var size := 2.15 - 0.2 * i
		_tier(pos, size, 1.65, size, dark)
		_tier(pos + Vector3.UP * 0.45, size + 0.04, 0.77, size + 0.04, Color("bd7155"))
		_tier(pos + Vector3.UP * 1.2, size * 1.72, 0.25, size * 1.73, Color("e2b474"), 0.54)
		_tier(pos + Vector3.UP * 1.45, size * 1.76, 1.2, size * 0.76, dark, 0.54)
		pos.y += 2.55
	_tier(pos, 1.5, 1.4, 0.14, dark)
	_tier(pos + Vector3.UP, 0.16, 1.7, 0, Color("ce985d"))


func _banner(base: Vector3, angle: float) -> void:
	var right := Vector3.RIGHT.rotated(Vector3.UP, angle)
	var top := base + Vector3.UP * 4.4
	_tier(base - Vector3.UP * 4, 0.085, 8.65, 0.065, Color("34435b"))
	_tier(top, 0.19, 0.6, 0, Color("f5bd69"))
	var side := right * 0.52
	var end := top - Vector3.UP * 3.3
	_quad(top - side, top + side, end + side, end - side, Color("ae453d"))
	_quad(end - side, end + side, end - Vector3.UP * 0.72, end, Color("ae453d"))
	var mid := top - Vector3.UP * 1.2 + Vector3.BACK.rotated(Vector3.UP, angle) * 0.09
	_quad(mid + Vector3.UP * 0.75, mid - side * 0.7, mid - Vector3.UP * 0.75, mid + side * 0.7, Color("ffdb88"))
