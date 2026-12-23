class_name BattleView
extends Node3D
## 只在 sync 中推进表现，不通过节点反写对局。

const Fighter := preload("battle_fighter.gd")
const Stage := preload("battle_stage.gd")
const Fx := preload("battle_fx.gd")
const Art := preload("battle_relic.gd")
const Finisher := preload("battle_finisher.gd")
const TURN_STEP := deg_to_rad(7.5)
const PITCH_STEP := deg_to_rad(3.0)

var camera: Camera3D = Camera3D.new()
var debug: bool = false

var _stage := Stage.new()
var _fighters: Array[Fighter] = []
var _shots: Dictionary[Projectile, Node3D] = {}
var _bursts: Array[Impact] = []
var _lotus: Node3D
var _finisher: Finisher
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
		fighter.free()
	_fighters.clear()
	for shot in _shots.values():
		shot.free()
	_shots.clear()
	_clear_bursts()
	_clear_cinematic()
	for i in 2:
		var source := sim.fighters[1 - i].data
		var capacity := source.detonate.max_seeds if source.trait_kind == "detonate" else 0
		var fighter := Fighter.new(sim.fighters[i].data.id == "xiaoyan", capacity)
		add_child(fighter)
		_fighters.append(fighter)
	_distance = 0.0
	_shake = 0.0
	sync(sim, [])


func sync(sim: MatchSim, events: Array[Dictionary]) -> void:
	for e in events:
		_on_event(sim, e)
	var over := sim.winner() != -1
	for i in 2:
		_fighters[i].sync(sim.fighters[i], sim.fighters[1 - i], debug, sim.frame, over)
	_sync_shots(sim)
	if over:
		_clear_bursts()
		_clear_cinematic()
		_shake = 0.0
		_frame_pair(sim, -1.0)
		return
	var progress := _cinematic(sim)
	_frame_pair(sim, progress)
	_sync_bursts()


func _sync_shots(sim: MatchSim) -> void:
	for p in _shots.keys():
		if not sim.projectiles.has(p):
			_shots[p].free()
			_shots.erase(p)
	for p in sim.projectiles:
		if not _shots.has(p):
			var item: SpecialData = sim.fighters[p.owner].data.specials.get("item")
			var is_item := item != null and (item == p.special or item.charged == p.special)
			if p.special.kind in ["dart", "volley"]:
				var dart := Art.new()
				dart.dart(p.volley != null)
				var bolt := dart.bake(self, true)
				bolt.scale *= p.special.radius
				_shots[p] = bolt
			else:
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
		var foe := sim.fighters[1 - i].position
		var t := 1.0 - float(f.cinematic_timer) / f.special.cinematic
		var bloom := smoothstep(0.66, 1.0, t)
		_stage.set_eclipse(smoothstep(0, 0.22, t) * (1.0 - bloom * 0.42))
		if _fighters[i].tang != null:
			if _finisher == null:
				_finisher = Finisher.new(f.special.ends_awaken)
				add_child(_finisher)
			_finisher.sync(f.position, foe, t)
			return t
		if _lotus == null:
			_lotus = Fx.lotus(self, f.special.ends_awaken)
		_lotus.position = f.position.lerp(foe, 0.41 + 0.59 * smoothstep(0.53, 0.79, t))
		_lotus.position.y += 1.12 - 0.57 * bloom
		_lotus.rotation.y = t * 7.0
		var size := 0.13 + 0.44 * smoothstep(0, 0.48, t) + 1.72 * bloom
		_lotus.scale = Vector3(size, size * (1.35 - 0.6 * bloom), size)
		return t
	_clear_cinematic()
	return -1.0


func _clear_cinematic() -> void:
	if _finisher != null:
		_finisher.free()
		_finisher = null
		_stage.set_eclipse(0.0)
	if _lotus != null:
		_lotus.free()
		_lotus = null
		_stage.set_eclipse(0.0)


