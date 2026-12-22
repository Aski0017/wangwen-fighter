class_name BattleView
extends Node3D
## 只在 sync 中推进表现，不通过节点反写对局。

const Fighter := preload("battle_fighter.gd")
const Stage := preload("battle_stage.gd")
const Fx := preload("battle_fx.gd")

var camera: Camera3D = Camera3D.new()
var debug: bool = false

var _stage := Stage.new()
var _fighters: Array[Fighter] = []
var _shots: Dictionary[Projectile, Node3D] = {}
var _bursts: Array[Impact] = []
var _lotus: Node3D
var _yaw := 0.0
var _distance := 0.0
var _shake := 0.0


class Impact:
	var mesh: MeshInstance3D
	var age := 0
	var radius: float


func _init() -> void:
	add_child(_stage)
	camera.fov = 39.0
	camera.far = 300.0
	add_child(camera)


func reset(sim: MatchSim) -> void:
	for fighter in _fighters:
		fighter.queue_free()
	_fighters.clear()
	for shot in _shots.values():
		shot.queue_free()
	_shots.clear()
	for burst in _bursts:
		burst.mesh.queue_free()
	_bursts.clear()
	_clear_cinematic()
	for state in sim.fighters:
		var fighter := Fighter.new(state.data.id == "xiaoyan")
		add_child(fighter)
		_fighters.append(fighter)
	_distance = 0.0
	_shake = 0.0
	sync(sim, [])


func sync(sim: MatchSim, events: Array[Dictionary]) -> void:
	for e in events:
		_on_event(sim, e)
	for i in 2:
		_fighters[i].sync(sim.fighters[i], debug)
	_sync_shots(sim)
	var progress := _cinematic(sim)
	_frame_pair(sim, progress)
	_sync_bursts()


func _sync_shots(sim: MatchSim) -> void:
	for p in _shots.keys():
		if not sim.projectiles.has(p):
			_shots[p].queue_free()
			_shots.erase(p)
	for p in sim.projectiles:
		if not _shots.has(p):
			var item: SpecialData = sim.fighters[p.owner].data.specials.get("item")
			var is_item := item != null and (item == p.special or item.charged == p.special)
			var shot := Fx.projectile(p, _fighters[p.owner].accent, is_item)
			add_child(shot)
			_shots[p] = shot
		var node := _shots[p]
		node.position = p.position + Vector3.UP * 0.94
		node.rotation.y = p.age * 0.18 if p.special.hits > 1 else atan2(p.direction.x, p.direction.z)


func _cinematic(sim: MatchSim) -> float:
	for i in 2:
		var f := sim.fighters[i]
		if f.action != &"cinematic" or f.cinematic_timer <= 0:
			continue
		if _lotus == null:
			_lotus = Fx.lotus(self, f.special.ends_awaken)
		var t := 1.0 - float(f.cinematic_timer) / f.special.cinematic
		var bloom := smoothstep(0.66, 1.0, t)
		_stage.set_eclipse(smoothstep(0, 0.22, t) * (1.0 - bloom * 0.42))
		var foe := sim.fighters[1 - i].position
		_lotus.position = f.position.lerp(foe, 0.41 + 0.59 * smoothstep(0.53, 0.79, t))
		_lotus.position.y += 1.12 - 0.57 * bloom
		_lotus.rotation.y = t * 7.0
		var size := 0.13 + 0.44 * smoothstep(0, 0.48, t) + 1.72 * bloom
		_lotus.scale = Vector3(size, size * (1.35 - 0.6 * bloom), size)
		return t
	_clear_cinematic()
	return -1.0


func _clear_cinematic() -> void:
	if _lotus != null:
		_lotus.queue_free()
		_lotus = null
		_stage.set_eclipse(0.0)


