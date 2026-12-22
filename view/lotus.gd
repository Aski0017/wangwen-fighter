class_name Lotus
extends Node3D
## 占位火莲：两圈花瓣，按进度合拢、旋转、绽放。

var _petals: Array[Node3D] = []


func _init(inner: Color, outer: Color) -> void:
	for ring in 2:
		for n in 8:
			var pivot := Node3D.new()
			pivot.rotation.y = TAU * (n + ring * 0.5) / 8
			var mesh := PrismMesh.new()
			mesh.size = Vector3(0.42, 0.9, 0.08)
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.albedo_color = inner if ring == 0 else outer
			var tilt := Node3D.new()
			pivot.add_child(tilt)
			DebugFighter._add(tilt, mesh, mat, Vector3(0, 0.45, 0))
			add_child(pivot)
			_petals.append(tilt)


## progress 从 0 到 1：前七成缓慢旋转，最后绽放。
func show_progress(progress: float) -> void:
	var bloom := smoothstep(0.7, 1.0, progress)
	rotation.y = progress * 7.0
	scale = Vector3.ONE * (0.35 + 0.45 * smoothstep(0.0, 0.5, progress) + bloom * 3.5)
	for n in _petals.size():
		_petals[n].rotation.x = lerpf(0.25 if n < 8 else 0.55, 1.1 if n < 8 else 1.4, bloom)
