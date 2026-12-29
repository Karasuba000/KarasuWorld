extends Control

## 娱乐工具箱：节拍器（BPM + 拍号 + 重音）+ 敲击计数器（复刻作者旧作「多轨节奏绘制器」的可调样式）
## 触屏与键鼠同权：所有操作都落在按钮/滑块上，手机横屏可用

const MAX_LANES := 10
const LANE_KEYS := ["X", "C", "V", "B", "N", "M", ",", ".", "/", ";"]
const LANE_CODES := [KEY_X, KEY_C, KEY_V, KEY_B, KEY_N, KEY_M, KEY_COMMA, KEY_PERIOD, KEY_SLASH, KEY_SEMICOLON]
const PALETTE := [
	Color("#E9EDF2"), Color("#4C8FDB"), Color("#6E93C9"), Color("#D9583F"), Color("#E3B04B"),
	Color("#B48CFF"), Color("#FF9A3C"), Color("#4DE1FF"), Color("#FF6FD8"), Color("#7CFF6B"),
]
const TICK_PATH := "res://assets/sfx/boot/boot_term_tick.ogg"
const BAR_CHOICES := [2, 3, 4, 6]

var page := 0
var tabs: Array[Button] = []
var pages: Array[Control] = []

# 节拍器
var metro_running := false
var bpm := 120.0
var beats_per_bar := 4
var accent_on := true
var beat_idx := 0
var beat_phase := 0.0
var flash := 0.0
var metro_lbl_bpm: Label
var metro_lbl_beat: Label
var metro_lbl_bar: Label
var metro_lbl_ms: Label
var metro_btn: Button
var bar_buttons: Array[Button] = []
var accent_btn: Button
var metro_canvas: Control
var tick_player: AudioStreamPlayer
var tick_accent: AudioStreamPlayer

# 敲击计数器
var tap_count := 0
var tap_best := 0.0
var bars: Array = []
var held: Array = []
var tap_times: Array = []
var lane_count := 6
var lane_colors: Array[Color] = []
var lane_alpha: Array[float] = []
var sel_lane := 0
var bar_w := 26.0
var tap_speed := 300.0
var glow_on := true
var grid_on := true
var grid_gap := 40.0
var grid_color := Color("#2A3340")
var tap_lbl_count: Label
var tap_lbl_rate: Label
var tap_canvas: Control
var pads_row: HBoxContainer
var hints_row: HBoxContainer
var chips_grid: GridContainer
var pads: Array[Button] = []
var hints: Array[Label] = []
var chips: Array[Button] = []
var color_pick: ColorPickerButton
var alpha_slider: HSlider
var alpha_value: Label
var lane_lbl: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.bg_rect(self)
	UIKit.grid_bg(self, 96, 0.02)
	UIKit.frame_ticks(self, 26)
	for i in MAX_LANES:
		lane_colors.append(PALETTE[i])
		lane_alpha.append(0.85)
		held.append(false)
	_build_audio()
	_build_header()
	_build_tabs()
	_build_pages()
	_build_footer()
	_select(0)
	_set_bar(beats_per_bar)
	UIKit.set_button_active(accent_btn, accent_on)

func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0

func _process(delta: float) -> void:
	if page == 0:
		flash = maxf(0.0, flash - delta)
		if metro_running:
			beat_phase += delta * bpm / 60.0
			while beat_phase >= 1.0:
				beat_phase -= 1.0
				beat_idx = (beat_idx + 1) % beats_per_bar
				_click(beat_idx == 0)
			metro_lbl_beat.text = "第 %d 拍" % (beat_idx + 1)
			metro_canvas.queue_redraw()
		elif flash > 0.0:
			metro_canvas.queue_redraw()
	else:
		var now := _now()
		while not tap_times.is_empty() and now - float(tap_times[0]) > 1.0:
			tap_times.pop_front()
		var rate := tap_times.size()
		tap_best = maxf(tap_best, float(rate))
		tap_lbl_rate.text = "最近 1 秒 %d 次 · 峰值 %d 次/秒" % [rate, int(tap_best)]
		var h := tap_canvas.size.y
		var i := bars.size() - 1
		while i >= 0:
			var b: Dictionary = bars[i]
			if h - (now - float(b.t0)) * tap_speed < -60.0:
				bars.remove_at(i)
			i -= 1
		tap_canvas.queue_redraw()