## 镜头沿对战轴侧拍。替身导致两人换边时，选同一轴上离上一帧最近的机位。
func _frame_pair(sim: MatchSim, cinematic: float) -> void:
	var a := sim.fighters[0].position
	var b := sim.fighters[1].position
	var delta := b - a
	var gap := Vector2(delta.x, delta.z).length()
	var target := atan2(-delta.z, delta.x) - deg_to_rad(14.0)
	if _distance == 0:
		_yaw = target
	elif gap > 0.25:
		_yaw += wrapf(target - _yaw, -PI / 2, PI / 2) * 0.18
	var orbit := 0.0
	var pitch := deg_to_rad(9.0 + minf(gap, 28.0) * 0.19)
	var focus := (a + b) * 0.5 + Vector3.UP * 1.14
	if cinematic >= 0:
		orbit = 0.48 * sin(TAU * cinematic)
		pitch += 0.18 * cinematic
		focus.y += 0.16
	var axes := Basis(Vector3.UP, _yaw + orbit) * Basis(Vector3.RIGHT, -pitch)
	var vertical := tan(deg_to_rad(camera.fov * 0.5))
	var aspect := get_viewport().get_visible_rect().size.aspect() if is_inside_tree() else 16.0 / 9.0
	var horizontal := vertical * aspect
	# 在相机坐标中解出包围盒投影所需的最小深度，给血条和脚底留白。
	var needed := 5.38 + 3.9 * smoothstep(0.65, 1.0, cinematic)
	if cinematic >= 0:
		needed += 0.65 * sin(PI * cinematic)
	for origin: Vector3 in [a, b]:
		for height: float in [-0.08, 2.14]:
			var p := axes.transposed() * (origin + Vector3.UP * height - focus)
			var fit_x := (absf(p.x) + 0.86) / (horizontal * 0.88)
			var fit_y := absf(p.y) / (vertical * (0.65 if p.y > 0 else 0.81))
			needed = maxf(needed, p.z + maxf(fit_x, fit_y) + 0.18)
	# 拉远即时生效，靠近时平滑推进。
	_distance = maxf(needed, lerpf(_distance, needed, 0.13))
	var kick := Vector3(sin(sim.frame * 2.5), cos(sim.frame * 2.8), 0) * _shake
	camera.transform = Transform3D(axes, focus + axes * (Vector3.BACK * _distance + kick))
	_shake = maxf(0, _shake * 0.8 - 0.003)


func _on_event(sim: MatchSim, event: Dictionary) -> void:
	var i: int = event["attacker"]
	var source := sim.fighters[i].position + Vector3.UP
	var target := sim.fighters[1 - i].position + Vector3.UP
	var color := _fighters[i].accent
	match event["type"]:
		"hit", "throw", "cinematic_end":
			var heavy: bool = event.get("heavy", true)
			_fighters[1 - i].flash()
			_burst(target, Fx.GOLD, 1.36 if heavy else 0.81)
			_shake = 0.095 if heavy else 0.037
			if event["type"] == "cinematic_end":
				_burst(target, color, 3.8)
				_shake = 0.19
			var pads := Input.get_connected_joypads()
			if 1 - i < pads.size():
				Input.start_joy_vibration(pads[1 - i], 0.3, 0.8 if heavy else 0.2, 0.13)
		"guard":
			_burst(target + sim.fighters[1 - i].forward() * 0.58, Color("9deaff"), 0.65)
		"guard_break":
			_burst(target, Fx.GOLD, 1.7)
			_shake = 0.08
		"substitute", "blink", "dash":
			_burst(_fighters[i].position + Vector3.UP * 0.8, color, 1.05)
			if event["type"] != "dash":
				_burst(source, Fx.WHITE, 1.1)
		"awaken", "stance":
			_burst(source, color, 1.7)
		"clash":
			_burst((source + target) / 2, Fx.WHITE, 2.7)
			_shake = 0.16


func _burst(at: Vector3, color: Color, radius: float) -> void:
	var burst := Impact.new()
	burst.mesh = Fx.burst(self, color)
	burst.mesh.position = at
	burst.radius = radius
	_bursts.append(burst)


func _sync_bursts() -> void:
	for i in range(_bursts.size() - 1, -1, -1):
		var burst := _bursts[i]
		var t := burst.age / 13.0
		burst.mesh.basis = camera.basis.scaled(Vector3.ONE * burst.radius * (0.64 + t))
		(burst.mesh.material_override as StandardMaterial3D).albedo_color.a = 1.0 - t
		burst.age += 1
		if burst.age >= 13:
			burst.mesh.queue_free()
			_bursts.remove_at(i)
