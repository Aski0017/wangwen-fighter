class_name DebugFighter
extends Node3D
## 占位人偶：胶囊身体加手臂，用姿势区分前摇、判定、收招。

var color: Color
var _body := Node3D.new()
var _arm := Node3D.new()
var _weapon: MeshInstance3D
var _skin: StandardMaterial3D
var _arm_mat: StandardMaterial3D
var _range: MeshInstance3D
var _flash := 0
var _wings := Node3D.new()
var _roots := Node3D.new()
var _cage := Node3D.new()
var _spear := Node3D.new()
var _trident: DebugTrident
var _seeds: Array[MeshInstance3D] = []


func _init(body_color: Color, weapon_length: float) -> void:
	color = body_color
	_skin = _mat(color)
	_arm_mat = _mat(color.lightened(0.35))
	add_child(_body)
	var torso := CapsuleMesh.new()
	torso.radius = 0.32
	torso.height = 1.25
	_add(_body, torso, _skin, Vector3(0, 0.75, 0))
	var head := SphereMesh.new()
	head.radius = 0.22
	head.height = 0.44
	_add(_body, head, _mat(Color(0.95, 0.85, 0.75)), Vector3(0, 1.6, 0))
	var nose := BoxMesh.new()
	nose.size = Vector3(0.3, 0.08, 0.12)
	_add(_body, nose, _mat(Color(0.1, 0.1, 0.12)), Vector3(0, 1.64, 0.18))
	_arm.position = Vector3(-0.35, 1.2, 0)
	_body.add_child(_arm)
	var arm := BoxMesh.new()
	arm.size = Vector3(0.16, 0.16, 0.7)
	_add(_arm, arm, _arm_mat, Vector3(0, 0, 0.35))
	if weapon_length > 0.0:
		var blade := BoxMesh.new()
		blade.size = Vector3(0.3, 0.06, weapon_length)
		_weapon = _add(_arm, blade, _mat(Color(0.16, 0.17, 0.2)), Vector3(0, 0, 0.6 + weapon_length / 2))
	for side: float in [-1.0, 1.0]:
		var wing := PrismMesh.new()
		wing.size = Vector3(0.7, 1.5, 0.05)
		var wing_mat := _mat(Color(1.0, 0.5, 0.15))
		wing_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var w := _add(_wings, wing, wing_mat, Vector3(side * 0.65, 1.45, -0.35))
		w.rotation_degrees = Vector3(0, side * 25, -side * 50)
	_body.add_child(_wings)
	_wings.visible = false
	var ring := CylinderMesh.new()
	ring.top_radius = 1.0
	ring.bottom_radius = 1.0
	ring.height = 0.02
	var ring_mat := _mat(Color(1, 0.2, 0.2, 0.3))
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_range = _add(self, ring, ring_mat, Vector3(0, 0.03, 0))
	_range.visible = false
	_build_vines(_roots, 0.52)
	_build_vines(_cage, 1.0)
	add_child(_spear)
	var shaft := BoxMesh.new()
	shaft.size = Vector3(0.12, 0.12, 0.9)
	_add(_spear, shaft, _mat(Color(0.18, 0.64, 1.0)), Vector3(0, 0, 0.45))
	var tip := CylinderMesh.new()
	tip.top_radius = 0.0
	tip.bottom_radius = 0.28
	tip.height = 0.2
	_add(_spear, tip, _mat(Color(0.65, 1.0, 1.0)), Vector3(0, 0, 0.9)).rotation.x = PI / 2
	_spear.position.y = 1.0


func _build_vines(parent: Node3D, radius: float) -> void:
	add_child(parent)
	var vine := _mat(Color(0.1, 0.42, 0.95))
	vine.emission = Color(0.04, 0.25, 0.6)
	for i in 8:
		var bar := CylinderMesh.new()
		bar.top_radius = 0.01
		bar.bottom_radius = 0.07
		bar.height = 1.7
		var a := TAU * i / 8
		_add(parent, bar, vine, Vector3(cos(a) * radius, 0.85, sin(a) * radius))
	for h: float in [0.08, 0.7, 1.25]:
		var ring := TorusMesh.new()
		ring.inner_radius = radius - 0.04
		ring.outer_radius = radius + 0.04
		_add(parent, ring, vine, Vector3(0, h, 0))


func _sync_status(s: FighterState) -> void:
	_roots.visible = s.action == &"rooted"
	_roots.rotation.y = s.action_frame * 0.04
	while _seeds.size() < s.seeds:
		var seed_mesh := SphereMesh.new()
		seed_mesh.radius = 0.085
		seed_mesh.height = 0.23
		var seed_mat := _mat(Color(0.2, 1.0, 0.65))
		seed_mat.emission = Color(0.1, 0.6, 0.4)
		_seeds.append(_add(self, seed_mesh, seed_mat, Vector3.ZERO))
	for n in _seeds.size():
		_seeds[n].visible = n < s.seeds
		_seeds[n].position = Vector3((n - (s.seeds - 1) * 0.5) * 0.24, 2.12, 0)
	var active := s.action == &"special" and s.phase() == "active"
	_spear.visible = active and s.special.kind == "line" and s.special.cinematic == 0
	if _spear.visible:
		_spear.scale = Vector3(s.special.width, 1.0, s.special.reach)
	_cage.visible = active and s.special.kind == "cage"
	if _cage.visible:
		_cage.position = (s.cage_center - s.position).rotated(Vector3.UP, -s.facing)
		_cage.position.y = -s.position.y
		_cage.scale = Vector3(s.special.radius, 1.0, s.special.radius)