func _build_audio() -> void:
	tick_player = AudioStreamPlayer.new()
	tick_player.volume_db = -8.0
	add_child(tick_player)
	tick_accent = AudioStreamPlayer.new()
	tick_accent.volume_db = -2.0
	tick_accent.pitch_scale = 1.22
	add_child(tick_accent)
	if ResourceLoader.exists(TICK_PATH):
		var st: AudioStream = load(TICK_PATH)
		tick_player.stream = st
		tick_accent.stream = st

func _click(accent: bool) -> void:
	flash = 0.14
	if bool(Game.settings.get("muted", false)):
		return
	var p := tick_accent if accent else tick_player
	if p.stream != null:
		p.play()

func _build_header() -> void:
	var head := UIKit.hbox(self, 12)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_left = 40
	head.offset_right = -40
	head.offset_top = 28
	head.offset_bottom = 68
	UIKit.label(head, "娱乐工具箱", 28, UIKit.TEXT)
	UIKit.tag(head, "TOOLBOX / ENTERTAINMENT", 11, UIKit.DIM)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var b_back := UIKit.icon_button(head, "arrow-left", "返回", 42.0, 25.0)
	b_back.pressed.connect(func() -> void: Game.goto_scene("res://scenes/settings.tscn"))

	var line := ColorRect.new()
	line.color = Color(UIKit.LINE, 0.9)
	line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	line.offset_left = 40
	line.offset_right = -40
	line.offset_top = 76
	line.offset_bottom = 77
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)

func _build_tabs() -> void:
	var row := UIKit.hbox(self, 10)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	row.offset_left = 40
	row.offset_right = -40
	row.offset_top = 90
	row.offset_bottom = 132
	for i in 2:
		var b := UIKit.button(row, ["节拍器", "敲击计数器"][i], Vector2(190, 42), 15)
		var idx := i
		b.pressed.connect(func() -> void: _select(idx))
		tabs.append(b)
	UIKit.tag(row, "随时可用 · 不影响成绩与存档", 11, UIKit.DIM)

func _select(i: int) -> void:
	page = i
	for k in tabs.size():
		UIKit.set_button_active(tabs[k], k == i)
	for k in pages.size():
		pages[k].visible = (k == i)
	if i == 1:
		metro_running = false
		metro_btn.text = "开始"
	if i >= 0 and i < pages.size():
		Game.page_in(pages[i] as Control)

func _build_pages() -> void:
	var panel := UIKit.panel(self)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 40
	panel.offset_right = -40
	panel.offset_top = 146
	panel.offset_bottom = -66

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)

	var stack := Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(stack)

	var p0 := _build_metro_page()
	p0.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.add_child(p0)
	pages.append(p0)

	var p1 := _build_tap_page()
	p1.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.add_child(p1)
	pages.append(p1)

func _stat_block(parent: Node, title: String, value: String, size := 30, color := UIKit.TEXT) -> Label:
	var box := UIKit.vbox(parent, 2)
	UIKit.tag(box, title, 11, UIKit.DIM)
	var v := UIKit.label(box, value, size, color)
	return v


