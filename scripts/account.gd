extends Control

## 账号：名字（最多 32 字符）+ 本地上传头像；数据独立于 save.json，删档不会丢账号。

const PANEL_SIZE := Vector2(980, 620)

var name_edit: LineEdit
var char_label: Label
var bio_edit: TextEdit
var bio_char_label: Label
var avatar_tex: TextureRect
var avatar_initial: Label
var avatar_button: Button
var id_label: Label
var toast: Label
var file_dialog: FileDialog
var _toast_tween: Tween

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.bg_rect(self)
	UIKit.grid_bg(self, 96, 0.025)
	UIKit.frame_ticks(self, 26)
	_build()
	_refresh_avatar()
	_refresh_counter()
	_refresh_bio_counter()

func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = PANEL_SIZE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.045, 0.05, 0.96)
	sb.border_color = Color(UIKit.LINE, 0.95)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var v := UIKit.vbox(panel, 14)
	var top := UIKit.hbox(v, 12)
	var back := UIKit.icon_button(top, "arrow-left", "返回选曲", 44.0, 25.0)
	back.pressed.connect(_back)
	UIKit.label(top, "账号", 28, UIKit.TEXT)
	UIKit.label(top, "PLAYER PROFILE", 11, UIKit.DIM)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	id_label = UIKit.label(top, "ID · " + Game.account_id(), 12, UIKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT)

	UIKit.hairline(v)

	var body := UIKit.hbox(v, 30)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var left := UIKit.vbox(body, 10)
	left.custom_minimum_size = Vector2(250, 0)
	left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	var avatar_frame := PanelContainer.new()
	avatar_frame.custom_minimum_size = Vector2(220, 220)
	var av_sb := StyleBoxFlat.new()
	av_sb.bg_color = Color(0.015, 0.022, 0.026)
	av_sb.border_color = Color(UIKit.LINE, 0.95)
	av_sb.set_border_width_all(1)
	av_sb.set_content_margin_all(0)
	avatar_frame.add_theme_stylebox_override("panel", av_sb)
	left.add_child(avatar_frame)

	avatar_tex = TextureRect.new()
	avatar_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	avatar_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	avatar_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar_frame.add_child(avatar_tex)

	avatar_initial = UIKit.label(avatar_frame, "旅", 54, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	avatar_initial.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	avatar_initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar_initial.mouse_filter = Control.MOUSE_FILTER_IGNORE

	avatar_button = Button.new()
	avatar_button.text = ""
	avatar_button.focus_mode = Control.FOCUS_NONE
	avatar_button.tooltip_text = "选择图片作为头像"
	avatar_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	avatar_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var av_btn_sb := StyleBoxFlat.new()
	av_btn_sb.bg_color = Color(0, 0, 0, 0)
	av_btn_sb.border_color = Color(0, 0, 0, 0)
	avatar_button.add_theme_stylebox_override("normal", av_btn_sb)
	avatar_button.add_theme_stylebox_override("hover", av_btn_sb)
	avatar_button.add_theme_stylebox_override("pressed", av_btn_sb)
	avatar_button.pressed.connect(func() -> void: file_dialog.popup_centered_ratio(0.6))
	avatar_frame.add_child(avatar_button)

	var upload := UIKit.button(left, "上传头像", Vector2(220, 44), 15)
	upload.pressed.connect(func() -> void: file_dialog.popup_centered_ratio(0.6))
	UIKit.label(left, "建议使用正方形图片，系统将自动裁切并保存至本机。", 11, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)

	var right := UIKit.vbox(body, 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL

	UIKit.label(right, "名称", 13, UIKit.DIM)
	var edit_row := UIKit.hbox(right, 10)
	name_edit = LineEdit.new()
	name_edit.text = Game.account_name()
	name_edit.max_length = 32
	name_edit.placeholder_text = "输入名称"
	name_edit.custom_minimum_size = Vector2(0, 48)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.add_theme_font_size_override("font_size", 20)
	var edit_sb := StyleBoxFlat.new()
	edit_sb.bg_color = Color(0.012, 0.018, 0.021)
	edit_sb.border_color = Color(UIKit.LINE, 0.95)
	edit_sb.set_border_width_all(1)
	edit_sb.content_margin_left = 12
	edit_sb.content_margin_right = 12
	edit_sb.content_margin_top = 8
	edit_sb.content_margin_bottom = 8
	name_edit.add_theme_stylebox_override("normal", edit_sb)
	name_edit.add_theme_stylebox_override("focus", edit_sb)
	name_edit.add_theme_color_override("font_color", UIKit.TEXT)
	name_edit.add_theme_color_override("font_placeholder_color", Color(UIKit.DIM, 0.65))
	name_edit.add_theme_color_override("caret_color", UIKit.ACCENT)
	edit_row.add_child(name_edit)
	char_label = UIKit.label(edit_row, "0 / 32", 12, UIKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	char_label.custom_minimum_size = Vector2(58, 0)
	name_edit.text_changed.connect(func(_t: String) -> void: _refresh_counter())
	name_edit.text_submitted.connect(func(_t: String) -> void: _save())

	# 简介：最多 80 字，随账号一起存进 account.json
	var bio_head := UIKit.hbox(right, 10)
	UIKit.label(bio_head, "简介", 13, UIKit.DIM)
	var bio_sp := Control.new()
	bio_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bio_head.add_child(bio_sp)
	bio_char_label = UIKit.label(bio_head, "0 / 80", 12, UIKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	bio_char_label.custom_minimum_size = Vector2(58, 0)

	bio_edit = TextEdit.new()
	bio_edit.text = Game.account_bio()
	bio_edit.placeholder_text = "填写简介（最多 80 字）"
	bio_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	bio_edit.custom_minimum_size = Vector2(0, 92)
	bio_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bio_edit.add_theme_font_size_override("font_size", 15)
	var bio_sb := StyleBoxFlat.new()
	bio_sb.bg_color = Color(0.012, 0.018, 0.021)
	bio_sb.border_color = Color(UIKit.LINE, 0.95)
	bio_sb.set_border_width_all(1)
	bio_sb.content_margin_left = 12
	bio_sb.content_margin_right = 12
	bio_sb.content_margin_top = 8
	bio_sb.content_margin_bottom = 8
	bio_edit.add_theme_stylebox_override("normal", bio_sb)
	bio_edit.add_theme_stylebox_override("focus", bio_sb)
	bio_edit.add_theme_color_override("font_color", UIKit.TEXT)
	bio_edit.add_theme_color_override("font_placeholder_color", Color(UIKit.DIM, 0.65))
	bio_edit.add_theme_color_override("caret_color", UIKit.ACCENT)
	bio_edit.text_changed.connect(_on_bio_changed)
	right.add_child(bio_edit)
	UIKit.label(right, "简介仅保存在本机账号文件中，不会联网同步。", 11, Color(UIKit.DIM, 0.9))

	UIKit.label(right, "玩家 ID 在首次启动时生成，并与名称一同显示在结算时间轴上方。", 12, Color(UIKit.DIM, 0.9))
	UIKit.hairline(right)
	UIKit.label(right, "账号仅保存在本机 user://account.json，清空存档或更换游戏版本不会影响该文件。", 12, UIKit.DIM)
	if not Game.account_sync.is_empty():
		UIKit.label(right, "账号同步：" + str(Game.account_sync.get("notice", "")), 12, UIKit.ACCENT)
	UIKit.label(right, "名称上限为 32 个字符；头像将裁切为正方形并保存至 user://account/avatar.png。", 12, UIKit.DIM)

	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(bottom_spacer)

	var buttons := UIKit.hbox(right, 10)
	var save := UIKit.primary_button(buttons, "保存账号", Vector2(190, 48), 17)
	save.pressed.connect(_save)
	var back2 := UIKit.button(buttons, "返回选曲", Vector2(150, 48), 15)
	back2.pressed.connect(_back)

	toast = UIKit.label(v, "", 13, UIKit.ACCENT)
	toast.visible = false

	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.add_filter("*.png,*.jpg,*.jpeg,*.webp", "图片")
	file_dialog.title = "选择头像图片"
	file_dialog.size = Vector2i(760, 520)
	file_dialog.file_selected.connect(_on_avatar_selected)
	add_child(file_dialog)

func _refresh_counter() -> void:
	if char_label != null and name_edit != null:
		char_label.text = str(name_edit.text.length()) + " / 32"

func _refresh_bio_counter() -> void:
	if bio_char_label != null and bio_edit != null:
		bio_char_label.text = str(bio_edit.text.length()) + " / 80"

func _on_bio_changed() -> void:
	if bio_edit != null and bio_edit.text.length() > 80:
		bio_edit.text = bio_edit.text.left(80)
	_refresh_bio_counter()
	# 简介彩蛋：输入包含 kskbl 即触发（unlock 自身去重）
	if bio_edit != null:
		Ach.check_bio(bio_edit.text)

func _refresh_avatar() -> void:
	if avatar_tex == null:
		return
	var tex: Texture2D = Game.account_avatar_texture()
	if tex != null:
		avatar_tex.texture = tex
		avatar_tex.visible = true
		avatar_initial.visible = false
	else:
		avatar_tex.visible = false
		avatar_initial.visible = true
		avatar_initial.text = Game.account_name().left(1)

func _on_avatar_selected(path: String) -> void:
	if Game.set_account_avatar_from_file(path):
		_refresh_avatar()
		_show_toast("头像已更新")
	else:
		_show_toast("无法读取该图片，请改用 PNG / JPG / WebP 格式。")

func _save() -> void:
	Game.set_account_name(name_edit.text)
	Game.set_account_bio(bio_edit.text)
	name_edit.text = Game.account_name()
	bio_edit.text = Game.account_bio()
	_refresh_counter()
	_refresh_bio_counter()
	_refresh_avatar()
	Ach.check_bio(Game.account_bio())
	# 预埋上报接口：现在只生成 payload，不发送
	Telemetry.report_event("profile", {
		"name_len": Game.account_name().length(),
		"has_avatar": Game.account.get("avatar", "") != "",
	})
	_show_toast("账号已保存")

func _back() -> void:
	Game.set_account_name(name_edit.text)
	Game.set_account_bio(bio_edit.text)
	Ach.check_bio(Game.account_bio())
	Game.goto_scene(Game.go_back_scene())

func _show_toast(text: String) -> void:
	toast.text = text
	toast.visible = true
	toast.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(toast, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(func() -> void: toast.visible = false)
