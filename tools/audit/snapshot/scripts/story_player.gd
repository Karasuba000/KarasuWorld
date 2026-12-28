class_name StoryPlayer
extends Control

## 剧情播放底层：读取 StoryScript（txt），负责逐句展示、逐字显示、点击/空格继续、
## 跳过间隙、停顿以及扩展指令分发。UI 只是一个最简可用的对话框底板，后续剧情场景可直接复用。

signal story_started(path: String)
signal line_shown(entry: Dictionary)
signal line_revealed(entry: Dictionary)
signal command_fired(name: String, args: Array)
signal choice_made(text: String, target: String)
signal exit_requested()
signal story_finished()

enum State { IDLE, TYPING, WAITING, PAUSED, FINISHED, CHOOSING, TRANSITION }

const DEFAULT_SKIP_GAP := 0.5
const DEFAULT_TYPE_SPEED := 36.0
## 场景切换的黑屏转场：淡出 → 黑场停留 → 淡入
const BG_FADE_OUT := 0.16
const BG_HOLD_BLACK := 0.12
const BG_FADE_IN := 0.32

@export_file("*.txt") var story_file := ""
@export var auto_start := true
## 头部参数没有写跳过间隙时使用
@export var fallback_skip_gap := DEFAULT_SKIP_GAP

var story: StoryScript
var entries: Array = []
var cursor := 0
var state: int = State.IDLE
var skip_gap := DEFAULT_SKIP_GAP
var default_skip_gap := DEFAULT_SKIP_GAP
var type_speed := DEFAULT_TYPE_SPEED
var default_text_color: Color = StoryScript.DEFAULT_TEXT
## 自定义指令处理器：指令名 -> Callable(args: Array)；未注册的指令只发 command_fired 信号
var custom_handlers: Dictionary = {}

var _lock_t := 0.0
var _pause_t := 0.0
var _typing_pos := 0.0
var _typing_len := 0
var _current_entry: Dictionary = {}
var _paused := false
var _transitioning := false
var _tr_stage := 0
var _tr_t := 0.0
var _tr_pending_args: Array = []
var _bg_spec := ""

var _bg_rect: ColorRect
var _bg_tex: TextureRect
var _title_label: Label
var _location_label: Label
var _pause_btn: Button
var _panel: PanelContainer
var _name_label: Label
var _speaker_title_label: Label
var _text_label: RichTextLabel
var _hint_label: Label
var _choice_panel: PanelContainer
var _choice_box: VBoxContainer
var _fade_rect: ColorRect
var _pause_overlay: Control
var labels: Dictionary = {}
var current_choices: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	if auto_start and story_file != "":
		load_file(story_file)
		start()


