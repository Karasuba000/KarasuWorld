extends Control

## 隐藏最终 BOSS「白穗 / 血日观测」。
## 结构按普通关卡走：曲名/难度/进度/判定/结算一套齐全，只是规则反过来。
## 白穗音符不能打，打了就结一粒穗；穗条涨满即“数完”。
## 视觉零贴图：本体与对话框底都由 BossCorruption（黑底 + 1px 红边正方形）出。

const LANES := 4
const FALL := 2.0            ## 音符出生到判定线秒数
const HIT_W := 0.115         ## Perfect 窗口 ±秒
const MISS_W := 0.22
const BPM := 120.0
const BEAT := 60.0 / BPM     ## 0.5s
const MUSIC := "res://assets/songs/baishui_riyue.mp3"
const MUSIC_FALLBACK_LEN := 150.0

const SPIKE_HIT_COST := 9.0
const SPIKE_MISS_COST := 3.0
const NORMAL_HIT_GAIN := -2.2
const BASE_RISE := 0.46
const KEYS := [KEY_D, KEY_F, KEY_J, KEY_K]
const DIFF := "IN"

var _t := 0.0
var _len := MUSIC_FALLBACK_LEN
var _end := 140.0
var _phase_t := [0.0, 42.0, 87.0, 129.0, 142.0]
var _gauge := 0.0
var _phase := 0
var _chart: Array = []
var _notes: Array = []
var _next_note := 0
var _hit_normal := 0
var _seen_normal := 0
var _total_normal := 0
var _grains := 0
var _dead := false
var _dead_reason := ""
var _clear := false
var _rng := RandomNumberGenerator.new()

var _font: Font
var _avatar_box: Control
var _box_corrupt: BossCorruption
var _dialog_lbl: Label
var _speaker: Label
var _hud: Label
var _gauge_lbl: Label
var _hint: Label
var _cover: Label
var _title: Label
var _meta: Label

var _line_i := 0
var _line_chars := 0.0
var _lines: Array = []

var _audio: AudioStreamPlayer
var _flash_lane := -1
var _flash_col := Color(1, 1, 1, 0)
var _flash_t := 0.0
var _pressed := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_rng.seed = 20261205
	_load_music()
	_build_chart()
	_build_ui()
	_start_music()
	_lines = _dialog_script()
	set_process(true)


func _load_music() -> void:
	if ResourceLoader.exists(MUSIC):
		var st: AudioStream = load(MUSIC)
		if st != null:
			_len = st.get_length()
	_end = maxf(20.0, _len - 1.2)
	_phase_t = [0.0, _len * 0.28, _len * 0.58, _len * 0.86, maxf(_len * 0.94, _len - 4.0)]


func _build_chart() -> void:
	var beat := 2.0
	var last_lane := -1
	while beat < _end - 1.0:
		var p := _phase_at(beat)
		var gap := BEAT
		var rest := 0.32
		if p == 1:
			rest = 0.16
		elif p == 2:
			gap = BEAT * 0.5
			rest = 0.26
		if _rng.randf() > rest:
			var lane := _rng.randi_range(0, LANES - 1)
			if lane == last_lane:
				lane = (lane + 1 + _rng.randi_range(0, 1)) % LANES
			last_lane = lane
			_chart.append({"t": beat, "lane": lane, "kind": 0})
			_total_normal += 1
		beat += gap

	var spike_t := 5.0
	var spike_beats := 16.0
	while spike_t < _end - 2.0:
		var p2 := _phase_at(spike_t)
		spike_beats = 16.0
		if p2 == 1:
			spike_beats = 10.0
		elif p2 == 2:
			spike_beats = 6.0
		_chart.append({"t": spike_t + BEAT * 0.5, "lane": _rng.randi_range(0, LANES - 1), "kind": 1})
		if p2 >= 1 and _rng.randf() < 0.3:
			_chart.append({"t": spike_t + BEAT * 0.5 + 0.25, "lane": _rng.randi_range(0, LANES - 1), "kind": 1})
		spike_t += BEAT * spike_beats
	_chart.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))


