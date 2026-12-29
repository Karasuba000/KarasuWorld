extends Control

## 章节选择：等边三角网格铺成的「地图」
## 只画三角形的边，不画顶点；越靠外缺边越多、越淡，所以四周是空的
## 正中间那块恒为第一章（屏幕宽高两个中点），右边隔一块是单曲精选集
## 滚轮 / 双指缩放，按住拖动平移，点一下选中

const STAR_IMAGE := "res://assets/star.png"
const AchLib := preload("res://scripts/ach.gd")
const HSPACE := 0.22
const EDGE_MIN := 24.0
const EDGE_MAX := 240.0
const SECRET_TAPS := 5
const SECRET_TAP_WINDOW := 3.0
const DEV_KC_GRANT := 10000
const BOOT_SFX_DIR := "res://assets/sfx/boot/"
# 新存档开机演示（假篡改系统 cmd）：时间轴绝对秒数
const DEMO_BLACK1 := 7.75
const DEMO_RUN2 := 10.75
const DEMO_FLOOD := 17.70
const DEMO_FLOOD_LEN := 5.50
const DEMO_FINAL := 23.20
const DEMO_END := 26.30
const DESKTOP_LEN := 3.30
const BOOT_SFX_FILES := [
	"boot_amb_industrial",
	"boot_amb_deep_wind",
	"boot_glitch_bed",
	"boot_panic_alarm",
	"boot_power_on",
	"boot_warn_sweep",
	"boot_glitch_buzz",
	"boot_crash_impact",
	"boot_crash_tail",
	"boot_load_system",
	"boot_load_riser",
	"boot_menu_tone",
	"boot_term_select",
	"boot_sweep_short",
	"boot_whoosh",
	"boot_term_tick",
	"boot_relay_click",
	"boot_warn_beep",
	"boot_ready_chime",
	"boot_user_start",
]

var edge := 72.0
var base_edge := 72.0
var cam := Vector2.ZERO
var tris: Array = []
var chapter_i := -1
var chapter2_i := -1
var chapter3_i := -1
var singles_i := -1
var create_i := -1
var hover_i := -1
var pulse := 0.0
var repaint_acc := 0.0

var dragging := false
var drag_moved := 0.0
var press_pos := Vector2.ZERO
var touches := {}
var pinch_dist := -1.0

var tri_layer: Control
var decor_layer: Control
var toast_label: Label
var debug_btn: Button
var dev_panel: Control
var dev_demo_btn: Button
var dev_auto_btn: Button
var dev_boss_btn: Button
var dev_kc_btn: Button
var dev_clear_btn: Button
var dev_status: Label
var dev_secret_input: LineEdit
var dev_clear_until := 0
var secret_word_buf := ""
var home_morse
var idle_t := 0.0
var intro_skipped := false
var zoom_lbl: Label
var secret_zone: Control
var secret_pressing := false
var secret_hold := 0.0
var secret_fired := false
var secret_tap_count := 0
var secret_tap_timer := 0.0
var secret_suppress_tap := false

var overlay: ColorRect
var term: Control
var intro_active := false
var term_lines: Array = []
var term_line := 0
var term_hold := 0.0
var term_done := false
var term_timer := 0.0
var term_font: SystemFont
var frame_ui: Control
var top_bar: Control
var bottom_bar: Control
var bottom_line: Control
var phase := 0
var phase_t := 0.0
var loading := false
var load_t := 0.0
var load_kind := ""
var boot_streams := {}
var boot_sfx_pool: Array = []
var boot_sfx_i := 0
var boot_beds := {}
var boot_bed_tweens := {}
var boot_cues := {}
var boot_audio_ok := false
var article: Control
var splash_logo: TextureRect
var article_text: RichTextLabel
var intro_tween: Tween
var boot_demo_active := false
var boot_desktop_active := false
var demo_font: Font
var desktop_tex: Texture2D

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_top()

	tri_layer = Control.new()
	tri_layer.name = "TriLayer"
	tri_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tri_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	tri_layer.draw.connect(_draw_tris)
	tri_layer.gui_input.connect(_on_tri_input)
	tri_layer.mouse_exited.connect(_on_mouse_out)
	add_child(tri_layer)

	decor_layer = Control.new()
	decor_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	decor_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(decor_layer)

	# 隐藏手势区必须压在三角网格上面，否则点击会被 tri_layer 吃掉。
	if secret_zone != null:
		secret_zone.move_to_front()

	_build_bottom()
	home_morse = preload("res://scripts/morse_sigil.gd").new()
	home_morse.configure("T", 120.0, 180.0)
	home_morse.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	home_morse.offset_left = -148
	home_morse.offset_right = -36
	home_morse.offset_top = 58
	home_morse.offset_bottom = 100
	home_morse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home_morse.z_index = 80
	home_morse.visible = false
	add_child(home_morse)
	term_font = SystemFont.new()
	term_font.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Courier New", "Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "DejaVu Sans Mono"])
	# 开机演示统一用随包内置的像素字体（缝合像素 Fusion Pixel 12px 等宽，OFL），三端表现一致
	demo_font = load("res://assets/fonts/fusion-pixel-12px-monospaced-zh_hans.ttf")
	if demo_font is FontFile:
		(demo_font as FontFile).antialiasing = TextServer.FONT_ANTIALIASING_NONE
		(demo_font as FontFile).subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	if ResourceLoader.exists("res://assets/tex/feather.png"):
		desktop_tex = load("res://assets/tex/feather.png")
	_build_overlay()
	frame_ui = UIKit.frame_ticks(self, 26)
	# 首启在 _maybe_play_intro 延迟执行前先盖黑，避免章节地图的原标题闪出一帧
	var st0 := _boot_flag_read()
	var need_intro := int(st0.get("demo", 0)) == 1 or (int(st0.get("seen", 0)) == 0 and not bool(Engine.get_meta("wuyu_intro_played_session", false)))
	if need_intro:
		overlay.visible = true
		overlay.color = Color(0.0, 0.0, 0.0, 1.0)
		_set_base_ui_visible(false)
	_setup_boot_audio()

	tri_layer.resized.connect(_on_resized)
	call_deferred("_boot_layout")
	call_deferred("_maybe_play_intro")

func _boot_layout() -> void:
	if tri_layer.size.x < 10.0:
		return
	base_edge = clampf(minf(tri_layer.size.x, tri_layer.size.y) * 0.155, 56.0, 132.0)
	edge = base_edge
	cam = Vector2.ZERO
	# 从曲包列表按「返回」回来时，回到离开前的那块地图，不再默认居中第一章
	if Game.boot_restore:
		edge = clampf(base_edge * Game.boot_zoom, EDGE_MIN, EDGE_MAX)
		cam = Game.boot_cam
		Game.boot_restore = false
	_relayout()
	_clamp_cam()
	_update_zoom_label()

func _on_resized() -> void:
	_relayout()
	_update_zoom_label()
	tri_layer.queue_redraw()

func _process(delta: float) -> void:
	# 潜在成就：在本机界面干坐 5 分钟不动（只在章节选择页算）
	idle_t += delta
	if idle_t >= 300.0 and not intro_active and dev_panel == null:
		AchLib.unlock("idle")
	# 左上角长按 1.6 秒 = 演示模式开关（触屏可用的隐藏手势）
	if secret_tap_timer > 0.0:
		secret_tap_timer -= delta
		if secret_tap_timer <= 0.0:
			secret_tap_count = 0
	if secret_pressing and not secret_fired:
		secret_hold += delta
		if secret_hold >= 1.6:
			secret_fired = true
			secret_pressing = false
			secret_hold = 0.0
			secret_suppress_tap = true
			secret_tap_count = 0
			_open_dev_panel()
	if not secret_pressing:
		secret_fired = false
		secret_hold = 0.0

	pulse += delta
	if home_morse != null:
		home_morse.visible = not intro_active and dev_panel == null
		home_morse.set_paused(intro_active or dev_panel != null)
		home_morse.tick(delta)
	repaint_acc += delta
	if repaint_acc >= 0.033 and tri_layer != null:
		repaint_acc = 0.0
		tri_layer.queue_redraw()
	if term != null:
		if intro_active:
			_tick_intro(delta)
		elif loading:
			_tick_loading(delta)

func _set_base_ui_visible(v: bool) -> void:
	if top_bar != null:
		top_bar.visible = v
	if bottom_bar != null:
		bottom_bar.visible = v
	if bottom_line != null:
		bottom_line.visible = v
	if tri_layer != null:
		tri_layer.visible = v
	if decor_layer != null:
		decor_layer.visible = v
	if secret_zone != null:
		secret_zone.visible = v
	if frame_ui != null:
		frame_ui.visible = v
	if home_morse != null:
		home_morse.visible = v and not intro_active and dev_panel == null

func _build_background() -> void:
	var black := ColorRect.new()
	black.color = UIKit.BG
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	UIKit.paper_bg(self, 0.028)

func _build_top() -> void:
	var top := UIKit.hbox(self, 10)
	top_bar = top
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 48
	top.offset_right = -48
	top.offset_top = 26
	top.offset_bottom = 52

	var ic := TextureRect.new()
	ic.texture = load(STAR_IMAGE)
	ic.custom_minimum_size = Vector2(20, 20)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.modulate = Color(0.95, 1.0, 1.0, 0.95)
	top.add_child(ic)
	UIKit.tag(top, "乌羽世界", 13, UIKit.TEXT)
	UIKit.tag(top, "4K 下落音游 · DEMO", 11, UIKit.DIM)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	if not bool(Game.settings.get("calibrated", false)):
		UIKit.tag(top, "尚未校准 · 请先前往「设置」完成校准", 11, UIKit.GOLD)

	# 隐藏手势区：盖在左上角图标+名字上。连点 5 下，或长按 1.6 秒，打开本机诊断面板。
	var zone := Control.new()
	zone.name = "SecretZone"
	zone.mouse_filter = Control.MOUSE_FILTER_STOP
	zone.position = Vector2(42, 20)
	zone.size = Vector2(178, 34)
	zone.gui_input.connect(_on_secret_input)
	add_child(zone)
	secret_zone = zone

func _on_secret_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			secret_pressing = mb.pressed
			if mb.pressed:
				secret_hold = 0.0
				secret_suppress_tap = false
			else:
				var tap := secret_hold < 0.35 and not secret_suppress_tap
				secret_hold = 0.0
				secret_suppress_tap = false
				if tap:
					_register_secret_tap()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		secret_pressing = st.pressed
		if st.pressed:
			secret_hold = 0.0
			secret_suppress_tap = false
		else:
			var touch_tap := secret_hold < 0.35 and not secret_suppress_tap
			secret_hold = 0.0
			secret_suppress_tap = false
			if touch_tap:
				_register_secret_tap()

func _register_secret_tap() -> void:
	secret_tap_count += 1
	secret_tap_timer = SECRET_TAP_WINDOW
	if secret_tap_count >= SECRET_TAPS:
		secret_tap_count = 0
		secret_tap_timer = 0.0
		_open_dev_panel()

func _build_bottom() -> void:
	var line := ColorRect.new()
	line.color = Color(UIKit.LINE, 0.9)
	line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	line.offset_left = 48
	line.offset_right = -48
	line.offset_top = -70
	line.offset_bottom = -69
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_line = line
	add_child(line)

	var bottom := UIKit.hbox(self, 10)
	bottom_bar = bottom
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 48
	bottom.offset_right = -48
	bottom.offset_top = -60
	bottom.offset_bottom = -26

	var b_set := UIKit.icon_button(bottom, "settings", "设置", 32.0, 16.0)
	b_set.pressed.connect(_goto_settings)
	var b_tut := UIKit.button(bottom, "新手教程", Vector2(104, 32), 13)
	b_tut.tooltip_text = "四键入门独立练习关，不计成绩。"
	b_tut.pressed.connect(func() -> void: _open_sub("res://scenes/tutorial.tscn"))
	var b_story := UIKit.button(bottom, "common.story", Vector2(76, 32), 13)
	b_story.tooltip_text = "主线剧情：按章节顺序阅读，读完一章开放下一章。"
	b_story.pressed.connect(func() -> void: _open_sub("res://scenes/story_hub.tscn"))
	var b_ach := UIKit.button(bottom, "成就", Vector2(76, 32), 13)
	b_ach.tooltip_text = "查看已解锁的成就"
	b_ach.pressed.connect(func() -> void: _open_sub("res://scenes/achievements.tscn"))
	var b_col := UIKit.button(bottom, "收集品", Vector2(88, 32), 13)
	b_col.tooltip_text = "《龙陨》档案：阅读已收录条目可领取 Kcoin。"
	b_col.pressed.connect(func() -> void: _open_sub("res://scenes/collectibles.tscn"))
	if Game.is_author():
		var b_ed := UIKit.button(bottom, "谱面编辑器", Vector2(112, 32), 13)
		b_ed.pressed.connect(_goto_editor)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(sp)

	var b_out := UIKit.button(bottom, "－", Vector2(38, 32), 14)
	b_out.tooltip_text = "缩小网格"
	b_out.pressed.connect(_zoom_out_click)
	var b_in := UIKit.button(bottom, "＋", Vector2(38, 32), 14)
	b_in.tooltip_text = "放大网格"
	b_in.pressed.connect(_zoom_in_click)
	var b_home := UIKit.button(bottom, "居中", Vector2(58, 32), 12)
	b_home.tooltip_text = "将第一章移至屏幕中央，并恢复默认大小"
	b_home.pressed.connect(_reset_camera)
	zoom_lbl = UIKit.tag(bottom, "×1.00", 11, UIKit.ACCENT)

func _update_zoom_label() -> void:
	if zoom_lbl == null:
		return
	zoom_lbl.text = "×%.2f" % (edge / maxf(base_edge, 1.0))
# ---------------- 网格 ----------------