func _build_metro_page() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var stats := UIKit.hbox(root, 46)
	metro_lbl_bpm = _stat_block(stats, "速度 / BPM", "120", 36, UIKit.ACCENT)
	metro_lbl_beat = _stat_block(stats, "当前", "第 1 拍", 24, UIKit.TEXT)
	metro_lbl_bar = _stat_block(stats, "拍号", "4 / 4", 24, UIKit.TEXT)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(sp)
	var f := UIKit.vbox(stats, 2)
	UIKit.tag(f, "每拍时长", 11, UIKit.DIM)
	metro_lbl_ms = UIKit.label(f, "500 ms", 15, UIKit.ACCENT)

	metro_canvas = Control.new()
	metro_canvas.custom_minimum_size = Vector2(0, 160)
	metro_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	metro_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	metro_canvas.draw.connect(_draw_metro)
	root.add_child(metro_canvas)

	var ctl := UIKit.hbox(root, 12)
	metro_btn = UIKit.primary_button(ctl, "开始", Vector2(160, 54), 18)
	metro_btn.pressed.connect(_toggle_metro)
	var b_stop := UIKit.icon_button(ctl, "pause", "停止", 52.0, 25.0)
	b_stop.pressed.connect(_stop_metro)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctl.add_child(spacer)

	UIKit.label(ctl, "拍号", 13, UIKit.DIM)
	for n in BAR_CHOICES:
		var b := UIKit.button(ctl, "%d / 4" % n, Vector2(74, 46), 14)
		var nn: int = int(n)
		b.pressed.connect(func() -> void: _set_bar(nn))
		bar_buttons.append(b)
	accent_btn = UIKit.button(ctl, "重音：开", Vector2(120, 46), 14)
	accent_btn.pressed.connect(_toggle_accent)

	var bpm_row := UIKit.hbox(root, 14)
	UIKit.label(bpm_row, "BPM", 13, UIKit.DIM)
	var s := HSlider.new()
	s.min_value = 40
	s.max_value = 240
	s.step = 1
	s.value = bpm
	s.custom_minimum_size = Vector2(0, 40)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_slider(s)
	bpm_row.add_child(s)
	var bv := UIKit.label(bpm_row, "120", 16, UIKit.TEXT)
	bv.custom_minimum_size = Vector2(52, 0)
	bv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(v: float) -> void:
		bpm = v
		bv.text = str(int(v))
		metro_lbl_bpm.text = str(int(v))
		metro_lbl_ms.text = "%d ms" % int(round(60000.0 / v))
		metro_canvas.queue_redraw()
	)
	return root

func _build_tap_page() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var top := UIKit.hbox(root, 16)
	var lbl_box := UIKit.hbox(top, 10)
	var t1 := UIKit.label(lbl_box, "你敲了", 18, UIKit.DIM)
	t1.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tap_lbl_count = UIKit.label(lbl_box, "0", 44, UIKit.ACCENT)
	var t2 := UIKit.label(lbl_box, "下", 18, UIKit.DIM)
	t2.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	tap_lbl_rate = UIKit.label(top, "最近 1 秒 0 次 · 峰值 0 次/秒", 12, UIKit.DIM)
	tap_lbl_rate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var b_reset := UIKit.button(top, "重置", Vector2(120, 48), 15)
	b_reset.pressed.connect(_reset_tap)

	var main := UIKit.hbox(root, 16)
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(left)

	tap_canvas = Control.new()
	tap_canvas.custom_minimum_size = Vector2(0, 110)
	tap_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tap_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tap_canvas.draw.connect(_draw_tap)
	left.add_child(tap_canvas)

	pads_row = UIKit.hbox(left, 8)
	pads_row.custom_minimum_size = Vector2(0, 84)
	hints_row = UIKit.hbox(left, 8)

	_build_style_panel(main)
	_rebuild_lanes()
	return root