func sync(s: FighterState, debug: bool) -> void:
	position = s.position
	rotation.y = s.facing
	_sync_status(s)
	var target := _pose(s)
	# 停顿时冻结姿势，只做细微抖动
	if s.hitstop == 0:
		var weight := 0.7 if s.phase() == "active" else 0.35
		_arm.rotation = _arm.rotation.lerp(target["arm"], weight)
		_arm.position.z = lerpf(_arm.position.z, target["reach"], weight)
		_body.rotation = _body.rotation.lerp(target["body"], 0.35)
		_body.position = _body.position.lerp(target["offset"], 0.35)
	elif s.action in [&"hit", &"launched", &"guard_stun"]:
		_body.position.x = 0.06 if s.hitstop % 2 == 0 else -0.06
	_flash = maxi(_flash - 1, 0)
	if _weapon != null:
		_weapon.visible = not s.light()
	var sea := DebugTrident.applies_to(s)
	if sea and _trident == null:
		_trident = DebugTrident.new()
		add_child(_trident)
	if _trident != null:
		_trident.sync(s)
	_wings.visible = s.awakened() and not sea
	_wings.scale.y = 1.0 + 0.12 * sin(s.awaken_timer * 0.3)
	var emit := Color.BLACK
	if _flash > 0:
		emit = Color.WHITE
	elif sea and s.action == &"awaken":
		emit = DebugTrident.SEA
	elif sea and s.action == &"special" and s.special == s.data.specials["awaken_ultimate"]:
		emit = DebugTrident.GOLD if s.phase() == "startup" else DebugTrident.SEA
	elif sea and s.action == &"special" and s.special.kind == "nova" and s.phase() == "active":
		emit = DebugTrident.GOLD if s.special.root_frames > 0 else DebugTrident.SEA
	elif s.action == &"special" and s.special.kind == "lunge":
		emit = Color(1.0, 0.04, 0.1) if s.phase() == "active" else Color(0.42, 0.01, 0.05)
	elif s.phase() == "active":
		emit = Color(0.9, 0.35, 0.1)
	elif s.action == &"awaken" or (s.action == &"special" and s.charged > 0 and s.charged % 6 < 3):
		emit = Color(1.0, 0.45, 0.1)
	elif s.burn_timer > 0 and s.burn_timer % 10 < 4:
		emit = Color(0.8, 0.2, 0.0)
	elif s.poison_timer > 0 and s.poison_timer % 24 < 12:
		emit = Color(0.46, 0.08, 0.68)
	elif s.action == &"charge":
		emit = Color(0.1, 0.5, 0.9) * (0.6 + 0.4 * sin(s.action_frame * 0.4))
	elif s.action == &"guard_broken":
		emit = Color(0.6, 0.5, 0.0)
	_skin.emission = emit
	_arm_mat.emission = emit
	visible = s.invuln == 0 or s.action in [&"step", &"awaken"] or s.invuln % 4 < 2
	_range.visible = debug and s.phase() == "active"
	if _cage.visible or _spear.visible or (s.action == &"special" and s.special.kind == "line"):
		_range.visible = false
	if _range.visible:
		var r := MatchSim.THROW_RANGE
		if s.action == &"attack":
			r = s.hit_reach() + MatchSim.BODY_RADIUS
		elif s.action == &"special":
			r = s.special.radius if s.special.kind == "nova" else s.special.reach + MatchSim.BODY_RADIUS
		_range.scale = Vector3(r, 1, r)


func flash() -> void:
	_flash = 5


func _pose(s: FighterState) -> Dictionary:
	var arm := Vector3(1.1, 0.0, 0.0)
	var body := Vector3.ZERO
	var offset := Vector3.ZERO
	var reach := 0.0
	var side := 1.0 if s.hit_index % 2 == 0 else -1.0
	match s.action:
		&"attack", &"throw", &"special":
			match s.phase():
				"startup":
					arm = Vector3(-0.9, -1.5 * side, 0.0)
					body = Vector3(-0.15, -0.5 * side, 0)
				"active":
					arm = Vector3(0.05, 0.25 * side, 0.0)
					body = Vector3(0.3, 0.45 * side, 0)
					reach = 0.45
				"recovery":
					arm = Vector3(0.8, 0.9 * side, 0.0)
					body = Vector3(0.15, 0.3 * side, 0)
		&"move", &"dash":
			body = Vector3(0.5 if s.action == &"dash" else 0.12, 0, 0)
		&"step":
			var local := s.step_dir.rotated(Vector3.UP, -s.facing)
			body = Vector3(local.z * 0.5, 0, -local.x * 0.5)
		&"guard", &"guard_stun":
			arm = Vector3(-0.7, 0.9, 0)
			body = Vector3(-0.1, 0, 0)
		&"awaken":
			arm = Vector3(-1.4, 0, 0)
			offset.y = 0.4
		&"detonate":
			arm = Vector3(-0.35, 0.8, 0)
			reach = 0.45
		&"stance":
			body = Vector3(0.6, 0, 0)
		&"cinematic":
			if s.cinematic_timer > 0:
				arm = Vector3(-0.1, 0.4, 0)
				reach = 0.3
			else:
				body = Vector3(-0.25, 0, 0)
		&"charge":
			arm = Vector3(0.6, -0.8, 0)
			offset.y = -0.12
		&"hit", &"guard_broken", &"rooted":
			body = Vector3(-0.45, 0, 0)
		&"launched":
			body = Vector3(-1.1, 0, 0)
			offset.y = 0.2
		&"down", &"ko":
			body = Vector3(-PI / 2, 0, 0)
			offset.y = 0.3
	return {"arm": arm, "body": body, "offset": offset, "reach": reach}


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.emission_enabled = true
	m.emission = Color.BLACK
	return m


static func _add(parent: Node3D, mesh: PrimitiveMesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	mesh.material = mat
	n.mesh = mesh
	n.position = at
	parent.add_child(n)
	return n
