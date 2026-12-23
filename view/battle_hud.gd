class_name BattleHud
extends CanvasLayer

const Fx := preload("battle_fx.gd")
const Tang := preload("battle_tangsan.gd")
const INK := Color("10192d")
const PAPER := Color("fff5d9")
const GOLD := Color("ffd484")
const NAMES: Array[String] = ["萧炎", "唐三"]
const COMBOS := {"combo_1": "玄玉手", "combo_2": "蓝银缠绕", "combo_3": "八蛛矛"}
const PHASES := {"startup": "前 摇", "active": "判 定", "recovery": "收 招"}
const HELP := [
	"WASD  移动     J  攻击     K  跳跃 / 闪步     空格  防御     L  替身     O  觉醒",
	"I  灵力（长按蓄力）     I → K  冲刺     空格 + J  投技     I → I → J  奥义",
	"U  异火弹     空格 + U  卸尺 / 背尺     I → J  焰分噬浪尺     I → 方向 + J  三千雷动",
	"连招分支（W 为前）     JJJ → W + J  八极崩     JJ → K + J  腾空",
	"F1  判定范围     F2  重开     F3  切换对手     F4  练习觉醒     Esc  继续",
]

var debug: bool = false
var _canvas := Control.new()
var _font := SystemFont.new()
var _title_font := SystemFont.new()
var _sim: MatchSim
var _dummy := ""
var _pause := ""
var _lag: Array[float] = []
var _combo: Array[String] = []
var _linger: Array[int] = []
var _hint: Array[String] = []
var _hint_time: Array[int] = []
var _title := ""
var _title_time := 0
var _title_color := GOLD
var _moves: Array[String] = []
var _move_time: Array[int] = []


func _init() -> void:
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "sans-serif"])
	_font.font_weight = 700
	_title_font.font_names = PackedStringArray(["KaiTi", "STKaiti", "Microsoft YaHei", "serif"])
	_title_font.font_weight = 700
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)
	reset("")


func reset(dummy_name: String) -> void:
	_sim = null
	_lag = [float(FighterState.MAX_HP), float(FighterState.MAX_HP)]
	_combo = ["", ""]
	_linger = [0, 0]
	_hint = ["", ""]
	_hint_time = [0, 0]
	_title_time = 0
	_title = ""
	_moves = ["", ""]
	_move_time = [0, 0]
	_pause = ""
	set_dummy(dummy_name)


func set_dummy(dummy_name: String) -> void:
	_dummy = dummy_name
	_canvas.queue_redraw()


func show_pause(text: String) -> void:
	_pause = text
	_canvas.queue_redraw()


func sync(sim: MatchSim, events: Array[Dictionary]) -> void:
	_sim = sim
	_title_time = maxi(0, _title_time - 1)
	for i in 2:
		var f := sim.fighters[i]
		_move_time[i] = maxi(0, _move_time[i] - 1)
		if not _jade(i):
			if f.action == &"attack":
				_moves[i] = COMBOS[f.move_id]
				_move_time[i] = 12
			elif f.action == &"special" and f.special.kind == "dart" and f.charged >= f.special.charge_frames:
				_moves[i] = f.special.charged.name
				_move_time[i] = 26
			elif f.action == &"special" and f.special.kind == "cage" and f.action_frame == f.special.startup:
				if Tang.cage_offstage(f.cage_center, f.special.radius):
					_moves[i] = f.special.name + " · 落点出界"
		_hint_time[i] = maxi(0, _hint_time[i] - 1)
		_linger[i] = maxi(0, _linger[i] - 1)
		if f.combo_hits > 0:
			_combo[i] = "%d 连击   %d 伤害" % [f.combo_hits, f.combo_damage]
			_linger[i] = 60 if f.combo_hits > 1 else 0
		if sim.fighters[1 - i].combo_hits == 0:
			_lag[i] = move_toward(_lag[i], f.hp, 8.0)
	for event in events:
		var i: int = event["attacker"]
		match event["type"]:
			"guard_break":
				_notify(1 - i, "破 防")
			"no_chakra":
				_notify(i, "灵力不足")
			"substitute":
				_notify(i, "替 身")
			"clash":
				_notify(i, "奥义相撞")
			"special":
				if not _jade(i) or event["slot"] != &"item":
					_announce(i, event["name"], 52)
			"detonate":
				_announce(i, "寄生·引爆", 40)
			"awaken":
				_announce(i, "觉醒 · 毁灭火体" if _jade(i) else "觉醒 · 海神三叉戟", 90)
			"cinematic":
				_move_time = [0, 0]
				_announce(i, event["name"], event["frames"] + MatchSim.HITSTOP_ULTIMATE)
	if sim.winner() != -1:
		_title_time = 0
		_move_time = [0, 0]
		_hint_time = [0, 0]
		_linger = [0, 0]
	_canvas.queue_redraw()


func _jade(i: int) -> bool:
	return _sim.fighters[i].data.id == "xiaoyan"


func _notify(i: int, message: String) -> void:
	_hint[i] = message
	_hint_time[i] = 48


