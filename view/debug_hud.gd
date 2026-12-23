class_name DebugHud
extends CanvasLayer
## 灰盒界面：血条、灵力、防御槽、替身格、连击数和操作提示。

const HELP := "WASD 移动  J 攻击  K 跳（带方向为闪步）  空格 防御  L 替身  I 灵力（长按蓄力）  I→K 冲刺  空格+J 投技  O 觉醒\n萧炎：I→J 焰分噬浪尺（按住 J 蓄力）  I→方向+J 三千雷动  I→I→J 奥义  空格+U 卸尺  U 异火弹（按住蓄力）  ｜  JJJ→W+J 八极崩  JJ→K+J 腾空\nF1 判定范围  F2 重开  F3 换陪练  F4 练觉醒（血降到 39%，灵力回满）  Esc 暂停"

var debug := false
var _canvas := Control.new()
var _sim: MatchSim
var _dummy := ""
var _pause := ""
var _break_fade := 0
var _title := ""
var _title_fade := 0
var _hint_fade := 0
var _lag: Array[float] = [1000.0, 1000.0]
var _combo: Array[int] = [0, 0]
var _combo_damage: Array[int] = [0, 0]
var _combo_fade: Array[int] = [0, 0]
var _font := SystemFont.new()


func _init() -> void:
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "WenQuanYi Zen Hei", "sans-serif"])
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)


func reset(dummy_name: String) -> void:
	_lag = [1000.0, 1000.0]
	_combo_fade = [0, 0]
	_title_fade = 0
	set_dummy(dummy_name)


func set_dummy(dummy_name: String) -> void:
	_dummy = dummy_name


func show_pause(text: String) -> void:
	_pause = text
	_canvas.queue_redraw()


func sync(sim: MatchSim, events: Array[Dictionary]) -> void:
	_sim = sim
	for e in events:
		if e["type"] == "guard_break":
			_break_fade = 45
		elif e["type"] == "detonate":
			_title = "寄生·引爆"
			_title_fade = 40
		elif e["type"] == "special" and e["slot"] != &"item":
			_title = e["name"]
			_title_fade = 55
		elif e["type"] == "awaken":
			_title = "觉醒·海神三叉戟" if DebugTrident.applies_to(sim.fighters[e["attacker"]]) else "觉醒·毁灭火体"
			_title_fade = 90
		elif e["type"] == "cinematic":
			_title = e["name"]
			_title_fade = e["frames"]
		elif e["type"] == "no_chakra" and e["attacker"] == 0:
			_hint_fade = 40
	_title_fade = maxi(_title_fade - 1, 0)
	_hint_fade = maxi(_hint_fade - 1, 0)
	_break_fade = maxi(_break_fade - 1, 0)
	for i in 2:
		var f := sim.fighters[i]
		if f.combo_hits > 0:
			_combo[i] = f.combo_hits
			_combo_damage[i] = f.combo_damage
			_combo_fade[i] = 60
		_combo_fade[i] = maxi(_combo_fade[i] - 1, 0)
		if sim.fighters[1 - i].combo_hits == 0:
			_lag[i] = move_toward(_lag[i], f.hp, 8.0)
	_canvas.queue_redraw()


func _fighter_name(i: int) -> String:
	return "唐三" if DebugTrident.applies_to(_sim.fighters[i]) else "萧炎"


func _draw_hud() -> void:
	if _sim == null:
		return
	var size := _canvas.size
	for i in 2:
		_draw_fighter(i, size)
	if _title_fade > 0:
		_text(Vector2(0, size.y * 0.8), _title, 52, Color(1, 0.93, 0.8, minf(_title_fade / 15.0, 1.0)), size.x)
	if _hint_fade > 0:
		_text(Vector2(24, 128), "灵力不足", 22, Color(0.5, 0.8, 1.0), 300, HORIZONTAL_ALIGNMENT_LEFT)
	if _break_fade > 0:
		_text(Vector2(0, size.y * 0.3), "破防", 44, Color(1, 0.95, 0.4), size.x)
	var win := _sim.winner()
	if win != -1:
		_text(Vector2(0, size.y * 0.4), "平局" if win == 2 else _fighter_name(win) + " 胜", 64, Color.WHITE, size.x)
		_text(Vector2(0, size.y * 0.4 + 44), "按 F2 重开", 22, Color.WHITE, size.x)
	if _pause != "":
		_canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.5))
		_text(Vector2(0, size.y * 0.5), _pause, 36, Color.WHITE, size.x)
	_canvas.draw_rect(Rect2(0, size.y - 80, size.x, 80), Color(0, 0, 0, 0.45))
	var y := size.y - 56
	for line in HELP.split("\n"):
		_text(Vector2(0, y), line, 16, Color(0.92, 0.92, 0.92), size.x)
		y += 23
	_text(Vector2(0, 92), "陪练：" + _dummy, 16, Color.WHITE, size.x)


