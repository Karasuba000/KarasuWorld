extends Control

## 新手教程 · 独立关卡
## 不进选歌列表、不算成绩：八段递进练习（键位 → tap → 判定 → 连击 → 长条 → 黄键 → 双押 → 综合演练）
## 键位与判定窗口直接复用 Game.LANE_KEYS 与 Judge 的默认窗口，保证和正式曲目一致

const TRAVEL := 1.15          ## 音符从轨道顶落到判定线的时间（秒）
const NOTE_W := 92.0
const NOTE_H := 18.0
const PERFECT_MS := 45.0
const GOOD_MS := 100.0
const CARD_W := 400.0

var phase := -1
var clock := 0.0
var notes: Array = []
var state := "idle"          ## idle | keys | run | result
var counts := {"perfect": 0, "good": 0, "miss": 0}
var combo := 0
var max_combo := 0
var key_seen := [false, false, false, false]
var key_active := [false, false, false, false]
var key_down := [false, false, false, false]
var touch_lanes := {}     ## 手指 index → 轨道，鼠标/触屏都走这条
var touch_layer: Control
var flash := [0.0, 0.0, 0.0, 0.0]
var feedbacks: Array = []
var field := Rect2()
var line_y := 0.0
var lane_w := 100.0
var _phase_end_guard := 0.0

var step_lbl: Label
var title_lbl: Label
var body_lbl: Label
var stat_lbl: Label
var chip_letters: Array = []
var chips: Array = []
var result_layer: Control
var result_box: VBoxContainer
var audio: AudioStreamPlayer
var sfx_perfect: AudioStream
var sfx_good: AudioStream
var sfx_miss: AudioStream
var sfx_players: Array = []
var field_view: FieldView

