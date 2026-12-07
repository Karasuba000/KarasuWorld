extends Control

## 隐藏关首次通关的假结局演出：
## 白穗一句「你该回到你们的世界了」→ Windows XP 蓝屏 → 假重启 POST → 回标题
## 全部按 1280×720 设计（项目基准分辨率），只用文字和色块，不加载任何图片。

const T_DIALOG := 0.35
const T_BSOD := 4.30
const T_POWER_OFF := 11.10
const T_POST := 11.70
const T_XP := 16.40
const T_FADE := 20.60
const T_END := 21.30

const BSOD_TEXT := """A problem has been detected and Windows has been shut down to prevent damage
to your computer.

DRIVER_IRQL_NOT_LESS_OR_EQUAL

If this is the first time you've seen this Stop error screen,
restart your computer. If this screen appears again, follow
these steps:

Check to make sure any new hardware or software is properly installed.
If this is a new installation, ask your hardware or software manufacturer
for any Windows updates you might need.

If problems continue, disable or remove any newly installed hardware
or software. Disable BIOS memory options such as caching or shadowing.
If you need to use Safe Mode to remove or disable components, restart
your computer, press F8 to select Advanced Startup Options, and then
select Safe Mode.

Technical information:

*** STOP: 0x000000D1 (0x0000000C,0x00000002,0x00000000,0xF86B5A89)

***  wuyu_baishui.sys - Address F86B5A89 base at F86B5A00, DateStamp 3dd9919a

Beginning dump of physical memory
Physical memory dump complete.
Contact your system administrator or technical support group for further
assistance."""

const POST_TEXT := """Award Modular BIOS v6.00PG, An Energy Star Ally
Copyright (C) 1984-2005, Award Software, Inc.

WUYU WORLD  AWRDACPI  BIOS v1.0
Main Processor : AMD Athlon(tm) 64 X2 Dual Core Processor 3800+
Speed          : 2.00 GHz
Memory Testing : 1048576K OK
Memory Clock   : DDR 400MHz  (200MHz x 2)

IDE Channel 0 Master : ST3160812AS            3.AAD
IDE Channel 0 Slave  : None
IDE Channel 1 Master : HL-DT-ST DVDRAM GSA-H10N  JL11
IDE Channel 1 Slave  : None

Hardware Monitor
  CPU Temperature  : 48 C / 118 F
  System Temperature: 41 C / 106 F
  CPU Fan Speed    : 2870 RPM
  CPU Vcore        : 1.35 V
  +3.3V            : 3.31 V
  +5V              : 5.02 V
  +12V             : 11.92 V
  System Power     : 189 W

Verifying DMI Pool Data ............
Booting from Hard Disk..."""

var t := 0.0
var done := false

var black: ColorRect
var dlg_box: Control
var dlg_name: Label
var dlg_text: Label
var bsod: Control
var bsod_text: Label
var post: Control
var post_text: Label
var xp: Control
var xp_draw: Control
var fade: ColorRect
var _font_mono: SystemFont
var _beeped := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font_mono = SystemFont.new()
	_font_mono.font_names = PackedStringArray(["Lucida Console", "Consolas", "Courier New", "monospace"])
	_build()
	set_process(true)


func _build() -> void:
	black = ColorRect.new()
	black.color = Color(0, 0, 0, 1)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)

	# ── 白穗的最后一句话 ──
	dlg_box = Control.new()
	dlg_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dlg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dlg_box.visible = false
	add_child(dlg_box)

	var line := ColorRect.new()
	line.color = Color(1, 0.188, 0.251, 0.55)
	line.position = Vector2(250, 316)
	line.size = Vector2(3, 92)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dlg_box.add_child(line)

	dlg_name = Label.new()
	dlg_name.text = "白穗"
	dlg_name.position = Vector2(276, 300)
	dlg_name.add_theme_font_size_override("font_size", 15)
	dlg_name.add_theme_color_override("font_color", Color(1, 0.55, 0.58, 0.9))
	dlg_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dlg_box.add_child(dlg_name)

	dlg_text = Label.new()
	dlg_text.position = Vector2(276, 334)
	dlg_text.size = Vector2(760, 90)
	dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dlg_text.add_theme_font_size_override("font_size", 26)
	dlg_text.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
	dlg_text.add_theme_constant_override("line_spacing", 8)
	dlg_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dlg_box.add_child(dlg_text)

	# ── Windows XP 蓝屏 ──
	bsod = Control.new()
	bsod.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bsod.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bsod.visible = false
	add_child(bsod)

	var blue := ColorRect.new()
	blue.color = Color(0.0, 0.0, 0.667, 1.0)
	blue.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bsod.add_child(blue)

	bsod_text = Label.new()
	bsod_text.text = BSOD_TEXT
	bsod_text.position = Vector2(40, 26)
	bsod_text.size = Vector2(1200, 664)
	bsod_text.add_theme_font_override("font", _font_mono)
	bsod_text.add_theme_font_size_override("font_size", 13)
	bsod_text.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	bsod_text.add_theme_constant_override("line_spacing", 3)
	bsod_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bsod.add_child(bsod_text)

	# ── 假重启：POST ──
	post = Control.new()
	post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post.visible = false
	add_child(post)

	var pbg := ColorRect.new()
	pbg.color = Color(0, 0, 0, 1)
	pbg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post.add_child(pbg)

	post_text = Label.new()
	post_text.position = Vector2(36, 24)
	post_text.size = Vector2(1208, 672)
	post_text.add_theme_font_override("font", _font_mono)
	post_text.add_theme_font_size_override("font_size", 13)
	post_text.add_theme_color_override("font_color", Color(0.80, 0.82, 0.80, 1))
	post_text.add_theme_constant_override("line_spacing", 2)
	post_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post.add_child(post_text)

	# ── 假重启：XP 启动画面 ──
	xp = Control.new()
	xp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	xp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp.visible = false
	add_child(xp)

	var xbg := ColorRect.new()
	xbg.color = Color(0, 0, 0, 1)
	xbg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	xbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp.add_child(xbg)

	xp_draw = Control.new()
	xp_draw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	xp_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_draw.draw.connect(_draw_xp)
	xp.add_child(xp_draw)

	var brand := Label.new()
	brand.text = "Microsoft® Windows XP"
	brand.position = Vector2(430, 300)
	brand.add_theme_font_size_override("font_size", 34)
	brand.add_theme_color_override("font_color", Color(0.93, 0.93, 0.90, 1))
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp.add_child(brand)

	var edition := Label.new()
	edition.text = "Professional"
	edition.position = Vector2(432, 344)
	edition.add_theme_font_size_override("font_size", 18)
	edition.add_theme_color_override("font_color", Color(0.72, 0.74, 0.72, 1))
	edition.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp.add_child(edition)

	var copy := Label.new()
	copy.text = "Copyright © Microsoft Corporation"
	copy.position = Vector2(430, 560)
	copy.add_theme_font_size_override("font_size", 11)
	copy.add_theme_color_override("font_color", Color(0.55, 0.56, 0.55, 1))
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp.add_child(copy)

	# ── 收尾淡出 ──
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)