func _phase_at(t: float) -> int:
	for i in range(_phase_t.size() - 1):
		if t >= float(_phase_t[i]) and t < float(_phase_t[i + 1]):
			return i
	return 3

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.show_behind_parent = true
	add_child(bg)

	# ── 头像：默认静态预渲染，设置里可以切回动态方块场 ──
	_avatar_box = Control.new()
	_avatar_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_avatar_box.offset_left = 44
	_avatar_box.offset_top = 20
	_avatar_box.offset_right = 44 + 176
	_avatar_box.offset_bottom = 20 + 176
	_avatar_box.clip_contents = true
	_avatar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_avatar_box)
	_build_avatar()
	var af := Panel.new()
	af.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	af.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var afs := StyleBoxFlat.new()
	afs.bg_color = Color(0, 0, 0, 0)
	afs.border_color = Color(1, 0.188, 0.251, 0.38)
	afs.set_border_width_all(1)
	af.add_theme_stylebox_override("panel", afs)
	_avatar_box.add_child(af)

	# ── 对话框：挪到上面，底是原生 ROW 乱码层，字纯白 ──
	var box := Control.new()
	box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	box.offset_left = -44 - 936
	box.offset_top = 20
	box.offset_right = -44
	box.offset_bottom = 196
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_box_corrupt = BossCorruption.new()
	_box_corrupt.configure(abs(hash("baishui_dialog")), BossCorruption.Mode.ROW, 2.0)
	_box_corrupt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_child(_box_corrupt)
	var frame := Panel.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color(1, 0.188, 0.251, 0.42)
	sb.set_border_width_all(1)
	frame.add_theme_stylebox_override("panel", sb)
	box.add_child(frame)

	_speaker = Label.new()
	_speaker.text = "白穗"
	_speaker.position = Vector2(18, 8)
	_speaker.add_theme_font_size_override("font_size", 12)
	_speaker.add_theme_color_override("font_color", Color(1, 1, 1, 0.66))
	_speaker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_speaker)

	_dialog_lbl = Label.new()
	_dialog_lbl.position = Vector2(18, 30)
	_dialog_lbl.size = Vector2(896, 140)
	_dialog_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialog_lbl.add_theme_font_size_override("font_size", 18)
	_dialog_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
	_dialog_lbl.add_theme_constant_override("line_spacing", 6)
	_dialog_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_dialog_lbl)

	# ── 普通关卡该有的抬头信息 ──
	_title = Label.new()
	_title.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_title.offset_left = 44
	_title.offset_top = -160
	_title.offset_right = 520
	_title.offset_bottom = -128
	_title.text = "日耀干扰"
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", Color(1, 1, 1, 0.94))
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)

	_meta = Label.new()
	_meta.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_meta.offset_left = 44
	_meta.offset_top = -132
	_meta.offset_right = 640
	_meta.offset_bottom = -108
	_meta.text = "%s · BPM %d · 隐藏关 · 白穗 / 血日观测" % [DIFF, int(BPM)]
	_meta.add_theme_font_size_override("font_size", 12)
	_meta.add_theme_color_override("font_color", Color(1, 0.188, 0.251, 0.78))
	_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_meta)

	_hud = Label.new()
	_hud.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hud.offset_left = 44
	_hud.offset_top = -104
	_hud.offset_right = 700
	_hud.offset_bottom = -78
	_hud.add_theme_font_size_override("font_size", 12)
	_hud.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)

	_gauge_lbl = Label.new()
	_gauge_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_gauge_lbl.offset_left = -260
	_gauge_lbl.offset_top = -104
	_gauge_lbl.offset_right = -44
	_gauge_lbl.offset_bottom = -78
	_gauge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gauge_lbl.add_theme_font_size_override("font_size", 12)
	_gauge_lbl.add_theme_color_override("font_color", Color(1, 0.188, 0.251, 0.9))
	_gauge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gauge_lbl)

	_hint = Label.new()
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_left = -380
	_hint.offset_top = -52
	_hint.offset_right = 380
	_hint.offset_bottom = -24
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.34))
	_hint.text = _phase_hint(0)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)

	_cover = Label.new()
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cover.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cover.add_theme_font_size_override("font_size", 28)
	_cover.add_theme_color_override("font_color", Color(1, 0.188, 0.251, 0.95))
	_cover.visible = false
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cover)