func _build_style_panel(parent: Node) -> void:
	var panel := UIKit.panel(parent)
	panel.custom_minimum_size = Vector2(326, 0)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(scroll)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	UIKit.tag(col, "样式 / STYLE", 10, UIKit.ACCENT)

	var lane_row := UIKit.hbox(col, 8)
	UIKit.label(lane_row, "轨道", 12, UIKit.DIM)
	var b_minus := UIKit.button(lane_row, "-", Vector2(38, 32), 16)
	lane_lbl = UIKit.label(lane_row, str(lane_count), 18, UIKit.TEXT)
	lane_lbl.custom_minimum_size = Vector2(28, 0)
	lane_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var b_plus := UIKit.button(lane_row, "+", Vector2(38, 32), 16)
	b_minus.pressed.connect(func() -> void: _set_lane_count(lane_count - 1))
	b_plus.pressed.connect(func() -> void: _set_lane_count(lane_count + 1))
	UIKit.tag(lane_row, "1-10", 10, UIKit.DIM)

	var w_row := UIKit.hbox(col, 8)
	var wl := UIKit.label(w_row, "条宽", 12, UIKit.DIM)
	wl.custom_minimum_size = Vector2(40, 0)
	var ws := HSlider.new()
	ws.min_value = 8
	ws.max_value = 48
	ws.step = 1
	ws.value = bar_w
	ws.custom_minimum_size = Vector2(0, 30)
	ws.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_slider(ws)
	w_row.add_child(ws)
	var wv := UIKit.label(w_row, "26", 12, UIKit.TEXT)
	wv.custom_minimum_size = Vector2(30, 0)
	wv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ws.value_changed.connect(func(v: float) -> void:
		bar_w = v
		wv.text = str(int(v))
		tap_canvas.queue_redraw()
	)

	var s_row := UIKit.hbox(col, 8)
	var sl := UIKit.label(s_row, "速度", 12, UIKit.DIM)
	sl.custom_minimum_size = Vector2(40, 0)
	var ss := HSlider.new()
	ss.min_value = 120
	ss.max_value = 900
	ss.step = 10
	ss.value = tap_speed
	ss.custom_minimum_size = Vector2(0, 30)
	ss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_slider(ss)
	s_row.add_child(ss)
	var sv := UIKit.label(s_row, "300", 12, UIKit.TEXT)
	sv.custom_minimum_size = Vector2(34, 0)
	sv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ss.value_changed.connect(func(v: float) -> void:
		tap_speed = v
		sv.text = str(int(v))
		tap_canvas.queue_redraw()
	)

	var g_row := UIKit.hbox(col, 8)
	var g_btn := UIKit.button(g_row, "网格：开", Vector2(88, 32), 12)
	g_btn.pressed.connect(func() -> void:
		grid_on = not grid_on
		g_btn.text = "网格：开" if grid_on else "网格：关"
		UIKit.set_button_active(g_btn, grid_on)
		tap_canvas.queue_redraw()
	)
	UIKit.set_button_active(g_btn, grid_on)
	var gs := HSlider.new()
	gs.min_value = 20
	gs.max_value = 80
	gs.step = 2
	gs.value = grid_gap
	gs.custom_minimum_size = Vector2(0, 30)
	gs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_slider(gs)
	g_row.add_child(gs)
	gs.value_changed.connect(func(v: float) -> void:
		grid_gap = v
		tap_canvas.queue_redraw()
	)
	var gpick := ColorPickerButton.new()
	gpick.custom_minimum_size = Vector2(32, 28)
	gpick.edit_alpha = false
	gpick.color = grid_color
	gpick.tooltip_text = "网格线颜色"
	gpick.color_changed.connect(func(c: Color) -> void:
		grid_color = c
		tap_canvas.queue_redraw()
	)
	g_row.add_child(gpick)
	var glow_btn := UIKit.button(col, "发光：开", Vector2(110, 32), 12)
	glow_btn.pressed.connect(func() -> void:
		glow_on = not glow_on
		glow_btn.text = "发光：开" if glow_on else "发光：关"
		UIKit.set_button_active(glow_btn, glow_on)
		tap_canvas.queue_redraw()
	)
	UIKit.set_button_active(glow_btn, glow_on)

	UIKit.tag(col, "轨道颜色（点击方块选择轨道）", 10, UIKit.DIM)
	chips_grid = GridContainer.new()
	chips_grid.columns = 5
	chips_grid.add_theme_constant_override("h_separation", 6)
	chips_grid.add_theme_constant_override("v_separation", 6)
	col.add_child(chips_grid)

	var c_row := UIKit.hbox(col, 8)
	color_pick = ColorPickerButton.new()
	color_pick.custom_minimum_size = Vector2(52, 30)
	color_pick.edit_alpha = false
	color_pick.color = lane_colors[0]
	color_pick.color_changed.connect(func(c: Color) -> void:
		lane_colors[sel_lane] = c
		_style_chips()
		tap_canvas.queue_redraw()
	)
	c_row.add_child(color_pick)
	var asl := HSlider.new()
	asl.min_value = 10
	asl.max_value = 100
	asl.step = 1
	asl.value = 85
	asl.custom_minimum_size = Vector2(0, 30)
	asl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_slider(asl)
	c_row.add_child(asl)
	alpha_slider = asl
	alpha_value = UIKit.label(c_row, "85%", 12, UIKit.TEXT)
	alpha_value.custom_minimum_size = Vector2(40, 0)
	alpha_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	asl.value_changed.connect(func(v: float) -> void:
		lane_alpha[sel_lane] = v / 100.0
		alpha_value.text = "%d%%" % int(v)
		_style_chips()
		tap_canvas.queue_redraw()
	)