## 轨道画布：必须是子节点，否则父节点 _draw 会被背景色块盖住
class FieldView extends Control:
	var host

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if host == null:
			return
		var lx: float = host.field.position.x
		var ry: float = host.field.position.y
		var rw: float = host.field.size.x
		var rh: float = host.field.size.y
		var lane_w: float = host.lane_w
		var line_y: float = host.line_y
		var clock: float = host.clock

		# 轨道底板
		for i in 4:
			var r := Rect2(lx + lane_w * i, ry, lane_w, rh)
			var tint := Color(1, 1, 1, 0.02) if i % 2 == 0 else Color(1, 1, 1, 0.045)
			draw_rect(r, tint, true)
			draw_line(Vector2(r.position.x, ry), Vector2(r.position.x, ry + rh), Color(UIKit.LINE, 0.55), 1.0)
		draw_line(Vector2(lx + rw, ry), Vector2(lx + rw, ry + rh), Color(UIKit.LINE, 0.55), 1.0)

		# 判定线
		draw_line(Vector2(lx, line_y), Vector2(lx + rw, line_y), Color(UIKit.ACCENT, 0.85), 1.5)
		draw_line(Vector2(lx, line_y + 3), Vector2(lx + rw, line_y + 3), Color(UIKit.ACCENT, 0.16), 2.0)

		# 按键命中光
		for i in 4:
			var f: float = float(host.flash[i])
			if f <= 0.0:
				continue
			var r2 := Rect2(lx + lane_w * i + 6.0, line_y - 26.0, lane_w - 12.0, 52.0)
			draw_rect(r2, Color(UIKit.LANE_COLORS[i], 0.1 * f), true)

		# 音符
		var px_per_s := (line_y - ry) / 1.15
		for n in host.notes:
			if bool(n["done"]):
				continue
			var lane := int(n["lane"])
			var tp := str(n.get("type", "tap"))
			var cx := lx + lane_w * (float(lane) + 0.5)
			var w := minf(150.0, lane_w - 24.0)
			var t_note := float(n["t"])
			var y_head := line_y - (t_note - clock) * px_per_s
			if tp == "hold":
				var dur := float(n.get("dur", 1.0))
				var y_tail := line_y - (t_note + dur - clock) * px_per_s
				var bw := w * 0.72
				var body := Rect2(cx - bw * 0.5, y_tail, bw, y_head - y_tail)
				if body.size.y > 0.0:
					draw_rect(body, Color(1, 1, 1, 0.26), true)
					draw_rect(body, Color(1, 1, 1, 0.72), false, 1.0)
				var rh2 := Rect2(cx - w * 0.5, y_head - 10.0, w, 20.0)
				draw_rect(rh2, Color(1, 1, 1, 0.97), true)
				draw_rect(rh2, Color(1, 1, 1, 0.6), false, 1.0)
			elif tp == "catch":
				var rc := Rect2(cx - w * 0.5, y_head - 6.0, w, 12.0)
				draw_rect(rc, Color(UIKit.HOLD, 0.92), true)
				draw_rect(rc, Color(1, 1, 1, 0.5), false, 1.0)
			else:
				if y_head < ry - 40.0 or y_head > line_y + 120.0:
					continue
				var r3 := Rect2(cx - w * 0.5, y_head - 9.0, w, 18.0)
				draw_rect(r3, Color(1, 1, 1, 0.95), true)
				draw_rect(r3, Color(1, 1, 1, 0.55), false, 1.0)

		# 轨道底部键名
		for i in 4:
			var cx2 := lx + lane_w * (float(i) + 0.5)
			draw_string(get_theme_default_font(), Vector2(cx2 - 30, ry + rh + 22), host._lane_word(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(UIKit.DIM, 0.85))

		# 判定反馈
		for fb in host.feedbacks:
			var lane2 := int(fb["lane"])
			var life := clampf(float(fb["life"]) / 0.85, 0.0, 1.0)
			var cx3 := lx + lane_w * (float(lane2) + 0.5)
			var col: Color = fb["color"]
			draw_string(get_theme_default_font(), Vector2(cx3 - 44, line_y - 46.0 - (1.0 - life) * 24.0), str(fb["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(col, life))


const PHASES := [
	{
		"title": "认识四个按键",
		"body": "四条轨道分别对应 D、F、J、K，也可使用方向键 ←↓↑→；移动端可直接点击右侧四条轨道。\n\n请先将四条轨道各触碰一次。轨道底部将逐一点亮，全部点亮后进入下一步。",
	},
	{
		"title": "击打第一个音符",
		"body": "音符自上而下下落，抵达判定线时按下对应按键。\n\n本组共六个音符，间隔较宽。请优先保证准确，避免提前按键。",
	},
	{
		"title": "判定分为三档",
		"body": "时间差在 ±45 毫秒以内判定为 PERFECT，±100 毫秒以内判定为 GOOD，超出则判定为 MISS。\n\n判定偏移时会标注「早」或「晚」，请根据提示调整节奏。",
	},
	{
		"title": "连击与准确率",
		"body": "十八个音符连续出现，左右交替。\n\n连击（COMBO）仅要求不出现 MISS；准确率中 GOOD 按 60% 计入，因此 PERFECT 占比决定最终评级。",
	},
	{
		"title": "长条：保持按住",
		"body": "长条带有白色拖尾。长条头部抵达判定线时按下，并持续按住，直至末端完全通过判定线。\n\n中途松开将判定为 MISS，并非单次按键即可完成。",
	},
	{
		"title": "黄键：按住接取，无需点按",
		"body": "黄色方块无需逐次点击。保持手指按住对应轨道，音符通过判定线时将自动接取。\n\n下方将连续出现一组黄键，保持按住即可一次接取整组，无需逐个点击。",
	},
	{
		"title": "双押：两个键一起按",
		"body": "同一时刻落下的两个音符叫双押：左右手各负责一个键，同时按下。\n\n双押按「一对音符」分别判定，只按中一个会漏掉另一个。触屏设备请用两根手指分别按住两条轨道。下方六组双押，请两手一起落键。",
	},
	{
		"title": "综合演练：混合节奏",
		"body": "最后一关把前面学到的内容混在一起：单点、双押、长条和黄键都会出现。\n\n按自己的节奏完成即可，不必追求全 PERFECT。",
	},
]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE   ## 触屏要能落到 _unhandled_input
	UIKit.bg_rect(self)
	UIKit.grid_bg(self, 96, 0.02)
	field_view = FieldView.new()
	field_view.host = self
	field_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(field_view)

	# 触屏接收层：铺在轨道区域上，手指按下 / 滑动 / 松开都从这里进
	touch_layer = Control.new()
	touch_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	touch_layer.gui_input.connect(_on_touch_gui)
	add_child(touch_layer)
	_build_ui()
	_setup_sfx()
	_restart()
	_notification(Control.NOTIFICATION_RESIZED)

## ---------- 界面 ----------

func _build_ui() -> void:
	var head := UIKit.hbox(self, 14)
	head.set_anchors_preset(Control.PRESET_TOP_LEFT)
	head.offset_left = 36
	head.offset_top = 20
	head.offset_right = 900
	head.offset_bottom = 62
	UIKit.label(head, "新手教程", 27, UIKit.TEXT)
	UIKit.label(head, "四键入门 · 独立练习关，不计成绩", 14, UIKit.DIM)

	var b_back := UIKit.button(self, "返回章节选择", Vector2(132, 40), 14)
	b_back.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	b_back.offset_left = -168
	b_back.offset_top = 22
	b_back.offset_right = -36
	b_back.offset_bottom = 62
	b_back.focus_mode = Control.FOCUS_NONE
	b_back.pressed.connect(_go_back)

	var card := UIKit.panel(self, UIKit.PANEL)
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.offset_left = 36
	card.offset_top = 96
	card.offset_right = 36 + CARD_W
	card.offset_bottom = 96 + 470

	var v := UIKit.vbox(card, 10)
	step_lbl = UIKit.label(v, "STEP 1 / 4", 12, UIKit.ACCENT)
	title_lbl = UIKit.label(v, "", 26, UIKit.TEXT)
	body_lbl = UIKit.label(v, "", 14, UIKit.DIM)
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UIKit.hairline(v, UIKit.LINE)

	var chip_row := UIKit.hbox(v, 8)
	for i in 4:
		var cp := PanelContainer.new()
		cp.custom_minimum_size = Vector2(64, 64)
		cp.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var l := UIKit.label(cp, _lane_hint(i), 18, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		chip_row.add_child(cp)
		chips.append(cp)
		chip_letters.append(l)

	UIKit.hairline(v, UIKit.LINE)
	stat_lbl = UIKit.label(v, "", 13, UIKit.DIM)
	stat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var bottom := UIKit.hbox(self, 10)
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 36
	bottom.offset_right = -36
	bottom.offset_top = -56
	bottom.offset_bottom = -20
	var b_again := UIKit.button(bottom, "重新练习", Vector2(118, 36), 13)
	b_again.focus_mode = Control.FOCUS_NONE
	b_again.pressed.connect(_restart)
	var b_skip := UIKit.button(bottom, "跳过教程", Vector2(108, 36), 13)
	b_skip.focus_mode = Control.FOCUS_NONE
	b_skip.pressed.connect(_go_menu)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(sp)

	result_layer = Control.new()
	result_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_layer.visible = false
	result_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(result_layer)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.74)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_layer.add_child(center)

	var rp := UIKit.panel(center, UIKit.PANEL_HI)
	rp.custom_minimum_size = Vector2(520, 0)
	result_box = UIKit.vbox(rp, 10)

func _lane_hint(i: int) -> String:
	match i:
		0:
			return "D\n←"
		1:
			return "F\n↓"
		2:
			return "J\n↑"
		3:
			return "K\n→"
	return "?"

func _lane_word(i: int) -> String:
	match i:
		0:
			return "D  左"
		1:
			return "F  下"
		2:
			return "J  上"
		3:
			return "K  右"
	return "?"

func _refresh_chips() -> void:
	for i in 4:
		var cp: PanelContainer = chips[i]
		var sb := StyleBoxFlat.new()
		var on := bool(key_active[i]) or bool(key_seen[i])
		sb.bg_color = Color(UIKit.LANE_COLORS[i], 0.28) if on else Color(UIKit.PANEL, 0.7)
		sb.border_color = Color(UIKit.LANE_COLORS[i], 0.95) if on else Color(UIKit.LINE, 0.85)
		sb.set_border_width_all(1)
		sb.set_content_margin_all(0)
		cp.add_theme_stylebox_override("panel", sb)
		var l: Label = chip_letters[i]
		l.add_theme_color_override("font_color", UIKit.LANE_COLORS[i] if on else UIKit.DIM)

## ---------- 音频（可选） ----------

func _setup_audio() -> void:
	for dir in ["res://assets/tutorial", "res://content/tutorial"]:
		for ext in ["ogg", "wav", "mp3"]:
			var p := str(dir).path_join("audio." + ext)
			var stream: AudioStream = null
			if ResourceLoader.exists(p):
				stream = load(p)
			elif FileAccess.file_exists(p):
				# 运行时新放进目录的音频没有 .import，直接按字节解出来
				stream = Karazip.audio_from_bytes(FileAccess.get_file_as_bytes(p), p)
			if stream != null:
				audio = AudioStreamPlayer.new()
				audio.stream = stream
				audio.volume_db = -8.0
				add_child(audio)
				audio.finished.connect(_play_audio)   # 循环
				return

func _play_audio() -> void:
	if audio != null:
		audio.play()

func _stop_audio() -> void:
	if audio != null:
		audio.stop()

## 打击音：跟随设置里的音色与开关，和正式曲目同一套资源
func _setup_sfx() -> void:
	var style := str(Game.settings.get("sfx_style", "wood"))
	var dir := "res://assets/sfx/%s/" % style
	sfx_perfect = _load_sfx(dir + "hit_perfect.wav")
	if sfx_perfect == null:
		dir = "res://assets/sfx/"
		sfx_perfect = _load_sfx(dir + "hit_perfect.wav")
	sfx_good = _load_sfx(dir + "hit_good.wav")
	sfx_miss = _load_sfx(dir + "hit_miss.wav")
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)

func _load_sfx(path: String) -> AudioStream:
	return ChartLoader.load_audio_file(path)

func _play_sfx(kind: String, lane := 0) -> void:
	if not bool(Game.settings.get("hit_sound", true)):
		return
	var st: AudioStream = null
	match kind:
		"perfect":
			st = sfx_perfect
		"good":
			st = sfx_good
		"miss":
			st = sfx_miss
	if st == null or sfx_players.is_empty():
		return
	var vol := clampf(float(Game.settings.get("hit_volume", 0.7)), 0.0, 1.0)
	var target: AudioStreamPlayer = null
	for p in sfx_players:
		if not p.playing:
			target = p
			break
	if target == null:
		target = sfx_players[0]
	target.stream = st
	var pitches := [1.0, 1.035, 0.975, 1.055]
	target.pitch_scale = float(pitches[clampi(lane, 0, 3)])
	target.volume_db = linear_to_db(maxf(vol, 0.001))
	if kind == "miss":
		target.volume_db -= 9.0
		target.pitch_scale = 1.0
	target.play()

## ---------- 流程 ----------

func _restart() -> void:
	result_layer.visible = false
	_stop_audio()
	counts = {"perfect": 0, "good": 0, "miss": 0}
	combo = 0
	max_combo = 0
	key_seen = [false, false, false, false]
	key_active = [false, false, false, false]
	key_down = [false, false, false, false]
	touch_lanes.clear()
	flash = [0.0, 0.0, 0.0, 0.0]
	feedbacks.clear()
	_stop_phase()
	_set_phase(0)

func _set_phase(i: int) -> void:
	phase = i
	clock = 0.0
	notes.clear()
	feedbacks.clear()
	combo = 0
	_phase_end_guard = 0.0
	if i >= PHASES.size():
		_finish()
		return
	var data: Dictionary = PHASES[i]
	step_lbl.text = "STEP %d / %d" % [i + 1, PHASES.size()]
	title_lbl.text = str(data["title"])
	body_lbl.text = str(data["body"])
	_refresh_chips()
	_update_stats()
	if i == 0:
		state = "keys"
	else:
		state = "run"
		_build_notes(i)
		_play_audio()

func _build_notes(i: int) -> void:
	var first := 1.5          ## 落在 120BPM 的第三拍上，和配乐对齐
	match i:
		1:
			var seq_a := [0, 1, 2, 3, 2, 1]
			for k in seq_a.size():
				_add_note(first + float(k) * 1.5, int(seq_a[k]), "tap")
		2:
			var seq_b := [0, 0, 1, 1, 2, 2, 3, 3]
			for k in seq_b.size():
				_add_note(first + float(k) * 1.5, int(seq_b[k]), "tap")
		3:
			var seq_c := [0, 2, 1, 3, 0, 2, 1, 3, 0, 1, 2, 3, 3, 2, 1, 0, 1, 2]
			for k in seq_c.size():
				_add_note(first + float(k) * 1.0, int(seq_c[k]), "tap")
		4:
			_add_note(first, 0, "hold", 2.0)
			_add_note(first + 4.0, 2, "hold", 2.0)
			_add_note(first + 8.0, 3, "hold", 3.0)
		5:
			# 十颗黄键挤成一条流水：按住一次就能全接，不需要一颗颗点
			for k in 10:
				_add_note(first + float(k) * 0.22, 1, "catch")
			for k in 4:
				_add_note(first + 4.6 + float(k) * 0.22, 3, "catch")
		6:
			# 六组双押：左右手各按一轨，同一时刻落下
			var pairs := [[0, 2], [1, 3], [0, 3], [0, 1], [2, 3], [1, 2]]
			for k in pairs.size():
				var pr: Array = pairs[k]
				var t0 := first + float(k) * 1.7
				_add_note(t0, int(pr[0]), "tap")
				_add_note(t0, int(pr[1]), "tap")
		7:
			# 综合演练：单点 → 双押 → 长条夹单点 → 黄键流水 → 双押 → 长条夹单点 → 黄键 → 收尾双押
			_add_note(first, 0, "tap")
			_add_note(first + 0.6, 1, "tap")
			_add_note(first + 1.2, 2, "tap")
			_add_note(first + 1.8, 1, "tap")
			_add_note(first + 1.8, 3, "tap")
			_add_note(first + 2.6, 0, "hold", 1.8)
			_add_note(first + 3.0, 1, "tap")
			_add_note(first + 3.4, 2, "tap")
			for k in 8:
				_add_note(first + 4.4 + float(k) * 0.2, 3, "catch")
			_add_note(first + 5.4, 1, "tap")
			_add_note(first + 5.8, 2, "tap")
			_add_note(first + 6.6, 0, "tap")
			_add_note(first + 6.6, 2, "tap")
			_add_note(first + 7.4, 3, "hold", 1.6)
			_add_note(first + 7.8, 0, "tap")
			_add_note(first + 8.2, 1, "tap")
			for k in 6:
				_add_note(first + 9.2 + float(k) * 0.2, 1, "catch")
			_add_note(first + 10.4, 0, "tap")
			_add_note(first + 10.4, 3, "tap")

func _add_note(t: float, lane: int, type: String, dur := 0.0) -> void:
	notes.append({
		"t": t, "lane": lane, "type": type, "dur": dur,
		"done": false, "holding": false, "head_grade": "",
	})

func _stop_phase() -> void:
	state = "idle"
	clock = 0.0
	notes.clear()

func _all_notes_done() -> bool:
	for n in notes:
		if not bool(n["done"]):
			return false
	return true

func _physics_process(delta: float) -> void:
	for i in 4:
		if flash[i] > 0.0:
			flash[i] = maxf(flash[i] - delta * 3.2, 0.0)
	for f in feedbacks:
		f["life"] = float(f["life"]) - delta
	feedbacks = feedbacks.filter(func(f): return float(f["life"]) > 0.0)

	if state != "run":
		_redraw_field()
		return
	clock += delta
	for n in notes:
		if bool(n["done"]):
			continue
		var tp := str(n.get("type", "tap"))
		var lane := int(n["lane"])
		if tp == "hold":
			if bool(n.get("holding", false)):
				if not bool(key_down[lane]):
					_fail_hold(n)
				elif clock >= float(n["t"]) + float(n["dur"]):
					_complete_hold(n)
			elif clock > float(n["t"]) + GOOD_MS / 1000.0:
				_judge_miss(n)
		elif tp == "catch":
			# 黄键只看"经过时有没有按住"，不看点按
			if clock >= float(n["t"]) - 0.02 and bool(key_down[lane]):
				n["done"] = true
				counts["perfect"] += 1
				combo += 1
				max_combo = maxi(max_combo, combo)
				_play_sfx("perfect", lane)
				_add_feedback("接取", UIKit.HOLD, lane)
				_update_stats()
			elif clock > float(n["t"]) + 0.16:
				_judge_miss(n)
		else:
			if clock > float(n["t"]) + GOOD_MS / 1000.0:
				_judge_miss(n)
	if _all_notes_done():
		_phase_end_guard += delta
		if _phase_end_guard > 0.9:
			_stop_audio()
			_set_phase(phase + 1)
	_redraw_field()

func _redraw_field() -> void:
	if field_view != null:
		field_view.queue_redraw()

func _finish() -> void:
	state = "result"
	var total: int = counts["perfect"] + counts["good"] + counts["miss"]
	var acc := Judge.accuracy(int(counts["perfect"]), int(counts["good"]), total)
	var grade := Judge.grade_for(acc)
	for c in result_box.get_children():
		result_box.remove_child(c)
		c.queue_free()
	UIKit.label(result_box, "练习完成", 22, UIKit.ACCENT)
	UIKit.label(result_box, "四键入门 · 已完成全部 %d 步" % PHASES.size(), 13, UIKit.DIM)
	UIKit.hairline(result_box, UIKit.LINE)
	var row := UIKit.hbox(result_box, 18)
	var grade_color: Color = Judge.grade_color(grade)
	UIKit.label(row, grade, 44, grade_color)
	UIKit.label(row, "%.2f%%" % (acc * 100.0), 24, UIKit.TEXT)
	UIKit.label(result_box, "P %d　G %d　M %d　最大连击 %d" % [
		int(counts["perfect"]), int(counts["good"]), int(counts["miss"]), max_combo
	], 14, UIKit.DIM)
	var tip := "现已可进入正式曲目。建议从 EZ 难度开始，逐步提高 PERFECT 比例。"
	if acc >= 0.98:
		tip = "准确率稳定。建议选择一首 EZ 难度曲目，尝试正式谱面。"
	elif acc < 0.78:
		tip = "请保持节奏，准确优先于速度。可点击「重新练习」再次尝试。"
	UIKit.label(result_box, tip, 13, UIKit.DIM)
	# 教程保底：第一章全部收集品直接收录（Kc 等玩家在图鉴里阅读时到账）
	var granted := Collect.grant_chapter(Collect.TUTORIAL_CHAPTER)
	var ch1_total := Collect.chapter_parts(Collect.TUTORIAL_CHAPTER).size()
	if granted > 0:
		UIKit.label(result_box, "卷宗《龙陨》第一章已全部收录（%d 条），并归入卷一「遗骸」；阅读后共可获得 +%d Kcoin。" % [granted, granted * Collect.KC_PER_ITEM], 14, UIKit.GOLD)
	else:
		UIKit.label(result_box, "卷宗《龙陨》第一章 %d 条已存入存档，请前往收集品页面阅读并领取 Kcoin。" % ch1_total, 13, UIKit.DIM)
	UIKit.hairline(result_box, UIKit.LINE)
	var btns := UIKit.hbox(result_box, 10)
	var story_pending := Game.needs_story_prologue()
	var b_again: Button
	if story_pending:
		var b_story := UIKit.primary_button(btns, "继续 · 进入序章", Vector2(176, 42), 15)
		b_story.focus_mode = Control.FOCUS_NONE
		b_story.pressed.connect(_go_story)
		b_again = UIKit.button(btns, "重新练习", Vector2(110, 42), 14)
	else:
		b_again = UIKit.primary_button(btns, "重新练习", Vector2(150, 42), 15)
	b_again.focus_mode = Control.FOCUS_NONE
	b_again.pressed.connect(_restart)
	var b_menu := UIKit.button(btns, "返回选曲", Vector2(120, 42), 15)
	b_menu.focus_mode = Control.FOCUS_NONE
	b_menu.pressed.connect(_go_menu)
	var b_coll := UIKit.button(btns, "查看收集品", Vector2(120, 42), 15)
	b_coll.focus_mode = Control.FOCUS_NONE
	b_coll.pressed.connect(func() -> void: Game.goto_scene("res://scenes/collectibles.tscn"))
	var b_back := UIKit.button(btns, "返回章节选择", Vector2(140, 42), 15)
	b_back.focus_mode = Control.FOCUS_NONE
	b_back.pressed.connect(_go_back)
	result_layer.visible = true

## ---------- 输入 ----------

func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch):
		return
	if result_layer != null and result_layer.visible:
		return
	var st := event as InputEventScreenTouch
	var lane := _lane_at(st.position)
	if lane < 0:
		return
	_apply_touch(st.index, lane, st.pressed)
	get_viewport().set_input_as_handled()

## 轨道上的触屏接收层：手机 / 平板走这条，桌面用鼠标左键也能点
func _on_touch_gui(event: InputEvent) -> void:
	if result_layer != null and result_layer.visible:
		return
	var pos := Vector2.ZERO
	var pressed := false
	var idx := 100
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		pos = st.position
		pressed = st.pressed
		idx = st.index
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		pos = mb.position
		pressed = mb.pressed
	else:
		return
	if touch_layer.size.x <= 1.0:
		return
	var lane := clampi(int(pos.x / (touch_layer.size.x / 4.0)), 0, 3)
	if pos.y < 0.0 or pos.y > touch_layer.size.y:
		return
	_apply_touch(idx, lane, pressed)
	touch_layer.accept_event()

func _apply_touch(index: int, lane: int, pressed: bool) -> void:
	if pressed:
		touch_lanes[index] = lane
		key_down[lane] = true
		key_active[lane] = true
		_refresh_chips()
		if state == "keys":
			key_seen[lane] = true
			flash[lane] = 1.0
			_check_keys_done()
		elif state == "run":
			_press_lane(lane)
	elif touch_lanes.has(index):
		var rel := int(touch_lanes[index])
		touch_lanes.erase(index)
		key_down[rel] = false
		key_active[rel] = false
		_refresh_chips()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.keycode == KEY_ESCAPE and k.pressed:
			_go_back()
			accept_event()
			return
		var lane := _lane_of(k)
		if lane < 0:
			return
		if k.pressed and not k.echo:
			key_active[lane] = true
			key_down[lane] = true
			_refresh_chips()
			if state == "keys":
				key_seen[lane] = true
				flash[lane] = 1.0
				_check_keys_done()
			elif state == "run":
				_press_lane(lane)
			accept_event()
		elif not k.pressed:
			key_active[lane] = false
			key_down[lane] = false
			_refresh_chips()
			accept_event()

func _lane_of(k: InputEventKey) -> int:
	for lane in 4:
		var keys: Array = Game.LANE_KEYS[lane]
		if k.physical_keycode in keys or k.keycode in keys:
			return lane
	return -1

func _lane_at(pos: Vector2) -> int:
	var local := pos - global_position
	if not field.has_point(local):
		return -1
	return clampi(int((local.x - field.position.x) / lane_w), 0, 3)

func _check_keys_done() -> void:
	for b in key_seen:
		if not bool(b):
			return
	state = "run"
	clock = 0.0
	_set_phase(1)

func _press_lane(lane: int) -> void:
	flash[lane] = 1.0
	var best := -1
	var best_d := 9.0
	for i in notes.size():
		var n: Dictionary = notes[i]
		if bool(n["done"]) or bool(n.get("holding", false)) or int(n["lane"]) != lane:
			continue
		if str(n.get("type", "tap")) == "catch":
			continue      # 黄键不吃点按
		var d := absf(clock - float(n["t"]))
		if d <= GOOD_MS / 1000.0 and d < best_d:
			best_d = d
			best = i
	if best < 0:
		_add_feedback("无音符", UIKit.DIM, lane)
		return
	var n: Dictionary = notes[best]
	var head := (clock - float(n["t"])) * 1000.0
	if str(n.get("type", "tap")) == "hold":
		# 长条：头部落点判定，然后要一直按住
		if absf(head) <= PERFECT_MS:
			n["head_grade"] = "perfect"
		else:
			n["head_grade"] = "good"
		n["holding"] = true
		_play_sfx(str(n["head_grade"]), lane)
		_add_feedback("保持按住", UIKit.HOLD, lane)
		return
	n["done"] = true
	if absf(head) <= PERFECT_MS:
		counts["perfect"] += 1
		combo += 1
		_play_sfx("perfect", lane)
		_add_feedback("PERFECT", UIKit.ACCENT, lane)
	elif absf(head) <= GOOD_MS:
		counts["good"] += 1
		combo += 1
		_play_sfx("good", lane)
		var tag := "早" if head < 0.0 else "晚"
		_add_feedback("GOOD · " + tag, UIKit.GOLD, lane)
	else:
		_judge_miss(n)
		return
	max_combo = maxi(max_combo, combo)
	_update_stats()

func _complete_hold(n: Dictionary) -> void:
	n["done"] = true
	n["holding"] = false
	var g := str(n.get("head_grade", "perfect"))
	if g == "perfect":
		counts["perfect"] += 1
		_play_sfx("perfect", int(n["lane"]))
		_add_feedback("长条完成", UIKit.HOLD, int(n["lane"]))
	else:
		counts["good"] += 1
		_play_sfx("good", int(n["lane"]))
		_add_feedback("长条完成 · GOOD", UIKit.GOLD, int(n["lane"]))
	combo += 1
	max_combo = maxi(max_combo, combo)
	_update_stats()

func _fail_hold(n: Dictionary) -> void:
	n["done"] = true
	n["holding"] = false
	counts["miss"] += 1
	combo = 0
	_play_sfx("miss", int(n["lane"]))
	_add_feedback("长条中断", UIKit.DANGER, int(n["lane"]))
	_update_stats()

func _judge_miss(n: Dictionary) -> void:
	n["done"] = true
	counts["miss"] += 1
	combo = 0
	_play_sfx("miss", int(n["lane"]))
	_add_feedback("MISS", UIKit.DANGER, int(n["lane"]))
	_update_stats()

func _add_feedback(text: String, color: Color, lane: int) -> void:
	feedbacks.append({"text": text, "color": color, "lane": lane, "life": 0.85})

func _update_stats() -> void:
	var total: int = counts["perfect"] + counts["good"] + counts["miss"]
	var acc := Judge.accuracy(int(counts["perfect"]), int(counts["good"]), total)
	stat_lbl.text = "P %d　G %d　M %d\nCOMBO %d　准确率 %.2f%%" % [
		int(counts["perfect"]), int(counts["good"]), int(counts["miss"]), combo, acc * 100.0
	]

## ---------- 布局与绘制 ----------

func _notification(what: int) -> void:
	if what == Control.NOTIFICATION_RESIZED:
		var w := size.x
		var h := size.y
		var left := 36.0 + CARD_W + 46.0
		var right := w - 36.0
		var top := 96.0
		var bottom := h - 84.0
		field = Rect2(left, top, maxf(right - left, 240.0), maxf(bottom - top, 240.0))
		line_y = field.position.y + field.size.y * 0.76
		lane_w = field.size.x / 4.0
		if touch_layer != null:
			touch_layer.position = field.position
			touch_layer.size = field.size
		_redraw_field()


## ---------- 场景跳转 ----------

func _go_story() -> void:
	_stop_audio()
	if Game.needs_story_prologue():
		Game.goto_scene("res://scenes/story_prologue.tscn")
	else:
		Game.goto_scene("res://scenes/boot.tscn")

func _go_back() -> void:
	_stop_audio()
	if Game.needs_story_prologue():
		Game.goto_scene("res://scenes/story_prologue.tscn")
		return
	Game.goto_scene("res://scenes/boot.tscn")

func _go_menu() -> void:
	_stop_audio()
	if Game.current_pack == "":
		Game.current_pack = Game.PACK_CHAPTER
	Game.goto_scene("res://scenes/menu.tscn")