func _announce(i: int, title: String, frames: int) -> void:
	if not _jade(i) and _sim.fighters[i].action != &"cinematic":
		_moves[i] = title
		_move_time[i] = frames
		return
	_title = title
	_title_time = frames
	_title_color = Fx.JADE if _jade(i) else Fx.IRIS


func _draw_hud() -> void:
	if _sim == null:
		return
	var scale := minf(_canvas.size.x / 1280, _canvas.size.y / 720)
	var size := _canvas.size / scale
	_canvas.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * scale)
	_draw_side(0, size.x)
	_draw_side(1, size.x)
	_draw_center(Vector2(size.x / 2, 61))
	var mid := size.x * 0.5
	var bottom := size.y
	var win := _sim.winner()
	if win != -1:
		_banner(mid, bottom * 0.45, "平 局" if win == 2 else NAMES[0 if _jade(win) else 1] + "   胜", GOLD)
		_text(Vector2(mid, bottom * 0.45 + 67), "F2   重开", 21, PAPER)
	elif _title_time > 0:
		_banner(mid, bottom * 0.90, _title, _title_color)
	if _sim.fighters[0].action != &"cinematic":
		_panel(26, bottom - 45, 194, 30, 1, Color("10192de0"))
		_text(Vector2(123, bottom - 24), "对手   /   " + _dummy, 15, PAPER)
		_panel(size.x - 26, bottom - 45, 248, 30, -1, Color("10192de0"))
		_text(Vector2(size.x - 150, bottom - 24), "F3  切换对手      Esc  暂停 / 操作", 15, PAPER)
	if not _pause.is_empty():
		_canvas.draw_rect(Rect2(Vector2.ZERO, size), Color("08122ade"))
		_text(Vector2(mid, bottom / 2 - 100), _pause, 39, GOLD, true)
		for i in HELP.size():
			var line: String = HELP[i]
			if not _jade(0):
				if i == 2:
					line = "U  暗器（长按诸葛神弩）    空格 + U  引爆     I → J  蓝银囚笼     I → 方向 + J  蓝银霸王枪"
				elif i == 3:
					line = "连招分支（W 为前）     JJ → S + J  蓝银缠绕     JJJ → K + J  八蛛矛"
			_text(Vector2(mid, bottom / 2 - 25 + 42 * i), line, 19, PAPER)


func _draw_side(i: int, width: float) -> void:
	var f := _sim.fighters[i]
	var side := 1.0 if i == 0 else -1.0
	var edge := 0.0 if i == 0 else width
	var accent := Fx.JADE if _jade(i) else Fx.IRIS
	var span := width * 0.5 - 165
	var x := edge + side * 87
	_panel(x, 23, span - 17, 62, side, Color("10192df5"))
	_panel(x, 48, span, 27, side, GOLD)
	_panel(x, 50, span - 3, 23, side, INK)
	_bar(x, 53, span - 8, 17, side, _lag[i] / FighterState.MAX_HP, Color("ed854a"))
	_bar(x, 53, span - 8, 17, side, float(f.hp) / FighterState.MAX_HP, accent)
	_bar(x, 53, span - 8, 4, side, float(f.hp) / FighterState.MAX_HP, accent.lightened(0.47))
	_bar(x, 77, span - 25, 4, side, float(f.guard) / FighterState.MAX_GUARD, GOLD)
	_panel(x, 86, span * 0.67, 21, side, INK)
	var energy := float(f.chakra) / FighterState.MAX_CHAKRA
	_bar(x + side * 54, 91, span * 0.67 - 72, 10, side, energy, Color("78cfff"))
	_text(Vector2(x + side * 30, 102), "灵力", 14, PAPER)
	for j in FighterState.MAX_SUBS:
		var pos := Vector2(x + side * (span * 0.67 + 24 + j * 26), 96)
		_diamond(pos, 12, INK)
		_diamond(pos, 8, PAPER if j < f.subs else Color("45516b"))
		_diamond(pos, 4, accent if j < f.subs else INK)
	_text(Vector2(x + side * 44, 44), NAMES[0 if _jade(i) else 1], 24, PAPER, true)
	_text(Vector2(x + side * (span - 65), 44), "%d / %d" % [f.hp, FighterState.MAX_HP], 16, PAPER)
	_draw_crest(Vector2(edge + 62 * side, 62), accent, i)
	if _sim.winner() != -1:
		return
	var status := ""
	if f.awakened():
		status = ("毁灭火体" if _jade(i) else "海神三叉戟") + "  " + _seconds(f.awaken_timer)
		_bar(x, 108, span * 0.66, 4, side, float(f.awaken_timer) / MatchSim.AWAKEN_DURATION, Fx.GOLD)
	elif f.can_awaken():
		status = "O  可觉醒" if i == 0 else "可觉醒"
	elif f.unarmed:
		status = "卸尺"
	if f.burn_timer > 0:
		status += "  灼烧"
	_text(Vector2(x + side * 214, 43), status, 15, GOLD)
	var phase := f.phase()
	if _hint_time[i] > 0 or PHASES.has(phase):
		var label: String = _hint[i] if _hint_time[i] > 0 else PHASES[phase]
		var tint := GOLD if _hint_time[i] > 0 or phase == "startup" else (accent if phase == "active" else Color("bac7de"))
		_panel(x, 117, 106, 29, side, INK)
		_text(Vector2(x + side * 53, 138), label, 17, tint)
	_draw_conditions(f, x + side * 112, side)
	if _move_time[i] > 0:
		var y := 181.0 if debug else 153.0
		var w := maxf(166.0, _moves[i].length() * 28.0 + 56)
		_panel(x, y, w, 42, side, Color("10192df2"))
		_panel(x, y + 40, w - 20, 3, side, accent)
		_diamond(Vector2(x + side * 14, y + 21), 6, accent)
		_text(Vector2(x + side * w / 2, y + 30), _moves[i], 27, PAPER, true)
	if _linger[i] > 0:
		_text(Vector2(x + side * 101, (252 if debug else 224) if _move_time[i] > 0 else 194), _combo[i], 25, GOLD)
	if not _jade(i) and _sim.fighters[1 - i].seeds >= f.data.detonate.max_seeds and f.action != &"cinematic":
		var y := 273.0 if debug else 239.0
		_panel(x, y, 194, 29, side, INK)
		_text(Vector2(x + side * 92, y + 21), "空格 + U  引爆" if i == 0 else "RB + X  引爆", 17, GOLD)
	if debug:
		var info := "%s  %d  %s   停顿 %d   硬直 %d" % [f.action, f.action_frame, phase, f.hitstop, f.stun]
		if f.action == &"attack":
			info += "  %s ×%d" % [f.move_id, f.hit_index + 1]
		_text(Vector2(edge + 294 * side, 166), info, 15, PAPER)