func _rebuild_lanes() -> void:
	for p in pads:
		p.queue_free()
	pads.clear()
	for l in hints:
		l.queue_free()
	hints.clear()
	for c in chips:
		c.queue_free()
	chips.clear()

	for i in lane_count:
		var b := UIKit.button(pads_row, LANE_KEYS[i], Vector2(0, 84), 20)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		var idx := i
		b.button_down.connect(func() -> void: _press_lane(idx))
		b.button_up.connect(func() -> void: _release_lane(idx))
		pads.append(b)

		var l := UIKit.tag(hints_row, "%d · %s" % [i + 1, LANE_KEYS[i]], 9, UIKit.DIM)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hints.append(l)

		var chip := Button.new()
		chip.custom_minimum_size = Vector2(46, 22)
		chip.focus_mode = Control.FOCUS_NONE
		chip.text = str(i + 1)
		chip.add_theme_font_size_override("font_size", 10)
		var ci := i
		chip.pressed.connect(func() -> void: _select_lane(ci))
		chips_grid.add_child(chip)
		chips.append(chip)

	if sel_lane >= lane_count:
		sel_lane = 0
	_style_chips()
	_sync_style_controls()
	tap_canvas.queue_redraw()

func _style_chips() -> void:
	for i in chips.size():
		var c := Color(lane_colors[i], 1.0)
		if lane_alpha[i] < 0.55:
			c = c.darkened(0.25)
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(0)
		sb.border_color = UIKit.ACCENT if i == sel_lane else Color(UIKit.LINE, 1.0)
		sb.set_border_width_all(2 if i == sel_lane else 1)
		chips[i].add_theme_stylebox_override("normal", sb)
		chips[i].add_theme_stylebox_override("hover", sb)
		chips[i].add_theme_stylebox_override("pressed", sb)
		chips[i].add_theme_color_override("font_color", UIKit.BG if c.get_luminance() > 0.55 else UIKit.TEXT)

func _select_lane(i: int) -> void:
	sel_lane = i
	_style_chips()
	_sync_style_controls()

func _sync_style_controls() -> void:
	if color_pick != null:
		color_pick.color = lane_colors[sel_lane]
	if alpha_slider != null:
		alpha_slider.set_value_no_signal(lane_alpha[sel_lane] * 100.0)
		alpha_value.text = "%d%%" % int(round(lane_alpha[sel_lane] * 100.0))

func _set_lane_count(n: int) -> void:
	lane_count = clampi(n, 1, MAX_LANES)
	lane_lbl.text = str(lane_count)
	_rebuild_lanes()

func _build_footer() -> void:
	var foot := UIKit.hbox(self, 12)
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_left = 40
	foot.offset_right = -40
	foot.offset_top = -54
	foot.offset_bottom = -20
	UIKit.tag(foot, "节拍器：拖动 BPM、选择拍号，第一拍可加重音；敲击计数器：按住绘制条，右侧可调整轨道数、条宽、颜色、透明度、速度、网格与发光。", 11, UIKit.DIM)


# ── 节拍器逻辑 ────────────────────────────────

func _toggle_metro() -> void:
	metro_running = not metro_running
	if metro_running:
		beat_idx = 0
		beat_phase = 0.0
		_click(accent_on)
		metro_btn.text = "暂停"
		metro_lbl_beat.text = "第 1 拍"
	else:
		metro_btn.text = "继续"
	metro_canvas.queue_redraw()

func _stop_metro() -> void:
	metro_running = false
	beat_idx = 0
	beat_phase = 0.0
	flash = 0.0
	metro_btn.text = "开始"
	metro_lbl_beat.text = "第 1 拍"
	metro_canvas.queue_redraw()

func _set_bar(n: int) -> void:
	beats_per_bar = clampi(n, 2, 6)
	beat_idx = 0
	beat_phase = 0.0
	metro_lbl_bar.text = "%d / 4" % beats_per_bar
	for i in bar_buttons.size():
		UIKit.set_button_active(bar_buttons[i], BAR_CHOICES[i] == beats_per_bar)
	if metro_canvas != null:
		metro_canvas.queue_redraw()

