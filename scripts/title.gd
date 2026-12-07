extends Control

## 标题页：纯黑 + 一个标题 + 一句「点击进入」
## 点任意处 / 任意键 → 三角密铺的章节选择页（boot.tscn）

const STAR_IMAGE := "res://assets/star.png"

var hint: Label
var title_l: Label
var overlay: ColorRect
var _going := false
var t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 根节点不吃鼠标事件，否则点击会被 STOP 吞掉，进不到 _unhandled_input
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var black := ColorRect.new()
	black.color = Color(0.0, 0.0, 0.0, 1.0)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	UIKit.grid_bg(self, 120, 0.012)
	UIKit.frame_ticks(self, 26)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 16)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(col)

	var ic := TextureRect.new()
	ic.texture = load(STAR_IMAGE)
	ic.custom_minimum_size = Vector2(52, 52)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(ic)

	title_l = UIKit.label(col, "乌 羽 世 界", 82, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	title_l.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var rule := ColorRect.new()
	rule.color = Color(UIKit.ACCENT, 0.35)
	rule.custom_minimum_size = Vector2(420, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rule)

	UIKit.label(col, "4K 下落音游  ·  四轨判定", 17, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 54)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)

	hint = UIKit.label(col, "点击进入", 16, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 底部留白，不放任何小字，免得抢标题

	overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)

	# 呼吸：标题极轻的明暗，提示字整段闪动
	var tw := create_tween()
	tw.set_loops()
	tw.tween_property(title_l, "modulate:a", 0.86, 2.4).set_trans(Tween.TRANS_SINE)
	tw.tween_property(title_l, "modulate:a", 1.0, 2.4).set_trans(Tween.TRANS_SINE)

	var tw2 := create_tween()
	tw2.set_loops()
	tw2.tween_property(hint, "modulate:a", 0.30, 1.1).set_trans(Tween.TRANS_SINE)
	tw2.tween_property(hint, "modulate:a", 1.0, 1.1).set_trans(Tween.TRANS_SINE)

func _process(delta: float) -> void:
	t += delta

func _unhandled_input(event: InputEvent) -> void:
	if _going:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_go()
	elif event is InputEventKey and event.pressed and not event.is_echo():
		_go()
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_go()

func _go() -> void:
	if _going:
		return
	_going = true
	# 从标题进章节地图 = 全新进入，不沿用上次的位置
	Game.boot_restore = false
	var tw := create_tween()
	tw.tween_property(overlay, "color:a", 1.0, 0.26).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void: Game.goto_scene("res://scenes/boot.tscn"))