func _build_ui() -> void:
	_bg_rect = ColorRect.new()
	_bg_rect.color = UIKit.BG
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)

	_bg_tex = TextureRect.new()
	_bg_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_tex.visible = false
	add_child(_bg_tex)

	UIKit.paper_bg(self, 0.02)

	_title_label = Label.new()
	_title_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_title_label.offset_left = 64
	_title_label.offset_top = 28
	_title_label.offset_right = 760
	_title_label.offset_bottom = 52
	_title_label.add_theme_font_size_override("font_size", 12)
	_title_label.add_theme_color_override("font_color", Color(UIKit.DIM, 0.80))
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title_label)

	_location_label = Label.new()
	_location_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_location_label.offset_left = 64
	_location_label.offset_top = 54
	_location_label.offset_right = 760
	_location_label.offset_bottom = 78
	_location_label.add_theme_font_size_override("font_size", 13)
	_location_label.add_theme_color_override("font_color", Color(UIKit.ACCENT, 0.90))
	_location_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_location_label.visible = false
	add_child(_location_label)

	_pause_btn = UIKit.button(self, "暂停", Vector2(84, 34), 13)
	_pause_btn.anchor_left = 1.0
	_pause_btn.anchor_right = 1.0
	_pause_btn.anchor_top = 0.0
	_pause_btn.anchor_bottom = 0.0
	_pause_btn.offset_left = -124
	_pause_btn.offset_right = -36
	_pause_btn.offset_top = 28
	_pause_btn.offset_bottom = 62
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_pause_btn.pressed.connect(_set_paused.bind(true))

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.anchor_left = 0.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 72
	_panel.offset_right = -72
	_panel.offset_top = -224
	_panel.offset_bottom = -44
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.045, 0.062, 0.94)
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_top = 1
	sb.border_width_bottom = 0
	sb.border_color = Color(UIKit.ACCENT, 0.60)
	sb.content_margin_left = 32.0
	sb.content_margin_right = 32.0
	sb.content_margin_top = 18.0
	sb.content_margin_bottom = 16.0
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(head)

	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", 22)
	_name_label.add_theme_color_override("font_color", UIKit.ACCENT)
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_name_label)

	_speaker_title_label = Label.new()
	_speaker_title_label.add_theme_font_size_override("font_size", 13)
	_speaker_title_label.add_theme_color_override("font_color", UIKit.DIM)
	_speaker_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_speaker_title_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(spacer)

	_hint_label = Label.new()
	_hint_label.text = "点击 / 空格继续"
	_hint_label.add_theme_font_size_override("font_size", 12)
	_hint_label.add_theme_color_override("font_color", Color(UIKit.DIM, 0.80))
	_hint_label.visible = false
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_hint_label)

	var rule := ColorRect.new()
	rule.color = Color(UIKit.LINE, 0.85)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(rule)

	_text_label = RichTextLabel.new()
	_text_label.bbcode_enabled = true
	_text_label.scroll_active = false
	_text_label.fit_content = false
	_text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.focus_mode = Control.FOCUS_NONE
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_label.add_theme_font_size_override("normal_font_size", 22)
	_text_label.add_theme_font_size_override("bold_font_size", 22)
	_text_label.add_theme_constant_override("line_separation", 8)
	_text_label.add_theme_color_override("default_color", default_text_color)
	vb.add_child(_text_label)

	# 分支选项板：悬浮在对话框上方，不遮住台词
	_choice_panel = PanelContainer.new()
	_choice_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_choice_panel.anchor_left = 0.18
	_choice_panel.anchor_right = 0.82
	_choice_panel.anchor_top = 0.30
	_choice_panel.anchor_bottom = 0.58
	_choice_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.020, 0.028, 0.042, 0.94)
	csb.border_width_left = 1
	csb.border_width_right = 1
	csb.border_width_top = 1
	csb.border_width_bottom = 1
	csb.border_color = Color(UIKit.ACCENT, 0.55)
	csb.content_margin_left = 18.0
	csb.content_margin_right = 18.0
	csb.content_margin_top = 16.0
	csb.content_margin_bottom = 16.0
	_choice_panel.add_theme_stylebox_override("panel", csb)
	_choice_panel.visible = false
	add_child(_choice_panel)

	_choice_box = VBoxContainer.new()
	_choice_box.add_theme_constant_override("separation", 10)
	_choice_box.mouse_filter = Control.MOUSE_FILTER_PASS
	_choice_panel.add_child(_choice_box)

	# 黑屏转场遮罩：压在场景与对话框之上、暂停菜单之下
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.visible = false
	_fade_rect.z_index = 90
	add_child(_fade_rect)

	# 暂停遮罩：覆盖选项板与对话框，暂停期间冻结逐字与自动推进计时
	_pause_overlay = Control.new()
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_overlay.visible = false
	_pause_overlay.z_index = 100
	add_child(_pause_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.74)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(center)

	var pause_panel := UIKit.panel(center, Color(0.030, 0.040, 0.056, 0.98))
	pause_panel.custom_minimum_size = Vector2(420, 0)
	pause_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var pvb := VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 12)
	pvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_panel.add_child(pvb)

	var cap := UIKit.tag(pvb, "STORY // PAUSED")
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ptitle := UIKit.label(pvb, "剧情暂停", 26, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	ptitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pnote := UIKit.label(pvb, "当前进度已保留。", 14, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	pnote.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var prule := UIKit.hairline(pvb, UIKit.LINE, true)
	prule.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var resume_btn := UIKit.primary_button(pvb, "继续阅读", Vector2(320, 46), 17)
	resume_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume_btn.focus_mode = Control.FOCUS_NONE
	resume_btn.pressed.connect(_set_paused.bind(false))
	var restart_btn := UIKit.button(pvb, "从头开始", Vector2(320, 42), 15)
	restart_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart_btn.focus_mode = Control.FOCUS_NONE
	restart_btn.pressed.connect(_restart_from_pause)
	var exit_btn := UIKit.button(pvb, "返回章节", Vector2(320, 42), 15)
	exit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exit_btn.focus_mode = Control.FOCUS_NONE
	exit_btn.pressed.connect(_exit_from_pause)
	var ptip := UIKit.label(pvb, "ESC 暂停 / 继续", 12, Color(UIKit.DIM, 0.80), HORIZONTAL_ALIGNMENT_CENTER)
	ptip.mouse_filter = Control.MOUSE_FILTER_IGNORE


# ---------------- 公开 API ----------------

func load_file(path: String) -> bool:
	story = StoryScript.load_file(path)
	_after_load()
	return story != null and not story.has_errors()


func load_text(text: String, path: String = "") -> bool:
	story = StoryScript.parse_text(text, path)
	_after_load()
	return story != null and not story.has_errors()


func register_command(name: String, handler: Callable) -> void:
	custom_handlers[name] = handler


func start() -> void:
	if story == null:
		return
	_reset_bg_transition()
	_apply_header()
	_update_title_label()
	_clear_display()
	cursor = 0
	_lock_t = 0.0
	_pause_t = 0.0
	state = State.IDLE
	_set_paused(false)
	story_started.emit(story.source_path)
	if entries.is_empty():
		_finish()
		return
	_step()


func stop() -> void:
	_set_paused(false)
	_reset_bg_transition()
	state = State.IDLE
	_lock_t = 0.0
	_pause_t = 0.0
	_update_hint()


func is_finished() -> bool:
	return state == State.FINISHED


func is_waiting_input() -> bool:
	return state == State.WAITING


func is_paused() -> bool:
	return state == State.PAUSED


func is_menu_paused() -> bool:
	return _paused


func set_paused(paused: bool) -> void:
	_set_paused(paused)


func _set_paused(paused: bool) -> void:
	if paused and (state == State.FINISHED or state == State.IDLE):
		return
	_paused = paused
	if _pause_overlay != null:
		_pause_overlay.visible = paused
	if _pause_btn != null:
		_pause_btn.visible = not paused and state != State.FINISHED and state != State.IDLE
	_update_hint()


func _toggle_pause() -> void:
	_set_paused(not _paused)


func _restart_from_pause() -> void:
	_set_paused(false)
	start()


func _exit_from_pause() -> void:
	_set_paused(false)
	exit_requested.emit()
	if exit_requested.get_connections().is_empty():
		var g := get_node_or_null("/root/Game")
		if g != null and g.has_method("goto_scene"):
			g.call("goto_scene", "res://scenes/title.tscn")


func get_errors() -> Array:
	return story.errors if story != null else []


## 外部调试/测试用：直接推进（仍遵守跳过间隙与停顿规则）
func try_advance() -> bool:
	if _paused:
		return false
	if state == State.TYPING:
		if _lock_t > 0.0:
			return false
		_complete_typing(true)
		return true
	if state == State.WAITING:
		if _lock_t > 0.0:
			return false
		_step()
		return true
	return false


# ---------------- 播放流程 ----------------

func _after_load() -> void:
	entries = story.entries.duplicate(true) if story != null else []
	labels.clear()
	for i in entries.size():
		var e: Dictionary = entries[i]
		if str(e.get("canonical", "")) == "label":
			var a: Array = e.get("args", [])
			if not a.is_empty():
				labels[str(a[0]).strip_edges()] = i
	cursor = 0
	state = State.IDLE
	_current_entry = {}
	_lock_t = 0.0
	_pause_t = 0.0
	_set_paused(false)
	_reset_bg_transition()
	state = State.IDLE
	_apply_header()
	_update_title_label()
	_clear_display()


func _apply_header() -> void:
	default_skip_gap = fallback_skip_gap
	type_speed = DEFAULT_TYPE_SPEED
	default_text_color = StoryScript.DEFAULT_TEXT
	if story == null:
		skip_gap = default_skip_gap
		return
	var raw_gap := story.get_meta_value(["跳过间隙", "skip_gap", "skipgap"], "")
	if raw_gap.is_valid_float():
		default_skip_gap = clampf(raw_gap.to_float(), 0.0, 30.0)
	skip_gap = default_skip_gap
	var raw_speed := story.get_meta_value(["文字速度", "text_speed", "type_speed", "字速"], "")
	if raw_speed.is_valid_float():
		type_speed = clampf(raw_speed.to_float(), 0.0, 500.0)
	var raw_color := story.get_meta_value(["默认颜色", "default_color", "text_color"], "")
	if raw_color != "":
		var c: Variant = StoryScript.parse_color(raw_color)
		if c is Color:
			default_text_color = c
	if _text_label != null:
		_text_label.add_theme_color_override("default_color", default_text_color)
	var raw_bg := story.get_meta_value(["背景", "bg"], "")
	if raw_bg != "":
		_apply_bg([raw_bg], false)
	var raw_loc := story.get_meta_value(["地点", "location"], "")
	if raw_loc != "":
		_set_location(raw_loc)
	elif _location_label != null:
		_location_label.visible = false


func _update_title_label() -> void:
	if _title_label == null:
		return
	if story == null:
		_title_label.text = ""
		_title_label.visible = false
		return
	var title := story.get_meta_value(["标题", "title"], "")
	var sid := story.get_meta_value(["编号", "id", "code"], "")
	var parts: Array = []
	if title != "":
		parts.append(title)
	if sid != "":
		parts.append(sid)
	_title_label.text = "  //  ".join(parts)
	_title_label.visible = not parts.is_empty()


func _clear_display() -> void:
	if _name_label != null:
		_name_label.text = ""
		_name_label.visible = false
	if _speaker_title_label != null:
		_speaker_title_label.text = ""
		_speaker_title_label.visible = false
	if _text_label != null:
		_text_label.text = ""
		_text_label.visible_characters = 0
	if _hint_label != null:
		_hint_label.visible = false
	_hide_choices()


func _process(delta: float) -> void:
	if _paused:
		return
	if state == State.IDLE or state == State.FINISHED or state == State.CHOOSING:
		return
	if state == State.TRANSITION:
		_advance_bg_transition(delta)
		return
	if _lock_t > 0.0:
		_lock_t = maxf(0.0, _lock_t - delta)
	if state == State.PAUSED:
		_pause_t -= delta
		if _pause_t <= 0.0:
			_pause_t = 0.0
			state = State.IDLE
			_step()
		_update_hint()
		return
	if state == State.TYPING:
		_typing_pos += delta * type_speed
		if _typing_pos >= float(_typing_len):
			_complete_typing(false)
		elif _text_label != null:
			_text_label.visible_characters = int(_typing_pos)
	_update_hint()


func _step() -> void:
	while cursor < entries.size():
		var e: Dictionary = entries[cursor]
		cursor += 1
		var etype := str(e.get("type", ""))
		if etype == "line":
			_show_line(e)
			return
		if etype == "choice":
			var opts: Array = [e]
			while cursor < entries.size() and str(entries[cursor].get("type", "")) == "choice":
				opts.append(entries[cursor])
				cursor += 1
			_show_choices(opts)
			return
		var canonical := str(e.get("canonical", e.get("name", "")))
		var raw_name := str(e.get("name", canonical))
		var args: Array = e.get("args", [])
		match canonical:
			"skip_gap":
				if not args.is_empty() and str(args[0]) != "" and str(args[0]).is_valid_float():
					skip_gap = clampf(str(args[0]).to_float(), 0.0, 30.0)
				else:
					skip_gap = default_skip_gap
			"pause":
				var sec := 0.0
				if not args.is_empty() and str(args[0]).is_valid_float():
					sec = maxf(0.0, str(args[0]).to_float())
				if sec > 0.0:
					_pause_t = sec
					state = State.PAUSED
					_update_hint()
					return
			"end":
				_finish()
				return
			"label":
				pass
			"jump":
				if not args.is_empty():
					var target := str(args[0]).strip_edges()
					if labels.has(target):
						cursor = int(labels[target]) + 1
					else:
						push_warning("StoryPlayer: 跳转目标不存在: " + target)
			"location":
				_set_location(str(args[0]) if not args.is_empty() else "")
				_dispatch_command(raw_name, args)
			"bg":
				var trans := _apply_bg(args)
				_dispatch_command(raw_name, args)
				if trans:
					return
			_:
				_dispatch_command(raw_name, args)
	_finish()


func _set_location(text: String) -> void:
	if _location_label == null:
		return
	var t := text.strip_edges()
	_location_label.text = ("// " + t) if t != "" else ""
	_location_label.visible = t != ""


func _show_choices(opts: Array) -> void:
	if _choice_panel == null or _choice_box == null:
		_finish()
		return
	_hide_choices()
	state = State.CHOOSING
	_lock_t = 0.0
	_update_hint()
	current_choices = opts.duplicate(true)
	for raw in opts:
		if not (raw is Dictionary):
			continue
		var e: Dictionary = raw
		var txt := str(e.get("text", "")).strip_edges()
		var target := str(e.get("target", "")).strip_edges()
		var btn := UIKit.button(_choice_box, txt, Vector2(0, 44), 18)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_choice_pressed.bind(txt, target))
	_choice_panel.visible = true


func _on_choice_pressed(text: String, target: String) -> void:
	if state != State.CHOOSING:
		return
	_hide_choices()
	choice_made.emit(text, target)
	if labels.has(target):
		cursor = int(labels[target]) + 1
	else:
		push_warning("StoryPlayer: 选项目标不存在: " + target)
	state = State.IDLE
	_step()


func _hide_choices() -> void:
	current_choices.clear()
	if _choice_box != null:
		for c in _choice_box.get_children():
			_choice_box.remove_child(c)
			c.queue_free()
	if _choice_panel != null:
		_choice_panel.visible = false


func _show_line(entry: Dictionary) -> void:
	_current_entry = entry
	_lock_t = skip_gap
	if _name_label != null:
		_name_label.text = str(entry.get("name", ""))
		_name_label.visible = _name_label.text != ""
	if _speaker_title_label != null:
		_speaker_title_label.text = str(entry.get("title", ""))
		_speaker_title_label.visible = _speaker_title_label.text != ""
	if _text_label != null:
		var base := _line_base_color(entry)
		_text_label.add_theme_color_override("default_color", base)
		_text_label.text = _build_bbcode(entry)
		_text_label.visible_characters = 0
		_typing_len = _text_label.get_total_character_count()
	else:
		_typing_len = str(entry.get("text", "")).length()
	_typing_pos = 0.0
	line_shown.emit(entry)
	if type_speed <= 0.0 or _typing_len <= 0:
		_complete_typing(false)
	else:
		state = State.TYPING
	_update_hint()


func _complete_typing(via_input: bool) -> void:
	if _text_label != null:
		_text_label.visible_characters = -1
	_typing_pos = float(_typing_len)
	state = State.WAITING
	if via_input:
		# 手动点掉逐字效果后也重新计入跳过间隙，防止连点直接跳下一句
		_lock_t = skip_gap
	line_revealed.emit(_current_entry)
	_update_hint()


func _finish() -> void:
	_set_paused(false)
	_reset_bg_transition()
	_hide_choices()
	state = State.FINISHED
	_update_hint()
	story_finished.emit()


func _update_hint() -> void:
	if _hint_label != null:
		_hint_label.visible = not _paused and state == State.WAITING and _lock_t <= 0.0
	if _pause_btn != null:
		_pause_btn.visible = not _paused and state != State.FINISHED and state != State.IDLE


func _dispatch_command(name: String, args: Array) -> void:
	if custom_handlers.has(name):
		var cb: Variant = custom_handlers[name]
		if cb is Callable and (cb as Callable).is_valid():
			(cb as Callable).call(args)
	command_fired.emit(name, args)


## 应用 <背景>。已有背景且换成另一张时，走黑屏转场；返回是否已启动转场。
func _apply_bg(args: Array, allow_transition: bool = true) -> bool:
	if args.is_empty() or _bg_rect == null:
		return false
	var spec := str(args[0]).strip_edges()
	if spec == "":
		return false
	var col: Variant = StoryScript.parse_color(spec)
	var valid_texture := false
	if not (col is Color) and ResourceLoader.exists(spec):
		var res: Resource = load(spec)
		valid_texture = res is Texture2D
	if not (col is Color) and not valid_texture:
		return false
	if allow_transition and not _transitioning and _bg_spec != "" and spec != _bg_spec:
		_transitioning = true
		_tr_stage = 0
		_tr_t = 0.0
		_tr_pending_args = args.duplicate()
		state = State.TRANSITION
		if _fade_rect != null:
			_fade_rect.color = Color(0, 0, 0, 0)
			_fade_rect.visible = true
		_update_hint()
		return true
	_apply_bg_immediate(args)
	return false


func _apply_bg_immediate(args: Array) -> void:
	if args.is_empty() or _bg_rect == null:
		return
	var spec := str(args[0]).strip_edges()
	if spec == "":
		return
	var col: Variant = StoryScript.parse_color(spec)
	if col is Color:
		_bg_rect.color = col
		if _bg_tex != null:
			_bg_tex.visible = false
		_bg_spec = spec
		return
	if ResourceLoader.exists(spec):
		var res: Resource = load(spec)
		if res is Texture2D and _bg_tex != null:
			_bg_tex.texture = res as Texture2D
			_bg_tex.visible = true
			_bg_rect.color = Color(0, 0, 0, 1)
			_bg_spec = spec


func _advance_bg_transition(delta: float) -> void:
	if not _transitioning or _fade_rect == null:
		_finish_bg_transition()
		return
	_tr_t += delta
	while true:
		if _tr_stage == 0:
			var a := clampf(_tr_t / BG_FADE_OUT, 0.0, 1.0)
			_fade_rect.color = Color(0, 0, 0, a)
			if _tr_t < BG_FADE_OUT:
				break
			_tr_t -= BG_FADE_OUT
			# 全黑时才换背景，避免新旧画面硬切
			_apply_bg_immediate(_tr_pending_args)
			_tr_stage = 1
			continue
		if _tr_stage == 1:
			_fade_rect.color = Color(0, 0, 0, 1)
			if _tr_t < BG_HOLD_BLACK:
				break
			_tr_t -= BG_HOLD_BLACK
			_tr_stage = 2
			continue
		var a2 := 1.0 - clampf(_tr_t / BG_FADE_IN, 0.0, 1.0)
		_fade_rect.color = Color(0, 0, 0, a2)
		if _tr_t < BG_FADE_IN:
			break
		_finish_bg_transition()
		break
	_update_hint()


func _finish_bg_transition() -> void:
	_transitioning = false
	_tr_stage = 0
	_tr_t = 0.0
	_tr_pending_args = []
	if _fade_rect != null:
		_fade_rect.color = Color(0, 0, 0, 0)
		_fade_rect.visible = false
	state = State.IDLE
	_update_hint()
	_step()


func _reset_bg_transition() -> void:
	_transitioning = false
	_tr_stage = 0
	_tr_t = 0.0
	_tr_pending_args = []
	if _fade_rect != null:
		_fade_rect.color = Color(0, 0, 0, 0)
		_fade_rect.visible = false


func _line_base_color(entry: Dictionary) -> Color:
	if entry.has("color") and entry["color"] is Color:
		return entry["color"] as Color
	return default_text_color


## 根据台词行条目生成带单字颜色的 BBCode
func _build_bbcode(entry: Dictionary) -> String:
	var text := str(entry.get("text", ""))
	var base := _line_base_color(entry)
	var n := text.length()
	var colors: Array = []
	for i in n:
		colors.append(base)
	var rules: Array = entry.get("char_colors", [])
	for rule in rules:
		if not (rule is Dictionary):
			continue
		var d: Dictionary = rule
		var col: Color = d.get("color", base)
		if str(d.get("token", "")) == "default":
			col = default_text_color
		var kind := str(d.get("kind", ""))
		match kind:
			"index":
				var idx := int(d.get("index", -1))
				if idx >= 0 and idx < n:
					colors[idx] = col
			"range":
				var a := clampi(int(d.get("start", 0)), 0, n)
				var b := clampi(int(d.get("end", -1)), -1, n - 1)
				for i in range(a, b + 1):
					colors[i] = col
			"text":
				var needle := str(d.get("text", ""))
				if needle == "":
					continue
				var from := 0
				while from <= n - needle.length():
					var pos := text.find(needle, from)
					if pos < 0:
						break
					for i in range(pos, pos + needle.length()):
						colors[i] = col
					from = pos + maxi(1, needle.length())
	var out := ""
	var i := 0
	while i < n:
		var col: Color = colors[i]
		var j := i + 1
		while j < n and colors[j] == col:
			j += 1
		var seg := _escape_bbcode(text.substr(i, j - i))
		if col == base:
			out += seg
		else:
			out += "[color=#%s]%s[/color]" % [col.to_html(true), seg]
		i = j
	return out


func _escape_bbcode(text: String) -> String:
	return text.replace("[", "[lb]")


# ---------------- 输入 ----------------

func _gui_input(event: InputEvent) -> void:
	if _paused:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			try_advance()
			accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			try_advance()
			accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not (event as InputEventKey).echo:
		var k := event as InputEventKey
		if k.keycode == KEY_ESCAPE:
			if _paused or (state != State.FINISHED and state != State.IDLE):
				_toggle_pause()
				get_viewport().set_input_as_handled()
			return
	if _paused or player_locked():
		return
	if event is InputEventKey and event.pressed and not (event as InputEventKey).echo:
		var k2 := event as InputEventKey
		if k2.keycode == KEY_SPACE or k2.keycode == KEY_ENTER or k2.keycode == KEY_KP_ENTER or event.is_action_pressed("ui_accept"):
			if try_advance():
				get_viewport().set_input_as_handled()


## 外部可查询的“当前是否还允许输入推进”
func player_locked() -> bool:
	if _paused:
		return true
	return (state != State.TYPING and state != State.WAITING) or _lock_t > 0.0