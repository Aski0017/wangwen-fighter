class_name InputBuffer
extends RefCounted
## 把按键变成指令，并保留最近一个指令若干帧。

const HOLD_FRAMES := 8
const CHAKRA_FRAMES := 20
const DIRECTION_DEADZONE := 0.5

var _prev := InputFrame.new()
var _command: StringName = &""
var _age := 0
var _chakra_taps := 0
var _chakra_age := 0
var _chakra_held := 0


## 每 tick 调用一次。frozen 为真（命中停顿中）时，已存的指令不会过期。
func push(frame: InputFrame, frozen: bool = false) -> void:
	if not frozen:
		_age += 1
		_chakra_age += 1
	if _age > HOLD_FRAMES:
		_command = &""
	if _chakra_age > CHAKRA_FRAMES:
		_chakra_taps = 0
	_chakra_held = _chakra_held + 1 if frame.chakra else 0

	if frame.chakra and not _prev.chakra:
		_chakra_taps += 1
		_chakra_age = 0
	var command := _read_command(frame)
	if command != &"":
		_command = command
		_age = 0
	_prev = frame


func peek() -> StringName:
	return _command


func consume() -> StringName:
	var c := _command
	_command = &""
	return c


func charging() -> bool:
	return _chakra_held > CHAKRA_FRAMES


func clear() -> void:
	_command = &""
	_chakra_taps = 0


func _read_command(f: InputFrame) -> StringName:
	var has_direction := f.move.length() > DIRECTION_DEADZONE
	if f.substitute and not _prev.substitute:
		return &"substitute"
	if f.awaken and not _prev.awaken:
		return &"awaken"
	if f.attack and not _prev.attack:
		if f.guard:
			return &"throw"
		if _chakra_taps > 0:
			var taps := _chakra_taps
			_chakra_taps = 0
			if taps >= 2:
				return &"ultimate"
			return &"skill_2" if has_direction else &"skill_1"
		if f.jump:
			return &"attack_up"
		if f.move.y > DIRECTION_DEADZONE:
			return &"attack_forward"
		if f.move.y < -DIRECTION_DEADZONE:
			return &"attack_back"
		return &"attack"
	if f.item and not _prev.item:
		return &"trait" if f.guard else &"item"
	if f.jump and not _prev.jump:
		if _chakra_taps > 0:
			_chakra_taps = 0
			return &"dash"
		return &"step" if has_direction else &"jump"
	return &""
