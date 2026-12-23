class_name DebugView
extends Node3D
## 灰盒画面：场地、人偶、镜头、打击反馈。正式画面由 Codex 的任务 5 替换。

const HALF := MatchSim.ARENA_HALF

var debug := false
var camera := Camera3D.new()
var _fighters: Array[DebugFighter] = []
var _yaw := 0.0
var _focus := Vector3.ZERO
var _distance := 9.0
var _shake := 0
var _shake_size := 0.0
var _sounds: Dictionary = {}
var _shots: Dictionary = {}
var _lotus: Lotus
var _blade: Node3D
var _thrown: Node3D
var _cinematic_length := 1


func _init() -> void:
	_build_arena()
	camera.fov = 55.0
	add_child(camera)
	_sounds = {
		"light": _make_sound(0.07, 900.0, 0.35), "heavy": _make_sound(0.2, 260.0, 0.8),
		"guard": _make_sound(0.05, 1800.0, 0.25), "whoosh": _make_sound(0.16, 420.0, 0.2),
	}


func reset(sim: MatchSim) -> void:
	for f in _fighters:
		f.queue_free()
	_fighters.clear()
	for state in sim.fighters:
		var sea := DebugTrident.applies_to(state)
		var f := DebugFighter.new(Color(0.42, 0.36, 0.9) if sea else Color(0.1, 0.62, 0.55), 0.0 if sea else 1.3)
		_fighters.append(f)
		add_child(f)
	for node: Node3D in _shots.values():
		node.queue_free()
	_shots.clear()
	_clear_cinematic()
	_yaw = _target_yaw(sim)
	_shake = 0
	_place_camera(sim, 1.0)
	sync(sim, [])


func sync(sim: MatchSim, events: Array[Dictionary]) -> void:
	for i in 2:
		_fighters[i].sync(sim.fighters[i], debug)
	for e in events:
		_on_event(sim, e)
	_sync_projectiles(sim)
	if not _sync_cinematic(sim):
		_place_camera(sim, 0.12)


func _sync_projectiles(sim: MatchSim) -> void:
	for p: Projectile in _shots.keys():
		if not sim.projectiles.has(p):
			(_shots[p] as Node3D).queue_free()
			_shots.erase(p)
	for p in sim.projectiles:
		if not _shots.has(p):
			if p.special.kind in ["dart", "volley"]:
				_shots[p] = _make_dart(p)
			else:
				_shots[p] = _make_ring(p.special.radius) if p.special.hits > 1 else (_make_ball(p) if p.special.reach > 10.0 else _make_wave(p))
			add_child(_shots[p])
		var node: Node3D = _shots[p]
		node.position = p.position + Vector3(0, 0.9, 0)
		if p.special.hits > 1:
			node.rotation.y += 0.25


func _make_dart(p: Projectile) -> Node3D:
	var node := Node3D.new()
	node.rotation.y = atan2(p.direction.x, p.direction.z)
	var tip := CylinderMesh.new()
	tip.bottom_radius = p.special.radius * 0.55
	tip.top_radius = 0.0
	tip.height = 0.72
	var color := Color(0.35, 0.98, 1.0) if p.volley != null else Color(0.8, 0.68, 1.0)
	DebugFighter._add(node, tip, _glow(color, 1.0), Vector3.ZERO).rotation.x = PI / 2
	var trail := BoxMesh.new()
	trail.size = Vector3(0.05, 0.05, 0.9)
	DebugFighter._add(node, trail, _glow(color, 0.55), Vector3(0, 0, -0.65))
	return node


func _make_blade() -> Node3D:
	var node := Node3D.new()
	var red := _glow(Color(1.0, 0.04, 0.14), 0.8)
	var core := _glow(Color(1.0, 0.88, 0.79), 1.0)
	var guard := BoxMesh.new()
	guard.size = Vector3(2.3, 0.22, 0.35)
	DebugFighter._add(node, guard, red, Vector3(0, 1.55, 0))
	for layer in 2:
		var blade := CylinderMesh.new()
		blade.radial_segments = 4
		blade.height = 3.8
		blade.top_radius = 0.55 if layer == 0 else 0.16
		blade.bottom_radius = 0.0
		DebugFighter._add(node, blade, red if layer == 0 else core, Vector3.ZERO)
	add_child(node)
	return node


## 奥义演出时镜头围着两人转。返回是否正在演出。
func _sync_cinematic(sim: MatchSim) -> bool:
	for i in 2:
		var f := sim.fighters[i]
		if f.action != &"cinematic" or f.cinematic_timer == 0:
			continue
		var progress := 1.0 - float(f.cinematic_timer) / _cinematic_length
		var foe := sim.fighters[1 - i].position
		var center := f.position.lerp(foe, 0.5) + Vector3(0, 1.0, 0)
		if _thrown != null:
			var flight := smoothstep(0.3, 0.85, progress)
			_thrown.rotation = Vector3(PI / 2, f.facing, 0)
			_thrown.position = f.position.lerp(foe, flight) + Vector3.UP * (1.0 + sin(flight * PI))
			_thrown.scale = Vector3.ONE * lerpf(0.6, 1.6, smoothstep(0.0, 0.3, progress))
		if _lotus != null:
			_lotus.position = f.position.lerp(foe, 0.35 + 0.65 * smoothstep(0.35, 0.65, progress)) + Vector3(0, 0.8, 0)
			_lotus.show_progress(progress)
		if _blade != null:
			_blade.position = foe + Vector3.UP * lerpf(3.6, 1.2, smoothstep(0.72, 0.95, progress))
			_blade.scale = Vector3.ONE * lerpf(0.1, 1.0, smoothstep(0.0, 0.55, progress))
			_blade.rotation.y = progress * TAU
		var angle := f.facing + PI * 0.65 + progress * 1.4
		var radius := 3.4 + f.position.distance_to(foe) * 0.75 + 5.0 * smoothstep(0.65, 1.0, progress)
		camera.look_at_from_position(center + Vector3(sin(angle) * radius, 0.8 + progress * 1.5, cos(angle) * radius), center)
		return true
	return false


func _clear_cinematic() -> void:
	if _thrown != null:
		_thrown.queue_free()
		_thrown = null
	if _blade != null:
		_blade.queue_free()
		_blade = null
	if _lotus != null:
		_lotus.queue_free()
		_lotus = null


func _make_wave(p: Projectile) -> Node3D:
	var node := Node3D.new()
	node.rotation.y = atan2(p.direction.x, p.direction.z)
	var mesh := PrismMesh.new()
	mesh.size = Vector3(1.8, 1.6, 0.25)
	DebugFighter._add(node, mesh, _glow(Color(0.2, 1.0, 0.75) if not p.guard_crush else Color(1.0, 0.6, 0.15), 0.85), Vector3.ZERO).rotation_degrees.x = 90
	return node


func _make_ball(p: Projectile) -> Node3D:
	var node := Node3D.new()
	for layer: Array in [[1.0, Color(0.1, 0.9, 0.65), 0.55], [0.6, Color(0.85, 1.0, 0.95), 1.0]]:
		var ball := SphereMesh.new()
		ball.radius = p.special.radius * float(layer[0])
		ball.height = ball.radius * 2.0
		DebugFighter._add(node, ball, _glow(layer[1], layer[2]), Vector3.ZERO)
	return node


func _make_ring(radius: float) -> Node3D:
	var node := Node3D.new()
	var colors: Array[Color] = [Color(0.2, 0.9, 0.7), Color(1.0, 0.45, 0.1), Color(0.95, 0.95, 1.0), Color(0.7, 0.3, 1.0)]
	for n in 24:
		var ball := SphereMesh.new()
		ball.radius = 0.38
		ball.height = 0.76
		var a := TAU * n / 24
		DebugFighter._add(node, ball, _glow(colors[n % 4], 0.8), Vector3(cos(a) * radius, 0.15 * sin(a * 3), sin(a) * radius))
	return node


func _glow(color: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color, alpha)
	return m


func _on_event(sim: MatchSim, e: Dictionary) -> void:
	var i: int = e["attacker"]
	var at := sim.fighters[1 - i].position + Vector3(0, 1.1, 0)
	match e["type"]:
		"detonate":
			_burst(at, Color(0.1, 1.0, 0.72), 3.5)
		"hit", "throw":
			var heavy: bool = e.get("heavy", true)
			_fighters[1 - i].flash()
			_burst(at, Color(1.0, 0.75, 0.3), 1.5 if heavy else 0.7)
			_play("heavy" if heavy else "light")
			_start_shake(8 if heavy else 3, 0.22 if heavy else 0.05)
			_rumble(1 - i, heavy)
		"guard":
			_burst(at, Color(0.4, 0.75, 1.0), 0.5)
			_play("guard")
		"guard_break":
			_burst(at, Color(1.0, 0.95, 0.3), 1.8)
			_play("heavy")
			_start_shake(8, 0.15)
		"substitute":
			_burst(sim.fighters[i].position + Vector3(0, 1, 0), Color(0.9, 0.9, 0.95), 1.4)
			_burst(sim.fighters[1 - i].position + sim.fighters[1 - i].forward() * 1.5 + Vector3(0, 1, 0), Color(0.9, 0.9, 0.95), 1.4)
			_play("whoosh")
		"blink":
			_burst(sim.fighters[i].position + Vector3(0, 1, 0), Color(0.6, 0.8, 1.0), 1.6)
			_play("whoosh")
		"special":
			_play("whoosh")
			if e["name"] == "黄泉天怒":
				_play("heavy")
		"awaken":
			var color := DebugTrident.SEA if DebugTrident.applies_to(sim.fighters[i]) else Color(1.0, 0.5, 0.1)
			_burst(sim.fighters[i].position + Vector3(0, 1, 0), color, 5.0)
			_play("heavy")
			_start_shake(20, 0.12)
		"clash":
			_burst(sim.fighters[0].position.lerp(sim.fighters[1].position, 0.5) + Vector3(0, 1, 0), Color.WHITE, 5.0)
			_play("heavy")
			_start_shake(14, 0.3)
		"cinematic":
			_cinematic_length = e["frames"]
			_clear_cinematic()
			if sim.fighters[i].special.kind == "line":
				_thrown = DebugTrident.make_weapon()
				add_child(_thrown)
			elif sim.fighters[i].special.kind == "lunge":
				_blade = _make_blade()
			else:
				var dark: bool = e["name"] == "毁灭火莲"
				_lotus = Lotus.new(Color(0.75, 0.2, 1.0) if dark else Color(0.25, 1.0, 0.8), Color(0.95, 0.15, 0.1) if dark else Color(1.0, 0.95, 0.9))
				add_child(_lotus)
			_play("heavy")
		"cinematic_end":
			var impact := DebugTrident.SEA if _thrown != null else Color(1.0, 0.95, 0.85)
			_clear_cinematic()
			_yaw = _target_yaw(sim)
			_place_camera(sim, 1.0)
			_burst(at, impact, 9.0)
			_play("heavy")
			_start_shake(20, 0.35)
			_rumble(1 - i, true)
		"dash":
			_burst(sim.fighters[i].position + Vector3(0, 0.4, 0), Color(0.3, 0.7, 1.0), 0.9)
			_play("whoosh")