## 头像：静态 = 烘一张 RGBA 图；动态 = 原生 COVER 方块场。设置里切。
func _build_avatar() -> void:
	if bool(Game.settings.get("boss_avatar_anim", false)):
		var corr := BossCorruption.new()
		corr.configure(abs(hash("baishui_avatar")), BossCorruption.Mode.COVER, 3.2)
		corr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_avatar_box.add_child(corr)
		return
	var tr := TextureRect.new()
	tr.texture = _make_static_avatar(176)
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_avatar_box.add_child(tr)


## 一次性烘图：黑底 + 红边正方形，块小、数量多，全是方的。
func _make_static_avatar(n: int) -> ImageTexture:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 1))
	var r := RandomNumberGenerator.new()
	r.seed = 20261205
	var red := Color("#FF3040")
	for i in 200:
		var s := r.randi_range(8, 28)
		var x := r.randi_range(-s / 2, n - s / 2)
		var y := r.randi_range(-s / 2, n - s / 2)
		for px in range(0, s):
			_put(img, x + px, y, red, n)
			_put(img, x + px, y + s - 1, red, n)
		for py in range(0, s):
			_put(img, x, y + py, red, n)
			_put(img, x + s - 1, y + py, red, n)
	return ImageTexture.create_from_image(img)


func _put(img: Image, x: int, y: int, c: Color, n: int) -> void:
	if x < 0 or y < 0 or x >= n or y >= n:
		return
	img.set_pixel(x, y, c)

func _start_music() -> void:
	_audio = AudioStreamPlayer.new()
	if ResourceLoader.exists(MUSIC):
		_audio.stream = load(MUSIC)
	_audio.volume_db = -3.0
	add_child(_audio)
	if _audio.stream != null:
		_audio.play()


func _dialog_script() -> Array:
	var l := _len
	return [
		{"t": 0.8, "s": "……你来了。"},
		{"t": l * 0.04, "s": "坐。别碰那些白的。"},
		{"t": l * 0.08, "s": "不用看我。这里的字是给我自己看的。"},
		{"t": l * 0.12, "s": "我在数。数到第十一穗，天就红了。"},
		{"t": l * 0.16, "s": "第一穗，是去年冬天留下的。"},
		{"t": l * 0.20, "s": "第二穗，没人来收。"},
		{"t": l * 0.24, "s": "第三穗，我替他们记着。"},
		{"t": l * 0.28, "s": "数字会咬人。别看太久。"},
		{"t": l * 0.32, "s": "给。"},
		{"t": l * 0.36, "s": "别停。你一停，就得我自己数了。"},
		{"t": l * 0.40, "s": "第四穗。风从东边来。"},
		{"t": l * 0.44, "s": "第五穗。你听见了吗？"},
		{"t": l * 0.48, "s": "第六穗。天色在变。"},
		{"t": l * 0.52, "s": "第七穗。它们都低着头。"},
		{"t": l * 0.56, "s": "三米。你还差三米。"},
		{"t": l * 0.60, "s": "第八穗。别数错。"},
		{"t": l * 0.64, "s": "它们不是麦子。"},
		{"t": l * 0.68, "s": "第九穗。快了。"},
		{"t": l * 0.72, "s": "第十穗。"},
		{"t": l * 0.76, "s": "丰收。丰收。丰收。"},
		{"t": l * 0.80, "s": "还差一穗。"},
		{"t": l * 0.84, "s": "十一。"},
		{"t": l * 0.87, "s": "把眼睛闭上。"},
		{"t": l * 0.90, "s": "不。别闭。"},
		{"t": l * 0.93, "s": "抬头。"},
		{"t": l * 0.95, "s": "……你抬头了。"},
	]


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	if k.keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://scenes/menu.tscn")
		return
	if _dead or _clear:
		return
	if _phase == 3:
		_fail("你抬头了。三米之内不该抬头。")
		return
	for i in LANES:
		if k.keycode == KEYS[i]:
			_press_lane(i)
			return


var _pop: Label