func _toggle_accent() -> void:
	accent_on = not accent_on
	accent_btn.text = "重音：开" if accent_on else "重音：关"
	UIKit.set_button_active(accent_btn, accent_on)
	metro_canvas.queue_redraw()

func _draw_metro() -> void:
	var sz := metro_canvas.size
	if sz.x < 40.0:
		return
	var cx := sz.x * 0.5

	# 顶部：拍点方块 + 拍内进度
	var box := 34.0
	var gap := 16.0
	var total := beats_per_bar * box + (beats_per_bar - 1) * gap
	var x0 := cx - total * 0.5
	var y0 := 2.0
	for i in beats_per_bar:
		var r := Rect2(Vector2(x0 + i * (box + gap), y0), Vector2(box, box))
		var on := i == beat_idx
		var col := Color(UIKit.LINE, 1.0)
		if on:
			var hot := accent_on and i == 0
			col = UIKit.GOLD if hot else UIKit.ACCENT
			if flash > 0.0:
				col = col.lerp(Color.WHITE, flash / 0.14 * 0.7)
		metro_canvas.draw_rect(r, col, on)
		if not on:
			metro_canvas.draw_rect(r, col, false, 2.0)

	var pw := total
	var px := cx - pw * 0.5
	var py := y0 + box + 11.0
	metro_canvas.draw_rect(Rect2(Vector2(px, py), Vector2(pw, 3.0)), Color(UIKit.LINE, 0.75), true)
	metro_canvas.draw_rect(Rect2(Vector2(px, py), Vector2(maxf(2.0, pw * beat_phase), 3.0)), Color(UIKit.ACCENT, 0.9), true)

	# 底部支点摆杆
	var top_h := py + 30.0
	var pivot := Vector2(cx, sz.y - 12.0)
	var rod := maxf(60.0, sz.y - top_h - 24.0)
	var max_a := 0.46
	var angle := max_a * sin(PI * (float(beat_idx) + beat_phase))

	# 摆动参考弧 + 拍点刻度
	metro_canvas.draw_arc(pivot, rod, -PI * 0.5 - max_a, -PI * 0.5 + max_a, 48, Color(UIKit.LINE, 0.45), 2.0)
	for i in beats_per_bar:
		var a := -max_a + 2.0 * max_a * float(i) / float(maxi(1, beats_per_bar - 1))
		var p1 := pivot + Vector2(sin(a), -cos(a)) * (rod - 5.0)
		var p2 := pivot + Vector2(sin(a), -cos(a)) * (rod + 9.0)
		metro_canvas.draw_line(p1, p2, Color(UIKit.LINE, 0.85), 2.0)

	# 机身（梯形）
	var body_top := pivot.y - rod * 0.66
	var half_b := 56.0
	var half_t := 30.0
	var body := PackedVector2Array([
		Vector2(cx - half_b, sz.y - 4.0),
		Vector2(cx + half_b, sz.y - 4.0),
		Vector2(cx + half_t, body_top),
		Vector2(cx - half_t, body_top),
	])
	metro_canvas.draw_colored_polygon(body, Color(UIKit.LINE, 0.55))
	metro_canvas.draw_polyline(body + PackedVector2Array([body[0]]), Color(UIKit.LINE, 1.0), 2.0)
	# 机身中线刻度
	var mid_y := body_top + (sz.y - 4.0 - body_top) * 0.5
	metro_canvas.draw_line(Vector2(cx - half_t - 4.0, mid_y), Vector2(cx + half_t + 4.0, mid_y), Color(UIKit.LINE, 0.9), 1.0)
	# 底座
	metro_canvas.draw_rect(Rect2(Vector2(cx - half_b - 6.0, sz.y - 12.0), Vector2(half_b * 2.0 + 12.0, 8.0)), Color(UIKit.LINE, 0.9), true)

	# 摆杆 + 摆锤（画在机身之上）
	var tip := pivot + Vector2(sin(angle), -cos(angle)) * rod
	metro_canvas.draw_line(pivot, tip, Color(UIKit.TEXT, 0.92), 3.0)
	var weight := pivot + Vector2(sin(angle), -cos(angle)) * rod * 0.6
	metro_canvas.draw_circle(weight, 15.0, Color(UIKit.ACCENT, 0.95 if flash > 0.0 else 0.6))
	metro_canvas.draw_circle(weight, 6.0, Color(UIKit.BG, 0.85))
	metro_canvas.draw_circle(pivot, 6.0, Color(UIKit.ACCENT, 0.95))