func _seconds(frames: int) -> String:
	return "%.1f秒" % (ceilf(frames * MatchSim.TICK * 10) / 10)


func _draw_conditions(f: FighterState, x: float, side: float) -> void:
	if f.seeds > 0:
		_chip(x, side, "种子×%d " % f.seeds + _seconds(f.seed_timer), Fx.JADE)
		x += side * 124
	if f.action == &"rooted":
		_chip(x, side, "定身 " + _seconds(f.stun), GOLD)
		x += side * 124
	elif f.root_immunity > 0:
		_chip(x, side, "免定身 " + _seconds(f.root_immunity), Color("85ddff"))
		x += side * 124
	if f.poison_timer > 0:
		_chip(x, side, "中毒 " + _seconds(f.poison_timer), Color("e7a3ff"))


func _chip(x: float, side: float, label: String, tint: Color) -> void:
	_panel(x, 117, 122, 29, side, INK)
	_text(Vector2(x + side * 56, 137), label, 15, tint)


func _draw_crest(center: Vector2, color: Color, i: int) -> void:
	_diamond(center, 48, INK)
	_diamond(center, 44, GOLD)
	_diamond(center, 41, INK)
	_diamond(center, 34, color.darkened(0.56))
	_diamond(center, 28, INK)
	_text(center + Vector2(0, 7), "%dP" % (i + 1), 20, color)


func _draw_center(center: Vector2) -> void:
	_canvas.draw_circle(center, 48, INK, true, -1, true)
	_canvas.draw_arc(center, 43, 0, TAU, 72, GOLD, 2, true)
	for i in 12:
		var dir := Vector2.UP.rotated(TAU * i / 12)
		_canvas.draw_line(center + dir * 34, center + dir * 40, GOLD, 2, true)
	var loop := PackedVector2Array()
	for i in 81:
		var t := i * TAU / 80.0
		loop.append(center + Vector2(26 * sin(t), 11 * sin(2 * t)))
	_canvas.draw_polyline(loop, PAPER, 5, true)


func _banner(mid: float, y: float, title: String, color: Color) -> void:
	var w := maxf(366.0, title.length() * 53.0 + 100)
	_panel(mid - w / 2, y - 35, w, 70, 1, Color("10192df2"))
	_canvas.draw_line(Vector2(mid - w / 2, y + 35), Vector2(mid + w / 2, y + 35), color, 3)
	_diamond(Vector2(mid - w * 0.43, y), 9, color)
	_diamond(Vector2(mid + w * 0.43, y), 9, color)
	_text(Vector2(mid, y + 16), title, 45, PAPER, true)


func _diamond(center: Vector2, r: float, color: Color) -> void:
	var points := PackedVector2Array()
	for dir: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		points.append(center + dir * r)
	_canvas.draw_colored_polygon(points, color)


func _panel(x: float, y: float, w: float, h: float, side: float, color: Color) -> void:
	var slant := minf(h * 0.52, w * 0.33)
	_canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(x, y), Vector2(x + side * w, y),
		Vector2(x + side * (w - slant), y + h), Vector2(x, y + h)
	]), color)


func _bar(x: float, y: float, w: float, h: float, side: float, ratio: float, color: Color) -> void:
	if ratio > 0:
		_panel(x, y, w * minf(1.0, ratio), h, side, color)


func _text(at: Vector2, text: String, size: int, color: Color, title := false) -> void:
	if text.is_empty():
		return
	var font := _title_font if title else _font
	var start := at - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2, 0)
	_canvas.draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, INK)
	_canvas.draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