## W 取相机水平前向，常规跟拍只改变俯角来错开两人。
func _frame_pair(sim: MatchSim, cinematic: float) -> void:
	var a := sim.fighters[0].position
	var b := sim.fighters[1].position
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
		# 贴身时抬高以错开两人。远距时将焦点拉向玩家一，放缓升高速度。
		var near_gap := minf(gap, 8.0)
		var extra := gap - near_gap
		var base := lerpf(27.0 + near_gap * 0.22, 18.0, extra / (extra + 8.0))
		var desired := maxf(atan2(2.72, maxf(gap - 0.12, 0.6)), deg_to_rad(base))
		focus -= Vector3(delta.x, 0, delta.z).normalized() * extra * 0.25
		yaw = _follow_yaw(target, gap, a)
		pitch = move_toward(_pitch, desired, PITCH_STEP) if _distance > 0 else desired
		minimum = (4.68 + near_gap * 0.37 + extra * 0.07) / sin(desired)

	var axes := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch)
	var distance := maxf(minimum, _fit_distance(a, b, focus, axes, bounds))
	if _finisher != null:
		# 延用同一环绕方向，按剑尖、光弧和地阵的实际外沿为唐三的演出留白。
		var height := maxf(1.6 * _finisher.blade.scale.y, 1.39 * _finisher.orbit.scale.x)
		var tip := _finisher.blade.position + Vector3.UP * height
		distance = maxf(distance, _fit_point(tip, focus, axes, bounds))
		var radius := _finisher.seal.scale.x
		for i in 12:
			var rim := _finisher.seal.position + Vector3.BACK.rotated(Vector3.UP, TAU * i / 12) * radius
			distance = maxf(distance, _fit_point(rim, focus, axes, bounds, 0.68))
	if not acting:
		for f in sim.fighters:
			if f.seeds > 0 or f.poison_timer > 0:
				distance = maxf(distance, _fit_point(f.position + Vector3.UP * 2.4, focus, axes, bounds))
		for fighter in _fighters:
			if fighter.tang != null and fighter.tang.visible:
				for point in fighter.tang.framing:
					distance = maxf(distance, _fit_point(point, focus, axes, bounds))
		for p in _shots:
			if p.special.kind in ["dart", "volley"]:
				distance = maxf(distance, _fit_point(_shots[p].position, focus, axes, bounds))
		if _distance > 0:
			distance = maxf(distance, lerpf(_distance, distance, 0.13))
		_yaw = yaw
		_pitch = pitch
		_distance = distance
	var kick := Vector3(sin(sim.frame * 2.5), cos(sim.frame * 2.8), 0) * _shake
	var eye := focus + axes * (Vector3.BACK * distance + kick)
	camera.transform = Transform3D(axes, eye)
	_stage.update_visibility(eye)
	_shake = maxf(0, _shake * 0.8 - 0.003)


func _fit_point(point: Vector3, focus: Vector3, axes: Basis, bounds: Vector2, bottom := 0.85) -> float:
	var p := axes.transposed() * (point - focus)
	var fit_x := (absf(p.x) + 0.28) / (bounds.x * 0.91)
	var fit_y := (absf(p.y) + 0.24) / (bounds.y * (0.66 if p.y > 0 else bottom))
	return p.z + maxf(fit_x, fit_y)


func _follow_yaw(target: float, gap: float, player: Vector3) -> float:
	if _distance == 0:
		return target
	# 腾空交错时忽略接近零的连线。
	if gap <= 0.18:
		return _yaw
	var turn := wrapf(target - _yaw, -PI, PI)
	if absf(turn) > PI - 0.01:
		# 两侧等距时让 W 经由场内转向，避免沿边换位时撞上人物边界。
		var right := Vector3.RIGHT.rotated(Vector3.UP, _yaw)
		turn = -PI if player.dot(right) < -0.01 else PI
	if absf(turn) < 0.005:
		return _yaw + turn
	return _yaw + clampf(turn * 0.72, -TURN_STEP, TURN_STEP)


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
		"detonate":
			_burst(target, Art.VINE, 1.83)
			_burst(target, Fx.IRIS, 1.22)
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
	burst.mesh = Fx.burst(self, color)
	burst.mesh.position = at
	burst.radius = radius
	_bursts.append(burst)


func _clear_bursts() -> void:
	for burst in _bursts:
		burst.mesh.free()
	_bursts.clear()


func _sync_bursts() -> void:
	for i in range(_bursts.size() - 1, -1, -1):
		var burst := _bursts[i]
		var t := burst.age / 13.0
		burst.mesh.basis = camera.basis.scaled(Vector3.ONE * burst.radius * (0.64 + t))
		(burst.mesh.material_override as StandardMaterial3D).albedo_color.a = 1.0 - t
		burst.age += 1
		if burst.age >= 13:
			burst.mesh.free()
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