# ── 敲击计数器逻辑 ────────────────────────────

func _press_lane(i: int) -> void:
	if i < 0 or i >= lane_count or i >= MAX_LANES:
		return
	if bool(held[i]):
		return
	held[i] = true
	var now := _now()
	tap_count += 1
	tap_times.append(now)
	bars.append({"lane": i, "t0": now})
	if bars.size() > 600:
		bars.remove_at(0)
	tap_lbl_count.text = str(tap_count)
	if i < pads.size():
		pads[i].modulate = Color(1.6, 1.6, 1.6, 1.0)
		var tw := create_tween()
		tw.tween_property(pads[i], "modulate", Color(1, 1, 1, 1), 0.16)

func _release_lane(i: int) -> void:
	if i < 0 or i >= held.size():
		return
	held[i] = false

func _reset_tap() -> void:
	tap_count = 0
	tap_best = 0.0
	tap_times.clear()
	bars.clear()
	for i in held.size():
		held[i] = false
	tap_lbl_count.text = "0"
	tap_lbl_rate.text = "最近 1 秒 0 次 · 峰值 0 次/秒"
	tap_canvas.queue_redraw()

func _input(event: InputEvent) -> void:
	if page != 1:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.echo:
			return
		for i in mini(lane_count, LANE_CODES.size()):
			if k.keycode == LANE_CODES[i] or k.physical_keycode == LANE_CODES[i]:
				if k.pressed:
					_press_lane(i)
				else:
					_release_lane(i)
				get_viewport().set_input_as_handled()
				return

func _draw_tap() -> void:
	var sz := tap_canvas.size
	if sz.x < 60.0 or sz.y < 40.0:
		return
	tap_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(UIKit.BG, 0.55), true)

	var lane_w := sz.x / float(lane_count)
	var now := _now()

	# 轨道底与网格
	for i in lane_count:
		var x0 := lane_w * float(i)
		var tint := Color(lane_colors[i], 0.05)
		tap_canvas.draw_rect(Rect2(Vector2(x0, 0.0), Vector2(lane_w, sz.y)), tint, true)
		if i > 0:
			tap_canvas.draw_line(Vector2(x0, 0.0), Vector2(x0, sz.y), Color(UIKit.LINE, 0.7), 1.0)

	if grid_on and grid_gap > 1.0:
		var y := 0.0
		while y < sz.y:
			tap_canvas.draw_line(Vector2(0.0, y), Vector2(sz.x, y), Color(grid_color.r, grid_color.g, grid_color.b, 0.30), 1.0)
			y += grid_gap

	# 条子
	for b in bars:
		var i2 := int(b["lane"])
		if i2 >= lane_count:
			continue
		var age := now - float(b["t0"])
		var ytop := sz.y - age * tap_speed
		if ytop < -80.0:
			continue
		var c := Color(lane_colors[i2], clampf(lane_alpha[i2], 0.1, 1.0))
		var wpx := minf(bar_w, maxf(6.0, lane_w - 8.0))
		var cx2 := lane_w * (float(i2) + 0.5)
		var height := sz.y - maxf(ytop, 0.0)
		var r := Rect2(Vector2(cx2 - wpx * 0.5, maxf(ytop, 0.0)), Vector2(wpx, height))
		if height > 0.5:
			if glow_on:
				var g := Rect2(r.position - Vector2(3, 0), r.size + Vector2(6, 0))
				tap_canvas.draw_rect(g, Color(c.r, c.g, c.b, 0.16), true)
			tap_canvas.draw_rect(r, c, true)
		if ytop > 0.0 and ytop < sz.y:
			var cap := Rect2(Vector2(cx2 - wpx * 0.5 - 2, ytop - 3.0), Vector2(wpx + 4, 5.0))
			tap_canvas.draw_rect(cap, Color.WHITE if held[i2] else c.lerp(Color.WHITE, 0.45), true)

	# 底部手线
	tap_canvas.draw_line(Vector2(0.0, sz.y - 1.0), Vector2(sz.x, sz.y - 1.0), Color(UIKit.ACCENT, 0.55), 2.0)