func _relayout() -> void:
	if tri_layer == null or tri_layer.size.x < 10.0:
		return
	var view := tri_layer.size
	var h := sqrt(3.0) * 0.5
	var half_w := view.x / edge * 0.5 * (1.0 + HSPACE)
	var half_h := view.y / edge * 0.5 * (1.0 + HSPACE)
	var cols := int(ceil(half_w)) + 1
	var rows := int(ceil(half_h / h)) + 1

	tris.clear()
	chapter_i = -1
	chapter2_i = -1
	chapter3_i = -1
	singles_i = -1
	var shift := Vector2.ZERO
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261129
	var max_norm := maxf(0.001, Vector2(view.x / edge, view.y / edge).length() * 0.5)

	for r in range(-rows, rows + 1):
		var xoff := 0.5 if (r % 2 != 0) else 0.0
		for c in range(-cols, cols + 1):
			var x0 := float(c) + xoff
			var y0 := float(r) * h
			var p0 := Vector2(x0, y0)
			var p1 := Vector2(x0 + 1.0, y0)
			var p2 := Vector2(x0 + 0.5, y0 + h)
			var p3 := Vector2(x0 + 1.5, y0 + h)
			var up := _make_tri([p0, p1, p2], r, c, 0)
			var down := _make_tri([p1, p3, p2], r, c, 1)
			if r == 0 and c == 0 and chapter_i < 0:
				chapter_i = tris.size()
				shift = (up["centroid"] as Vector2)
			tris.append(up)
			tris.append(down)

	for t in tris:
		var poly: PackedVector2Array = t["poly"]
		var moved := PackedVector2Array()
		for p in poly:
			moved.append((p as Vector2) - shift)
		t["poly"] = moved
		t["centroid"] = (t["centroid"] as Vector2) - shift

	for i in tris.size():
		if int(tris[i]["band"]) == 0 and int(tris[i]["orient"]) == 0 and int(tris[i]["cell"]) == 2:
			singles_i = i
	if singles_i < 0:
		for i in tris.size():
			if int(tris[i]["band"]) == 0 and int(tris[i]["orient"]) == 0 and int(tris[i]["cell"]) == -2:
				singles_i = i
	create_i = -1
	for i in tris.size():
		if int(tris[i]["band"]) == 0 and int(tris[i]["orient"]) == 1 and int(tris[i]["cell"]) == -2:
			create_i = i
			break

	for t in tris:
		var ctr: Vector2 = t["centroid"]
		var norm := ctr.length() / max_norm
		t["norm"] = norm
		t["bright"] = rng.randf_range(0.62, 1.0)
		var over: Array = []
		for e in 3:
			over.append(rng.randf_range(0.05, 0.42))
		t["over"] = over
		var skip_p := 0.10
		if norm > 0.36:
			skip_p = 0.10 + (norm - 0.36) * 1.45
		skip_p = clampf(skip_p, 0.05, 0.86)
		var sk: Array = []
		for e in 3:
			sk.append(rng.randf() < skip_p)
		t["skip"] = sk

	if chapter_i >= 0:
		tris[chapter_i]["kind"] = "chapter"
		tris[chapter_i]["pack"] = Game.PACK_CHAPTER
	# 第二章挂第一章正下方，第三章挂正上方偏左；都保持一块三角的间距，不压字
	for i in tris.size():
		var bt := int(tris[i]["band"])
		var cl := int(tris[i]["cell"])
		if int(tris[i]["orient"]) != 0:
			continue
		if bt == 2 and cl == -1 and chapter2_i < 0:
			chapter2_i = i
		elif bt == -2 and cl == -1 and chapter3_i < 0:
			chapter3_i = i
	if chapter2_i >= 0:
		tris[chapter2_i]["kind"] = "chapter2"
		tris[chapter2_i]["pack"] = Game.PACK_CHAPTER2
	if chapter3_i >= 0:
		tris[chapter3_i]["kind"] = "chapter3"
		tris[chapter3_i]["pack"] = Game.PACK_CHAPTER3
	if singles_i >= 0:
		tris[singles_i]["kind"] = "singles"
		tris[singles_i]["pack"] = Game.PACK_SINGLES
	if create_i >= 0:
		tris[create_i]["kind"] = "create"

	var soon := 0
	for t in tris:
		if soon >= 3:
			break
		if str(t["kind"]) != "ghost":
			continue
		var n: float = t["norm"]
		if n > 0.28 and n < 0.55 and int(t["orient"]) == 1:
			t["kind"] = "soon"
			soon += 1

	_build_glitch()
	tri_layer.queue_redraw()

func _make_tri(poly: Array, r: int, c: int, o: int) -> Dictionary:
	var pts := PackedVector2Array(poly)
	var ctr := Vector2.ZERO
	for p in poly:
		ctr += p
	ctr /= 3.0
	return {"poly": pts, "centroid": ctr, "kind": "ghost", "band": r, "cell": c, "orient": o}