func _draw_fighter(i: int, size: Vector2) -> void:
	var f := _sim.fighters[i]
	var w := size.x * 0.42
	var x := 24.0 if i == 0 else size.x - 24.0 - w
	_bar(Rect2(x, 40, w, 22), _lag[i] / 1000.0, Color(0.95, 0.85, 0.5), i, true)
	_bar(Rect2(x, 40, w, 22), f.hp / 1000.0, Color(0.9, 0.25, 0.2), i, false)
	_bar(Rect2(x, 66, w, 6), f.guard / 100.0, Color(0.95, 0.95, 0.95), i, true)
	_bar(Rect2(x, 76, w * 0.6 , 12) if i == 0 else Rect2(x + w * 0.4, 76, w * 0.6, 12), f.chakra / 100.0, Color(0.25, 0.65, 1.0), i, true)
	for n in FighterState.MAX_SUBS:
		var cx := x + w * 0.66 + n * 30 if i == 0 else x + w * 0.34 - n * 30
		_canvas.draw_circle(Vector2(cx, 84), 9, Color(0.35, 0.9, 0.45) if n < f.subs else Color(0.15, 0.15, 0.15, 0.7))
	var align := HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	var sea := DebugTrident.applies_to(f)
	var label := "%s  %d" % [_fighter_name(i), f.hp]
	if sea and f.awakened():
		label += "    海神三叉戟  %.1f秒" % (f.awaken_timer * MatchSim.TICK)
	_text(Vector2(x, 32), label, 20, DebugTrident.SEA if sea and f.awakened() else Color.WHITE, w, align)
	var status := PackedStringArray()
	if f.seeds > 0:
		status.append("种子 ×%d  %.1f秒" % [f.seeds, f.seed_timer * MatchSim.TICK])
	if f.action == &"rooted":
		status.append("定身 %.1f秒" % (f.stun * MatchSim.TICK))
	elif f.root_immunity > 0:
		status.append("免定身 %.1f秒" % (f.root_immunity * MatchSim.TICK))
	if f.poison_timer > 0:
		status.append("中毒 %.1f秒" % (f.poison_timer * MatchSim.TICK))
	if not status.is_empty():
		_text(Vector2(x, 185), "   ".join(status), 17, Color(0.6, 1.0, 0.95), w, align)
	if f.awakened():
		var tint := DebugTrident.SEA if sea else Color(1.0, 0.5, 0.1)
		_bar(Rect2(x, 94, w * 0.6, 5) if i == 0 else Rect2(x + w * 0.4, 94, w * 0.6, 5), float(f.awaken_timer) / MatchSim.AWAKEN_DURATION, tint, i, true)
	elif f.can_awaken() and _sim.frame % 40 < 28:
		_text(Vector2(x, 218 if not status.is_empty() else 200), "可觉醒（按 O）" if i == 0 else "可觉醒", 24, Color(1.0, 0.6, 0.2), w, align)
	if _combo_fade[i] > 0 and _combo[i] > 1:
		var text := "%d 连击  %d" % [_combo[i], _combo_damage[i]]
		_text(Vector2(x, 160), text, 34, Color(1, 0.85, 0.3, minf(_combo_fade[i] / 20.0, 1.0)), w, HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT)
	if debug:
		var info := "%s %d %s  停顿%d 硬直%d" % [f.action, f.action_frame, f.phase(), f.hitstop, f.stun]
		if f.action == &"attack":
			info += "  %s 第%d击" % [f.move_id, f.hit_index + 1]
		_text(Vector2(x, 118), info, 16, Color.WHITE, w, HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT)


func _bar(r: Rect2, ratio: float, color: Color, side: int, back: bool) -> void:
	if back:
		_canvas.draw_rect(r, Color(0.08, 0.08, 0.1, 0.75))
	var w := r.size.x * clampf(ratio, 0.0, 1.0)
	# 双方血条都向屏幕两侧收缩
	var x := r.position.x if side == 0 else r.end.x - w
	_canvas.draw_rect(Rect2(x, r.position.y, w, r.size.y), color)


func _text(at: Vector2, text: String, size: int, color: Color, width: float, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	_canvas.draw_string_outline(_font, at, text, align, width, size, 5, Color(0, 0, 0, color.a * 0.8))
	_canvas.draw_string(_font, at, text, align, width, size, color)