func _popup(text: String, c: Color) -> void:
	if _pop == null:
		_pop = Label.new()
		_pop.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_pop.offset_left = -200
		_pop.offset_top = -300
		_pop.offset_right = 200
		_pop.offset_bottom = -250
		_pop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_pop.add_theme_font_size_override("font_size", 20)
		_pop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_pop)
	_pop.text = text
	_pop.add_theme_color_override("font_color", c)
	_pop.modulate.a = 1.0


func _press_lane(lane: int) -> void:
	var best := -1
	var best_d := 99.0
	var win := HIT_W * (0.5 if _phase == 2 else 1.0)
	for i in _notes.size():
		var n: Dictionary = _notes[i]
		if bool(n["judged"]) or int(n["lane"]) != lane:
			continue
		var d: float = absf(float(n["t"]) - _t)
		if d <= win and d < best_d:
			best_d = d
			best = i
	if best < 0:
		_flash_lane = lane
		_flash_col = Color(1, 1, 1, 0.08)
		_flash_t = 0.1
		return
	var nt: Dictionary = _notes[best]
	nt["judged"] = true
	_notes[best] = nt
	if int(nt["kind"]) == 1:
		_grains += 1
		_gauge = minf(100.0, _gauge + SPIKE_HIT_COST)
		_flash_lane = lane
		_flash_col = Color(1, 0.188, 0.251, 0.85)
		_flash_t = 0.12
		_popup("结 穗", Color(1, 0.188, 0.251, 0.95))
	else:
		_hit_normal += 1
		_gauge = maxf(0.0, _gauge + NORMAL_HIT_GAIN)
		_flash_lane = lane
		_flash_col = Color(1, 1, 1, 0.32)
		_flash_t = 0.12
		_popup("PERFECT", Color(1, 1, 1, 0.9))


func _process(delta: float) -> void:
	if not _dead and not _clear:
		_t += delta
		if _audio != null and _audio.playing:
			var mt := _audio.get_playback_position()
			if absf(mt - _t) > 0.15:
				_t = mt
		var p := _phase_at(_t)
		if p != _phase:
			_phase = p
			_hint.text = _phase_hint(p)
		while _next_note < _chart.size() and float(_chart[_next_note]["t"]) - FALL <= _t:
			var c: Dictionary = _chart[_next_note]
			_notes.append({"t": c["t"], "lane": c["lane"], "kind": c["kind"], "judged": false})
			if int(c["kind"]) == 0:
				_seen_normal += 1
			_next_note += 1
		for i in _notes.size():
			var n: Dictionary = _notes[i]
			if bool(n["judged"]):
				continue
			if _t > float(n["t"]) + MISS_W:
				n["judged"] = true
				_notes[i] = n
				if int(n["kind"]) == 1:
					_gauge = minf(100.0, _gauge + SPIKE_MISS_COST)
		_gauge = minf(100.0, _gauge + BASE_RISE * delta)
		if _gauge >= 100.0:
			_fail("数完了。")
		elif _t >= _end:
			_finish()
		_tick_dialog(delta)
		_refresh_hud()
	if _pop != null:
		_pop.modulate.a = maxf(0.0, _pop.modulate.a - delta * 3.2)
	_flash_t = maxf(0.0, _flash_t - delta)
	queue_redraw()


func _phase_hint(p: int) -> String:
	match p:
		1:
			return "D F J K 击打普通音符 · 请勿触碰白穗 · ESC 退出"
		2:
			return "判定窗口减半 · 白穗更密集 · 请勿触碰"
		3:
			return "抬头。什么都不要按。"
	return "D F J K 击打普通音符 · 请勿触碰白穗 · ESC 退出"


func _tick_dialog(delta: float) -> void:
	if _line_i < _lines.size() and _t >= float(_lines[_line_i]["t"]):
		_line_chars += delta * 26.0
		var full := str(_lines[_line_i]["s"])
		_dialog_lbl.text = full.substr(0, mini(int(_line_chars), full.length()))
		if _line_chars >= float(full.length()) + 36.0:
			_line_i += 1
			_line_chars = 0.0


