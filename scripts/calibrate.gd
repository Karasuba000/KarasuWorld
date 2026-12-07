extends Control

## 延时校准 2.0
## 判定偏移（音频/输入）与画面偏移（音符显示）分开保存；当前设备单独记档。
## 判定用 10 声「嘀」跟打取中位数；画面用手动滑杆微调，不改判定。

const TICK_COUNT := 10
const TICK_INTERVAL := 0.5
const MAX_DELTA_MS := 350.0

var player: AudioStreamPlayer
var gen: AudioStreamGenerator
var playback: AudioStreamGeneratorPlayback
var tick_ms: Array = []
var tick_start_ms := 0
var pushed_frames := 0
var samples: Array = []
var tapped := 0
var active := false
var suggestion := 0.0

var player_row: HBoxContainer
var offset_label: Label
var progress_label: Label
var hint_label: Label
var result_label: Label
var adopt_btn: Button
var start_btn: Button
var dots: Array = []
var slider: HSlider
var slider_value: Label
var visual_slider: HSlider
var visual_value: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.bg_rect(self)
	UIKit.grid_bg(self, 96, 0.02)
	UIKit.frame_ticks(self, 26)
	_build_header()
	_build_main()
	_update_offset_label()

func _build_header() -> void:
	var head := UIKit.hbox(self, 12)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_left = 40
	head.offset_right = -40
	head.offset_top = 32
	head.offset_bottom = 72
	UIKit.label(head, "延时校准 2.0", 30, UIKit.TEXT)
	UIKit.tag(head, "判定与画面分开校准", 11, UIKit.DIM)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var b_back := UIKit.button(head, "返回设置", Vector2(130, 42), 15)
	b_back.pressed.connect(func() -> void:
		_stop_ticks()
		Game.goto_scene("res://scenes/settings.tscn")
	)

	var line := ColorRect.new()
	line.color = Color(UIKit.LINE, 0.9)
	line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	line.offset_left = 40
	line.offset_right = -40
	line.offset_top = 80
	line.offset_bottom = 81
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)

func _build_main() -> void:
	var col := UIKit.vbox(self, 12)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 40
	col.offset_right = -40
	col.offset_top = 92
	col.offset_bottom = -28

	# 当前偏移
	offset_label = UIKit.label(col, "", 34, UIKit.ACCENT)

	# 说明
	var intro := UIKit.label(col, "请佩戴耳机，听到「嘀」声后按任意键（D / F / J / K 均可），共 10 次。", 16, UIKit.TEXT)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# 进度点
	player_row = UIKit.hbox(col, 8)
	dots.clear()
	for i in TICK_COUNT:
		var d := ColorRect.new()
		d.color = Color(1, 1, 1, 0.10)
		d.custom_minimum_size = Vector2(30, 8)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		player_row.add_child(d)
		dots.append(d)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(10, 0)
	player_row.add_child(gap)
	progress_label = UIKit.label(player_row, "0 / 10", 13, UIKit.DIM)

	result_label = UIKit.label(col, "", 18, UIKit.ACCENT)
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var btn_row := UIKit.hbox(col, 12)
	start_btn = UIKit.primary_button(btn_row, "开始（10 拍）", Vector2(220, 54), 17)
	start_btn.pressed.connect(_start)
	adopt_btn = UIKit.button(btn_row, "采用建议值", Vector2(180, 54), 16)
	adopt_btn.disabled = true
	adopt_btn.pressed.connect(_adopt)
	var b_reset := UIKit.button(btn_row, "归零", Vector2(110, 54), 15)
	b_reset.pressed.connect(func() -> void:
		suggestion = 0.0
		Game.set_setting("offset", 0.0)
		Game.set_setting("visual_offset", 0.0)
		Game.set_setting("calibrated", true)
		Game.save_device_profile()
		slider.value = 0.0
		visual_slider.value = 0.0
		_update_offset_label()
		result_label.text = "本设备的判定与画面偏移已归零。"
	)

	hint_label = UIKit.label(col, "按键后，此处将显示每次偏差。", 13, UIKit.DIM)

	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(grow)

	# 手动微调
	var man := UIKit.panel(col)
	var man_box := UIKit.vbox(man, 8)
	UIKit.tag(man_box, "手动微调 / FINE TUNE", 11, UIKit.DIM)
	var row := UIKit.hbox(man_box, 12)
	slider = HSlider.new()
	slider.min_value = -250
	slider.max_value = 250
	slider.step = 1
	slider.value = float(Game.settings.get("offset", 0.0))
	slider.custom_minimum_size = Vector2(0, 32)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_slider(slider)
	row.add_child(slider)
	slider_value = UIKit.label(row, "", 15, UIKit.TEXT)
	slider_value.custom_minimum_size = Vector2(80, 0)
	slider_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider_value.text = "%+d ms" % int(slider.value)
	slider.value_changed.connect(func(v: float) -> void:
		slider_value.text = "%+d ms" % int(v)
	)
	var b_save := UIKit.button(row, "保存", Vector2(90, 40), 14)
	b_save.pressed.connect(func() -> void:
		Game.set_setting("offset", float(slider.value))
		Game.set_setting("visual_offset", float(visual_slider.value))
		Game.set_setting("calibrated", true)
		Game.save_device_profile()
		_update_offset_label()
		result_label.text = "已保存本设备：判定 %+d ms / 画面 %+d ms" % [int(slider.value), int(visual_slider.value)]
	)

	var vrow := UIKit.hbox(man_box, 12)
	UIKit.tag(vrow, "画面偏移", 12, UIKit.DIM)
	visual_slider = HSlider.new()
	visual_slider.min_value = -200
	visual_slider.max_value = 200
	visual_slider.step = 1
	visual_slider.value = float(Game.settings.get("visual_offset", 0.0))
	visual_slider.custom_minimum_size = Vector2(0, 32)
	visual_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_slider(visual_slider)
	vrow.add_child(visual_slider)
	visual_value = UIKit.label(vrow, "%+d ms" % int(visual_slider.value), 15, UIKit.TEXT)
	visual_value.custom_minimum_size = Vector2(80, 0)
	visual_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	visual_slider.value_changed.connect(func(v: float) -> void:
		visual_value.text = "%+d ms" % int(v)
	)
	UIKit.tag(vrow, "只移动音符显示，不改判定", 11, UIKit.DIM)