func _process(delta: float) -> void:
	if done:
		return
	t += delta

	dlg_box.visible = t >= T_DIALOG and t < T_BSOD
	bsod.visible = t >= T_BSOD and t < T_POWER_OFF
	post.visible = t >= T_POST and t < T_XP
	xp.visible = t >= T_XP

	if dlg_box.visible:
		var full := "……你该回到你们的世界了。"
		var n := clampi(int((t - T_DIALOG) * 22.0), 0, full.length())
		dlg_text.text = full.substr(0, n)

	if post.visible:
		if not _beeped:
			_beeped = true
			_post_beep()
		var n2 := clampi(int((t - T_POST) * 420.0), 0, POST_TEXT.length())
		post_text.text = POST_TEXT.substr(0, n2)

	if xp.visible:
		xp_draw.queue_redraw()

	if t >= T_FADE:
		var a := clampf((t - T_FADE) / maxf(T_END - T_FADE - 0.15, 0.01), 0.0, 1.0)
		fade.color = Color(0, 0, 0, a)

	if t >= T_END:
		done = true
		Game.goto_scene("res://scenes/title.tscn")


func _input(event: InputEvent) -> void:
	if done or t < 1.0:
		return
	var skip := false
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).is_echo():
		skip = true
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		skip = true
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		skip = true
	if skip:
		done = true
		Game.goto_scene("res://scenes/title.tscn")


## XP 的四色旗 + 三段式进度条
func _draw_xp() -> void:
	var c := xp_draw
	var cx := 250.0
	var cy := 318.0
	var s := 74.0
	var skew := 8.0
	var cols := [Color("#F35325"), Color("#81BC06"), Color("#05A6F0"), Color("#FFBA08")]
	var quads := [
		PackedVector2Array([Vector2(cx, cy), Vector2(cx + s * 0.5, cy - skew), Vector2(cx + s * 0.5, cy + s * 0.5 - skew), Vector2(cx, cy + s * 0.5)]),
		PackedVector2Array([Vector2(cx + s * 0.5 + 4, cy - skew), Vector2(cx + s, cy - skew * 2), Vector2(cx + s, cy + s * 0.5 - skew * 2), Vector2(cx + s * 0.5 + 4, cy + s * 0.5 - skew)]),
		PackedVector2Array([Vector2(cx, cy + s * 0.5 + 4), Vector2(cx + s * 0.5, cy + s * 0.5 + 4 - skew), Vector2(cx + s * 0.5, cy + s + 4 - skew), Vector2(cx, cy + s + 4)]),
		PackedVector2Array([Vector2(cx + s * 0.5 + 4, cy + s * 0.5 + 4 - skew), Vector2(cx + s, cy + s * 0.5 + 4 - skew * 2), Vector2(cx + s, cy + s + 4 - skew * 2), Vector2(cx + s * 0.5 + 4, cy + s + 4 - skew)]),
	]
	for i in 4:
		c.draw_colored_polygon(quads[i], cols[i])

	# 进度条：深色槽 + 三段蓝色方块循环
	var bx := 430.0
	var by := 400.0
	var bw := 300.0
	var bh := 14.0
	c.draw_rect(Rect2(bx - 1, by - 1, bw + 2, bh + 2), Color(0.35, 0.35, 0.35, 1), false, 1.0)
	c.draw_rect(Rect2(bx, by, bw, bh), Color(0.02, 0.02, 0.02, 1), true)
	var phase := fmod(maxf(t - T_XP, 0.0) * 0.55, 1.0)
	for i in 3:
		var seg_w := 34.0
		var x := bx + phase * (bw + seg_w) - seg_w - float(i) * 46.0
		var x0 := clampf(x, bx, bx + bw)
		var x1 := clampf(x + seg_w, bx, bx + bw)
		if x1 - x0 > 2.0:
			c.draw_rect(Rect2(x0, by + 3, x1 - x0, bh - 6), Color("#2E8BD6"), true)


func _post_beep() -> void:
	var rate := 44100
	var frames := int(rate * 0.18)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var tt := float(i) / float(rate)
		var env := exp(-tt * 9.0)
		var v := sin(TAU * 1046.5 * tt) * env * 0.5
		data.encode_s16(i * 2, clampi(int(v * 32767.0), -32768, 32767))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	st.data = data
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.volume_db = -6.0
	add_child(p)
	p.play()