func _refresh_hud() -> void:
	var rate := 0.0
	if _seen_normal > 0:
		rate = float(_hit_normal) / float(_seen_normal) * 100.0
	_hud.text = "接取 %d/%d（%.0f%%）· 结穗 %d · %05.1fs / %.0fs" % [_hit_normal, _seen_normal, rate, _grains, _t, _len]
	if _phase >= 2:
		_gauge_lbl.text = "数至 %s" % _to_farm(_gauge)
	else:
		_gauge_lbl.text = "数至 %.1f%%" % _gauge


func _to_farm(v: float) -> String:
	var ch := ["丰", "收", "丰", "收", "满", "仓"]
	var n := int(clampf(v / 100.0, 0.0, 1.0) * 8.0)
	var s := ""
	for i in n:
		s += ch[i % ch.size()]
	return s if s != "" else "…"

func _draw() -> void:
	var sz := size
	if sz.x < 10.0:
		return
	var lane_w := clampf(sz.x * 0.068, 72.0, 116.0)
	var field_w := lane_w * LANES
	var left := sz.x * 0.58 - field_w * 0.5
	var top_y := 212.0
	var judge_y := sz.y - 210.0
	var span := judge_y - top_y
	if span < 10.0:
		return

	for i in LANES + 1:
		var x := left + float(i) * lane_w
		draw_line(Vector2(x, top_y), Vector2(x, judge_y + 20.0), Color(1, 1, 1, 0.06), 1.0)
	draw_line(Vector2(left - 12.0, judge_y), Vector2(left + field_w + 12.0, judge_y), Color(1, 0.188, 0.251, 0.55), 2.0)

	# 穗条
	var gx := sz.x - 344.0
	var gw := 300.0
	draw_rect(Rect2(gx, sz.y - 92.0, gw, 6.0), Color(1, 1, 1, 0.09), true)
	draw_rect(Rect2(gx, sz.y - 92.0, gw * clampf(_gauge / 100.0, 0.0, 1.0), 6.0), Color(1, 0.188, 0.251, 0.9), true)

	for n in _notes:
		var t := float(n["t"])
		var dy := judge_y - (t - _t) / FALL * span
		if dy < top_y - lane_w or dy > judge_y + lane_w:
			continue
		var lx := left + float(int(n["lane"])) * lane_w
		if int(n["kind"]) == 1:
			var s := lane_w * 0.86
			var r := Rect2(lx + (lane_w - s) * 0.5, dy - s * 0.5, s, s)
			draw_rect(r, Color(0, 0, 0, 1), true)
			draw_rect(r, Color(1, 0.188, 0.251, 0.95), false, 2.0)
		else:
			var s2 := lane_w * 0.5
			var r2 := Rect2(lx + (lane_w - s2) * 0.5, dy - s2 * 0.5, s2, s2)
			draw_rect(r2, Color(0, 0, 0, 1), true)
			draw_rect(r2, Color(1, 0.188, 0.251, 0.62), false, 1.0)

	if _flash_t > 0.0 and _flash_lane >= 0:
		var fx := left + float(_flash_lane) * lane_w
		draw_rect(Rect2(fx + 2.0, judge_y - lane_w * 0.5, lane_w - 4.0, lane_w), Color(_flash_col, 0.22), true)


func _fail(reason: String) -> void:
	if _dead or _clear:
		return
	_dead = true
	_dead_reason = reason
	if _audio != null:
		_audio.stop()
	_cover.text = "数 完 了\n\n%s\n\n结穗 %d · 接取 %d/%d\nESC 离开" % [reason, _grains, _hit_normal, _seen_normal]
	_cover.visible = true
	_dialog_lbl.text = ""
	_hint.text = ""


func _finish() -> void:
	var rate := 0.0
	if _seen_normal > 0:
		rate = float(_hit_normal) / float(_seen_normal)
	if rate < 0.55:
		_fail("接取率 %.0f%%，未达到通关要求。" % (rate * 100.0))
		return
	_clear = true
	if _audio != null:
		_audio.stop()
	_cover.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
	_cover.text = "你 没 数 完\n\n白穗停在第九粒\n\n接取 %d/%d（%.0f%%）· 结穗 %d\nESC 离开" % [_hit_normal, _seen_normal, rate * 100.0, _grains]
	_cover.visible = true
	_dialog_lbl.text = ""
	_hint.text = ""