func _update_offset_label() -> void:
	var off := float(Game.settings.get("offset", 0.0))
	var vis := float(Game.settings.get("visual_offset", 0.0))
	offset_label.text = "判定  %+d ms   ·   画面  %+d ms" % [int(off), int(vis)]
	offset_label.text += "\n设备  %s" % Game.device_key()
	if not bool(Game.settings.get("calibrated", false)):
		offset_label.text += "   ·   未校准"

# ---------- tick 合成 ----------

func _start_ticks(count: int, interval: float) -> void:
	_stop_ticks()
	player = AudioStreamPlayer.new()
	gen = AudioStreamGenerator.new()
	gen.mix_rate = 44100
	gen.buffer_length = 0.15
	player.stream = gen
	add_child(player)
	player.play()
	playback = player.get_stream_playback()
	tick_start_ms = Time.get_ticks_msec() + 200
	tick_ms.clear()
	for i in count:
		tick_ms.append(tick_start_ms + int(i * interval * 1000.0))
	pushed_frames = 0

func _stop_ticks() -> void:
	playback = null
	if player != null:
		player.queue_free()
		player = null

func _process(_delta: float) -> void:
	if playback == null:
		return
	var avail := playback.get_frames_available()
	if avail <= 0:
		return
	for i in avail:
		var t_s := (pushed_frames + i) / float(gen.mix_rate)
		var sample := 0.0
		for k in tick_ms:
			var tk_s: float = (float(k) - float(tick_start_ms)) / 1000.0
			var dt: float = t_s - tk_s
			if dt >= 0.0 and dt <= 0.06:
				sample += 0.5 * sin(TAU * 880.0 * dt) * (1.0 - dt / 0.06)
		playback.push_frame(Vector2(sample, sample))
	pushed_frames += avail

# ---------- 跟打 ----------

func _start() -> void:
	_stop_ticks()
	samples.clear()
	tapped = 0
	active = true
	suggestion = 0.0
	adopt_btn.disabled = true
	result_label.text = ""
	progress_label.text = "0 / 10"
	hint_label.text = "跟随「嘀」声按键，请勿着急。"
	for d in dots:
		d.color = Color(1, 1, 1, 0.10)
	_start_ticks(TICK_COUNT, TICK_INTERVAL)
	start_btn.text = "重新开始"

func _unhandled_key_input(event: InputEvent) -> void:
	if not active or playback == null:
		return
	var e := event as InputEventKey
	if e == null or not e.pressed or e.echo:
		return
	if e.keycode == KEY_ESCAPE:
		return
	var tap_ms := Time.get_ticks_msec()
	var best := -1
	var best_d := 1e9
	for k in tick_ms:
		var d := absf(tap_ms - k)
		if d < best_d:
			best_d = d
			best = k
	if best < 0 or best_d > MAX_DELTA_MS:
		return
	samples.append(tap_ms - best)
	tapped += 1
	if tapped <= dots.size():
		dots[tapped - 1].color = UIKit.ACCENT
	progress_label.text = "%d / 10" % tapped
	hint_label.text = "第 %d 次：%+d ms" % [tapped, int(tap_ms - best)]
	if tapped >= TICK_COUNT:
		_finish()

func _finish() -> void:
	active = false
	_stop_ticks()
	var median := _median(samples)
	suggestion = clampf(median, -250.0, 250.0)
	result_label.text = "建议偏移 %+d ms（10 次的中位数）" % int(suggestion)
	hint_label.text = "点击「采用建议值」写入设置，也可在下方手动微调。"
	adopt_btn.disabled = false
	progress_label.text = "10 / 10"

func _adopt() -> void:
	Game.set_setting("offset", suggestion)
	Game.set_setting("calibrated", true)
	Game.save_device_profile()
	slider.value = suggestion
	slider_value.text = "%+d ms" % int(suggestion)
	_update_offset_label()
	result_label.text = "已采用 %+d ms，可返回设置或直接开始游玩。" % int(suggestion)
	adopt_btn.disabled = true

func _median(arr: Array) -> float:
	if arr.is_empty():
		return 0.0
	var a := arr.duplicate()
	a.sort()
	var n := a.size()
	if n % 2 == 1:
		return float(a[n / 2])
	return (float(a[n / 2 - 1]) + float(a[n / 2])) / 2.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_stop_ticks()
