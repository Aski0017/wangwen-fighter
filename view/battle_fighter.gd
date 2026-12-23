extends Node3D
## 人偶以 +Z 为前方。脚、髋、手腕都是局部坐标，停顿时直接保留判定姿势。
const Fx := preload("battle_fx.gd")
const Tang := preload("battle_tangsan.gd")
const Status := preload("battle_status.gd")
const Art := preload("battle_relic.gd")
const INK := Color("18213b")
const TRIM := Color("ffcb70")

var accent: Color
var tang: Tang
var status: Status
var _jade: bool
var _outline := ShaderMaterial.new()
var _paints: Dictionary[Color, ShaderMaterial] = {}
var _rig := Node3D.new()
var _torso := Node3D.new()
var _head := Node3D.new()
var _scarf := Node3D.new()
var _weapon := Node3D.new()
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _boots: Array[Node3D] = []
var _slash := Node3D.new()
var _windup := Node3D.new()
var _aura := Node3D.new()
var _wings := Node3D.new()
var _shadow := Node3D.new()
var _guard: MeshInstance3D
var _range: MeshInstance3D
var _disk: MeshInstance3D
var _nova: MeshInstance3D
var _flash := 0


func _init(jade: bool, seed_capacity: int) -> void:
	_jade = jade
	accent = Fx.JADE if jade else Fx.IRIS
	var cloth := Color("118882") if jade else Color("5455bd")
	var silk := Color("34ddb4") if jade else Color("a98aff")
	_outline.shader = preload("battle_outline.gdshader")
	add_child(_rig)
	_rig.add_child(_torso)
	_torso.add_child(_scarf)
	_torso.add_child(_weapon)
	_torso.add_child(_head)

	# 束腰、交领、面甲，左右两套配色共用关节。
	_part(_torso, Vector3(0.52, 0.54, 0.35), Vector3(0, 0.28, 0), cloth, 0.65)
	_part(_torso, Vector3(0.5, 0.3, 0.39), Vector3(0, -0.15, 0), cloth, 1.35)
	_part(_torso, Vector3(0.46, 0.13, 0.39), Vector3.ZERO, INK)
	_box(_torso, Vector3(0.12, 0.12, 0.045), Vector3(0, 0, 0.21), TRIM).rotation.z = PI / 4
	_box(_torso, Vector3(0.12, 0.54, 0.04), Vector3(0, 0.28, 0.165), INK).rotation.z = -0.58
	_part(_torso, Vector3(0.36, 0.19, 0.34), Vector3(0, 0.56, 0), silk, 0.83)
	_part(_head, Vector3(0.39, 0.38, 0.39), Vector3(0, 0.8, 0), INK, 0.76)
	_part(_head, Vector3(0.32, 0.15, 0.34), Vector3(0, 0.96, -0.02), cloth, 1.44)
	_part(_head, Vector3(0.48, 0.035, 0.5), Vector3(0, 0.89, -0.02), TRIM)
	_part(_head, Vector3(0.13, 0.1, 0.13), Vector3(0, 1.06, -0.1), TRIM)
	if jade:
		_part(_head, Vector3(0.19, 0.13, 0.23), Vector3(0, 1.14, -0.14), INK, 0.68)
	else:
		_part(_head, Vector3(0.115, 0.48, 0.12), Vector3(0, 0.91, -0.32), INK, 1.56).rotation.x = 0.78
		_part(_head, Vector3(0.14, 0.11, 0.16), Vector3(0, 1.1, -0.15), silk)
		var crest := Art.new()
		for s: float in [-1, 1]:
			for i in 3:
				var tip := Vector3(s * (0.17 + i * 0.07), 0.51 - 0.084 * i, -0.21)
				crest.shard(Vector3(0, 0.08, -0.19), tip, Vector3.RIGHT * 0.062,
					Art.SEA if i == 1 else TRIM)
		crest.shard(Vector3(0, 0.07, -0.23), Vector3(0, 0.47, -0.23), Vector3.RIGHT * 0.093, Art.SEA)
		crest.bake(_torso)
	_box(_head, Vector3(0.075, 0.075, 0.075), Vector3(0, 0.947, 0.188), accent).rotation.z = PI / 4
	_scarf.position = Vector3(0, 0.58, -0.11)
	for side: float in [-1.0, 1.0]:
		var eye := _box(_head, Vector3(0.174, 0.04, 0.044), Vector3(side * 0.084, 0.8, 0.152), accent)
		eye.rotation = Vector3(0, side * 0.51, side * 0.33)
		var ear := _box(_head, Vector3(0.052, 0.098, 0.098), Vector3(side * 0.178, 0.805, -0.036), TRIM)
		ear.rotation.x = PI / 4
		_box(_head, Vector3(0.056, 0.053, 0.053), ear.position, cloth).rotation.x = PI / 4
		var tail := _box(_scarf, Vector3(0.115, 0.043, 0.74), Vector3(side * 0.13, 0, -0.35), silk)
		tail.rotation = Vector3(0.18 * side, -side * 0.28, side * 0.4)
		var shoulder := Vector3(side * 0.29, 0.43, 0)
		_part(_torso, Vector3(0.255, 0.18, 0.29), shoulder, TRIM, 1.24)
		_part(_torso, Vector3(0.29, 0.18, 0.31), shoulder + Vector3.UP * 0.036, cloth, 1.32)
		var seal := shoulder + Vector3(side * 0.172, 0.023, 0)
		_box(_torso, Vector3(0.057, 0.107, 0.107), seal, INK).rotation.x = PI / 4
		_box(_torso, Vector3(0.067, 0.064, 0.064), seal, accent).rotation.x = PI / 4
		_arms.append(_limb(_torso, 0.18, INK))
		_arms.append(_limb(_torso, 0.165, silk))
		_legs.append(_limb(_rig, 0.24, INK))
		_legs.append(_limb(_rig, 0.177, cloth))
		var boot := _part(_rig, Vector3(0.18, 0.17, 0.34), Vector3.ZERO, INK, 1.1)
		_boots.append(boot)
	if jade:
		_box(_weapon, Vector3(0.08, 0.08, 0.46), Vector3.ZERO, INK)
		_box(_weapon, Vector3(0.13, 0.34, 0.09), Vector3(0, 0, 0.2), TRIM)
		_box(_weapon, Vector3(0.095, 0.22, 1.13), Vector3(0, 0, 0.8), INK)
		_box(_weapon, Vector3(0.101, 0.034, 1.09), Vector3(0, -0.06, 0.8), accent)
	_build_effects()
	status = Status.new(seed_capacity)
	add_child(status)
	if not jade:
		tang = Tang.new()
		add_child(tang)


func _paint(color: Color) -> ShaderMaterial:
	if not _paints.has(color):
		var mat := ShaderMaterial.new()
		mat.shader = preload("battle_toon.gdshader")
		mat.set_shader_parameter("tint", color)
		mat.next_pass = _outline
		_paints[color] = mat
	return _paints[color]


func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return Fx.add_mesh(parent, mesh, _paint(color), at)


func _part(parent: Node3D, size: Vector3, at: Vector3, color: Color, taper := 1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 8
	mesh.rings = 0
	mesh.height = size.y
	mesh.bottom_radius = size.x * 0.5 * taper
	mesh.top_radius = size.x * 0.5
	var part := Fx.add_mesh(parent, mesh, _paint(color), at)
	part.scale.z = size.z / size.x
	return part


func _limb(parent: Node3D, width: float, color: Color) -> Node3D:
	var joint := Node3D.new()
	parent.add_child(joint)
	_part(joint, Vector3(width, 1.04, width), Vector3.ZERO, color, 0.78)
	_part(joint, Vector3(width, 0.14, width), Vector3(0, -0.29, 0), TRIM)
	_part(joint, Vector3(width * 0.97, 0.37, width), Vector3(0, -0.45, 0), INK, 0.9)
	return joint


func _link(joint: Node3D, a: Vector3, b: Vector3) -> void:
	joint.position = (a + b) / 2
	joint.quaternion = Quaternion(Vector3.UP, (a - b).normalized())
	joint.scale.y = a.distance_to(b)


func _build_effects() -> void:
	add_child(_shadow)
	Fx.orb(_shadow, Color("15203f77"), Vector3(1.17, 0.009, 0.73))
	Fx.arc(_shadow, accent, 0.047, 5.4).scale = Vector3.ONE * 0.6
	add_child(_slash)
	Fx.arc(_slash, accent, 0.55, 2.9, true)
	Fx.arc(_slash, Fx.WHITE, 0.08, 2.75, true).scale = Vector3.ONE * 1.01
	Fx.arc(_slash, accent, 0.07, 2.4, true).scale = Vector3.ONE * 0.83
	_torso.add_child(_windup)
	Fx.orb(_windup, Color(Fx.GOLD, 0.41), Vector3.ONE * 0.42)
	Fx.orb(_windup, Fx.WHITE, Vector3.ONE * 0.17)
	Fx.arc(_windup, Fx.GOLD, 0.11).scale = Vector3.ONE * 0.31
	add_child(_aura)
	_torso.add_child(_wings)
	_wings.position = Vector3(0, 0.38, -0.16)
	if _jade:
		for side: float in [-1.0, 1.0]:
			Fx.flame_wing(_wings, side)
	for i in 9:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 9.0)
		var flame := Fx.orb(_aura, Color(accent if i % 2 else Fx.GOLD, 0.62),
			Vector3(0.09, 0.55 + 0.31 * sin(i * 5.2), 0.085), dir * 0.55 + Vector3.UP * 0.53)
		flame.rotation.z = 0.25
	_guard = Fx.arc(self, accent.lightened(0.45), 0.065)
	_guard.position = Vector3(0, 1.14, 0.64)
	_guard.rotation.x = PI / 2
	_guard.scale = Vector3.ONE * 0.57
	_nova = Fx.arc(self, accent, 0.09)
	_nova.position.y = 0.11
	_range = Fx.arc(self, Color("ff493955"), 1.0, 2 * acos(MatchSim.HIT_ANGLE_COS))
	_range.position.y = 0.025
	_disk = Fx.arc(self, Color("ff493955"), 1.0)
	_disk.position.y = 0.026


func flash() -> void:
	_flash = 5


func sync(f: FighterState, foe: FighterState, debug: bool, frame: int, over: bool) -> void:
	position = f.position
	rotation.y = f.facing
	_shadow.position.y = 0.012 - position.y
	_shadow.scale = Vector3.ONE / (1.0 + position.y * 0.15)
	var phase := f.phase()
	_pose(f, phase, f.position.distance_to(foe.position))
	# 判胜后种子、毒等计时停止，动作和命中停顿仍会推进。
	status.visible = not over and f.action != &"cinematic"
	if status.visible:
		status.sync(f)
	if tang != null:
		# 只播完已经命中的这一击，避免预读的下一招在判胜后重新亮起。
		tang.visible = status.visible or (over and f.hp > 0 and f.hit_done and phase == "active")
		if tang.visible:
			tang.sync(f, foe, _rig.transform * _torso.transform * _weapon.position, frame, debug)
	_guard.visible = f.action in [&"guard", &"guard_stun"]
	_aura.visible = f.action in [&"charge", &"dash"] or f.burn_timer > 0
	_wings.visible = _jade and f.awakened()
	if _wings.visible:
		var spread := smoothstep(0.0, MatchSim.AWAKEN_FRAMES * 0.7, f.action_frame) if f.action == &"awaken" else 1.0
		_wings.scale = Vector3.ONE * maxf(0.01, spread)
		_wings.rotation = Vector3(0.11 * sin(f.awaken_timer * 0.14), -_torso.rotation.y, 0)
	_aura.rotation.y = f.action_frame * 0.12
	_aura.scale.y = 1.45 + 0.45 * sin(f.action_frame * 0.32)
	_weapon.visible = _jade and not f.light() and f.action != &"cinematic"
	var nova := _jade and f.action == &"special" and f.special.kind == "nova"
	_nova.visible = nova and phase == "active"
	if _nova.visible:
		_nova.scale = Vector3.ONE * f.special.radius
	_slash.visible = phase == "active" and (_jade or f.action == &"throw") and not nova and not (f.action == &"special" and f.special.kind == "blink")
	_slash.position.y = 1.15
	_slash.rotation.z = 0.38 if f.hit_index % 2 == 0 else -0.38
	_slash.scale = Vector3.ONE * (1.83 if _weapon.visible else 1.28)
	_windup.visible = phase == "startup" and (_jade or not over)
	_windup.rotation.x = f.action_frame * 0.22 + f.charged * 0.15
	_windup.scale = Vector3.ONE * (0.72 + f.charged * 0.025 if f.action == &"special" else 0.78)
	_disk.visible = debug and _nova.visible
	_disk.scale = _nova.scale
	_range.visible = debug and _slash.visible
	if _range.visible:
		var reach := MatchSim.THROW_RANGE
		if f.action == &"attack":
			reach = f.hit_reach() + MatchSim.BODY_RADIUS
		elif f.action == &"special":
			_range.visible = f.special.kind == "strike"
			reach = f.special.reach + MatchSim.BODY_RADIUS
		_range.scale = Vector3.ONE * reach
	var intensity := _flash * 0.14 if _flash > 0 else (0.33 if f.invuln > 0 else 0.0)
	for paint in _paints.values():
		paint.set_shader_parameter("flash", intensity)
	_flash = maxi(_flash - 1, 0)


func _pose(f: FighterState, phase: String, gap: float) -> void:
	var beat := float(f.action_frame)
	var stride := sin(beat * 0.37) if f.action == &"move" else 0.0
	var lean := 0.09
	var twist := -0.32
	var hip := Vector3(0, 0.88 + 0.018 * sin(beat * 0.1), 0)
	var fist := Vector3(-0.4, 0.23, 0.34)
	var off := Vector3(0.2, 0.52, 0.55)
	var blade := Vector3(0.26, -2.65, 0.1)
	var fall := 0.0
	# 贴身时缩短架势，避免前臂在俯拍下穿进另一人的轮廓。
	var tight := 1.0 - smoothstep(0.8, 2.2, gap) if f.action in [&"idle", &"move"] else 0.0
	hip.z -= 0.16 * tight
	fist.z -= 0.15 * tight
	off.z -= 0.35 * tight
	match phase:
		"startup":
			hip += Vector3(0, -0.12, -0.14)
			lean = -0.19
			twist = -0.94
			fist = Vector3(-0.55, 0.79, -0.19)
			blade = Vector3(-0.45, -2.55, 0)
		"active":
			hip += Vector3(0, -0.1, 0.29)
			lean = 0.39
			twist = 0.35
			fist = Vector3(-0.26, 0.56, 0.73)
			off = Vector3(0.53, 0.14, -0.28)
			blade = Vector3(-0.36, -0.36, 0)
		"recovery":
			var recovery := MatchSim.THROW_RECOVERY
			if f.action == &"attack":
				recovery = f.current_hit().recovery
			elif f.action == &"special":
				recovery = f.special.recovery
			var u := smoothstep(recovery * 0.35, recovery, beat - _active_end(f))
			hip.y -= 0.15 * (1 - u)
			lean = lerpf(0.58, lean, u)
			twist = lerpf(0.58, twist, u)
			fist = Vector3(-0.39, -0.03, 0.36).lerp(fist, u)
			blade = Vector3(0.11, -1.32, 0).lerp(blade, u)
	if not _jade and f.action == &"attack" and phase == "active":
		match f.move_id:
			"combo_1":
				twist = 0.49 if f.hit_index % 2 == 0 else -0.49
				if f.hit_index % 2:
					off = Vector3(0.25, 0.53, 0.74)
					fist = Vector3(-0.42, 0.13, -0.22)
			"combo_2":
				twist = 0.0
				var extension := 0.31 if f.current_hit().effect == "pull" else 0.77
				fist = Vector3(-0.3, 0.42, extension)
				off = Vector3(0.3, 0.42, extension)
			"combo_3":
				lean = 0.65
				off.x = 0.7
	match f.action:
		&"detonate":
			fist = Vector3(-0.11, 0.66, 0.53)
			off = Vector3(0.11, 0.51, 0.56)
			twist = 0.0
		&"rooted":
			hip.y -= 0.14
			lean = -0.21
			off = Vector3(0.51, 0.16, 0.12)
		&"move", &"dash", &"step", &"jump":
			lean = lerpf(0.26, 0.09, tight) if f.action == &"move" else 0.54
			fist.z = -0.39
			off.z -= stride * 0.29 * (1.0 - tight)
		&"guard", &"guard_stun":
			hip.y -= 0.11
			fist = Vector3(0.05, 0.71, 0.41)
			off = Vector3(-0.09, 0.59, 0.48)
			blade = Vector3(0.92, -1.5, 0)
		&"hit", &"guard_broken", &"launched":
			lean = -0.57
			off = Vector3(0.56, 0.13, 0.04)
			fall = 0.51 if f.action == &"launched" else 0.0
		&"charge", &"stance":
			hip.y -= 0.19
			lean = 0.43
			off.y = 0.12
		&"awaken", &"cinematic":
			if f.action == &"cinematic" and f.cinematic_timer == 0:
				lean = -0.34
			else:
				fist = Vector3(-0.35, 0.6, 0.61)
				off = Vector3(0.25, 0.47, 0.63)
				twist = 0
		&"down", &"ko", &"getup":
			fall = 1.0 - beat / MatchSim.GETUP_FRAMES if f.action == &"getup" else 1.0
			lean = 0.0
	_rig.rotation.x = -PI / 2 * fall
	_rig.position = Vector3(0, 0.29, 0.76) * fall
	_torso.position = hip
	_torso.rotation = Vector3(lean, twist, 0.0)
	_head.rotation.y = -twist * 0.74
	_scarf.rotation.x = -0.32 + 0.15 * sin(beat * 0.21) + lean
	_weapon.position = fist
	_weapon.rotation = blade
	_windup.position = fist
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var hand := fist if i == 0 else off
		var shoulder := Vector3(side * 0.29, 0.43, 0)
		var elbow := (shoulder + hand) / 2 + Vector3(side * 0.11, -0.21, -0.1)
		_link(_arms[i * 2], shoulder, elbow)
		_link(_arms[i * 2 + 1], elbow, hand)
		var step := 0.31 + 0.43 * stride * (1.0 - tight)
		var foot := Vector3(side * 0.245, 0.1, side * lerpf(step, 0.11, tight) - 0.10 * tight)
		if f.action == &"move":
			foot.y += maxf(0, side * cos(beat * 0.37)) * 0.2
		elif f.airborne() or f.action == &"dash":
			foot.y += 0.19
			foot.z -= 0.34
		var thigh := hip + Vector3(side * 0.115, -0.085, 0)
		var knee := (thigh + foot) / 2 + Vector3(side * 0.045, 0.02, 0.2)
		_link(_legs[i * 2], thigh, knee)
		_link(_legs[i * 2 + 1], knee, foot)
		_boots[i].position = foot + Vector3.BACK * 0.055


func _active_end(f: FighterState) -> int:
	if f.action == &"attack":
		return f.hit_startup() + f.current_hit().active
	if f.action == &"special":
		return f.special.startup + f.special.active
	return MatchSim.THROW_STARTUP + MatchSim.THROW_ACTIVE
