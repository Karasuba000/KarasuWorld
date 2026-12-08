extends Control

## 0.9.2 隐藏彩蛋：THE STAR / 凯尔特三角。
## 六个节点 = 六首魔王。全部通关后三角解锁，长按 1.5 秒进入终极串烧。
## 入口只有两个：开发者面板底部口令框，或章节选择页直接键入 thestar。

const ACCENT := Color("#FF3040")
const GOLD := Color("#E8B34A")
const CREAM := Color("#E8E0C8")
const DIM := Color(0.55, 0.56, 0.56, 0.8)
const HOLD_TIME := 1.5
const ULTIMATE_DIR := "res://songs/_boss_star"

var _hold := 0.0
var _holding := false
var _entered := false
var _pulse := 0.0
var _font: Font
var _status: Label
var _back: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = ThemeDB.fallback_font
	_build_ui()
	gui_input.connect(_on_gui_input)
	set_process(true)

func _build_ui() -> void:
	var kicker := UIKit.label(self, "HIDDEN TRANSMISSION · 0.9.2", 10, Color(GOLD, 0.65), HORIZONTAL_ALIGNMENT_RIGHT)
	kicker.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	kicker.offset_left = 180
	kicker.offset_right = -40
	kicker.offset_top = 34
	kicker.offset_bottom = 52
	kicker.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title := UIKit.label(self, "THE STAR", 40, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_left = 40
	title.offset_right = -40
	title.offset_top = 58
	title.offset_bottom = 112
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sub := UIKit.label(self, "凯尔特三角 · 六魔王残响", 13, Color(CREAM, 0.55), HORIZONTAL_ALIGNMENT_CENTER)
	sub.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	sub.offset_left = 40
	sub.offset_right = -40
	sub.offset_top = 112
	sub.offset_bottom = 136
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_back = UIKit.button(self, "返回章节", Vector2(124, 38), 13)
	_back.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_back.offset_left = 32
	_back.offset_top = 30
	_back.pressed.connect(func() -> void: Game.goto_scene("res://scenes/boot.tscn"))

	_status = UIKit.label(self, "", 13, Color(CREAM, 0.72), HORIZONTAL_ALIGNMENT_CENTER)
	_status.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_status.offset_left = 40
	_status.offset_right = -40
	_status.offset_top = -66
	_status.offset_bottom = -30
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh_status()

func _refresh_status() -> void:
	if _status == null:
		return
	var n := Game.star_cleared_count()
	if Game.star_unlocked():
		_status.text = "六首魔王已全部通关 · 长按三角 1.5 秒，进入「白穗」终极串烧"
		_status.add_theme_color_override("font_color", GOLD)
	else:
		_status.text = "已击败 %d / 6 位魔王 · 集齐六点后解锁" % n
		_status.add_theme_color_override("font_color", Color(CREAM, 0.62))

func _process(delta: float) -> void:
	_pulse += delta
	if _holding and not _entered:
		if Game.star_unlocked():
			_hold += delta
			if _hold >= HOLD_TIME:
				_enter_ultimate()
		else:
			_hold = 0.0
	if int(_pulse * 20.0) % 2 == 0:
		queue_redraw()

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_holding = true
				_hold = 0.0
			else:
				_holding = false
				_hold = 0.0
			accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_holding = true
			_hold = 0.0
		else:
			_holding = false
			_hold = 0.0
		accept_event()

func _enter_ultimate() -> void:
	if _entered:
		return
	_entered = true
	_holding = false
	var hidden := Game.load_dir_song(ULTIMATE_DIR)
	if hidden.is_empty():
		_entered = false
		_status.text = "终极曲目缺失：%s" % ULTIMATE_DIR
		_status.add_theme_color_override("font_color", ACCENT)
		return
	Game.last_play = {
		"song": hidden,
		"diff": "in",
		"hidden_ultimate": true,
	}
	Game.back_scene = "res://scenes/hidden_triquetra.tscn"
	Game.goto_scene("res://scenes/play.tscn")

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.004, 0.005, 0.006, 1.0))
	var w := size.x
	var h := size.y
	var center := Vector2(w * 0.5, h * 0.54)
	var r := clampf(minf(w, h) * 0.255, 110.0, 240.0)
	var verts: Array[Vector2] = []
	for i in 3:
		var a := -PI * 0.5 + float(i) * TAU / 3.0
		verts.append(center + Vector2(cos(a), sin(a)) * r)

	# 外圈微光
	var glow := 0.10 + 0.06 * sin(_pulse * 1.7)
	draw_circle(center, r * 1.18, Color(ACCENT, glow * 0.20))

	# 三顶点连成的等边三角形：这是「三角」的骨架。
	var tri := PackedVector2Array([verts[0], verts[1], verts[2], verts[0]])
	draw_polyline(tri, Color(CREAM, 0.22), 1.0, true)

	# 凯尔特三角：以每个顶点为圆心、边长为半径画 60° 弧，三条弧互相咬合。
	var side := verts[0].distance_to(verts[1])
	for i in 3:
		var v := verts[i]
		var a0 := (verts[(i + 1) % 3] - v).angle()
		var a1 := (verts[(i + 2) % 3] - v).angle()
		var delta := fposmod(a1 - a0 + PI, TAU) - PI
		draw_arc(v, side, a0, a0 + delta, 56, Color(CREAM, 0.82), 1.8, true)
		draw_arc(v, side, a0, a0 + delta, 56, Color(ACCENT, 0.18), 5.0, true)

	# 六节点：外顶点 + 每两个外顶点之间的内点。
	var pts: Array[Vector2] = []
	for i in 3:
		var a := -PI * 0.5 + float(i) * TAU / 3.0
		pts.append(center + Vector2(cos(a), sin(a)) * r)
		var mid_a := a + TAU / 6.0
		pts.append(center + Vector2(cos(mid_a), sin(mid_a)) * r * 0.46)
	var ring := PackedVector2Array()
	for p in pts:
		ring.append(p)
	ring.append(pts[0])
	draw_polyline(ring, Color(ACCENT, 0.30), 1.0, true)

	var bosses: Array = Game.star_bosses()
	for i in 6:
		var b: Dictionary = bosses[i]
		var p := pts[i]
		var cleared := Game.star_boss_cleared(str(b.get("id", "")))
		var col := GOLD if cleared else Color(ACCENT, 0.60)
		draw_circle(p, 10.0, Color(0.004, 0.005, 0.006, 1.0))
		draw_arc(p, 10.0, 0.0, TAU, 32, col, 2.0, true)
		if cleared:
			draw_circle(p, 3.5, col)
		# 名字放在节点外侧，避免压住三角线条。
		var dir := (p - center).normalized()
		var lp := p + dir * 28.0
		var txt := "%s · %s" % [str(b.get("chapter", "")), str(b.get("short", ""))]
		draw_string(_font, lp + Vector2(-58, 4), txt, HORIZONTAL_ALIGNMENT_CENTER, 116, 11,
			Color(col, 0.92))

	if Game.star_unlocked():
		var rp := r * 1.02
		var frac := clampf(_hold / HOLD_TIME, 0.0, 1.0)
		if frac > 0.0:
			draw_arc(center, rp, -PI * 0.5, -PI * 0.5 + TAU * frac, 72, GOLD, 4.0, true)
		else:
			draw_arc(center, rp, -PI * 0.5, -PI * 0.5 + TAU, 72, Color(GOLD, 0.22), 1.5, true)
		draw_string(_font, center + Vector2(-120, 4), "长按", HORIZONTAL_ALIGNMENT_CENTER, 240, 18, GOLD)
	else:
		draw_string(_font, center + Vector2(-150, 4), "LOCKED", HORIZONTAL_ALIGNMENT_CENTER, 300, 20, Color(ACCENT, 0.55))
