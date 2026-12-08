extends Control

## 0.9.2 隐藏彩蛋：THE STAR / 凯尔特三角。
## 画面只保留图案和六个状态节点，不显示标题、说明或操作提示。

const ACCENT := Color("#FF3040")
const GOLD := Color("#E8B34A")
const CREAM := Color("#E8E0C8")
const HOLD_TIME := 1.5
const ULTIMATE_DIR := "res://songs/_boss_star"
const SIGIL := "res://assets/hidden_triquetra.png"

## 三个外顶点 + 三个内交点，按顺时针顺序对应 STAR_BOSSES。
## 坐标取自中心线路径的真实自交点 / 尖点，除以原图 634x600。
const NODE_NORM := [
	Vector2(0.50000, 0.05943),  # 顶部外尖点
	Vector2(0.27476, 0.47165),  # 左内交点
	Vector2(0.72524, 0.47165),  # 右内交点
	Vector2(0.50000, 0.88397),  # 下方内交点
	Vector2(0.04953, 0.88388),  # 左下外尖点
	Vector2(0.95047, 0.88388),  # 右下外尖点
]

var _hold := 0.0
var _holding := false
var _entered := false
var _pulse := 0.0
var _tex: Texture2D
var _sigil_rect := Rect2()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_tex = load(SIGIL)
	gui_input.connect(_on_gui_input)
	set_process(true)

func _process(delta: float) -> void:
	_pulse += delta
	if _holding and not _entered and Game.star_unlocked():
		_hold += delta
		if _hold >= HOLD_TIME:
			_enter_ultimate()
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
		_holding = st.pressed
		_hold = 0.0
		accept_event()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Game.goto_scene("res://scenes/boot.tscn")
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not (event as InputEventKey).echo:
		var k := event as InputEventKey
		if k.keycode == KEY_ESCAPE:
			Game.goto_scene("res://scenes/boot.tscn")
			get_viewport().set_input_as_handled()

func _enter_ultimate() -> void:
	if _entered:
		return
	_entered = true
	_holding = false
	var hidden := Game.load_dir_song(ULTIMATE_DIR)
	if hidden.is_empty():
		_entered = false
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
	if _tex == null:
		return
	var center := Vector2(size.x * 0.5, size.y * 0.48)
	var box := clampf(minf(size.x * 0.74, size.y * 0.70), 180.0, 760.0)
	var sigil_size := Vector2(box, box * 600.0 / 634.0)
	_sigil_rect = Rect2(center - sigil_size * 0.5, sigil_size)
	# 纹理是透明底白线稿，直接用奶油色调制；外圈已经在上游素材里去掉。
	draw_texture_rect(_tex, _sigil_rect, false, Color(CREAM, 0.94))

	for i in NODE_NORM.size():
		var p := _node_pos(i)
		var boss: Dictionary = Game.star_bosses()[i]
		var cleared := Game.star_boss_cleared(str(boss.get("id", "")))
		var col := GOLD if cleared else Color(ACCENT, 0.62)
		draw_circle(p, 9.0, Color(0.004, 0.005, 0.006, 1.0))
		draw_arc(p, 9.0, 0.0, TAU, 28, col, 1.8, true)
		if cleared:
			draw_circle(p, 3.2, col)

	if Game.star_unlocked() and _holding and not _entered:
		var rp := box * 0.56
		var frac := clampf(_hold / HOLD_TIME, 0.0, 1.0)
		draw_arc(center, rp, -PI * 0.5, -PI * 0.5 + TAU * frac, 72, GOLD, 3.0, true)

func _node_pos(index: int) -> Vector2:
	var n: Vector2 = NODE_NORM[index]
	return _sigil_rect.position + Vector2(n.x * _sigil_rect.size.x, n.y * _sigil_rect.size.y)