func _build_glitch() -> void:
	for ch in decor_layer.get_children():
		ch.queue_free()
	var pool := [
		"0x4F2A", "PACK//NULL", "TRK 03", "SYNC 0.0412", "ERR 0x00E1",
		"CH.01", "SIGNAL LOST", "01001101", "OFFLINE", "0xFFFF",
		"pack>mount", "grid 0.866", "clock_drift 0.00",
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261129 + 7
	var w := tri_layer.size.x
	var h := tri_layer.size.y
	for i in 12:
		var l := Label.new()
		l.text = str(pool[rng.randi_range(0, pool.size() - 1)]).substr(0, rng.randi_range(3, 15))
		l.add_theme_font_size_override("font_size", rng.randi_range(9, 12))
		var dim := rng.randf_range(0.07, 0.22)
		l.add_theme_color_override("font_color", Color(UIKit.ACCENT, dim) if rng.randf() < 0.6 else Color(UIKit.DIM, dim))
		l.position = Vector2(rng.randf_range(30.0, maxf(40.0, w - 120.0)), rng.randf_range(70.0, maxf(90.0, h - 80.0)))
		l.rotation = 0.0 if rng.randf() < 0.75 else (PI * 0.5 if rng.randf() < 0.5 else -PI * 0.5)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		decor_layer.add_child(l)

# ---------------- 相机 ----------------

func _w2s(p: Vector2) -> Vector2:
	return (p - cam) * edge + tri_layer.size * 0.5

func _s2w(p: Vector2) -> Vector2:
	return (p - tri_layer.size * 0.5) / edge + cam

func _clamp_cam() -> void:
	var slack := tri_layer.size / edge * HSPACE * 0.92
	cam.x = clampf(cam.x, -slack.x, slack.x)
	cam.y = clampf(cam.y, -slack.y, slack.y)

func _set_edge(new_edge: float, anchor: Vector2) -> void:
	if tri_layer.size.x < 10.0:
		return
	var ne := clampf(new_edge, EDGE_MIN, EDGE_MAX)
	if absf(ne - edge) < 0.5:
		return
	var w := _s2w(anchor)
	edge = ne
	_relayout()
	cam = w - (anchor - tri_layer.size * 0.5) / edge
	_clamp_cam()
	_update_zoom_label()
	tri_layer.queue_redraw()

func _reset_camera() -> void:
	edge = base_edge
	cam = Vector2.ZERO
	_relayout()
	_clamp_cam()
	_update_zoom_label()
	tri_layer.queue_redraw()
	_toast("已回到屏幕中央，大小已恢复默认。")

# ---------------- 绘制 ----------------

func _draw_tris() -> void:
	if tris.is_empty():
		return
	var view := tri_layer.size
	var breathe := 0.62 + 0.26 * sin(pulse * 1.5)

	# 第一轮：只铺线。旗帜/触手先铺，第二轮才写字，免得后面的三角形把字划穿
	for i in tris.size():
		var t: Dictionary = tris[i]
		var kind := str(t["kind"])
		var ctr := _w2s(t["centroid"] as Vector2)
		if ctr.x < -edge * 2.0 or ctr.y < -edge * 2.0 or ctr.x > view.x + edge * 2.0 or ctr.y > view.y + edge * 2.0:
			continue

		var norm: float = t["norm"] if t.has("norm") else 1.0
		var fade := clampf((0.58 - norm) / 0.38, 0.0, 1.0)
		fade = fade * fade * (3.0 - 2.0 * fade)
		if fade <= 0.02:
			continue

		var poly := PackedVector2Array()
		for p in (t["poly"] as PackedVector2Array):
			poly.append(_w2s(p))

		var line := Color(0.88, 1.0, 0.97, 0.34 * fade * float(t["bright"]))
		var width := 1.0
		var fill := Color(0, 0, 0, 0)
		match kind:
			"chapter", "chapter2", "chapter3":
				line = Color(UIKit.ACCENT, 0.92)
				width = 2.2
				fill = Color(UIKit.ACCENT, 0.075 + 0.020 * sin(pulse * 1.5))
			"singles":
				line = Color(UIKit.ACCENT, 0.62)
				width = 1.6
				fill = Color(UIKit.ACCENT, 0.032)
			"create":
				line = Color(UIKit.ACCENT, 0.55)
				width = 1.6
				fill = Color(UIKit.ACCENT, 0.028)
			"soon":
				line = Color(UIKit.LINE, 0.44)
				width = 1.1
				fill = Color(0.10, 0.12, 0.13, 0.28)

		if kind == "ghost" and i == hover_i:
			line = Color(UIKit.ACCENT, 0.58)
			width = 1.3
			fill = Color(UIKit.ACCENT, 0.018)

		if fill.a > 0.0:
			tri_layer.draw_colored_polygon(poly, fill)

		var over: Array = t["over"]
		var sk: Array = t["skip"]
		for e in 3:
			if kind == "ghost" and bool(sk[e]):
				continue
			var p1 := poly[e]
			var p2 := poly[(e + 1) % 3]
			var dir := (p2 - p1).normalized()
			var o: float = over[e] * (0.55 + 0.45 * breathe)
			tri_layer.draw_line(p1 - dir * (o * edge), p2 + dir * (o * edge * 0.8), line, width, true)

	# 第二轮：文字
	for i in tris.size():
		var t2: Dictionary = tris[i]
		var k2 := str(t2["kind"])
		if k2 != "chapter" and k2 != "chapter2" and k2 != "chapter3" and k2 != "singles" and k2 != "create":
			continue
		_draw_texts(_w2s(t2["centroid"] as Vector2), k2, i)

func _draw_texts(ctr: Vector2, kind: String, idx: int) -> void:
	var hot := (idx == hover_i)
	if kind == "chapter":
		var f1 := clampf(edge * 0.22, 13, 30)
		var f2 := clampf(edge * 0.115, 9, 14)
		_text_at(ctr + Vector2(0, -edge * 0.30), "第 一 章", f1, UIKit.TEXT, true)
		_text_at(ctr + Vector2(0, -edge * 0.06), "残 响", f2, UIKit.ACCENT, false)
		_text_at(ctr + Vector2(0, edge * 0.20), "%d 首曲目" % Game.songs_of_pack(Game.PACK_CHAPTER).size(), f2 * 0.82, UIKit.DIM, false)
	elif kind == "chapter2":
		var g1 := clampf(edge * 0.20, 12, 27)
		var g2 := clampf(edge * 0.105, 8, 13)
		_text_at(ctr + Vector2(0, -edge * 0.28), "第 二 章", g1, UIKit.TEXT, true)
		_text_at(ctr + Vector2(0, -edge * 0.06), "薄 暮", g2, UIKit.ACCENT, false)
		_text_at(ctr + Vector2(0, edge * 0.16), "%d 首曲目" % Game.songs_of_pack(Game.PACK_CHAPTER2).size(), g2 * 0.82, UIKit.DIM, false)
	elif kind == "chapter3":
		var h1 := clampf(edge * 0.20, 12, 27)
		var h2 := clampf(edge * 0.105, 8, 13)
		_text_at(ctr + Vector2(0, -edge * 0.28), "第 三 章", h1, UIKit.TEXT, true)
		_text_at(ctr + Vector2(0, -edge * 0.06), "长 夜", h2, UIKit.ACCENT, false)
		_text_at(ctr + Vector2(0, edge * 0.16), "%d 首曲目" % Game.songs_of_pack(Game.PACK_CHAPTER3).size(), h2 * 0.82, UIKit.DIM, false)
	elif kind == "singles":
		var f1 := clampf(edge * 0.125, 9, 16)
		var f2 := clampf(edge * 0.13, 9, 15)
		_text_at(ctr + Vector2(0, -edge * 0.10), "单曲精选集", f1, UIKit.TEXT, true)
		_text_at(ctr + Vector2(0, edge * 0.16), "试运营 · %d 首" % Game.songs_of_pack(Game.PACK_SINGLES).size(), f2, UIKit.ACCENT, false)
	elif kind == "create":
		var fc1 := clampf(edge * 0.115, 9, 15)
		var fc2 := clampf(edge * 0.105, 8, 13)
		_text_at(ctr + Vector2(0, -edge * 0.10), "谱面编辑器", fc1, UIKit.TEXT if hot else Color(UIKit.TEXT, 0.86), true)
		_text_at(ctr + Vector2(0, edge * 0.16), "编谱 · 导入", fc2, Color(UIKit.ACCENT, 0.72), false)

func _text_at(pos: Vector2, text: String, fs: int, col: Color, back := false) -> void:
	var f: Font = ThemeDB.fallback_font
	if f == null:
		return
	var sz := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var p := pos - Vector2(sz.x * 0.5, -fs * 0.34)
	if back:
		tri_layer.draw_rect(Rect2(p.x - 9, p.y - fs - 4, sz.x + 18, sz.y + 8), Color(0, 0, 0, 0.70), true)
	tri_layer.draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
# ---------------- 交互 ----------------

func _on_tri_input(event: InputEvent) -> void:
	if intro_active:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if dragging:
			drag_moved += mm.relative.length()
			cam -= mm.relative / edge
			_clamp_cam()
			tri_layer.queue_redraw()
		else:
			hover_i = _hit(mm.position)
			tri_layer.queue_redraw()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_set_edge(edge * 1.15, mb.position)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_set_edge(edge / 1.15, mb.position)
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			dragging = true
			drag_moved = 0.0
			press_pos = mb.position
		else:
			dragging = false
			if drag_moved < 8.0:
				var i := _hit(mb.position)
				if i >= 0:
					_activate(i)
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			touches[st.index] = st.position
			if touches.size() == 1:
				press_pos = st.position
				drag_moved = 0.0
			pinch_dist = -1.0
		else:
			if touches.size() == 1 and drag_moved < 12.0:
				var i2 := _hit(st.position)
				if i2 >= 0:
					_activate(i2)
			touches.erase(st.index)
			pinch_dist = -1.0
		return

	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		touches[sd.index] = sd.position
		if touches.size() >= 2:
			var ids := touches.keys()
			var a: Vector2 = touches[ids[0]]
			var b: Vector2 = touches[ids[1]]
			var d := a.distance_to(b)
			if pinch_dist > 1.0:
				_set_edge(edge * (d / pinch_dist), (a + b) * 0.5)
			pinch_dist = d
		elif touches.size() == 1:
			drag_moved += sd.relative.length()
			cam -= sd.relative / edge
			_clamp_cam()
			tri_layer.queue_redraw()
		return

func _hit(screen_pos: Vector2) -> int:
	var w := _s2w(screen_pos)
	for i in tris.size():
		if Geometry2D.is_point_in_polygon(w, tris[i]["poly"]):
			return i
	return -1

func _activate(i: int) -> void:
	var kind := str(tris[i]["kind"])
	if kind == "chapter" or kind == "chapter2" or kind == "chapter3" or kind == "singles":
		_enter_chapter(i)
	elif kind == "create":
		Game.editor_entry = ""
		_open_sub("res://scenes/editor.tscn")
	elif kind == "soon":
		_toast("本章尚未开放，请先游玩第一章。")

func _debug_text() -> String:
	var on := int(_boot_flag_read().get("demo", 0)) == 1
	return "开机演示：%s" % ("每次进入" if on else "仅首次启动")

func _toggle_debug() -> void:
	var on := int(_boot_flag_read().get("demo", 0)) == 1
	_boot_flag_set("demo", 0 if on else 1)
	if debug_btn != null:
		debug_btn.text = _debug_text()
		debug_btn.add_theme_color_override("font_color", UIKit.GOLD if not on else UIKit.ACCENT)
	if not on:
		_play_intro()
		_toast("演示模式已开启")
	else:
		_toast("演示模式已关闭")

# ---------------- 本机诊断面板（隐藏，玩家看不到入口） ----------------

func _open_dev_panel() -> void:
	if dev_panel != null:
		return
	dev_panel = Control.new()
	dev_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dev_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dev_panel)
	var bg := ColorRect.new()
	bg.color = Color(0.004, 0.006, 0.008, 0.95)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dev_panel.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dev_panel.add_child(center)
	var box := UIKit.vbox(center, 8)
	UIKit.tag(box, "LOCAL DIAG", 10, UIKit.DIM)
	UIKit.label(box, "本机诊断", 26, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	UIKit.tag(box, "不联网 · 不上传 · 仅本机", 10, UIKit.DIM)

	dev_demo_btn = UIKit.button(box, "", Vector2(300, 40), 14)
	dev_demo_btn.pressed.connect(_on_dev_demo)
	dev_auto_btn = UIKit.button(box, "", Vector2(300, 40), 14)
	dev_auto_btn.pressed.connect(_on_dev_auto)
	dev_boss_btn = UIKit.button(box, "", Vector2(300, 40), 14)
	dev_boss_btn.pressed.connect(_on_dev_boss)
	dev_kc_btn = UIKit.button(box, "", Vector2(300, 40), 14)
	dev_kc_btn.tooltip_text = "每次点击向存档增加 10,000 Kcoin，用于抽卡测试。"
	dev_kc_btn.pressed.connect(_on_dev_kc)
	var b_perfect := UIKit.button(box, "写入全部曲目满分成绩", Vector2(300, 40), 14)
	b_perfect.pressed.connect(_on_dev_perfect)
	dev_clear_btn = UIKit.button(box, "清空存档", Vector2(300, 40), 14)
	dev_clear_btn.pressed.connect(_on_dev_clear)
	var b_log := UIKit.button(box, "导出错误日志", Vector2(300, 40), 14)
	b_log.pressed.connect(_on_dev_log)
	var secret_row := UIKit.hbox(box, 8)
	secret_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dev_secret_input = LineEdit.new()
	dev_secret_input.custom_minimum_size = Vector2(224, 40)
	dev_secret_input.placeholder_text = ""
	dev_secret_input.max_length = 32
	dev_secret_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dev_secret_input.add_theme_color_override("font_color", UIKit.TEXT)
	dev_secret_input.add_theme_color_override("font_placeholder_color", UIKit.DIM)
	dev_secret_input.add_theme_color_override("caret_color", UIKit.GOLD)
	dev_secret_input.text_submitted.connect(func(_t: String) -> void: _on_dev_secret_submit())
	secret_row.add_child(dev_secret_input)
	var b_secret := UIKit.button(secret_row, "确认", Vector2(68, 40), 13)
	b_secret.pressed.connect(_on_dev_secret_submit)
	var b_close := UIKit.icon_button(box, "x", "关闭", 36.0, 25.0)
	b_close.pressed.connect(_close_dev_panel)
	dev_status = UIKit.tag(box, "", 10, UIKit.DIM)
	_refresh_dev()

func _on_dev_secret_submit() -> void:
	var word := ""
	if dev_secret_input != null:
		word = dev_secret_input.text.strip_edges().to_lower()
	if word != "thestar":
		if dev_status != null:
			dev_status.text = "口令无效。"
		return
	_close_dev_panel()
	Game.goto_scene("res://scenes/hidden_triquetra.tscn")

func _close_dev_panel() -> void:
	if dev_panel == null:
		return
	dev_panel.queue_free()
	dev_panel = null
	dev_status = null
	dev_secret_input = null

func _refresh_dev() -> void:
	if dev_demo_btn != null:
		dev_demo_btn.text = "开机演示：%s" % ("每次进入" if int(_boot_flag_read().get("demo", 0)) == 1 else "仅首次启动")
	if dev_auto_btn != null:
		dev_auto_btn.text = "全自动游玩：%s" % ("开" if Game.autoplay_on() else "关")
	if dev_boss_btn != null:
		dev_boss_btn.text = "解锁魔王曲：%s" % ("已解锁" if Game.dev_boss_unlocked() else "未解锁")
	if dev_kc_btn != null:
		dev_kc_btn.text = "增加 Kcoin +%d（当前 %d）" % [DEV_KC_GRANT, Game.kcoin]
	if dev_clear_btn != null:
		dev_clear_btn.text = "清空存档"
	if dev_status != null:
		dev_status.text = "成绩 %d 条 · 曲库 %d 首" % [Game.scores.size(), Game.songs.size()]

func _on_dev_demo() -> void:
	var on := int(_boot_flag_read().get("demo", 0)) == 1
	_boot_flag_set("demo", 0 if on else 1)
	var now_on := not on
	_refresh_dev()
	if now_on:
		_close_dev_panel()
		_play_intro()

func _on_dev_auto() -> void:
	Game.set_autoplay(not Game.autoplay_on())
	if dev_status != null:
		dev_status.text = "全自动游玩已%s：进入曲目后将自动完成。" % ("开启" if Game.autoplay_on() else "关闭")
	_refresh_dev()

func _on_dev_boss() -> void:
	var on := not Game.dev_boss_unlocked()
	Game.set_dev_boss_unlock(on)
	_refresh_dev()
	if dev_status != null:
		dev_status.text = ("魔王曲已解锁：将跳过章节门槛与难度链，不写入成绩。" if on else "魔王曲已恢复锁定")

func _on_dev_kc() -> void:
	Game.kcoin += DEV_KC_GRANT
	Game.save_game()
	_refresh_dev()
	if dev_status != null:
		dev_status.text = "Kcoin +%d · 当前 %d" % [DEV_KC_GRANT, Game.kcoin]

func _on_dev_perfect() -> void:
	var n := Game.perfect_all()
	if dev_status != null:
		dev_status.text = "已写入 %d 档满分成绩" % n
	_refresh_dev()

func _on_dev_clear() -> void:
	var ms := Time.get_ticks_msec()
	if ms > dev_clear_until:
		dev_clear_until = ms + 3000
		if dev_clear_btn != null:
			dev_clear_btn.text = "再次点击确认清空（3 秒内）"
		return
	dev_clear_until = 0
	Game.clear_save()
	_refresh_dev()
	if dev_status != null:
		dev_status.text = "存档已清空，正在重走新玩家启动流程…"
	# 清空后不留在当前章节页：重新载入 boot，让开机演示、教程与主线从头走一遍
	_close_dev_panel()
	Game.boot_restore = false
	Game.goto_scene("res://scenes/boot.tscn")

func _on_dev_log() -> void:
	var path := Game.export_error_log()
	if dev_status != null:
		dev_status.text = "已导出 %s（全文已复制到剪贴板）。" % path.get_file()



func _toast(text: String) -> void:
	if toast_label == null:
		toast_label = UIKit.label(tri_layer, "", 13, UIKit.ACCENT)
		toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label.text = text
	toast_label.size = Vector2(tri_layer.size.x - 120.0, 24)
	toast_label.position = Vector2(60, tri_layer.size.y - 132.0)
	toast_label.modulate.a = 1.0
	toast_label.visible = true
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(toast_label, "modulate:a", 0.0, 0.5)

# ---------------- 首次启动：黑屏 + 终端 ----------------

func _build_overlay() -> void:
	overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	overlay.gui_input.connect(_on_intro_gui_input)
	add_child(overlay)

	splash_logo = TextureRect.new()
	splash_logo.name = "IntroLogo"
	splash_logo.texture = load("res://assets/boot_splash.png")
	splash_logo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	splash_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	splash_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	splash_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash_logo.visible = false
	overlay.add_child(splash_logo)

	term = Control.new()
	term.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	term.mouse_filter = Control.MOUSE_FILTER_IGNORE
	term.visible = false
	term.draw.connect(_draw_terminal)
	overlay.add_child(term)
	_build_article(overlay)

func _build_article(parent: Control) -> void:
	article = Control.new()
	article.name = "IntroArticle"
	article.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	article.mouse_filter = Control.MOUSE_FILTER_IGNORE
	article.visible = false
	article.modulate.a = 0.0
	parent.add_child(article)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.anchor_left = 0.15
	margin.anchor_right = 0.85
	margin.anchor_top = 0.085
	margin.anchor_bottom = 0.915
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	article.add_child(margin)

	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Source Han Sans SC", "PingFang SC"])
	font.font_weight = 400
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "Courier New"])

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(col)

	var meta := Label.new()
	meta.text = "HEALTH & SAFETY NOTICE        PHOTOSENSITIVE SEIZURE WARNING"
	meta.add_theme_font_override("font", mono)
	meta.add_theme_font_size_override("font_size", 11)
	meta.add_theme_color_override("font_color", Color(0.62, 0.56, 0.46))
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(meta)

	var rule := ColorRect.new()
	rule.color = Color(0.76, 0.32, 0.22, 0.6)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rule)

	article_text = RichTextLabel.new()
	article_text.bbcode_enabled = true
	article_text.scroll_active = false
	article_text.fit_content = true
	article_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	article_text.add_theme_font_override("normal_font", font)
	article_text.add_theme_font_override("bold_font", font)
	article_text.add_theme_font_size_override("normal_font_size", 18)
	article_text.add_theme_font_size_override("bold_font_size", 18)
	article_text.add_theme_constant_override("line_separation", 8)
	article_text.add_theme_color_override("default_color", Color(0.87, 0.83, 0.75))
	article_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	article_text.text = "[center][font_size=44][color=#E9EDF2]光敏性癫痫警告[/color][/font_size]\n[font_size=11][color=#9A8F7C]PHOTOSENSITIVE SEIZURE WARNING[/color][/font_size][/center]\n\n[font_size=18][color=#DED5C3]极少数人在接触闪烁的光线或图形时，可能会突发癫痫。如果您或家人曾因闪光、快速切换的画面而出现不适或抽搐，请在游玩前咨询医生。[/color][/font_size]\n\n[font_size=18][color=#DED5C3]游玩过程中，如出现头晕、视物模糊、眼睛或面部抽搐、肢体不自主抽动、意识模糊等症状，请立即停止游玩；症状持续时请及时就医。[/color][/font_size]\n\n[font_size=18][color=#DED5C3]请在光线充足的房间内游玩，与屏幕保持适当距离；长时间游玩时，建议每隔一小时休息片刻。[/color][/font_size]\n\n[font_size=18][color=#D9A441]本游戏包含闪光与快速变化的画面。\n如感不适，请立即停止游玩。[/color][/font_size]"
	col.add_child(article_text)

	var foot := Label.new()
	foot.text = "请仔细阅读并妥善保管本提示"
	foot.add_theme_font_override("font", font)
	foot.add_theme_font_size_override("font_size", 11)
	foot.add_theme_color_override("font_color", Color(0.45, 0.41, 0.34))
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(foot)

# ---------------- 开机音效 ----------------

func _setup_boot_audio() -> void:
	for key in BOOT_SFX_FILES:
		var path := BOOT_SFX_DIR + str(key) + ".ogg"
		var stream: AudioStream = load(path)
		if stream != null:
			boot_streams[str(key)] = stream
		else:
			push_warning("boot sfx missing: " + path)
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.name = "BootSfx%d" % i
		add_child(p)
		boot_sfx_pool.append(p)
	for key in ["industrial", "crash_wind", "glitch_bed", "panic_alarm", "user_start"]:
		var b := AudioStreamPlayer.new()
		b.name = "BootBed_" + str(key)
		add_child(b)
		boot_beds[str(key)] = b
	boot_audio_ok = true

func _boot_stream(key: String, loop: bool = false) -> AudioStream:
	var base: AudioStream = boot_streams.get(key)
	if base == null:
		return null
	if not loop:
		return base
	var copy: AudioStream = base.duplicate()
	if copy is AudioStreamOggVorbis:
		(copy as AudioStreamOggVorbis).loop = true
	return copy

func _boot_sfx(key: String, vol: float, pitch: float = 1.0) -> void:
	if not boot_audio_ok:
		return
	var stream: AudioStream = boot_streams.get(key)
	if stream == null or boot_sfx_pool.is_empty():
		return
	var p: AudioStreamPlayer = boot_sfx_pool[boot_sfx_i]
	boot_sfx_i = (boot_sfx_i + 1) % boot_sfx_pool.size()
	p.stop()
	p.stream = stream
	p.volume_db = vol
	p.pitch_scale = pitch
	p.play()

func _kill_bed_tween(bed: String) -> void:
	var tw = boot_bed_tweens.get(bed)
	if tw != null and tw.is_valid():
		tw.kill()
	boot_bed_tweens.erase(bed)

func _boot_bed_start(bed: String, key: String, vol: float, loop: bool) -> void:
	if not boot_audio_ok:
		return
	var p: AudioStreamPlayer = boot_beds.get(bed)
	if p == null:
		return
	_kill_bed_tween(bed)
	var stream := _boot_stream(key, loop)
	if stream == null:
		return
	p.stop()
	p.stream = stream
	p.volume_db = vol
	p.play()

func _boot_bed_fade(bed: String, sec: float) -> void:
	if not boot_audio_ok:
		return
	var p: AudioStreamPlayer = boot_beds.get(bed)
	if p == null or not p.playing:
		return
	_kill_bed_tween(bed)
	if sec <= 0.0:
		p.stop()
		return
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -60.0, sec)
	tw.tween_callback(Callable(p, "stop"))
	boot_bed_tweens[bed] = tw

func _boot_stop_beds(sec: float) -> void:
	for key in boot_beds.keys():
		_boot_bed_fade(str(key), sec)

func _boot_stop_all(sec: float) -> void:
	_boot_stop_beds(sec)
	for p in boot_sfx_pool:
		p.stop()

func _boot_cue_once(key: String) -> bool:
	if bool(boot_cues.get(key, false)):
		return false
	boot_cues[key] = true
	return true

func _boot_intro_start() -> void:
	boot_cues.clear()
	_boot_stop_all(0.0)
	# 开局用素材库里那份自制启动音效；结尾的章节选择提示音保留。
	_boot_bed_start("user_start", "boot_user_start", -8.0, false)

func _boot_console_line(line: String, idx: int) -> void:
	if not boot_audio_ok or line == "":
		return
	if line.begins_with("KARA RHYTHM"):
		_boot_sfx("boot_ready_chime", -8.0)
		_boot_bed_fade("industrial", 0.6)
	elif line.begins_with("[ WARN ]"):
		_boot_sfx("boot_warn_beep", -8.0)
		_boot_sfx("boot_warn_sweep", -14.0)
	elif line.find("sleep ") >= 0:
		_boot_sfx("boot_relay_click", -16.0, randf_range(0.92, 1.06))
	elif line.begins_with("[ dump ]"):
		_boot_sfx("boot_term_select", -15.0)
	elif line.begins_with("[  OK  ]"):
		if idx % 2 == 0:
			_boot_sfx("boot_term_tick", -18.0, randf_range(0.96, 1.06))
		elif idx % 7 == 0:
			_boot_sfx("boot_relay_click", -18.0, randf_range(0.92, 1.04))
	else:
		if idx % 3 != 0:
			_boot_sfx("boot_term_tick", -18.0, randf_range(0.95, 1.08))
		if idx % 5 == 0:
			_boot_sfx("boot_term_select", -17.0)

func _boot_crash_begin() -> void:
	if not _boot_cue_once("crash"):
		return
	_boot_stop_beds(0.12)
	_boot_bed_start("crash_wind", "boot_amb_deep_wind", -18.0, false)
	_boot_bed_start("glitch_bed", "boot_glitch_bed", -15.0, false)
	_boot_sfx("boot_crash_impact", -4.0)
	_boot_sfx("boot_glitch_buzz", -9.0, 1.05)

func _boot_reboot_begin() -> void:
	if not _boot_cue_once("reboot"):
		return
	_boot_stop_beds(0.15)
	_boot_sfx("boot_power_on", -6.0)

func _boot_reboot_cues() -> void:
	if phase_t >= 4.0 and _boot_cue_once("rb_sweep"):
		_boot_sfx("boot_sweep_short", -8.0)
	if phase_t >= 5.0 and _boot_cue_once("rb_riser"):
		_boot_sfx("boot_load_riser", -8.0)
	if phase_t >= 5.3 and _boot_cue_once("rb_system"):
		_boot_sfx("boot_load_system", -10.0)
	if phase_t >= 8.3 and _boot_cue_once("rb_whoosh"):
		_boot_sfx("boot_whoosh", -8.0)
	if phase_t >= 13.2 and _boot_cue_once("rb_menu"):
		_boot_sfx("boot_menu_tone", -8.0)

# ---------------- 开机演示：内核日志 → 系统错误 → 重启 ----------------

func _maybe_play_intro() -> void:
	var st := _boot_flag_read()
	var demo := int(st.get("demo", 0)) == 1
	var seen := int(st.get("seen", 0)) == 1
	# 开机动画 = 衔接剧情的开场演示，只在首次启动（seen=0）或作者打开演示覆盖时播。
	# 日常启动不播，直接停在章节地图；开始画面由 title.tscn 每次承担。
	if not demo and seen:
		_after_intro_route()
		return
	# 每个进程只在第一次进入时播；回设置/选曲再回来不重播。
	if not demo and bool(Engine.get_meta("wuyu_intro_played_session", false)):
		_after_intro_route()
		return
	Engine.set_meta("wuyu_intro_played_session", true)
	_play_intro()

# 双变量，都在存档里（Game.boot / save.json）：seen 只在真首启跑完时置 1；demo 是演示覆盖，强行播但不消耗 seen
func _boot_flag_read() -> Dictionary:
	return Game.boot_flags()

func _boot_flag_set(key: String, value: int) -> void:
	Game.set_boot_flag(key, value)


func _play_intro() -> void:
	intro_active = true
	intro_skipped = false
	boot_demo_active = false
	boot_desktop_active = false
	phase = 0
	phase_t = 0.0
	term_done = true
	overlay.visible = true
	overlay.color = Color(0, 0, 0, 1)
	if term != null:
		term.visible = false
	if splash_logo != null:
		splash_logo.visible = true
		splash_logo.modulate.a = 1.0
	if article != null:
		article.visible = true
		article.modulate.a = 0.0
		article.position = Vector2(0, 10)
	if frame_ui != null:
		frame_ui.visible = false
	_set_base_ui_visible(false)
	_boot_intro_start()
	if intro_tween != null and intro_tween.is_valid():
		intro_tween.kill()
	# 启动图在场景里显示，和自制启动音效同步；之后压到黑，再浮出文章。
	intro_tween = create_tween()
	# 用户提供的启动图与素材库启动音效同时开始；再慢慢压到黑。
	intro_tween.tween_interval(2.2)
	intro_tween.tween_property(splash_logo, "modulate:a", 0.0, 1.0).set_trans(Tween.TRANS_SINE)
	intro_tween.tween_interval(0.2)
	intro_tween.tween_property(article, "modulate:a", 1.0, 2.1).set_trans(Tween.TRANS_SINE)
	intro_tween.parallel().tween_property(article, "position", Vector2.ZERO, 2.8).set_trans(Tween.TRANS_SINE)
	intro_tween.tween_interval(8.2)
	intro_tween.tween_property(article, "modulate:a", 0.0, 1.1).set_trans(Tween.TRANS_SINE)
	intro_tween.tween_interval(0.45)
	intro_tween.tween_callback(_begin_boot_demo)

func _tick_intro(delta: float) -> void:
	phase_t += delta
	if boot_demo_active:
		if term != null:
			term.queue_redraw()
		_tick_demo_audio()
		if phase_t >= DEMO_END:
			_begin_desktop_shell()
		return
	if boot_desktop_active:
		if term != null:
			term.queue_redraw()
		if phase_t >= 0.16 and _boot_cue_once("desk_window"):
			_boot_sfx("boot_relay_click", -16.0)
		if phase_t >= 1.35 and _boot_cue_once("desk_bar"):
			_boot_sfx("boot_term_tick", -18.0)
		if phase_t >= DESKTOP_LEN:
			_end_intro()
		return

func _tick_console(delta: float) -> void:
	if term_done:
		term_hold += delta
		return
	if term_timer > 0.0:
		term_timer -= delta
		return
	if term_line < term_lines.size():
		var line := str(term_lines[term_line])
		term_line += 1
		_boot_console_line(line, term_line)
		if line == "":
			term_timer = 0.32
		elif line.find("sleep ") >= 0:
			term_timer = _sleep_seconds(line)
		elif line.begins_with("[  OK  ]"):
			term_timer = 0.10
		elif line.begins_with("[ WARN ]"):
			term_timer = 0.26
		else:
			term_timer = 0.18
		if term_line >= term_lines.size():
			term_done = true
			term_hold = 0.0
	else:
		term_done = true
		term_hold = 0.0

func _sleep_seconds(line: String) -> float:
	var idx := line.find("sleep ")
	if idx < 0:
		return 0.6
	var tail := line.substr(idx + 6).strip_edges()
	var cut := tail.find("s")
	if cut > 0:
		tail = tail.substr(0, cut)
	return clampf(tail.to_float(), 0.2, 3.0)

# ---------------- 新存档开机演示：被篡改的 cmd（假代码，纯视觉） ----------------

func _begin_boot_demo() -> void:
	if not intro_active:
		return
	if splash_logo != null:
		splash_logo.visible = false
	if article != null:
		article.visible = false
		article.modulate.a = 0.0
	boot_demo_active = true
	boot_desktop_active = false
	phase = 3
	phase_t = 0.0
	if term != null:
		term.visible = true
		term.queue_redraw()

func _tick_demo_audio() -> void:
	var t := phase_t
	if t >= 0.05 and _boot_cue_once("demo_start"):
		_boot_bed_fade("user_start", 0.45)
		_boot_sfx("boot_relay_click", -13.0)
	if t >= 5.30 and _boot_cue_once("demo_deny"):
		_boot_sfx("boot_warn_beep", -7.0)
		_boot_sfx("boot_warn_sweep", -12.0)
	if t >= DEMO_BLACK1 and _boot_cue_once("demo_black1"):
		_boot_sfx("boot_relay_click", -17.0)
	if t >= DEMO_RUN2 and _boot_cue_once("demo_run2"):
		_boot_sfx("boot_power_on", -8.0)
	if t >= DEMO_RUN2 + 0.88 and _boot_cue_once("demo_plugins"):
		_boot_sfx("boot_term_tick", -15.0)
	if t >= DEMO_RUN2 + 1.95 and _boot_cue_once("demo_jump1"):
		_boot_sfx("boot_relay_click", -15.0)
	if t >= DEMO_RUN2 + 2.95 and _boot_cue_once("demo_jump2"):
		_boot_sfx("boot_term_select", -16.0)
	if t >= DEMO_RUN2 + 4.25 and _boot_cue_once("demo_jump3"):
		_boot_sfx("boot_relay_click", -15.0)
	if t >= DEMO_RUN2 + 5.35 and _boot_cue_once("demo_jump4"):
		_boot_sfx("boot_term_select", -15.0)
	if t >= DEMO_FLOOD and _boot_cue_once("demo_flood"):
		_boot_bed_start("glitch_bed", "boot_glitch_bed", -16.0, false)
		_boot_sfx("boot_glitch_buzz", -10.0)
		_boot_sfx("boot_load_riser", -12.0)
	if t >= DEMO_FLOOD + 3.80 and _boot_cue_once("demo_color_4f"):
		_boot_sfx("boot_warn_beep", -10.0)
	if t >= DEMO_FLOOD + 4.75 and _boot_cue_once("demo_color_07"):
		_boot_sfx("boot_relay_click", -15.0)
	if t >= DEMO_FINAL and _boot_cue_once("demo_final"):
		_boot_bed_fade("glitch_bed", 0.7)
		_boot_sfx("boot_ready_chime", -10.0)
	if t >= DEMO_FINAL + 1.62 and _boot_cue_once("demo_start_ch"):
		_boot_sfx("boot_term_select", -14.0)

func _dl(t: float, c: String, s: String, type_sec: float = 0.0, extra: Dictionary = {}) -> Dictionary:
	var d: Dictionary = {"t": t, "c": c, "s": s}
	if type_sec > 0.0:
		d["type"] = type_sec
	for k in extra.keys():
		d[k] = extra[k]
	return d

# 第一遍：进入被篡改的系统 → 一路拒绝访问
func _demo_script_run1() -> Array:
	return [
		_dl(0.15, "hdr", "KarASuba XII [Version 6.1.7601]"),
		_dl(0.42, "hdr", "Copyright (c) 2009 KarASuba XII. All rights reserved."),
		_dl(0.75, "cmd", "C:\\KarASubaXII\\system32>ver", 0.25),
		_dl(1.15, "out", "KarASuba XII [Version 6.1.7601]"),
		_dl(1.55, "cmd", "C:\\KarASubaXII\\system32>systeminfo | findstr /C:\"OS Name\" /C:\"System Model\"", 0.60),
		_dl(2.25, "out", "OS Name:          KarASuba XII Ultimate"),
		_dl(2.46, "out", "System Model:     TAMPERED-NODE-01"),
		_dl(2.80, "cmd", "C:\\KarASubaXII\\system32>sfc /verifyonly", 0.32),
		_dl(3.20, "out", "Beginning system scan.  This process will take some time."),
		_dl(3.38, "out", "Verification 37% complete."),
		_dl(3.52, "out", "Verification 100% complete."),
		_dl(3.70, "out", "KarASuba XII Resource Protection found corrupt files."),
		_dl(3.98, "cmd", "C:\\KarASubaXII\\system32>chkdsk C: /f", 0.30),
		_dl(4.35, "out", "The type of the file system is NTFS."),
		_dl(4.52, "out", "Volume label is System."),
		_dl(4.69, "out", "Cannot lock current drive."),
		_dl(4.88, "out", "Schedule volume check on next restart? (Y/N) Y"),
		_dl(5.04, "out", "This volume will be checked on next restart."),
		_dl(5.20, "cmd", "C:\\KarASubaXII\\system32>kara_boot.exe --override", 0.30),
		_dl(5.56, "err", "System error 5 has occurred."),
		_dl(5.74, "err", "Access is denied."),
		_dl(6.00, "err", "[ACCESS DENIED] Unable to access system core. (0x00000005)", 0.0, {"bang": true}),
	]

# 第二遍：不按正常顺序滚动，而是硬切多个不同的终端画面，像被注入后跳出来的
func _demo_run2_screens() -> Array:
	return [
		{
			"t0": 0.00, "t1": 1.95,
			"lines": [
				_dl(0.05, "hdr", "KarASuba XII [Version 6.1.7601]"),
				_dl(0.22, "hdr", "Copyright (c) 2009 KarASuba XII. All rights reserved."),
				_dl(0.38, "cmd", "C:\\KarASubaXII\\system32>inject /install kara_plugins/*.sys", 0.35),
				_dl(0.78, "plugin", "[KARA] Found 7 plugins pending injection. Injecting into kernel..."),
				_dl(0.88, "ok", "  [ OK ] KARA_KRNL.SYS       Kernel takeover        LOADED"),
				_dl(0.97, "ok", "  [ OK ] CLFS_PATCH.SYS      Log bypass patch       LOADED"),
				_dl(1.06, "ok", "  [ OK ] CMD_HOOK.DLL        Command hook           LOADED"),
				_dl(1.15, "ok", "  [ OK ] KARAZIP_FS.SYS      Pack filesystem        LOADED"),
				_dl(1.24, "ok", "  [ OK ] RING0_LOADER.EXE    Ring-0 bootloader      LOADED"),
				_dl(1.33, "ok", "  [ OK ] BAISHUI_AUDIO.DRV   Baishui audio driver   LOADED"),
				_dl(1.42, "ok", "  [ OK ] FEATHER_UI.DLL      Feather UI module      LOADED"),
				_dl(1.66, "plugin", "[KARA] Injected 7/7 plugins."),
			],
		},
		{
			"t0": 1.95, "t1": 2.95,
			"lines": [
				_dl(0.04, "cmd", "C:\\KarASubaXII\\system32>sc query KARA_KRNL", 0.22),
				_dl(0.32, "out", "SERVICE_NAME: KARA_KRNL"),
				_dl(0.40, "out", "        TYPE               : 1  KERNEL_DRIVER"),
				_dl(0.48, "out", "        STATE              : 4  RUNNING"),
				_dl(0.56, "out", "        WIN32_EXIT_CODE    : 0  (0x0)"),
				_dl(0.66, "ok", "  [ OK ] Kernel hooks active."),
				_dl(0.78, "plugin", "[KARA] CLFS_PATCH.SYS / CMD_HOOK.DLL attached."),
			],
		},
		{
			"t0": 2.95, "t1": 4.25,
			"lines": [
				_dl(0.04, "cmd", "C:\\KarASubaXII\\system32>ver", 0.16),
				_dl(0.26, "out", "KarASuba XII [Version 5.1.2600]"),
				_dl(0.38, "out", "(C) Copyright 1985-2001 KarASuba XII."),
				_dl(0.50, "out", "KarASuba XII [Version 6.1.7601]"),
				_dl(0.62, "out", "KarASuba XII"),
				_dl(0.74, "out", "   (C)Copyright KarASuba XII 1981-2001."),
				_dl(0.92, "plugin", "[PLUGIN] CMD_HOOK.DLL rewrote version tables."),
				_dl(1.06, "plugin", "[KARA] Runtime identity layers: 3"),
			],
		},
		{
			"t0": 4.25, "t1": 5.35,
			"lines": [
				_dl(0.04, "cmd", "C:\\KarASubaXII\\system32>sfc /verifyonly", 0.20),
				_dl(0.34, "ok", "KarASuba XII Resource Protection did not find any integrity violations."),
				_dl(0.48, "cmd", "C:\\KarASubaXII\\system32>chkdsk C: /f", 0.22),
				_dl(0.78, "out", "The type of the file system is NTFS."),
				_dl(0.86, "out", "Volume label is System."),
				_dl(0.94, "out", "Scanning 3 large file records..."),
				_dl(1.02, "ok", "Cleared 1 orphan file."),
			],
		},
		{
			"t0": 5.35, "t1": 6.95,
			"lines": [
				_dl(0.05, "cmd", "C:\\KarASubaXII\\system32>kara_boot.exe --override", 0.26),
				_dl(0.40, "ok", "[Plugin] Permission check bypassed."),
				_dl(0.54, "ok", "[Plugin] Writing kernel code section..."),
				_dl(0.68, "ok", "[Plugin] Ring-0 loader armed."),
				_dl(0.82, "plugin", "[KARA] 7/7 plugins live."),
			],
		},
	]

# 代码洪流结束后的收尾
func _demo_script_final() -> Array:
	return [
		_dl(0.10, "cmd", "C:\\KarASubaXII\\system32>kara_boot.exe --status", 0.28),
		_dl(0.50, "ok", "[ OK ] Kernel patch ........... Applied"),
		_dl(0.68, "ok", "[ OK ] Permission check ....... Bypassed"),
		_dl(0.86, "ok", "[ OK ] KARAZIP_FS ............. Mounted"),
		_dl(1.04, "ok", "[ OK ] Legacy layer ........... Online"),
		_dl(1.22, "ok", "[ OK ] KARASUBA CORE SYSTEM ..... READY"),
		_dl(1.62, "cmd", "C:\\KarASubaXII\\system32>start ch.01", 0.26),
		_dl(2.02, "out", "Starting graphical shell..."),
	]

func _draw_boot_demo() -> void:
	var t := phase_t
	if t < DEMO_BLACK1:
		_draw_cmd_script(_demo_script_run1(), t)
	elif t < DEMO_RUN2:
		term.draw_rect(Rect2(0.0, 0.0, term.size.x, term.size.y), Color(0.0, 0.0, 0.0, 1.0), true)
	elif t < DEMO_FLOOD:
		_draw_cmd_screens(_demo_run2_screens(), t - DEMO_RUN2)
	elif t < DEMO_FINAL:
		_draw_cmd_flood(t - DEMO_FLOOD)
	else:
		_draw_cmd_script(_demo_script_final(), t - DEMO_FINAL)

func _demo_col(_code: String) -> Color:
	# cmd 默认就是黑底银字（RGB 192,192,192），错误提示也不变色
	return Color(0.753, 0.753, 0.753, 1.0)

func _draw_grad_rect(rect: Rect2, top: Color, bottom: Color) -> void:
	var bands := 16
	var bh := rect.size.y / float(bands)
	for i in bands:
		var k := float(i) / float(maxi(bands - 1, 1))
		term.draw_rect(Rect2(rect.position.x, rect.position.y + bh * float(i), rect.size.x, bh + 0.6), top.lerp(bottom, k), true)

# 无边框全屏 cmd：整屏就是控制台本体，只有右侧一条不按匀速走的滚动条
func _draw_cmd_window(bg_col: Color, scroll_t: float) -> Rect2:
	var w := term.size.x
	var hgt := term.size.y
	term.draw_rect(Rect2(0.0, 0.0, w, hgt), bg_col, true)
	var sb_w := 12.0
	var track := Rect2(w - sb_w - 5.0, 8.0, sb_w, hgt - 16.0)
	term.draw_rect(track, Color(0.12, 0.12, 0.12, 0.92), true)
	var p := 0.0
	var thumb_frac := 0.30
	if scroll_t >= 0.0:
		p = _demo_scroll_jitter(scroll_t)
		thumb_frac = 0.09
	var thumb_h := maxf(24.0, track.size.y * thumb_frac)
	var thumb_y := track.position.y + (track.size.y - thumb_h) * p
	term.draw_rect(Rect2(track.position.x, thumb_y, sb_w, thumb_h), Color(0.43, 0.45, 0.48, 0.96), true)
	return Rect2(16.0, 14.0, w - 16.0 - sb_w - 14.0, hgt - 26.0)

# 洪流阶段滚动条不是匀速下滑，而是卡顿 + 突然乱跳，像缓冲区被反复冲垮
func _demo_scroll_jitter(ft: float) -> float:
	var ticks := ft * 5.5
	var seg := int(floor(ticks))
	var ease := smoothstep(0.70, 1.0, ticks - float(seg))
	var a := float((seg * 73 + 41) % 29) / 28.0
	var b := float(((seg + 1) * 73 + 41) % 29) / 28.0
	return clampf(0.46 + lerpf(a, b, ease) * 0.54, 0.0, 1.0)

func _draw_cmd_lines(lines: Array, t: float, content: Rect2) -> void:
	var font: Font = demo_font if demo_font != null else ThemeDB.fallback_font
	var fsi := 16
	var fs := 16.0
	var lh := 19.0
	var x0 := content.position.x + 11.0
	var y := content.position.y + fs + 7.0
	var max_w := content.size.x - 16.0
	var last_x := x0
	var last_y := y
	for ev in lines:
		var at: float = float(ev.get("t", 0.0))
		if t < at:
			break
		var txt: String = str(ev.get("s", ""))
		var typ: float = float(ev.get("type", 0.0))
		var typing := false
		if typ > 0.0 and t < at + typ:
			var frac := clampf((t - at) / typ, 0.0, 1.0)
			txt = txt.substr(0, int(ceil(float(txt.length()) * frac)))
			typing = true
		var code := str(ev.get("c", "out"))
		var col := _demo_col(code)
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsi).x
		term.draw_string(font, Vector2(x0, y), txt, HORIZONTAL_ALIGNMENT_LEFT, max_w, fsi, col)
		if typing or code == "cmd":
			last_x = x0 + tw
			last_y = y
		else:
			last_x = x0
			last_y = y + lh
		y += lh
	if int(phase_t * 2.4) % 2 == 0:
		term.draw_rect(Rect2(last_x + 2.0, last_y - fs + 1.0, 8.0, fs + 1.0), Color(0.753, 0.753, 0.753, 0.95), true)

func _draw_cmd_script(lines: Array, t: float) -> void:
	var content := _draw_cmd_window(Color(0.0, 0.0, 0.0, 1.0), -1.0)
	_draw_cmd_lines(lines, t, content)

# 第二遍：每个画面都是硬切清屏；切换瞬间扫一条亮线，强调是界面被顶掉
func _draw_cmd_screens(screens: Array, t: float) -> void:
	var act: Dictionary = screens[screens.size() - 1]
	for s in screens:
		var sd: Dictionary = s
		if t >= float(sd.get("t0", 0.0)) and t < float(sd.get("t1", 0.0)):
			act = sd
			break
	var content := _draw_cmd_window(Color(0.0, 0.0, 0.0, 1.0), -1.0)
	var t0: float = float(act.get("t0", 0.0))
	var lt := t - t0
	var page_lines: Array = act.get("lines", [])
	_draw_cmd_lines(page_lines, lt, content)
	if t0 > 0.0 and lt < 0.08:
		var sweep_y := content.position.y + content.size.y * fposmod(float(int(t * 100.0)) * 0.37, 1.0)
		term.draw_rect(Rect2(0.0, sweep_y, term.size.x, 2.0), Color(0.82, 0.82, 0.82, 0.6), true)
func _demo_flood_total(ft: float) -> int:
	return 96 + int(6.0 * ft * ft * ft + 25.0 * ft * ft + 55.0 * ft)

func _draw_cmd_flood(ft: float) -> void:
	# 用真正的 cmd color 命令换色：color 0A（黑底亮绿）→ color 4F（红底白字）→ color 07（黑底白字）
	var fg := Color(0.0, 1.0, 0.0, 1.0)
	var bg := Color(0.0, 0.0, 0.0, 1.0)
	if ft >= 3.80:
		fg = Color(1.0, 1.0, 1.0, 1.0)
		bg = Color(0.5, 0.0, 0.0, 1.0)
	if ft >= 4.75:
		fg = Color(0.933, 0.933, 0.933, 1.0)
		bg = Color(0.0, 0.0, 0.0, 1.0)
	var content := _draw_cmd_window(bg, ft)
	var font: Font = demo_font if demo_font != null else ThemeDB.fallback_font
	var fsi := 16
	var fs := 16.0
	var lh := 19.0
	var rows := maxi(int((content.size.y - 10.0) / lh), 1)
	var total := _demo_flood_total(ft)
	var base := total - rows
	var x0 := content.position.x + 11.0
	var max_w := content.size.x - 16.0
	var y := content.position.y + fs + 5.0
	for r in rows:
		var idx := base + r
		if idx < 0:
			continue
		var ln := _demo_flood_line(idx)
		var txt: String = str(ln.get("s", ""))
		term.draw_string(font, Vector2(x0, y), txt, HORIZONTAL_ALIGNMENT_LEFT, max_w, fsi, fg)
		y += lh

func _demo_flood_line(i: int) -> Dictionary:
	var a := (i * 40503 + 12345) & 0xFFFF
	var b := (i * 7919 + 97) & 0xFFFF
	# 颜色切换行：与 _draw_cmd_flood 的时间阈值一一对应
	var i4f := _demo_flood_total(3.80)
	var i07 := _demo_flood_total(4.75)
	if i == i4f:
		return {"c": "cmd", "s": "C:\\KarASubaXII\\system32>color 4F"}
	if i == i07:
		return {"c": "cmd", "s": "C:\\KarASubaXII\\system32>color 07"}
	if i == 95:
		return {"c": "cmd", "s": "C:\\KarASubaXII\\system32>color 0A"}
	match i % 26:
		0:
			return {"c": "cmd", "s": "C:\\KarASubaXII\\system32>sc create KaraBoot binPath= C:\\KarASubaXII\\System32\\kara_krnl.sys type= kernel start= boot"}
		1:
			return {"c": "out", "s": "[SC] CreateService SUCCESS"}
		2:
			return {"c": "cmd", "s": "C:\\KARASUBAXII>reg add HKLM\\SYSTEM\\CurrentControlSet\\Services\\KaraBoot /v Start /t REG_DWORD /d 0 /f"}
		3:
			return {"c": "out", "s": "The operation completed successfully."}
		4:
			return {"c": "cmd", "s": "C:\\KarASubaXII\\system32>bcdedit /set {current} testsigning on"}
		5:
			return {"c": "out", "s": "The operation completed successfully."}
		6:
			return {"c": "asm", "s": "00007FF7`A2C4%04X  48 8B 05 %02X %02X 00 00   mov     rax, qword ptr [rip+%X]" % [a, b & 3, a & 255, (b & 7) + 8]}
		7:
			var hex := "0x%08X  " % [0x0A3D7000 + i * 16]
			for k in 8:
				hex += "%02X " % [(i * 37 + k * 53 + 0x5A) & 0xFF]
			hex += " "
			for k in 4:
				hex += "%02X " % [(i * 91 + k * 29 + 0x13) & 0xFF]
			return {"c": "hex", "s": hex}
		8:
			return {"c": "cmd", "s": "C:\\KarASubaXII\\system32>net start KaraFS"}
		9:
			return {"c": "out", "s": "The KaraFS service has started successfully."}
		10:
			return {"c": "cmd", "s": "C:\\KARASUBAXII>attrib -r -s -h C:\\KARASUBAXII\\SYSTEM.DAT"}
		11:
			return {"c": "cmd", "s": "C:\\KarASubaXII\\system32>kara_boot --trace 0x%X" % [0x1000 + (i % 0xEFF)]}
		12:
			return {"c": "code", "s": "NTSTATUS KaraHook%02d(PDEVICE_OBJECT DeviceObject, PIRP Irp) {" % [i % 32]}
		13:
			return {"c": "code", "s": "    PIO_STACK_LOCATION irpSp = IoGetCurrentIrpStackLocation(Irp);"}
		14:
			return {"c": "code", "s": "    if (irpSp->Parameters.DeviceIoControl.IoControlCode == 0x%08X) {" % [0x00220000 + (i % 7) * 4]}
		15:
			return {"c": "code", "s": "        return KaraPatchMemory(Irp, 0x%08X, %d);" % [0xC0000000 + ((i * 4096) & 0xFFFF), (i % 16) + 1]}
		16:
			return {"c": "code", "s": "    }"}
		17:
			return {"c": "asm", "s": "00007FF7`A2C5%04X  E8 %02X %02X 00 00   call    KaraDispatch+0x%X" % [a, b & 255, a & 255, (b & 0x3F) + 8]}
		18:
			return {"c": "cmd", "s": "C:\\KarASubaXII\\Users\\Administrator>for %i in (*.karazip) do call :load %i"}
		19:
			return {"c": "out", "s": "Processing: C:\\KaraSuba\\songs\\ch%02d.karazip" % [(i % 3) + 1]}
		20:
			return {"c": "ok", "s": "[ OK ] Mounted karazip -> C:\\KaraSuba\\songs\\ch%02d" % [(i % 3) + 1]}
		21:
			return {"c": "code", "s": "    KeAcquireSpinLockAtDpcLevel(&g_KaraLock);"}
		22:
			return {"c": "code", "s": "    InterlockedIncrement(&g_KaraRefCount);  // %d" % [(i % 997) + 1]}
		23:
			return {"c": "plugin", "s": "[PLUGIN] 0x%08X -> KARA_KRNL.SYS injected into kernel · ring0" % [0xFFFFF800 + ((i * 64) & 0xFFFF)]}
		24:
			return {"c": "asm", "s": "00007FF7`A2C6%04X  48 89 5C 24 08   mov     qword ptr [rsp+8], rbx" % [a]}
		_:
			return {"c": "code", "s": "    InterlockedExchange(&g_KaraState, %d);  // 0x%08X" % [(i % 7) + 1, 0x4B415241 + (i % 0xFFFF)]}

# ---------------- 载入过渡（非首启点进去也走一遍） ----------------

func _enter_chapter(i: int) -> void:
	if loading or i < 0 or i >= tris.size():
		return
	var kind := str(tris[i].get("kind", "chapter"))
	var pack := str(tris[i].get("pack", Game.PACK_CHAPTER))
	Game.current_pack = pack
	# 记下现在看的这块地图，menu 里按返回时能原样回来
	Game.boot_cam = cam
	Game.boot_zoom = clampf(edge / maxf(base_edge, 1.0), 0.1, 10.0)
	Game.boot_pack = pack
	loading = true
	load_t = 0.0
	load_kind = kind
	_boot_sfx("boot_whoosh", -10.0)
	overlay.visible = true
	overlay.color = Color(0, 0, 0, 0)
	var tw := create_tween()
	tw.tween_property(overlay, "color:a", 1.0, 0.26).set_trans(Tween.TRANS_SINE)
	if term != null:
		term.visible = true
		term.queue_redraw()
	if frame_ui != null:
		frame_ui.visible = false

func _tick_loading(delta: float) -> void:
	load_t += delta
	if term != null:
		term.queue_redraw()
	if load_t >= 1.55:
		loading = false
		if term != null:
			term.visible = false
		Game.goto_scene("res://scenes/menu.tscn")

# ---------------- 启动系统后的图形化桌面壳 ----------------

func _begin_desktop_shell() -> void:
	boot_demo_active = false
	boot_desktop_active = true
	phase_t = 0.0
	_boot_sfx("boot_power_on", -10.0)
	if term != null:
		term.visible = true
		term.queue_redraw()

func _draw_desk_icon(pos: Vector2, kind: String, label: String, font: Font) -> void:
	var body := Rect2(pos.x + 16.0, pos.y, 36.0, 32.0)
	if kind == "cmd":
		term.draw_rect(body, Color(0.02, 0.03, 0.05, 0.95), true)
		term.draw_rect(body, Color(0.55, 0.68, 0.85, 0.80), false, 1.0)
		term.draw_string(font, Vector2(body.position.x + 6.0, body.position.y + 21.0), ">_", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.85, 0.92, 1.0, 0.95))
	elif kind == "folder":
		term.draw_rect(Rect2(body.position.x + 3.0, body.position.y + 1.0, 16.0, 7.0), Color(0.70, 0.55, 0.24, 0.95), true)
		term.draw_rect(Rect2(body.position.x, body.position.y + 5.0, 34.0, 27.0), Color(0.56, 0.42, 0.16, 0.95), true)
		term.draw_rect(Rect2(body.position.x, body.position.y + 5.0, 34.0, 27.0), Color(0.90, 0.74, 0.36, 0.75), false, 1.0)
	else:
		term.draw_line(Vector2(body.position.x + 28.0, body.position.y + 3.0), Vector2(body.position.x + 8.0, body.position.y + 28.0), Color(0.63, 0.82, 1.0, 0.95), 4.0)
		term.draw_line(Vector2(body.position.x + 25.0, body.position.y + 9.0), Vector2(body.position.x + 12.0, body.position.y + 22.0), Color(0.95, 0.96, 1.0, 0.85), 1.5)
	var label_w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	term.draw_string(font, Vector2(pos.x + 34.0 - label_w * 0.5, pos.y + 50.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.86, 0.92, 0.98, 0.88))

func _draw_desktop_shell() -> void:
	var w := term.size.x
	var hgt := term.size.y
	var t := phase_t
	var font: Font = demo_font if demo_font != null else ThemeDB.fallback_font
	# 壁纸：深蓝渐变 + 右侧半透明水墨羽
	var top := Color(0.035, 0.075, 0.125, 1.0)
	var bot := Color(0.006, 0.012, 0.022, 1.0)
	var bands := 24
	var bh := hgt / float(bands)
	for i in bands:
		var k := float(i) / float(maxi(bands - 1, 1))
		term.draw_rect(Rect2(0.0, bh * float(i), w, bh + 1.0), top.lerp(bot, k), true)
	for i in 5:
		var gy := hgt * 0.22 + float(i) * 46.0
		term.draw_line(Vector2(0.0, gy), Vector2(w, gy), Color(0.35, 0.55, 0.80, 0.045), 1.0)
	if desktop_tex != null:
		var fsize := minf(hgt * 0.94, 660.0)
		var drift := sin(t * 0.7) * 5.0
		term.draw_texture_rect(desktop_tex, Rect2(w - fsize * 0.86 + drift, hgt * 0.10, fsize, fsize), false, Color(0.55, 0.76, 1.0, 0.26))

	# 桌面图标
	_draw_desk_icon(Vector2(34.0, 30.0), "cmd", "Command Prompt", font)
	_draw_desk_icon(Vector2(34.0, 126.0), "folder", "system_core", font)
	_draw_desk_icon(Vector2(34.0, 222.0), "feather", "karazip_xii", font)

	# 打开的 boot_loader 启动窗口
	var appear := clampf((t - 0.10) / 0.30, 0.0, 1.0)
	var ae := 1.0 - pow(1.0 - appear, 3.0)
	var win_w := minf(w * 0.58, 690.0)
	var win_h := minf(hgt * 0.56, 380.0)
	var wx := (w - win_w) * 0.5 + (1.0 - ae) * 28.0
	var wy := (hgt - win_h) * 0.5 - 14.0 + (1.0 - ae) * 20.0
	term.draw_rect(Rect2(wx + 9.0, wy + 11.0, win_w, win_h), Color(0.0, 0.0, 0.0, 0.42 * ae), true)
	term.draw_rect(Rect2(wx, wy, win_w, win_h), Color(0.045, 0.062, 0.088, 0.98 * ae), true)
	term.draw_rect(Rect2(wx, wy, win_w, win_h), Color(0.33, 0.56, 0.84, 0.90 * ae), false, 1.0)
	var tb_h := 34.0
	term.draw_rect(Rect2(wx + 1.0, wy + 1.0, win_w - 2.0, tb_h - 1.0), Color(0.085, 0.145, 0.230, 0.98 * ae), true)
	term.draw_rect(Rect2(wx + 1.0, wy + tb_h, win_w - 2.0, 1.0), Color(0.33, 0.56, 0.84, 0.55 * ae), true)
	term.draw_rect(Rect2(wx + 12.0, wy + 10.0, 16.0, 14.0), Color(0.02, 0.03, 0.05, ae), true)
	term.draw_rect(Rect2(wx + 12.0, wy + 10.0, 16.0, 14.0), Color(0.70, 0.82, 0.95, 0.85 * ae), false, 1.0)
	term.draw_string(font, Vector2(wx + 16.0, wy + 21.0), ">_", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.90, 0.95, 1.0, ae))
	term.draw_string(font, Vector2(wx + 36.0, wy + 22.0), "boot_loader.exe  -  KarASuba XII", HORIZONTAL_ALIGNMENT_LEFT, win_w - 150.0, 16, Color(0.90, 0.95, 1.0, ae))
	term.draw_string(font, Vector2(wx + win_w - 92.0, wy + 21.0), "_   []   X", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.75, 0.84, 0.95, 0.80 * ae))

	# 窗口内容：左侧标题，右侧系统状态
	var pad := 26.0
	var cy := wy + tb_h + 44.0
	term.draw_string(font, Vector2(wx + pad, cy), "KARASUBA XII", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.87, 0.93, 1.0, ae))
	term.draw_string(font, Vector2(wx + pad, cy + 28.0), "KARASUBA XII  //  SYSTEM READY", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.42, 0.68, 0.95, ae))
	term.draw_rect(Rect2(wx + pad, cy + 48.0, 58.0, 3.0), Color(0.35, 0.64, 0.97, 0.90 * ae), true)
	var split_x := wx + win_w * 0.54
	term.draw_line(Vector2(split_x, wy + tb_h + 18.0), Vector2(split_x, wy + win_h - 78.0), Color(0.30, 0.45, 0.62, 0.35 * ae), 1.0)
	var rx := split_x + 22.0
	var rlines := [
		["SYSTEM", "KarASuba XII"],
		["USER", "administrator"],
		["LINK", "ONLINE // 135 BPM"],
		["PLUGINS", "7 / 7 ACTIVE"],
	]
	var ry := wy + tb_h + 42.0
	for row_v in rlines:
		var row: Array = row_v
		term.draw_string(font, Vector2(rx, ry), str(row[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.35, 0.52, 0.68, 0.85 * ae))
		term.draw_string(font, Vector2(rx + 72.0, ry), str(row[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.80, 0.88, 0.96, 0.95 * ae))
		ry += 25.0

	# 底部进度条
	var prog := clampf((t - 0.55) / maxf(DESKTOP_LEN - 1.15, 0.1), 0.0, 1.0)
	var bar_y := wy + win_h - 46.0
	var bar_w := win_w - pad * 2.0
	var status := "Launching graphical shell..."
	if prog >= 1.0:
		status = "Ready."
	elif prog > 0.65:
		status = "Mounting karazip..."
	elif prog > 0.30:
		status = "Loading audio kernel..."
	term.draw_string(font, Vector2(wx + pad, bar_y - 12.0), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.66, 0.78, 0.90, 0.90 * ae))
	term.draw_string(font, Vector2(wx + win_w - pad - 48.0, bar_y - 12.0), "%d%%" % int(round(prog * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.42, 0.68, 0.95, 0.90 * ae))
	term.draw_rect(Rect2(wx + pad, bar_y, bar_w, 10.0), Color(0.10, 0.14, 0.20, ae), true)
	term.draw_rect(Rect2(wx + pad, bar_y, bar_w * prog, 10.0), Color(0.30, 0.62, 0.96, 0.95 * ae), true)
	var segs := 24
	for i in segs:
		var sx := wx + pad + bar_w * float(i) / float(segs)
		term.draw_rect(Rect2(sx + bar_w / float(segs) - 2.0, bar_y, 2.0, 10.0), Color(0.045, 0.062, 0.088, 0.90 * ae), true)

	# 底部任务栏
	var tb := 46.0
	var ty := hgt - tb
	term.draw_rect(Rect2(0.0, ty, w, tb), Color(0.035, 0.060, 0.090, 0.96), true)
	term.draw_rect(Rect2(0.0, ty, w, 1.0), Color(0.33, 0.56, 0.84, 0.55), true)
	term.draw_rect(Rect2(10.0, ty + 7.0, 92.0, tb - 14.0), Color(0.16, 0.36, 0.62, 0.92), true)
	term.draw_rect(Rect2(10.0, ty + 7.0, 92.0, tb - 14.0), Color(0.48, 0.72, 0.98, 0.75), false, 1.0)
	term.draw_string(font, Vector2(22.0, ty + 29.0), "START", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.92, 0.96, 1.0, 0.96))
	term.draw_rect(Rect2(112.0, ty + 7.0, 148.0, tb - 14.0), Color(0.08, 0.13, 0.19, 0.92), true)
	term.draw_rect(Rect2(112.0, ty + 7.0, 148.0, tb - 14.0), Color(0.42, 0.64, 0.90, 0.35), false, 1.0)
	term.draw_string(font, Vector2(124.0, ty + 29.0), "cmd.exe", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.76, 0.85, 0.95, 0.82))
	term.draw_rect(Rect2(268.0, ty + 7.0, 164.0, tb - 14.0), Color(0.10, 0.18, 0.28, 0.95), true)
	term.draw_rect(Rect2(268.0, ty + 7.0, 164.0, tb - 14.0), Color(0.42, 0.70, 1.0, 0.55), false, 1.0)
	term.draw_string(font, Vector2(280.0, ty + 29.0), "boot_loader.exe", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.90, 0.95, 1.0, 0.95))
	term.draw_string(font, Vector2(w - 212.0, ty + 29.0), "LINK  ONLINE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.50, 0.82, 0.96, 0.90))
	term.draw_string(font, Vector2(w - 112.0, ty + 29.0), "23:58", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.92, 1.0, 0.92))

# ---------------- 三块屏幕 ----------------

func _draw_terminal() -> void:
	if loading:
		_draw_loading()
		return
	if boot_demo_active:
		_draw_boot_demo()
		return
	if boot_desktop_active:
		_draw_desktop_shell()
		return
	if phase == 1:
		_draw_crash()
	elif phase == 2:
		_draw_reboot()
	else:
		_draw_console()

func _draw_console() -> void:
	var w := term.size.x
	var hgt := term.size.y
	var pad := 80.0
	var top := 84.0
	var lh := 16.2
	var fs := 13
	var font: Font = term_font if term_font != null else ThemeDB.fallback_font

	term.draw_rect(Rect2(0, 0, w, hgt), Color(0.0, 0.0, 0.0, 1.0), true)
	term.draw_rect(Rect2(pad, top - 34, w - pad * 2, 24), Color(UIKit.ACCENT, 0.045), true)
	term.draw_line(Vector2(pad, top - 9), Vector2(w - pad, top - 9), Color(UIKit.ACCENT, 0.40), 1.0)
	term.draw_string(font, Vector2(pad + 8, top - 18), "KARA//BOOT — RECOVERY CONSOLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(UIKit.ACCENT, 0.9))
	term.draw_string(font, Vector2(w - pad - 232, top - 18), "TTY0 / OFFLINE / NO HANDOFF", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.45, 0.52, 0.50))

	var y := top + 12.0
	for i in range(mini(term_line, term_lines.size())):
		var full := str(term_lines[i])
		if full == "":
			y += lh
			continue
		var col := Color(0.60, 0.70, 0.67)
		if full.begins_with("[  OK  ]"):
			col = Color(UIKit.ACCENT, 0.95)
		elif full.find("[ WARN ]") >= 0:
			col = Color(UIKit.GOLD, 0.95)
		elif full.find("sleep ") >= 0:
			col = Color(0.50, 0.58, 0.56, 0.50)
		elif full.begins_with("KARA RHYTHM"):
			col = Color(0.92, 1.0, 0.98)
		elif full.begins_with("KARA/BOOT") or full.begins_with("cold start"):
			col = Color(UIKit.ACCENT, 0.9)
		elif full.begins_with("[ dump ]"):
			col = Color(0.40, 0.56, 0.52)
		term.draw_string(font, Vector2(pad, y), full, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		y += lh

	if term_line > 0 and int(pulse * 2.0) % 2 == 0:
		var last := str(term_lines[mini(term_line, term_lines.size()) - 1])
		var cw := font.get_string_size(last, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		term.draw_rect(Rect2(pad + cw + 4, y - lh - 11, 8, 13), Color(UIKit.ACCENT, 0.85), true)

	_draw_block_bar(pad, hgt - 56.0, float(term_line) / maxf(float(term_lines.size()), 1.0), 30, Color(UIKit.ACCENT, 0.90))
	var pct_x := pad + 13.0 + 30.0 * 12.0 + 26.0
	term.draw_string(font, Vector2(pct_x, hgt - 56.0 + 28), "%d%%" % int(round(float(term_line) / maxf(float(term_lines.size()), 1.0) * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.62, 0.60))
	term.draw_string(font, Vector2(pct_x + 58, hgt - 56.0 + 28), "%d/%d" % [term_line, term_lines.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.38, 0.45, 0.43))
	term.draw_string(font, Vector2(w - pad - 190, hgt - 56.0 + 28), "click / space  ·  skip", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.32, 0.40, 0.38))

func _draw_block_bar(x: float, y_line: float, prog: float, blocks: int, col: Color) -> void:
	var font: Font = term_font if term_font != null else ThemeDB.fallback_font
	term.draw_line(Vector2(x, y_line), Vector2(term.size.x - x, y_line), Color(UIKit.LINE, 0.5), 1.0)
	var cell := 12.0
	var filled := int(clampf(prog, 0.0, 1.0) * float(blocks))
	term.draw_string(font, Vector2(x, y_line + 32), "[", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(col, 0.95))
	for i in blocks:
		var bx := x + 13.0 + float(i) * cell
		if i < filled:
			term.draw_rect(Rect2(bx, y_line + 15.0, cell - 3.0, 12), Color(col, 0.90), true)
		else:
			term.draw_rect(Rect2(bx, y_line + 22.0, cell - 3.0, 5), Color(col, 0.22), true)
	term.draw_string(font, Vector2(x + 13.0 + float(blocks) * cell + 4.0, y_line + 32), "]", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(col, 0.95))

func _draw_crash() -> void:
	var w := term.size.x
	var hgt := term.size.y
	var pad := 64.0
	var font: Font = term_font if term_font != null else ThemeDB.fallback_font
	var bg := Color(0.062, 0.010, 0.012)

	term.draw_rect(Rect2(0, 0, w, hgt), bg, true)
	# 扫描线
	var sy := 0.0
	while sy < hgt:
		term.draw_line(Vector2(0, sy), Vector2(w, sy), Color(1.0, 0.86, 0.84, 0.028), 1.0)
		sy += 4.0
	# 边缘电源噪点
	term.draw_rect(Rect2(0, 0, w, 3), Color(0.88, 0.12, 0.10, 0.55), true)
	term.draw_rect(Rect2(0, hgt - 3, w, 3), Color(0.88, 0.12, 0.10, 0.35), true)

	var head_a := 0.86 + sin(phase_t * 9.0) * 0.10
	term.draw_string(font, Vector2(pad, 54), "*** KARASUBA KERNEL PANIC — NOT SYNCHRONIZED ***", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.32, 0.28, head_a))
	var stamp := int(phase_t * 60.0)
	term.draw_string(font, Vector2(w - pad - 210, 54), "T+0.%03d  ·  UTC+8 12:43:%02d" % [stamp * 4 % 1000, (int(phase_t) + 7) % 60], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.72, 0.36, 0.32))
	term.draw_line(Vector2(pad, 66), Vector2(w - pad, 66), Color(0.62, 0.14, 0.12, 0.55), 1.0)

	var body := [
		"BUG: unable to handle kernel paging request at ffffc900`0a3d7000",
		"PGD 1a2b3067 P4D 1a2b3067 PUD 1a2b4067 PMD 0",
		"Oops: 0002 [#1] PREEMPT SMP NOPTI",
		"CPU: 2 PID: 1337 Comm: karazip-mount Tainted: G   O E   6.4.7-karasuba",
		"Hardware name: KARASUBA CORE SYSTEM / KARAZIP0",
		"RIP: 0010:karazip_mount+0x1c4/0x2f0 [kara_fs]",
		"RSP: 0018:ffffb41c40b97c80 EFLAGS: 00010246",
		"RAX: 0000000000000000 RBX: ffff9d2a0c3f8000 RCX: 00000000deadbeef",
		"RDX: 0000000000000004 RSI: ffffffff81a2c0e0 RDI: ffff9d2a0c3f8018",
		"RBP: ffffb41c40b97d10 R08: 0000000000000001 R09: 0000000000000000",
		"R10: 0000000000000000 R11: 0000000000000246 R12: ffff9d2a0c3f8000",
		"R13: ffffffffc0a1e0c0 R14: 0000000000000000 R15: 0000000000000000",
		"FS:  00007f2a1c3fa740(0000) GS:ffff9d2a1c3fb000(0000) knlGS:0000000000000000",
		"CS:  0010 DS: 0000 ES: 0000 CR0: 0000000080050033",
		"CR2: ffffc900`0a3d7000 CR3: 000000010a2b4003 CR4: 00000000007706e0",
		"",
		"Call Trace:",
		" <TASK>",
		" karazip_read_chunk+0x88/0x1a0 [kara_fs]",
		" clfs_flush_log+0x2aa/0x9c0",
		" vfs_read+0x9c/0x1b0",
		" ksys_read+0x5f/0xb0",
		" do_syscall_64+0x3b/0xa0",
		" entry_SYSCALL_64_after_hwframe+0x6e/0xd0",
		" </TASK>",
		"Kernel Offset: 0x1a000000 from 0xffffffff81000000  (relocation range: ffffffff80000000-ffffffffbfffffff)",
	]
	var by := 92.0
	for i in body.size():
		if phase_t < 0.12 + float(i) * 0.038:
			break
		var ln := str(body[i])
		var col := Color(1.0, 0.88, 0.86, 0.94)
		if ln.begins_with("RIP") or ln.begins_with("BUG"):
			col = Color(1.0, 0.40, 0.34)
		elif ln.begins_with("Call Trace") or ln.begins_with(" <TASK>") or ln.begins_with(" </TASK>"):
			col = Color(0.72, 0.46, 0.42)
		elif ln.begins_with("Kernel Offset"):
			col = Color(0.62, 0.38, 0.34)
		term.draw_string(font, Vector2(pad, by), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		by += 19.0

	# 右侧物理内存转储列（滚动十六进制）
	var hx := w - 344.0
	term.draw_line(Vector2(hx - 22, 92), Vector2(hx - 22, hgt - 132), Color(0.62, 0.14, 0.12, 0.45), 1.0)
	term.draw_string(font, Vector2(hx, 92), "PHYSICAL MEMORY DUMP · 0xFFFFC900", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.66, 0.30, 0.28))
	var row0 := int(phase_t * 6.0)
	for r in 18:
		var seg := (row0 + r)
		var addr := "0x%08x" % (0x0a3d7000 + seg * 16)
		var words := ""
		for c in 4:
			words += "%04x " % int((seg * 7919 + c * 4177 + 0x5a3d) % 65536)
		var a := 0.30 + 0.10 * sin(phase_t * 3.0 + float(r))
		term.draw_string(font, Vector2(hx, 116.0 + float(r) * 18.0), addr + "  " + words, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.86, 0.34, 0.28, a))
	# 故障行闪烁标记
	var mark := int(phase_t * 4.0) % 2
	if mark == 0:
		term.draw_rect(Rect2(w - pad - 10, 92, 8, 18 * 18), Color(0.95, 0.22, 0.18, 0.16), true)

	var dump := clampf((phase_t - 0.4) / 5.0, 0.0, 1.0)
	var mb := dump * 4.6
	term.draw_string(font, Vector2(pad, hgt - 108), Loc.t("boot.kernel_halted_writing_memory_dump"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.58, 0.52))
	term.draw_string(font, Vector2(pad, hgt - 84), "MEMORY.DMP   %.1f MB / 4.6 MB      0x0000E1A7   KARAZIP_MOUNT_FAILED   ·   NT 10.0.26100 x64" % mb, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.72, 0.36, 0.32))
	term.draw_string(font, Vector2(w - pad - 232, hgt - 84), Loc.t("boot.press_any_key_to_skip"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.55, 0.26, 0.24))
	_draw_block_bar(pad, hgt - 44.0, dump, 34, Color(0.95, 0.20, 0.16, 0.95))

func _draw_reboot() -> void:
	var w := term.size.x
	var hgt := term.size.y
	var pad := 80.0
	var font: Font = term_font if term_font != null else ThemeDB.fallback_font
	var t := phase_t
	term.draw_rect(Rect2(0, 0, w, hgt), Color(0, 0, 0, 1), true)

	# ---- 1. 固件 POST 0.45 ~ 4.00s ----
	if t < 4.00:
		if t < 0.45:
			return
		var mem := int(clampf((t - 1.1) / 1.9, 0.0, 1.0) * 16384.0)
		term.draw_string(font, Vector2(w - pad - 300, 96), "KARA", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(0.30, 0.36, 0.34))
		term.draw_string(font, Vector2(w - pad - 300, 122), "UEFI BIOS · x64 · Build 20261129", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.30, 0.36, 0.34))
		term.draw_string(font, Vector2(pad, 96), "KARA BIOS v0.4.0   (C) 2026 YU LABS. All Rights Reserved.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.50, 0.58, 0.56))
		term.draw_string(font, Vector2(pad, 126), "Version 0.4.0.1   ·   UEFI 2.9   ·   ACPI 6.4   ·   SMBIOS 3.5", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.42, 0.50, 0.48))
		term.draw_line(Vector2(pad, 146), Vector2(w - pad, 146), Color(0.16, 0.20, 0.19, 1.0), 1.0)
		term.draw_string(font, Vector2(w * 0.5 - 96, hgt - 150), "W U Y U", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(0.20, 0.26, 0.25))
		term.draw_string(font, Vector2(w * 0.5 - 96, hgt - 118), "RHYTHM SYSTEM   ·   UEFI", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.16, 0.21, 0.20))
		term.draw_string(font, Vector2(pad, 176), "CPU      :  KARA-CORE 4C/4T @ 3.20 GHz   L2 512KB   uCode 0x0B00021A", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.64, 0.72, 0.69))
		term.draw_string(font, Vector2(pad, 200), "DDR4     :  16384 MB @ 3200 MHz   dual-channel   22-22-22-52", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.64, 0.72, 0.69))
		term.draw_string(font, Vector2(pad, 224), "Memory Test :  %5d MB     0 errors" % mem, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(UIKit.ACCENT if mem >= 16384 else Color(0.64, 0.72, 0.69)))
		if t > 2.20:
			term.draw_string(font, Vector2(pad, 262), "SATA0    :  KARAZIP0   SSD 1182 MB   ( GPT, bootable )", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.64, 0.72, 0.69))
		if t > 2.60:
			term.draw_string(font, Vector2(pad, 286), "NVMe0    :  userdata   SSD 4096 MB   ( NTFS )", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.64, 0.72, 0.69))
		if t > 2.95:
			term.draw_string(font, Vector2(pad, 310), "USB      :  4 ports, 4 devices ( keyboard / mouse / storage )", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.64, 0.72, 0.69))
		if t > 3.25:
			term.draw_string(font, Vector2(pad, 334), "TPM 2.0  :  present, PCR bank SHA-256, measured boot ON", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.64, 0.72, 0.69))
		if t > 3.55:
			term.draw_string(font, Vector2(pad, 366), "POST     :  completed in 2.84 s   ·   handing off to Windows Boot Manager", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(UIKit.ACCENT, 0.88))
		term.draw_string(font, Vector2(pad, hgt - 88), "Press <DEL> or <F2> to enter SETUP      <F12> Boot Menu      <F8> Recovery", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.34, 0.42, 0.40))

	# ---- 2. Windows Boot Manager 4.00 ~ 5.30s ----
	elif t < 5.30:
		term.draw_string(font, Vector2(pad, 96), "Windows Boot Manager", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.90, 0.96, 0.94))
		term.draw_line(Vector2(pad, 106), Vector2(pad + 300, 106), Color(UIKit.LINE, 0.6), 1.0)
		var bcd := [
			"identifier        {bootmgr}",
			"device            \\Device\\HarddiskVolume1",
			"description       Windows Boot Manager",
			"locale            zh-CN",
			"default           {current}",
			"displayorder      {current}",
			"timeout           3",
			"",
			"identifier        {current}",
			"device            \\Device\\HarddiskVolume2",
			"path              \\Windows\\system32\\winload.efi",
			"description       KARASUBA CORE SYSTEM (ch.01)",
			"osdevice          \\Device\\HarddiskVolume2",
			"systemroot        \\Windows",
			"nx                OptIn",
			"bootmenupolicy    Standard",
		]
		var by := 138.0
		for i in bcd.size():
			term.draw_string(font, Vector2(pad, by), str(bcd[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.46, 0.54, 0.52))
			by += 21.0
		var dots := ".".repeat(1 + int(t * 5.0) % 3)
		term.draw_string(font, Vector2(pad, by + 18), Loc.t("boot.starting_windows") + dots, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.80, 0.88, 0.85))

	# ---- 3. winload 5.30 ~ 8.30s ----
	elif t < 8.30:
		var p := clampf((t - 5.30) / 3.00, 0.0, 1.0)
		# 中心品牌块（四格窗 + 系统标识）
		var lx := w * 0.5 - 21.0
		var ly := 436.0
		var pane := Color(0.86, 0.90, 0.89, 0.20 + 0.06 * sin(t * 2.0))
		for gx in 2:
			for gy in 2:
				term.draw_rect(Rect2(lx + float(gx) * 22.0, ly + float(gy) * 22.0, 18, 18), pane, true)
		term.draw_string(font, Vector2(w * 0.5 - 92.0, 502.0), "KARASUBA CORE SYSTEM", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.62, 0.68, 0.66, 0.75))
		term.draw_string(font, Vector2(w * 0.5 - 60.0, 522.0), "NT 10.0.26100  ·  x64", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.46, 0.52, 0.50, 0.7))
		term.draw_string(font, Vector2(pad, 96), Loc.t("boot.windows_boot_loader_winload_efi_nt_10_0_"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.52, 0.60, 0.58))
		var steps := [
			["ntoskrnl.exe", 0.12],
			["hal.dll", 0.24],
			["ci.dll", 0.34],
			["kdcom.dll", 0.42],
			["mcupdate.dll", 0.50],
			["Wdf01000.sys", 0.58],
			["CLFS.sys", 0.66],
			["BOOT_START 驱动 (12)", 0.74],
			["SYSTEM 注册表配置单元 (4716 KB)", 0.84],
			["CLFS 日志重放", 0.92],
			["控制权移交 ntoskrnl.exe", 1.00],
		]
		var sy := 132.0
		for i in steps.size():
			var label := str(steps[i][0])
			var at := float(steps[i][1])
			if p < at - 0.16:
				break
			var done := p >= at
			var dots := "  " + ".".repeat(int(clampf((p - (at - 0.16)) / 0.16, 0.0, 1.0) * 14.0 + 1.0))
			var col := Color(UIKit.ACCENT, 0.92) if done else Color(0.50, 0.58, 0.56)
			term.draw_string(font, Vector2(pad, sy), str(Loc.t("boot.loading"), "  ", Loc.t(label), dots, "  OK" if done else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
			sy += 24.0
		_draw_block_bar(pad, hgt - 168.0, p, 30, Color(UIKit.ACCENT, 0.95))
		term.draw_string(font, Vector2(pad + 13.0 + 30.0 * 12.0 + 26.0, hgt - 136.0), "%d%%" % int(round(p * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.62, 0.60))
		term.draw_string(font, Vector2(pad, hgt - 96.0), Loc.t("boot.starting_do_not_turn_off_power"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.40, 0.48, 0.46))

	# ---- 4. 内核 / 会话 / 服务 8.30 ~ 13.20s ----
	else:
		term.draw_string(font, Vector2(pad, 96), "ntoskrnl.exe   ·   KARASUBA CORE SYSTEM   ·   kernel init", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.42, 0.50, 0.48))
		term.draw_line(Vector2(pad, 108), Vector2(w - pad, 108), Color(UIKit.LINE, 0.5), 1.0)
		var klines := [
			"[    0.000000] KeInitSystem  :  4 logical processors, 1 boot CPU, APIC x2",
			"[    0.000812] MmInitSystem  :  16384 MB, PFN 32 MB, 0 bad pages, paging on",
			"[    0.002204] ObInitSystem  :  object namespace \\, handle table ok",
			"[    0.003517] IoInitSystem  :  I/O manager up, BOOT_START 12/12",
			"[    0.004960] PsInitSystem  :  idle + system process, thread scheduler",
			"[    0.006388] CcInitSystem  :  cache manager, lazy writer armed",
			"[    0.007902] SeInitSystem  :  token / SRM / licensing ok, DSE ON",
			"[    0.009311] Smss.exe      :  session 0, subsystem 1 (Windows)",
			"[    0.011044] Wininit.exe   :  services.exe / lsass.exe starting",
			"[    0.012773] services.exe  :  audio / input / glyph / pack-mount  ok",
			"[    0.014366] winlogon.exe  :  shell handoff, desktop session ready",
			"[    0.015912] KARA          :  karazip 挂载 ch.01 + singles, 只读",
		]
		var shown := int(clampf((phase_t - 8.30) / 0.38, 0.0, float(klines.size())))
		var y := 138.0
		for i in mini(shown, klines.size()):
			var ln := str(klines[i])
			var col := Color(0.56, 0.66, 0.63)
			if ln.find("karazip") >= 0:
				col = Color(UIKit.ACCENT, 0.90)
			term.draw_string(font, Vector2(pad, y), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
			y += 21.0
		var overall := clampf((phase_t - 0.45) / 12.75, 0.0, 1.0)
		_draw_block_bar(pad, hgt - 92.0, overall, 30, Color(UIKit.ACCENT, 0.95))
		term.draw_string(font, Vector2(pad + 13.0 + 30.0 * 12.0 + 26.0, hgt - 60.0), "%d%%" % int(round(overall * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.62, 0.60))
		if phase_t > 12.80:
			term.draw_string(font, Vector2(pad, hgt - 26.0), Loc.t("boot.desktop_ready_entering_chapter_select"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(UIKit.ACCENT, 0.85))
func _draw_loading() -> void:
	var w := term.size.x
	var hgt := term.size.y
	var pad := 80.0
	var font: Font = term_font if term_font != null else ThemeDB.fallback_font
	var pack := Game.current_pack
	var title := Game.pack_title(pack)
	var sub := str(Loc.t("boot.local_library"), "   ·   ", Game.songs_of_pack(pack).size(), " ", Loc.t("boot.tracks"))
	if pack == Game.PACK_SINGLES:
		sub = str(Loc.t("common.trial_gacha"), "   ·   ", Game.songs_of_pack(pack).size(), " ", Loc.t("boot.tracks"))
	elif pack == Game.PACK_CUSTOM:
		sub = str(Loc.t("boot.imported_custom"), "   ·   ", Game.songs_of_pack(pack).size(), " ", Loc.t("boot.tracks"))

	term.draw_rect(Rect2(0, 0, w, hgt), Color(0, 0, 0, 1), true)
	var cy := hgt * 0.46
	term.draw_string(font, Vector2(pad, cy - 40), str(Loc.t("boot.loading_2"), "  ", Loc.t(title)), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(UIKit.TEXT, 0.95))
	term.draw_string(font, Vector2(pad, cy - 8), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.42, 0.50, 0.48))
	var prog := clampf(load_t / 1.30, 0.0, 1.0)
	_draw_block_bar(pad, cy + 22.0, prog, 30, Color(UIKit.ACCENT, 0.95))
	var pct_x := pad + 13.0 + 30.0 * 12.0 + 26.0
	term.draw_string(font, Vector2(pct_x, cy + 54.0), "%d%%" % int(round(prog * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.62, 0.60))
	var step := Loc.t("boot.extracting_chart")
	if prog > 0.35:
		step = Loc.t("boot.verifying_audio")
	if prog > 0.72:
		step = Loc.t("boot.aligning_judgment_line")
	term.draw_string(font, Vector2(pad, cy + 92.0), step + " …", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.42, 0.50, 0.48))
	term.draw_string(font, Vector2(w - pad - 210, cy + 92.0), Loc.t("boot.loading_do_not_close_the_window"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.26, 0.33, 0.31))

# ---------------- 结束与跳过 ----------------

func _on_intro_gui_input(event: InputEvent) -> void:
	if not intro_active:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_skip_intro_to_demo()
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_skip_intro_to_demo()

## 跳过启动图/光敏提示只跳到开机演示，不能连演示一起跳过；演示与桌面壳本身不可跳过
func _skip_intro_to_demo() -> void:
	if not intro_active or boot_demo_active or boot_desktop_active:
		return
	if intro_tween != null and intro_tween.is_valid():
		intro_tween.kill()
	if splash_logo != null:
		splash_logo.visible = false
		splash_logo.modulate.a = 0.0
	if article != null:
		article.visible = false
		article.modulate.a = 0.0
	_begin_boot_demo()

func _unhandled_input(event: InputEvent) -> void:
	idle_t = 0.0
	# 章节选择页直接键入 thestar：与开发者面板的口令框共用同一个隐藏页面。
	if (event is InputEventKey and event.pressed and not (event as InputEventKey).echo
			and not intro_active and not loading and dev_panel == null):
		var k := event as InputEventKey
		if k.keycode == KEY_BACKSPACE:
			secret_word_buf = ""
		elif k.unicode >= 32 and k.unicode < 127:
			if _feed_secret_char(String.chr(k.unicode)):
				Game.goto_scene("res://scenes/hidden_triquetra.tscn")
				return
	# 演示开关不进 UI：F8 是本机隐藏手势，玩家界面看不到
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_F8 and Game.is_author():
		if dev_panel == null:
			_open_dev_panel()
		else:
			_close_dev_panel()
		return
	if not intro_active and not loading and event.is_action_pressed("ui_cancel"):
		# 章节地图按返回 = 回标题，不是回第一章
		Game.boot_restore = false
		Game.goto_scene("res://scenes/title.tscn")
		return
	if not intro_active:
		return
	if event is InputEventKey and event.pressed:
		_skip_intro_to_demo()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_skip_intro_to_demo()
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_skip_intro_to_demo()

func _feed_secret_char(ch: String) -> bool:
	secret_word_buf = (secret_word_buf + ch.to_lower()).right(24)
	if secret_word_buf.ends_with("thestar"):
		secret_word_buf = ""
		return true
	return false

func _end_intro() -> void:
	if not intro_active:
		return
	intro_active = false
	boot_demo_active = false
	boot_desktop_active = false
	if term != null:
		term.visible = false
	if intro_tween != null and intro_tween.is_valid():
		intro_tween.kill()
	if int(_boot_flag_read().get("demo", 0)) == 1:
		pass # 演示模式：只播不记，seen 原样保留
	else:
		_boot_flag_set("seen", 1)
	if intro_skipped:
		_boot_stop_all(0.25)
	else:
		_boot_sfx("boot_menu_tone", -9.0)
		_boot_stop_beds(0.5)
	var tw := create_tween()
	tw.tween_property(overlay, "color:a", 0.0, 0.55 if intro_skipped else 1.15).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_on_intro_faded)

func _show_term() -> void:
	if term == null:
		return
	term.visible = true
	term.queue_redraw()

func _on_intro_faded() -> void:
	if not intro_skipped:
		AchLib.unlock("boot_watch")
	if splash_logo != null:
		splash_logo.visible = false
	if overlay != null:
		overlay.visible = false
	if term != null:
		term.visible = false
		term.queue_redraw()
	_after_intro_route()

## 启动主流程收尾：
## 1) 本次是自动新建存档的新玩家 → 自动进入新手教程（只走一次）；
## 2) 老玩家 / 教程结束后 → 在章节页底部提示一次账号同步结论。
## 剧情不再由启动流程接管：入口是底栏「剧情」，从 story_hub.tscn 自己读。
func _after_intro_route() -> void:
	var demo_mode := int(_boot_flag_read().get("demo", 0)) == 1
	# 新存档：开机演示结束后必须进入新手教程
	if not demo_mode and Game.needs_onboarding():
		# 标记“引导已开始”，避免玩家从教程中途返回章节页又被反复拉回教程
		Game.set_boot_flag("guide", 1)
		Game.goto_scene("res://scenes/tutorial.tscn")
		return
	_set_base_ui_visible(true)
	if bool(Engine.get_meta("wuyu_sync_notice_shown_session", false)):
		return
	Engine.set_meta("wuyu_sync_notice_shown_session", true)
	var info: Dictionary = Game.account_sync
	if info.is_empty():
		info = Game.run_account_sync()
	var notice := str(info.get("notice", ""))
	if notice != "":
		_toast(notice)

# ---------------- 小回调 ----------------

func _on_mouse_out() -> void:
	hover_i = -1
	if tri_layer != null:
		tri_layer.queue_redraw()

func _goto_settings() -> void:
	_open_sub("res://scenes/settings.tscn")

func _goto_editor() -> void:
	_open_sub("res://scenes/editor.tscn")

## 从章节地图去子界面：记住看的位置和来源，子界面按返回时回这里
func _open_sub(path: String) -> void:
	Game.boot_cam = cam
	Game.boot_zoom = clampf(edge / maxf(base_edge, 1.0), 0.1, 10.0)
	Game.boot_pack = Game.current_pack
	Game.boot_restore = true
	Game.back_scene = "res://scenes/boot.tscn"
	Game.goto_scene(path)

func _goto_menu() -> void:
	Game.goto_scene("res://scenes/menu.tscn")

func _zoom_out_click() -> void:
	_set_edge(edge / 1.25, tri_layer.size * 0.5)

func _zoom_in_click() -> void:
	_set_edge(edge * 1.25, tri_layer.size * 0.5)


