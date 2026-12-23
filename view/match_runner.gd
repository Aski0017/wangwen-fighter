extends Node
## 读取键盘和手柄，每个物理帧推进一次 MatchSim，再通知画面。

enum Dummy { STAND, GUARD, CPU_EASY, CPU_NORMAL, CPU_HARD, HUMAN }

const DUMMY_NAMES: Array[String] = ["站着不动", "一直防御", "电脑·简单", "电脑·普通", "电脑·困难", "玩家二手柄"]
const KO_SLOWMO := 0.5
const KO_SECONDS := 1.0

var sim: MatchSim
var view: DebugView
var hud: DebugHud
var dummy := Dummy.CPU_NORMAL
var _tick := 0
var _slow_debt := 0.0
var _cpu: CpuPlayer


func _ready() -> void:
	view = DebugView.new()
	add_child(view)
	hud = DebugHud.new()
	add_child(hud)
	Input.joy_connection_changed.connect(_on_joy_changed)
	if Input.get_connected_joypads().size() >= 2:
		dummy = Dummy.HUMAN
	_restart()


func _restart() -> void:
	Engine.time_scale = 1.0
	_slow_debt = 0.0
	_new_cpu()
	sim = MatchSim.new(
		FighterData.load_file("res://data/fighters/xiaoyan.json"),
		FighterData.load_file("res://data/fighters/tangsan.json"))
	view.reset(sim)
	hud.reset(DUMMY_NAMES[dummy])


func _physics_process(_delta: float) -> void:
	# time_scale 不会减少物理帧数，慢镜头要自己少推进模拟
	_slow_debt += 1.0 - Engine.time_scale
	if _slow_debt >= 1.0:
		_slow_debt -= 1.0
		return
	var before := sim.winner()
	var inputs: Array[InputFrame] = [_read_player(0), _read_opponent()]
	var events := sim.tick(inputs)
	_tick += 1
	view.sync(sim, events)
	hud.sync(sim, events)
	if before == -1 and sim.winner() != -1:
		_slow_motion()


func _slow_motion() -> void:
	Engine.time_scale = KO_SLOWMO
	await get_tree().create_timer(KO_SECONDS, true, false, true).timeout
	Engine.time_scale = 1.0


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		match key.keycode:
			KEY_F1:
				view.debug = not view.debug
				hud.debug = view.debug
			KEY_F2:
				_restart()
			KEY_F3:
				dummy = ((dummy + 1) % Dummy.size()) as Dummy
				_new_cpu()
				sim.clear_input(1)
				hud.set_dummy(DUMMY_NAMES[dummy])
			KEY_F4:
				if sim.winner() == -1:
					sim.fighters[0].hp = 390
					sim.fighters[0].chakra = FighterState.MAX_CHAKRA
					sim.fighters[0].awaken_used = false
			KEY_ESCAPE:
				_set_paused(not get_tree().paused, "已暂停")
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed and pad.button_index == JOY_BUTTON_START and sim.winner() != -1:
		_restart()


func _set_paused(paused: bool, reason: String) -> void:
	# 自己仍要接收 Esc，所以只停止推进
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = paused
	set_physics_process(not paused)
	hud.show_pause(reason if paused else "")


func _on_joy_changed(device: int, connected: bool) -> void:
	if not connected and device <= 1:
		_set_paused(true, "手柄已断开，重新接上后按 Esc 继续")


# ---- 输入 ----

func _read_player(player: int) -> InputFrame:
	var f := InputFrame.new()
	var stick := Vector2.ZERO
	if player == 0:
		stick.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		stick.y = float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		stick = stick.limit_length(1.0)
		f.attack = Input.is_physical_key_pressed(KEY_J)
		f.jump = Input.is_physical_key_pressed(KEY_K)
		f.item = Input.is_physical_key_pressed(KEY_U)
		f.chakra = Input.is_physical_key_pressed(KEY_I)
		f.guard = Input.is_physical_key_pressed(KEY_SPACE)
		f.substitute = Input.is_physical_key_pressed(KEY_L)
		f.awaken = Input.is_physical_key_pressed(KEY_O)
	var pads := Input.get_connected_joypads()
	if player < pads.size():
		var d := pads[player]
		var s := Vector2(Input.get_joy_axis(d, JOY_AXIS_LEFT_X), -Input.get_joy_axis(d, JOY_AXIS_LEFT_Y))
		if s.length() > 0.25:
			stick = s.limit_length(1.0)
		f.attack = f.attack or Input.is_joy_button_pressed(d, JOY_BUTTON_B)
		f.jump = f.jump or Input.is_joy_button_pressed(d, JOY_BUTTON_A)
		f.item = f.item or Input.is_joy_button_pressed(d, JOY_BUTTON_X)
		f.chakra = f.chakra or Input.is_joy_button_pressed(d, JOY_BUTTON_Y)
		f.guard = f.guard or Input.is_joy_button_pressed(d, JOY_BUTTON_RIGHT_SHOULDER)
		f.substitute = f.substitute or Input.get_joy_axis(d, JOY_AXIS_TRIGGER_LEFT) > 0.4
		f.awaken = f.awaken or Input.is_joy_button_pressed(d, JOY_BUTTON_RIGHT_STICK)
	f.move = _to_relative(player, stick)
	return f


## 屏幕方向 → 以「右、朝对手」为轴的方向。
func _to_relative(player: int, stick: Vector2) -> Vector2:
	var basis := view.camera.global_basis
	var cam_fwd := Vector3(-basis.z.x, 0, -basis.z.z).normalized()
	var cam_right := Vector3(basis.x.x, 0, basis.x.z).normalized()
	var world := cam_right * stick.x + cam_fwd * stick.y
	var me := sim.fighters[player].position
	var to := sim.fighters[1 - player].position - me
	var fwd := Vector3(to.x, 0, to.z).normalized()
	var right := Vector3(-fwd.z, 0, fwd.x)
	return Vector2(world.dot(right), world.dot(fwd))


# ---- 对手 ----

func _read_opponent() -> InputFrame:
	match dummy:
		Dummy.HUMAN:
			return _read_player(1)
		Dummy.GUARD:
			var g := InputFrame.new()
			g.guard = true
			return g
		Dummy.CPU_EASY, Dummy.CPU_NORMAL, Dummy.CPU_HARD:
			return _cpu.decide(sim)
	return InputFrame.new()


## 每局、每次换对手都换新的一份，避免沿用上一局的按键和计时。
func _new_cpu() -> void:
	_cpu = CpuPlayer.new(1, dummy - Dummy.CPU_EASY, randi())
