extends Control
class_name FinaleOverlay

## 0.9.2 第三章终局：Boss 台词 + 假报错。
## 只负责画，不负责结算；OK 由 play.gd 接走并退出程序。

signal crash_ack

var _dialog: Control
var _crash: Control
var _dialog_queue: Array = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 90

func show_dialogue(lines: Array, hold := 8.0) -> void:
	_dialog_queue.append({"lines": lines, "hold": hold})
	_try_show_dialogue()

func _try_show_dialogue() -> void:
	if _dialog != null or _dialog_queue.is_empty():
		return
	var cue: Dictionary = _dialog_queue.pop_front()
	var lines: Array = cue["lines"]
	var hold := float(cue["hold"])
	_dialog = Control.new()
	_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dialog)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.10
	panel.anchor_right = 0.90
	panel.anchor_top = 0.62
	panel.anchor_bottom = 0.91
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _box(Color(0.01, 0.012, 0.016, 0.88), Color("#FF3040"), 1))
	_dialog.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 5)
	margin.add_child(box)
	for i in lines.size():
		var line := Label.new()
		line.text = str(lines[i])
		line.add_theme_font_size_override("font_size", 22 if i == 0 else 17)
		line.add_theme_color_override("font_color", Color("#FF3040") if i == 0 else Color("#E8E0C8"))
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(line)

	_dialog.modulate = Color(1, 1, 1, 0)
	var tw := create_tween()
	tw.tween_property(_dialog, "modulate:a", 1.0, 0.45)
	tw.tween_interval(hold)
	tw.tween_property(_dialog, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_dialog):
			_dialog.queue_free()
		_dialog = null
		_try_show_dialogue()
	)

func show_crash() -> void:
	if _crash != null:
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	_crash = Control.new()
	_crash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_crash.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_crash)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.72)
	_crash.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_crash.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(600, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _box(Color("#F0F0F0"), Color("#777777"), 1))
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)
	var icon := Label.new()
	icon.text = "×"
	icon.add_theme_font_size_override("font_size", 34)
	icon.add_theme_color_override("font_color", Color("#C00000"))
	head.add_child(icon)
	var is_android := OS.get_name() == "Android"
	var title := Label.new()
	title.text = "乌羽世界 - 应用无响应" if is_android else "乌羽世界.exe - 应用程序错误"
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color("#1A1A1A"))
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)

	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, 1)
	line.color = Color("#B8B8B8")
	box.add_child(line)

	var body := Label.new()
	body.text = "应用发生未知错误，已被系统终止。\n错误代码：0x00000000" if is_android else "0x00000000 指令引用的 0x00000000 内存。\n该内存不能为 read。"
	body.add_theme_font_size_override("font_size", 15)
	body.add_theme_color_override("font_color", Color("#202020"))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(body)

	var quote := Label.new()
	quote.text = "还真是渺小又勇敢，你知道自己在做什么。"
	quote.add_theme_font_size_override("font_size", 17)
	quote.add_theme_color_override("font_color", Color("#8B1018"))
	quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(quote)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(row)
	var ok := Button.new()
	ok.text = "确定"
	ok.custom_minimum_size = Vector2(96, 32)
	ok.add_theme_font_size_override("font_size", 15)
	ok.add_theme_color_override("font_color", Color("#1A1A1A"))
	ok.add_theme_color_override("font_hover_color", Color("#1A1A1A"))
	ok.add_theme_color_override("font_pressed_color", Color("#1A1A1A"))
	ok.add_theme_color_override("font_disabled_color", Color("#777777"))
	ok.add_theme_stylebox_override("normal", _box(Color("#E1E1E1"), Color("#707070"), 1))
	ok.add_theme_stylebox_override("hover", _box(Color("#EDEDED"), Color("#3A6FB0"), 1))
	ok.add_theme_stylebox_override("pressed", _box(Color("#D0D0D0"), Color("#3A6FB0"), 1))
	ok.pressed.connect(func() -> void:
		ok.disabled = true
		crash_ack.emit()
	)
	row.add_child(ok)

func _box(fill: Color, border: Color, width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb
