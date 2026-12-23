extends Node3D
## 唐三的常规招式。局部 +Z 朝前，地面刻线给出招式本体范围，
## F1 额外标出对手中心可被命中的区域。
const Art := preload("battle_relic.gd")
const Fx := preload("battle_fx.gd")
const DEBUG := Color("ff493955")
const SECTOR := 2.0 * acos(MatchSim.HIT_ANGLE_COS)

var weapon: MeshInstance3D
var halo: MeshInstance3D
var palm := Node3D.new()
var bind: MeshInstance3D
var coil: MeshInstance3D
var legs: MeshInstance3D
var thrust: MeshInstance3D
var spear: MeshInstance3D
var cast: MeshInstance3D
var wind := Node3D.new()
var wave: MeshInstance3D
var cage: MeshInstance3D
var mark: MeshInstance3D
var circle: MeshInstance3D
var lane: MeshInstance3D
var sector: MeshInstance3D
var _disk: MeshInstance3D
var _box: MeshInstance3D
var _near: MeshInstance3D
var _fan: MeshInstance3D
var _bow: MeshInstance3D
var _last_target := Vector3.ZERO
var _last_frame := -2
var framing: Array[Vector3] = []


func _init() -> void:
	var fork := Art.new()
	fork.trident()
	weapon = fork.bake(self)
	var crown := Art.new()
	crown.seal(Art.GOLD, 18)
	halo = crown.bake(self)
	halo.position.y = 0.055
	Fx.arc(halo, Art.SEA, 0.035).scale *= 0.82
	_build_combos()
	_build_ranged()
	_build_fields()
	sector = Fx.arc(self, Color(Art.ICE, 0.8), 0.024, SECTOR)
	sector.position.y = 0.06
	_fan = Fx.arc(self, DEBUG, 1.0, SECTOR)
	_fan.position.y = 0.025
	_near = Fx.arc(self, DEBUG, 1.0, TAU - SECTOR)
	_near.rotation.y = PI
	_near.scale *= 0.9
	_near.position.y = 0.025


func _build_combos() -> void:
	add_child(palm)
	for i in 3:
		var ring := Fx.arc(palm, Art.ICE if i == 1 else Art.SEA, 0.19, 1.9, true)
		ring.rotation.y = (i - 1) * 0.23
		ring.rotation.z = (i - 1) * 0.27
		ring.scale *= 1.0 - i * 0.115
	var hand := Art.new()
	hand.shard(Vector3(0, 0, 0.15), Vector3(0, 0.08, 0.75), Vector3.RIGHT * 0.213, Art.SEA, 0.62)
	for i in 4:
		var x := float(i - 1.5) * 0.081
		hand.shard(Vector3(x, 0.04, 0.49), Vector3(x * 1.32, 0.17, 0.99 - absf(x + 0.04)),
			Vector3.RIGHT * 0.051, Art.ICE, 0.65)
	hand.shard(Vector3(0, 0, 0.36), Vector3(0.29, 0.12, 0.65), Vector3.BACK * 0.083, Art.ICE)
	hand.bake(palm)
	var cords := Art.new()
	var spider := Art.new()
	for s: float in [-1, 1]:
		for i in 3:
			var h := 0.48 + 0.26 * i
			cords.strand(Vector3(0.22 * s, 1.14, 0), Vector3((1.48 + 0.51 * i) * s, h + 1, 0.26),
				Vector3((-0.94 + i * 0.46) * s, h - 0.5, 0.73), Vector3(0.38 * s, h, 1),
				Vector3(s * 0.093, 0.076, 0), [Art.BLUE, Art.SEA, Art.VINE][i])
		for i in 4:
			var base := Vector3(s * 0.15, 1.29 - i * 0.06, -0.13)
			var knee := Vector3(s * (0.65 + 0.31 * i), 2.15 - i * 0.5, -0.28 + 0.16 * i)
			var tip := Vector3(s * (0.12 + 0.21 * i), 1.65 - i * 0.4, 1.0 - i * 0.08)
			spider.shard(base, knee, Vector3.UP * 0.16, Fx.IRIS)
			spider.shard(knee, tip, Vector3.RIGHT * 0.14, Art.VENOM, 0.22)
			spider.shard(knee - Vector3.UP * 0.13, knee + Vector3.UP * 0.17, Vector3.RIGHT * 0.12, Art.GOLD)
	bind = cords.bake(self)
	var knot := Art.new()
	knot.vines(7, 1.81)
	coil = knot.bake(self)
	coil.scale = Vector3(0.93, 1, 0.93)
	legs = spider.bake(self)


func _build_ranged() -> void:
	var bow := Art.new()
	var lance := Art.new()
	var dash := Art.new()
	for s: float in [-1, 1]:
		bow.shard(Vector3.ZERO, Vector3(0.67 * s, 0.09, -0.28), Vector3.UP * 0.13, Art.GOLD)
		bow.strand(Vector3(0.67 * s, 0.09, -0.28), Vector3(0.51 * s, 0, -0.32),
			Vector3(0.4 * s, 0, -0.39), Vector3.FORWARD * 0.42, Vector3.UP * 0.019, Art.SEA)
		lance.strand(Vector3.ZERO, Vector3(0.95 * s, 0.38, 0.27), Vector3(-0.6 * s, -0.18, 0.72),
			Vector3.BACK, Vector3(0.078, 0.058, 0), Art.SEA)
		lance.shard(Vector3.BACK * 0.7, Vector3(s * 0.41, 0, 0.82), Vector3.UP * 0.13, Art.BLUE)
		for i in 3:
			var start := Vector3(s * 0.26, 1.4 - i * 0.27, 0.76)
			dash.shard(start, start + Vector3(s * (0.24 + i * 0.095), 0.14, -1.93),
				Vector3(0.084, 0.09, 0), Art.RED, 0.23)
	bow.shard(Vector3.FORWARD * 0.56, Vector3.BACK * 0.54, Vector3.RIGHT * 0.144, Art.BLUE)
	_bow = bow.bake(self)
	_bow.position = Vector3(0, 1.08, 0.7)
	lance.shard(Vector3.ZERO, Vector3.BACK * 0.83, Vector3.RIGHT * 0.087, Art.BLUE)
	lance.shard(Vector3.BACK * 0.68, Vector3.BACK, Vector3.RIGHT * 0.31, Art.ICE)
	spear = lance.bake(self)
	spear.position.y = 1.04
	thrust = dash.bake(self)
	var fork := Art.new()
	fork.trident()
	cast = fork.bake(self)
	cast.rotation.x = PI / 2
	lane = _lane(Art.SEA, 0.036)
	_box = _lane(DEBUG, 0.5)


