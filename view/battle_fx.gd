extends Node3D
## 所有特效随 sync 推进。网格顶点色用于刀光、火莲和冲击碎片。

const JADE := Color("26ffcb")
const IRIS := Color("9475ff")
const GOLD := Color("ffbd51")
const WHITE := Color("fffedf")


static func add_mesh(parent: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.position = at
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	# 与开场的投影共用透明管线，避免第一次显示亮芯时编译新着色器。
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


static func orb(parent: Node3D, color: Color, size: Vector3, at := Vector3.ZERO) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 12
	sphere.rings = 6
	var node := add_mesh(parent, sphere, flat(color), at)
	node.scale = size
	return node


static func _colored(parent: Node3D, surface: SurfaceTool) -> MeshInstance3D:
	var mat := flat(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	return add_mesh(parent, surface.commit(), mat)


static func _strip(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inner: Color, outer: Color) -> void:
	for pt: Vector3 in [a, b, c, a, c, d]:
		st.set_color(inner if pt == a or pt == d else outer)
		st.add_vertex(pt)


## 单位半径，圆弧以角色的正前方 +Z 为中心。
static func arc(parent: Node3D, color: Color, width: float, span := TAU, taper := false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge := Vector3.BACK.rotated(Vector3.UP, -span * 0.5)
	var inside := edge * (1.0 if taper else 1.0 - width)
	for i in range(1, 49):
		var u := i / 48.0
		var tip := Vector3.BACK.rotated(Vector3.UP, span * (u - 0.5))
		var base := tip * (1.0 - width * (sin(PI * u) if taper else 1.0))
		_strip(st, inside, edge, tip, base, Color(color, 0.0 if taper else color.a), color)
		edge = tip
		inside = base
	return _colored(parent, st)


static func burst(parent: Node3D, color: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 19:
		var dir := Vector3.UP.rotated(Vector3.FORWARD, i * TAU / 19)
		var side := dir.cross(Vector3.FORWARD) * (0.095 if i % 3 == 0 else 0.035)
		var tip := dir * (0.55 + 0.48 * cos(i * 4.2))
		_strip(st, dir * 0.06, dir * 0.25 + side, tip, dir * 0.25 - side, WHITE, color)
	return _colored(parent, st)


## 以肩胛为原点，两层弯曲火羽在翼尖收束。局部 -Z 指向角色背后。
static func flame_wing(parent: Node3D, side: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var u := i / 6.0
		var start := Vector3(side * 0.14, -0.12 * u, 0)
		var bend := Vector3(side * (1.02 - 0.5 * u), 0.52 - u * 0.74, -0.5)
		var tip := Vector3(side * (1.62 - u * 0.9), 1.34 - 1.55 * u, -0.68 - 0.29 * u)
		for layer in 2:
			var core := Color(WHITE, 0.98) if layer else Color(JADE, 0.95)
			var edge := Color(GOLD, 0.92) if layer else Color("09b99566")
			var prev := start
			var lip := start
			for n in range(1, 10):
				var t := n / 9.0
				var spine := start.bezier_interpolate(bend, bend, tip, t)
				var flare := sin(PI * t)
				var next := spine + Vector3(side * 0.07, -0.25, -0.08) * flare * (0.26 if layer else 1.0)
				_strip(st, prev, lip, next, spine, core, edge)
				prev = spine
				lip = next
	return _colored(parent, st)


static func projectile(p: Projectile, color: Color, item: bool) -> Node3D:
	var node := Node3D.new()
	if p.special.hits > 1:
		var colors: Array[Color] = [color, Color("ff682b"), WHITE, Color("b354ff")]
		for i in 4:
			var ring := arc(node, colors[i], 0.17, PI * 0.55, true)
			ring.rotation.y = i * PI / 2
			ring.rotation.x = 0.16
			ring.scale = Vector3.ONE * p.special.radius
	elif item:
		var diameter := Vector3.ONE * p.special.radius * 2
		orb(node, Color(color, 0.65), diameter)
		orb(node, WHITE, diameter * 0.7)
		orb(node, Color(color, 0.47), diameter * Vector3(0.7, 0.68, 1.9), -Vector3.BACK * p.special.radius)
	else:
		var wave := arc(node, GOLD if p.guard_crush else color, 0.55, PI, true)
		wave.scale = Vector3.ONE * p.special.radius
		wave.rotation.z = 1.15
		var rim := arc(wave, WHITE, 0.095, PI, true)
		rim.scale = Vector3.ONE * 1.01
	return node


## 每片花瓣沿中脊折成两面，内外三层错开。
static func lotus(parent: Node3D, dark: bool) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var color := Color("ed3aff") if dark else JADE
	var edge := Color("ff6434") if dark else WHITE
	for layer in 3:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 9:
			var angle := TAU * (i + 0.5 * layer) / 9
			var out := Vector3.BACK.rotated(Vector3.UP, angle)
			var side := Vector3.RIGHT.rotated(Vector3.UP, angle)
			for sign_x: float in [-1.0, 1.0]:
				var last := Vector3.ZERO
				var last_edge := Vector3.ZERO
				for n in range(1, 11):
					var t := n / 10.0
					var bulge := sin(t * PI)
					var p := out * (t * (0.52 + layer * 0.43) + bulge * 0.16)
					p.y = t * t * (1.45 - layer * 0.39) + bulge * 0.12
					var lip := p + (side * sign_x * (0.22 + 0.09 * layer) + Vector3.UP * 0.14) * bulge
					_strip(st, last, last_edge, lip, p, color.lerp(edge, t * 0.6), edge)
					last = p
					last_edge = lip
		_colored(root, st)
	for i in 3:
		var halo := arc(root, Color(color.lerp(edge, 0.5 * i), 0.9), 0.022, TAU * 0.82, true)
		halo.rotation = Vector3(0.42 + i * 0.5, i * 2.1, 0.0)
		halo.position.y = 0.6
		halo.scale = Vector3.ONE * (1.38 + i * 0.19)
	for i in 36:
		var a := i * 2.4
		var mote := orb(root, edge if i % 2 else color, Vector3(0.033, 0.15, 0.033),
			Vector3(sin(a) * 1.62, 0.7 + 1.13 * sin(i * 7.0), cos(a) * 1.62))
		mote.rotation.z = 0.55
	return root
