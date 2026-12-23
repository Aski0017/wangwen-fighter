class_name BattleView
extends Node3D
## 只在 sync 中推进表现，不通过节点反写对局。

const Fighter := preload("battle_fighter.gd")
const Stage := preload("battle_stage.gd")
const Fx := preload("battle_fx.gd")
const TURN_STEP := deg_to_rad(7.5)
const PITCH_STEP := deg_to_rad(3.0)
const WALL := MatchSim.ARENA_HALF - 0.15
# 为火莲原有的环绕和拉远预留完整机位。
const ORBIT_ROOM := 5.38 + 3.9 + 0.65

var camera: Camera3D = Camera3D.new()
var debug: bool = false

var _stage := Stage.new()
var _actors := Node3D.new()
var _fighters: Array[Fighter] = []
var _shots: Dictionary[Projectile, Node3D] = {}
var _bursts: Array[Impact] = []
var _lotus: Node3D
var _yaw := 0.0
var _pitch := 0.0
var _distance := 0.0
var _shake := 0.0
var _sounds: Dictionary[String, AudioStreamPlayer] = {}


class Impact:
	var mesh: MeshInstance3D
	var age := 0
	var radius: float


func _init() -> void:
	add_child(_stage)
	add_child(_actors)
	camera.fov = 39.0
	camera.far = 300.0
	add_child(camera)
	_sound("light", 0.07, 900.0, 0.35)
	_sound("heavy", 0.2, 260.0, 0.8)
	_sound("guard", 0.05, 1800.0, 0.25)
	_sound("whoosh", 0.16, 420.0, 0.2)


func reset(sim: MatchSim) -> void:
	for player in _sounds.values():
		player.stop()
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
		_actors.add_child(fighter)
		_fighters.append(fighter)
	_distance = 0.0
	_shake = 0.0
	sync(sim, [])


func sync(sim: MatchSim, events: Array[Dictionary]) -> void:
	for e in events:
		_on_event(sim, e)
	var gap := sim.fighters[0].position.distance_to(sim.fighters[1].position)
	for i in 2:
		_fighters[i].sync(sim.fighters[i], debug, gap)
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
			_actors.add_child(shot)
			_shots[p] = shot
		var node := _shots[p]
		node.position = p.position + Vector3.UP * 0.94
		node.rotation.y = p.age * 0.18 if p.special.hits > 1 else atan2(p.direction.x, p.direction.z)


func _cinematic(sim: MatchSim) -> float:
	for i in 2:
		var f := sim.fighters[i]
		if f.action != &"cinematic" or f.cinematic_timer <= 0:
			continue
		var foe := sim.fighters[1 - i].position
		if _lotus == null:
			# 切镜时一次性平移演出，避免靠墙时把环绕镜头挤成俯拍。
			var center := (f.position + foe) * 0.5
			var limit := WALL - ORBIT_ROOM
			_actors.position = Vector3(clampf(center.x, -limit, limit) - center.x,
				0, clampf(center.z, -limit, limit) - center.z)
			_lotus = Fx.lotus(_actors, f.special.ends_awaken)
		var t := 1.0 - float(f.cinematic_timer) / f.special.cinematic
		var bloom := smoothstep(0.66, 1.0, t)
		_stage.set_eclipse(smoothstep(0, 0.22, t) * (1.0 - bloom * 0.42))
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
		_actors.position = Vector3.ZERO
		_stage.set_eclipse(0.0)


## W 取相机水平前向，常规跟拍只改变俯角来错开两人。
func _frame_pair(sim: MatchSim, cinematic: float) -> void:
	var a := sim.fighters[0].position + _actors.position
	var b := sim.fighters[1].position + _actors.position
	var delta := b - a
	var gap := Vector2(delta.x, delta.z).length()
	var target := atan2(-delta.x, -delta.z)
	var focus := (a + b) * 0.5 + Vector3.UP * 1.14
	var vertical := tan(deg_to_rad(camera.fov * 0.5))
	var aspect := get_viewport().get_visible_rect().size.aspect() if is_inside_tree() else 16.0 / 9.0
	var bounds := Vector2(vertical * aspect, vertical)
	var yaw: float
	var pitch: float
	var minimum: float
	var acting := cinematic >= 0
	if acting:
		# 原来的侧拍、环绕和绽放拉远，不继承跟拍距离和转速。
		yaw = target + deg_to_rad(76.0) + 0.48 * sin(TAU * cinematic)
		pitch = deg_to_rad(9.0 + minf(gap, 28.0) * 0.19) + 0.18 * cinematic
		focus.y += 0.16
		minimum = 5.38 + 3.9 * smoothstep(0.65, 1.0, cinematic) + 0.65 * sin(PI * cinematic)
	else:
		var desired := maxf(atan2(2.72, maxf(gap - 0.12, 0.6)), deg_to_rad(27.0 + gap * 0.22))
		yaw = _follow_yaw(target, gap)
		pitch = move_toward(_pitch, desired, PITCH_STEP) if _distance > 0 else desired
		minimum = (4.68 + gap * 0.37) / sin(desired)

	var swivel := Basis(Vector3.UP, yaw)
	var axes := swivel * Basis(Vector3.RIGHT, -pitch)
	var distance := maxf(minimum, _fit_distance(a, b, focus, axes, bounds))
	var tracking := not acting and _distance > 0
	if tracking:
		distance = maxf(distance, lerpf(_distance, distance, 0.13))
	var room := _clearance(focus, swivel.z)
	if distance * cos(pitch) > room:
		# 求最小安全俯角。每次抬高都要重算头脚投影和相机距离。
		var high := minf(_pitch + PITCH_STEP, PI / 2) if tracking else PI / 2
		for n in 11:
			var mid := (pitch + high) * 0.5
			var trial := swivel * Basis(Vector3.RIGHT, -mid)
			if maxf(distance, _fit_distance(a, b, focus, trial, bounds)) * cos(mid) <= room:
				high = mid
			else:
				pitch = mid
		pitch = high
		if tracking and distance * cos(pitch) > room:
			yaw = _wall_turn(focus, yaw, distance * cos(pitch))
			swivel = Basis(Vector3.UP, yaw)
		axes = swivel * Basis(Vector3.RIGHT, -pitch)
		distance = maxf(distance, _fit_distance(a, b, focus, axes, bounds))
	if not acting:
		_yaw = yaw
		_pitch = pitch
		_distance = distance
	var kick := Vector3(sin(sim.frame * 2.5), cos(sim.frame * 2.8), 0) * _shake
	var eye := focus + axes * (Vector3.BACK * distance + kick)
	eye.x = clampf(eye.x, -WALL, WALL)
	eye.z = clampf(eye.z, -WALL, WALL)
	camera.transform = Transform3D(axes, eye)
	_shake = maxf(0, _shake * 0.8 - 0.003)