func _target_yaw(sim: MatchSim) -> float:
	var d := sim.fighters[1].position - sim.fighters[0].position
	return atan2(d.x, d.z)


## 镜头在玩家一后上方，两人都留在画面内。
func _place_camera(sim: MatchSim, weight: float) -> void:
	var a := sim.fighters[0].position
	var b := sim.fighters[1].position
	var gap := Vector2(a.x - b.x, a.z - b.z).length()
	if gap > 1.0:
		_yaw = lerp_angle(_yaw, _target_yaw(sim), weight * 0.6)
	_focus = _focus.lerp(a.lerp(b, 0.5 - gap * 0.006) + Vector3(0, 1.0, 0), weight * 1.5 if weight < 0.6 else 1.0)
	_distance = lerpf(_distance, 4.8 + gap * 0.78, weight)
	var pitch := deg_to_rad(16.0 + gap * 0.35)
	# 稍微偏到一侧，避免玩家一挡住对手
	var angle := _yaw + deg_to_rad(24.0)
	var back := Vector3(-sin(angle) * cos(pitch), sin(pitch), -cos(angle) * cos(pitch))
	camera.position = _focus + back * _distance
	if _shake > 0:
		_shake -= 1
		camera.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake_size
	camera.look_at_from_position(camera.position, _focus)


func _start_shake(frames: int, size: float) -> void:
	_shake = frames
	_shake_size = size


func _rumble(player: int, heavy: bool) -> void:
	var pads := Input.get_connected_joypads()
	if player < pads.size():
		Input.start_joy_vibration(pads[player], 0.3, 0.8 if heavy else 0.2, 0.18 if heavy else 0.08)


func _burst(at: Vector3, color: Color, size: float) -> void:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color, 0.85)
	s.material = mat
	m.mesh = s
	m.position = at
	m.scale = Vector3.ONE * 0.2
	add_child(m)
	var t := create_tween().set_parallel()
	t.tween_property(m, "scale", Vector3.ONE * size, 0.14).set_ease(Tween.EASE_OUT)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.2)
	t.chain().tween_callback(m.queue_free)


func _play(sound: String) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = _sounds[sound]
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## 用噪声加低频音合成占位音效，不依赖素材文件。
func _make_sound(seconds: float, freq: float, volume: float) -> AudioStreamWAV:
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
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = bytes
	return w


func _build_arena() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.66, 0.77, 0.87)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.35
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(HALF * 2, 1, HALF * 2)
	DebugFighter._add(self, floor_mesh, DebugFighter._mat(Color(0.62, 0.61, 0.58)), Vector3(0, -0.5, 0))
	var line_mat := DebugFighter._mat(Color(0.5, 0.49, 0.47))
	for n in range(-7, 8):
		for flip: bool in [false, true]:
			var line := BoxMesh.new()
			line.size = Vector3(0.05, 0.02, HALF * 2) if flip else Vector3(HALF * 2, 0.02, 0.05)
			DebugFighter._add(self, line, line_mat, Vector3(n * 2, 0.0, 0) if flip else Vector3(0, 0.0, n * 2))
	var wall_mat := DebugFighter._mat(Color(0.35, 0.6, 0.85, 0.22))
	wall_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for side: float in [-1.0, 1.0]:
		for flip: bool in [false, true]:
			var wall := BoxMesh.new()
			wall.size = Vector3(0.1, 2.5, HALF * 2) if flip else Vector3(HALF * 2, 2.5, 0.1)
			DebugFighter._add(self, wall, wall_mat, Vector3(side * HALF, 1.25, 0) if flip else Vector3(0, 1.25, side * HALF))