func _lane(color: Color, thickness: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x: float in [-0.5, 0.5 - thickness]:
		Fx._strip(st, Vector3(x, 0, 0), Vector3(x + thickness, 0, 0),
			Vector3(x + thickness, 0, 1), Vector3(x, 0, 1), color, color)
	Fx._strip(st, Vector3(-0.5, 0, 0.991), Vector3(0.5, 0, 0.991),
		Vector3(0.5, 0, 1), Vector3(-0.5, 0, 1), color, color)
	var node := Fx._colored(self, st)
	node.position.y = 0.045
	return node


func _build_fields() -> void:
	var reticle := Art.new()
	reticle.seal(Art.GOLD, 12)
	mark = reticle.bake(self)
	Fx.arc(mark, Color("ffbf4066"), 0.19).scale *= 0.97
	Fx.arc(mark, Art.ICE, 0.023).scale *= 0.81
	circle = Fx.arc(self, Art.SEA, 0.025)
	_disk = Fx.arc(self, DEBUG, 1.0)
	var bars := Art.new()
	bars.vines(12, 2.28)
	cage = bars.bake(self)
	var foam := Art.new()
	foam.surf()
	wave = foam.bake(self)
	add_child(wind)
	for i in 3:
		var ring := Fx.arc(wind, Art.ICE if i == 1 else Art.GOLD, 0.038 if i != 1 else 0.018)
		ring.scale *= 0.95 - i * 0.085
		ring.rotation.x = 0.16 * (i - 1)
		ring.position.y = 0.16
	var gold := Art.new()
	gold.seal(Art.GOLD, 24)
	gold.bake(wind)


func sync(f: FighterState, foe: FighterState, hand: Vector3, frame: int, debug: bool) -> void:
	framing.clear()
	var phase := f.phase()
	var active := phase == "active"
	var ready := phase == "startup"
	var casting := f.action == &"special"
	var s := f.special
	var kind := s.kind if casting else ""
	var combo := f.move_id if f.action == &"attack" else ""
	var thrown := kind == "line" and s.ends_awaken
	_sync_weapon(f, hand, frame, thrown, active, combo)
	_sync_melee(f, foe, combo, kind, ready, active, debug)
	_sync_fields(f, foe, frame, kind, ready, active, debug)
	_last_target = foe.position
	_last_frame = frame
	_bow.visible = kind == "dart" and f.charged > 0 and phase != "recovery"
	spear.visible = active and kind == "line" and not thrown
	cast.visible = active and thrown
	lane.visible = kind == "line" and active
	_box.visible = lane.visible and debug
	if lane.visible:
		lane.scale = Vector3(s.width, 1, s.reach)
		_box.scale = lane.scale + Vector3(2, 0, 1) * MatchSim.BODY_RADIUS
		spear.scale = lane.scale
		cast.position = Vector3(0, 1, s.reach - 1.77 * s.width)
		cast.scale = Vector3.ONE * s.width
	if (ready or active) and (kind == "line" or combo != ""):
		var span := s.reach if kind == "line" else f.hit_reach()
		var startup := s.startup if kind == "line" else f.hit_startup()
		var length := span * smoothstep(0, startup, f.action_frame)
		var end := f.position + f.forward() * length
		framing.append(end)
		framing.append(end + Vector3.UP * 1.65)


func _sync_weapon(f: FighterState, hand: Vector3, frame: int, thrown: bool, active: bool, combo: String) -> void:
	halo.visible = f.awakened()
	halo.scale = Vector3.ONE * (0.82 + 0.045 * sin(frame * 0.12))
	halo.rotation.y = frame * 0.028
	weapon.visible = f.awakened() and not (thrown and active)
	weapon.position = hand
	weapon.rotation = Vector3(0.29, 0, 0.42)
	if active and combo != "":
		weapon.rotation = Vector3(1.38, 0, 0.24)
	elif f.action == &"awaken":
		weapon.rotation.z = 0.85 - 0.53 * smoothstep(0, MatchSim.AWAKEN_FRAMES, f.action_frame)
	if weapon.visible:
		framing.append(f.position + (weapon.transform * (Vector3.UP * 1.77)).rotated(Vector3.UP, f.facing))


func _sync_melee(f: FighterState, foe: FighterState, combo: String, kind: String, ready: bool, active: bool, debug: bool) -> void:
	palm.visible = active and combo == "combo_1"
	bind.visible = active and combo == "combo_2"
	coil.visible = bind.visible and f.hit_done and foe.action == &"hit"
	legs.visible = combo == "combo_3" and (ready or active)
	thrust.visible = kind == "lunge" and active
	sector.visible = active and (combo != "" or kind == "lunge")
	_fan.visible = debug and sector.visible
	_near.visible = _fan.visible
	if combo != "" or kind == "lunge":
		var reach := f.hit_reach() if combo != "" else f.special.reach
		sector.scale = Vector3.ONE * reach
		_fan.scale = Vector3.ONE * (reach + MatchSim.BODY_RADIUS)
		palm.position.y = 1.05
		palm.scale = Vector3(reach, 1, reach)
		bind.scale.z = reach
		if coil.visible:
			var target := (foe.position - f.position).rotated(Vector3.UP, -f.facing)
			coil.position = target
			coil.rotation.y = f.action_frame * 0.23
		legs.scale.z = reach if active else -0.46
		legs.scale.x = 1.0 if active else 0.69
		if legs.visible:
			# 顶端的矛节在身后，觉醒拉长矛时也要给它的后沿留空间。
			var spread := smoothstep(0, f.hit_startup(), f.action_frame)
			var back := lerpf(0.46, 0.35 * reach, spread)
			framing.append(f.position - f.forward() * back + Vector3.UP * 2.32)


## 瞬移也可能被当作一帧位移外推。圆内没有任何可站立的位置时，不让镜头追向场外。
static func cage_offstage(center: Vector3, radius: float) -> bool:
	var limit := Vector2.ONE * (MatchSim.ARENA_HALF - MatchSim.BODY_RADIUS)
	var flat := Vector2(center.x, center.z)
	return flat.distance_to(flat.clamp(-limit, limit)) > radius + MatchSim.BODY_RADIUS


func _sync_fields(f: FighterState, foe: FighterState, frame: int, kind: String, ready: bool, active: bool, debug: bool) -> void:
	var s := f.special
	var field := kind == "cage" or kind == "nova"
	mark.visible = field and ready
	circle.visible = field and active
	_disk.visible = circle.visible and debug
	cage.visible = active and kind == "cage"
	wind.visible = active and kind == "nova" and s.root_frames > 0
	wave.visible = active and kind == "nova" and s.root_frames == 0
	if field and (active or ready):
		var center := f.position
		if kind == "cage":
			# 锁定前用相邻两帧的位置差预览。最后一帧起只认模拟的锁定坐标。
			center = f.cage_center
			if f.action_frame < s.startup:
				var delta := foe.position - _last_target if frame == _last_frame + 1 else Vector3.ZERO
				center = foe.position + delta * s.predict_frames
				if cage_offstage(center, s.radius):
					center = foe.position
			elif cage_offstage(center, s.radius):
				mark.hide()
				cage.hide()
				circle.hide()
				_disk.hide()
				return
		var local := (center - f.position).rotated(Vector3.UP, -f.facing)
		local.y = 0.055 - f.position.y
		center.y = 0.0
		# 觉醒蓄势的金环展开至完整半径，蓝银囚笼始终显示完整落点。
		var radius := s.radius
		if kind == "nova" and ready:
			radius *= lerpf(0.15, 1.0, smoothstep(0, s.startup * 0.7, f.action_frame))
		for i in 12:
			var point := center + Vector3.BACK.rotated(Vector3.UP, i * TAU / 12) * radius
			framing.append(point)
			var rise := smoothstep(0, s.startup, f.action_frame)
			framing.append(point + Vector3.UP * (2.2 if kind == "cage" else 1.5) * rise)
		for node: Node3D in [mark, circle, cage, wind, wave, _disk]:
			node.position = local
			node.scale = Vector3(s.radius, 1, s.radius)
		if kind == "cage":
			_disk.scale += Vector3(1, 0, 1) * MatchSim.BODY_RADIUS
		mark.rotation.y = f.action_frame * 0.035
		mark.scale = Vector3(radius, 1, radius)
		wind.position.y += 0.018
		wind.scale.y = s.radius
		wind.rotation.y = f.action_frame * 0.17
		wave.rotation.y = f.action_frame * 0.046
		wave.scale.y = 0.75 + 0.31 * sin(PI * (f.action_frame - s.startup) / s.active)