func _follow_yaw(target: float, gap: float) -> float:
	if _distance == 0:
		return target
	# 腾空交错时忽略接近零的连线，180 度附近固定选边。
	if gap <= 0.18:
		return _yaw
	var turn := wrapf(target - _yaw, -PI, PI)
	if absf(turn) > PI - 0.01:
		turn = PI
	if absf(turn) < 0.005:
		return _yaw + turn
	return _yaw + clampf(turn * 0.72, -TURN_STEP, TURN_STEP)


## 沿侧墙换位时，如果本帧来不及抬高，先转到允许的最远角度。
func _wall_turn(focus: Vector3, target: float, radius: float) -> float:
	var safe := _yaw
	for n in 9:
		var mid := (safe + target) * 0.5
		if radius <= _clearance(focus, Vector3.BACK.rotated(Vector3.UP, mid)):
			safe = mid
		else:
			target = mid
	return safe


func _clearance(center: Vector3, back: Vector3) -> float:
	var room := INF
	for axis: int in [0, 2]:
		if absf(back[axis]) > 0.0001:
			room = minf(room, (WALL - signf(back[axis]) * center[axis]) / absf(back[axis]))
	return room


func _fit_distance(a: Vector3, b: Vector3, focus: Vector3, axes: Basis, bounds: Vector2) -> float:
	var needed := 0.0
	# 俯拍时头顶不一定是画面最高点，给马尾、披巾和脚尖留出纵深。
	var margin := 0.48 * smoothstep(0.83, 1.0, axes.z.y)
	for origin: Vector3 in [a, b]:
		for height: float in [-0.08, 2.14]:
			var p := axes.transposed() * (origin + Vector3.UP * height - focus)
			var fit_x := (absf(p.x) + 0.86) / (bounds.x * 0.88)
			var fit_y := (absf(p.y) + margin) / (bounds.y * (0.65 if p.y > 0 else 0.81))
			needed = maxf(needed, p.z + maxf(fit_x, fit_y) + 0.18)
	return needed


func _on_event(sim: MatchSim, event: Dictionary) -> void:
	var i: int = event["attacker"]
	var source := sim.fighters[i].position + Vector3.UP
	var target := sim.fighters[1 - i].position + Vector3.UP
	var color := _fighters[i].accent
	match event["type"]:
		"hit", "throw", "cinematic_end":
			var heavy: bool = event.get("heavy", true)
			_sounds["heavy" if heavy else "light"].play()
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
			_sounds["guard"].play()
			_burst(target + sim.fighters[1 - i].forward() * 0.58, Color("9deaff"), 0.65)
		"guard_break":
			_sounds["heavy"].play()
			_burst(target, Fx.GOLD, 1.7)
			_shake = 0.08
		"substitute", "blink", "dash":
			_sounds["whoosh"].play()
			_burst(_fighters[i].position + Vector3.UP * 0.8, color, 1.05)
			if event["type"] != "dash":
				_burst(source, Fx.WHITE, 1.1)
		"awaken", "stance":
			_sounds["heavy" if event["type"] == "awaken" else "whoosh"].play()
			_burst(source, color, 1.7)
		"special":
			_sounds["whoosh"].play()
		"cinematic":
			_sounds["heavy"].play()
		"clash":
			_sounds["heavy"].play()
			_burst((source + target) / 2, Fx.WHITE, 2.7)
			_shake = 0.16


func _burst(at: Vector3, color: Color, radius: float) -> void:
	var burst := Impact.new()
	burst.mesh = Fx.burst(_actors, color)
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


## 沿用灰盒的噪声和低频合成方式。每种声音只合成一次，允许同帧互击。
func _sound(key: String, seconds: float, freq: float, volume: float) -> void:
	var rate := 22050
	var bytes := PackedByteArray()
	var count := int(seconds * rate)
	bytes.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var low := 0.0
	for n in count:
		var t := float(n) / rate
		var fade := pow(1.0 - float(n) / count, 2.0)
		low = lerpf(low, rng.randf_range(-1, 1), clampf(freq / 3000.0, 0.05, 1.0))
		var v := (low * 1.2 + 0.6 * sin(TAU * freq * 0.35 * t)) * fade * volume
		bytes.encode_s16(n * 2, int(clampf(v, -1.0, 1.0) * 32000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = bytes
	var player := AudioStreamPlayer.new()
	player.stream = wav
	player.max_polyphony = 2
	add_child(player)
	_sounds[key] = player
