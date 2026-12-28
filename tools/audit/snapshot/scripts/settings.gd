extends Control

## 设置：音频 / 游玩 / 偏移校准入口（校准从主界面移到这里）

const AchLib := preload("res://scripts/ach.gd")
const QR_PATH := "res://assets/ui/afdian_qr.png"

var volume_slider: HSlider
var hit_slider: HSlider
var speed_slider: HSlider
var offset_slider: HSlider
var visual_slider: HSlider
var volume_value: Label
var hit_value: Label
var speed_value: Label
var offset_value: Label
var visual_value: Label
var slant_btn: Button
var sound_btn: Button
var mute_btn: Button
var perfect_slider: HSlider
var good_slider: HSlider
var perfect_value: Label
var good_value: Label
var style_buttons := {}
var bg_buttons := {}
var bg_picker: ColorPickerButton
var tool_row_btn: Button
var boss_anim_btn: Button
var note_lite_btn: Button
var perf_low_btn: Button
var toast: Label
var preview: AudioStreamPlayer
var _modal: Control
var cur_cat := "audio"
var cat_pages := {}
var settings_tabs := {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.bg_rect(self)
	UIKit.grid_bg(self, 96, 0.02)
	UIKit.frame_ticks(self, 26)
	_build_header()
	_build_body()
	_build_footer()
	preview = AudioStreamPlayer.new()
	preview.volume_db = linear_to_db(maxf(float(Game.settings.get("hit_volume", 0.7)), 0.0001))
	add_child(preview)
	Game.apply_audio()
	_sync_buttons()

func _build_header() -> void:
	var head := UIKit.hbox(self, 12)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_left = 40
	head.offset_right = -40
	head.offset_top = 32
	head.offset_bottom = 72
	UIKit.label(head, "设置", 30, UIKit.TEXT)
	UIKit.tag(head, "SYSTEM / SETTINGS", 11, UIKit.DIM)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var b_back := UIKit.button(head, "返回", Vector2(110, 42), 15)
	b_back.pressed.connect(_on_back)

	var line := ColorRect.new()
	line.color = Color(UIKit.LINE, 0.9)
	line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	line.offset_left = 40
	line.offset_right = -40
	line.offset_top = 80
	line.offset_bottom = 81
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)

func _build_body() -> void:
	var root := UIKit.vbox(self, 10)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 40
	root.offset_right = -40
	root.offset_top = 92
	root.offset_bottom = -92

	# 顶部分类：音频 / 游玩与判定 / 外观 / 性能 / 数据与存档 / 其他
	var tabs := UIKit.hbox(root, 6)
	var pages_box := UIKit.vbox(root, 0)
	pages_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var cats := [
		["audio", "settings.tab_audio", "音频 / AUDIO"],
		["play", "settings.tab_play", "游玩与判定 / PLAY"],
		["look", "settings.tab_look", "外观 / LOOK"],
		["perf", "settings.tab_perf", "性能 / PERFORMANCE"],
		["data", "settings.tab_data", "数据与存档 / DATA"],
		["other", "settings.tab_other", "其他 / OTHER"],
	]
	for it in cats:
		var key: String = str(it[0])
		var tb := UIKit.button(tabs, Loc.t(str(it[1])), Vector2(0, 38), 14)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.focus_mode = Control.FOCUS_NONE
		tb.pressed.connect(func() -> void: _set_cat(key))
		settings_tabs[key] = tb

	for it in cats:
		var key: String = str(it[0])
		var made := _cat_page(pages_box)
		cat_pages[key] = made[0]
		var page: VBoxContainer = made[1]
		var slot := _panel(page, str(it[2]))
		slot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		match key:
			"audio": _fill_audio(slot)
			"play": _fill_play(slot)
			"look": _fill_look(slot)
			"perf": _fill_perf(slot)
			"data": _fill_data(slot)
			_: _fill_other(slot)
	_set_cat("audio")

func _cat_page(parent: Node) -> Array:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	UIKit.style_scroll(scroll)
	var box := UIKit.vbox(scroll, 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return [scroll, box]

func _set_cat(key: String) -> void:
	cur_cat = key
	for k in cat_pages.keys():
		(cat_pages[k] as Control).visible = (str(k) == key)
	for k in settings_tabs.keys():
		UIKit.set_button_active(settings_tabs[k], str(k) == key)

func _fill_audio(box: VBoxContainer) -> void:
	volume_slider = _slider_row(box, "主音量", 0, 100, float(Game.settings.get("volume", 0.8)) * 100.0,
		func(v: float) -> void:
			volume_value.text = "%d%%" % int(v)
			Game.set_setting("volume", v / 100.0)
			preview.volume_db = linear_to_db(maxf(float(Game.settings.get("hit_volume", 0.7)) * float(Game.settings.get("volume", 0.8)), 0.0001))
	)
	volume_value = _last_value
	volume_value.text = "%d%%" % int(volume_slider.value)

	hit_slider = _slider_row(box, "打击音", 0, 100, float(Game.settings.get("hit_volume", 0.7)) * 100.0,
		func(v: float) -> void:
			hit_value.text = "%d%%" % int(v)
			Game.set_setting("hit_volume", v / 100.0)
			preview.volume_db = linear_to_db(maxf(float(Game.settings.get("hit_volume", 0.7)) * float(Game.settings.get("volume", 0.8)), 0.0001))
	)
	hit_value = _last_value
	hit_value.text = "%d%%" % int(hit_slider.value)

	var row := UIKit.hbox(box, 10)
	var b_preview := UIKit.button(row, "试听打击音", Vector2(160, 42), 15)
	b_preview.pressed.connect(_play_preview)
	sound_btn = UIKit.button(row, "打击音：开", Vector2(160, 42), 15)
	sound_btn.pressed.connect(func() -> void: _toggle("hit_sound"))
	mute_btn = UIKit.button(row, "静音：关", Vector2(150, 42), 15)
	mute_btn.pressed.connect(func() -> void: _toggle("muted"))

	var style_row := UIKit.hbox(box, 8)
	UIKit.label(style_row, "音色", 13, UIKit.DIM)
	for st in [["wood", "木质"], ["electronic", "电子"], ["metal", "金属"]]:
		var b := UIKit.button(style_row, str(st[1]), Vector2(84, 38), 14)
		var key: String = str(st[0])
		b.pressed.connect(func() -> void:
			Game.set_setting("sfx_style", key)
			_sync_buttons()
			_play_preview()
		)
		style_buttons[key] = b
	UIKit.tag(box, "打击音由程序合成，起音短促，不易掩盖节拍", 11, UIKit.DIM)

func _fill_play(box: VBoxContainer) -> void:
	speed_slider = _slider_row(box, "下落速度", 50, 300, float(Game.settings.get("speed", 1.0)) * 100.0,
		func(v: float) -> void:
			speed_value.text = "x%.2f" % (v / 100.0)
			Game.set_setting("speed", v / 100.0)
	)
	speed_value = _last_value
	speed_value.text = "x%.2f" % (speed_slider.value / 100.0)

	perfect_slider = _slider_row(box, "Perfect", 20, 120, float(Game.settings.get("perfect_ms", 60.0)),
		func(v: float) -> void:
			perfect_value.text = "±%d ms" % int(v)
			Game.set_setting("perfect_ms", v)
	)
	perfect_value = _last_value
	perfect_value.text = "±%d ms" % int(perfect_slider.value)

	good_slider = _slider_row(box, "Good", 80, 250, float(Game.settings.get("good_ms", 120.0)),
		func(v: float) -> void:
			good_value.text = "±%d ms" % int(v)
			Game.set_setting("good_ms", v)
			if float(Game.settings.get("perfect_ms", 60.0)) >= v:
				perfect_slider.value = v - 10.0
	)
	good_value = _last_value
	good_value.text = "±%d ms" % int(good_slider.value)

	var slant_row := UIKit.hbox(box, 10)
	UIKit.label(slant_row, "轨道形态", 13, UIKit.DIM)
	slant_btn = UIKit.button(slant_row, "斜轨", Vector2(120, 40), 14)
	slant_btn.pressed.connect(func() -> void: _toggle("slant"))
	UIKit.tag(slant_row, "开启：透视收窄；关闭：垂直四轨", 11, UIKit.DIM)

	offset_slider = _slider_row(box, "判定偏移", -250, 250, float(Game.settings.get("offset", 0.0)),
		func(v: float) -> void:
			offset_value.text = "%+d ms" % int(v)
			Game.set_setting("offset", v)
			Game.set_setting("calibrated", true)
			if absf(v) <= 10.0:
				AchLib.unlock("calib")
	)
	offset_value = _last_value
	offset_value.text = "%+d ms" % int(offset_slider.value)
	offset_slider.drag_ended.connect(func(_changed: bool) -> void: Game.save_device_profile())

	visual_slider = _slider_row(box, "画面偏移", -200, 200, float(Game.settings.get("visual_offset", 0.0)),
		func(v: float) -> void:
			visual_value.text = "%+d ms" % int(v)
			Game.set_setting("visual_offset", v)
	)
	visual_value = _last_value
	visual_value.text = "%+d ms" % int(visual_slider.value)
	visual_slider.drag_ended.connect(func(_changed: bool) -> void: Game.save_device_profile())
	UIKit.tag(box, "画面偏移只移动音符显示，不改判定；当前设备的校准会单独记档", 11, UIKit.DIM)

	var cal_row := UIKit.hbox(box, 10)
	var b_cal := UIKit.primary_button(cal_row, "打开校准向导", Vector2(220, 46), 16)
	b_cal.pressed.connect(func() -> void: Game.goto_scene("res://scenes/calibrate.tscn"))
	UIKit.tag(cal_row, "负值：判定提前；正值：判定延后", 11, UIKit.DIM)

func _fill_look(box: VBoxContainer) -> void:
	var lang_row := UIKit.hbox(box, 10)
	UIKit.label(lang_row, "语言", 13, UIKit.DIM)
	var b_zh := UIKit.button(lang_row, "中文", Vector2(96, 38), 14)
	b_zh.pressed.connect(func() -> void: _set_language("zh"))
	var b_en := UIKit.button(lang_row, "English", Vector2(110, 38), 14)
	b_en.pressed.connect(func() -> void: _set_language("en"))
	UIKit.set_button_active(b_zh, Loc.language == "zh")
	UIKit.set_button_active(b_en, Loc.language == "en")

	var bg_row := UIKit.hbox(box, 8)
	UIKit.label(bg_row, Loc.t("settings.bg"), 13, UIKit.DIM)
	for item in [["#000000", "settings.bg_black"], ["#0A0C10", "settings.bg_ink"]]:
		var hex: String = str(item[0])
		var b_bg := UIKit.button(bg_row, Loc.t(str(item[1])), Vector2(92, 38), 14)
		b_bg.pressed.connect(func() -> void: _set_bg(hex))
		bg_buttons[hex] = b_bg
		UIKit.set_button_active(b_bg, UIKit.BG.is_equal_approx(Color(hex)))
	bg_picker = ColorPickerButton.new()
	bg_picker.custom_minimum_size = Vector2(92, 38)
	bg_picker.focus_mode = Control.FOCUS_NONE
	bg_picker.edit_alpha = false
	bg_picker.color = UIKit.BG
	bg_picker.tooltip_text = Loc.t("settings.bg_custom")
	bg_picker.popup_closed.connect(func() -> void: _set_bg("#" + bg_picker.color.to_html(false)))
	bg_row.add_child(bg_picker)
	UIKit.tag(box, Loc.t("settings.bg_hint"), 11, UIKit.DIM)

	UIKit.hairline(box)
	var note_row := UIKit.hbox(box, 10)
	UIKit.label(note_row, "音符", 13, UIKit.DIM)
	note_lite_btn = UIKit.button(note_row, "音符样式：方块簇", Vector2(220, 42), 14)
	note_lite_btn.pressed.connect(func() -> void: _toggle("note_lite"))
	UIKit.tag(note_row, "方块簇：黑底红边并带拖尾；节能长条：扁平横条（适用于低性能显卡）", 11, UIKit.DIM)

func _fill_perf(box: VBoxContainer) -> void:
	var perf_row := UIKit.hbox(box, 10)
	UIKit.label(perf_row, "BOSS 头像", 13, UIKit.DIM)
	boss_anim_btn = UIKit.button(perf_row, "BOSS 头像：静态", Vector2(220, 42), 14)
	boss_anim_btn.pressed.connect(func() -> void: _toggle("boss_avatar_anim"))
	UIKit.tag(perf_row, "静态：预渲染图像；动态：逐帧重绘方块场（显卡占用较高）", 11, UIKit.DIM)

	var low_row := UIKit.hbox(box, 10)
	UIKit.label(low_row, "低配模式", 13, UIKit.DIM)
	perf_low_btn = UIKit.button(low_row, "低配模式：关", Vector2(220, 42), 14)
	perf_low_btn.pressed.connect(func() -> void: _toggle("perf_low"))
	UIKit.tag(low_row, "关闭背景频谱地形、拖尾方块与后台线程，适合核显 / 老手机", 11, UIKit.DIM)

func _fill_data(box: VBoxContainer) -> void:
	UIKit.tag(box, Loc.t("settings.save_data"), 11, UIKit.ACCENT)
	var save_row := UIKit.hbox(box, 10)
	var b_export := UIKit.button(save_row, Loc.t("settings.export_save"), Vector2(0, 44), 14)
	b_export.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_export.pressed.connect(_export_save_dialog)
	var b_import := UIKit.button(save_row, Loc.t("settings.import_save"), Vector2(0, 44), 14)
	b_import.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_import.pressed.connect(_confirm_import_save)
	UIKit.tag(box, Loc.t("settings.save_data_hint"), 11, UIKit.DIM)
	if Game.save_notice != "":
		UIKit.tag(box, Game.save_notice, 11, UIKit.DANGER)

	UIKit.hairline(box)
	var mystery_row := UIKit.hbox(box, 12)
	var b_mystery := UIKit.button(mystery_row, Loc.t("mystery.title"), Vector2(210, 46), 15)
	b_mystery.pressed.connect(_open_mystery)
	UIKit.tag(mystery_row, Loc.t("mystery.hint"), 11, UIKit.DIM)

func _fill_other(box: VBoxContainer) -> void:
	var credits_row := UIKit.hbox(box, 12)
	var b_credits := UIKit.button(credits_row, "观看制作人员名单", Vector2(210, 46), 15)
	b_credits.pressed.connect(func() -> void: Game.open_credits("res://scenes/settings.tscn", false))
	UIKit.tag(credits_row, "CREDITS · 六首魔王曲全部通关后也会自动播放", 11, UIKit.DIM)

	var tool_row := UIKit.hbox(box, 12)
	var b_tool := UIKit.button(tool_row, "娱乐工具箱", Vector2(210, 46), 15)
	b_tool.pressed.connect(func() -> void: Game.goto_scene("res://scenes/toolbox.tscn"))
	UIKit.tag(tool_row, "TOOLBOX · 节拍器 / 敲击计数器", 11, UIKit.DIM)

	var chart_row := UIKit.hbox(box, 12)
	var b_chart := UIKit.button(chart_row, "白穗谱面编辑器", Vector2(210, 46), 15)
	b_chart.pressed.connect(func() -> void:
		Game.editor_target = "res://songs/_boss_riyue"
		Game.goto_scene("res://scenes/editor.tscn")
	)
	UIKit.tag(chart_row, "SPECIAL CHART · 血日关键位 / 血量事件 / 边缘红光", 11, UIKit.DIM)

func _panel(parent: Node, title: String) -> VBoxContainer:
	var p := UIKit.panel(parent)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := UIKit.vbox(p, 12)
	UIKit.tag(box, title, 11, UIKit.ACCENT)
	var line := ColorRect.new()
	line.color = Color(UIKit.LINE, 0.9)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line)
	return box

var _last_value: Label

## 可上下滚动的设置栏：项目一多就会超出屏幕，右边这栏单独套一层 ScrollContainer
## 手机端没有滚轮，靠手指上下拖；桌面端照旧走滚轮
func _scroll_panel(parent: Node, title: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.follow_focus = true
	UIKit.style_scroll(sc)
	parent.add_child(sc)
	var p := UIKit.panel(sc)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := UIKit.vbox(p, 12)
	UIKit.tag(box, title, 11, UIKit.ACCENT)
	var line := ColorRect.new()
	line.color = Color(UIKit.LINE, 0.9)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line)
	return box

func _slider_row(parent: VBoxContainer, label_text: String, min_v: float, max_v: float, value: float, on_change: Callable) -> HSlider:
	var row := UIKit.hbox(parent, 12)
	var l := UIKit.label(row, label_text, 14, UIKit.DIM)
	l.custom_minimum_size = Vector2(72, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = 1 if max_v > 10 else 0.05
	s.value = value
	s.custom_minimum_size = Vector2(0, 34)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_slider(s)
	row.add_child(s)
	var v := UIKit.label(row, "", 14, UIKit.TEXT)
	v.custom_minimum_size = Vector2(70, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_last_value = v
	s.value_changed.connect(on_change)
	return s

func _build_footer() -> void:
	var foot := UIKit.hbox(self, 12)
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_left = 40
	foot.offset_right = -40
	foot.offset_top = -64
	foot.offset_bottom = -28

	var b_reset := UIKit.button(foot, "恢复默认", Vector2(140, 40), 14)
	b_reset.pressed.connect(func() -> void:
		Game.settings = Game.DEFAULT_SETTINGS.duplicate(true)
		Game.apply_audio()
		Game.save_game()
		Game.goto_scene("res://scenes/settings.tscn")
	)
	toast = UIKit.label(foot, "设置将即时生效并自动保存。", 12, UIKit.DIM)
	toast.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _sync_buttons() -> void:
	sound_btn.text = Loc.t("settings.hit_sound_on") if bool(Game.settings.get("hit_sound", true)) else Loc.t("settings.hit_sound_off")
	mute_btn.text = Loc.t("settings.muted_on") if bool(Game.settings.get("muted", false)) else Loc.t("settings.muted_off")
	slant_btn.text = Loc.t("settings.slant_on") if bool(Game.settings.get("slant", true)) else Loc.t("settings.slant_off")
	UIKit.set_button_active(sound_btn, bool(Game.settings.get("hit_sound", true)))
	UIKit.set_button_active(mute_btn, bool(Game.settings.get("muted", false)))
	UIKit.set_button_active(slant_btn, bool(Game.settings.get("slant", true)))
	boss_anim_btn.text = Loc.t("settings.boss_anim_on") if bool(Game.settings.get("boss_avatar_anim", false)) else Loc.t("settings.boss_anim_off")
	if note_lite_btn != null:
		note_lite_btn.text = Loc.t("settings.note_lite_on") if bool(Game.settings.get("note_lite", false)) else Loc.t("settings.note_lite_off")
		UIKit.set_button_active(note_lite_btn, bool(Game.settings.get("note_lite", false)))
	if perf_low_btn != null:
		perf_low_btn.text = Loc.t("settings.perf_low_on") if bool(Game.settings.get("perf_low", false)) else Loc.t("settings.perf_low_off")
		UIKit.set_button_active(perf_low_btn, bool(Game.settings.get("perf_low", false)))
	var cur := str(Game.settings.get("sfx_style", "wood"))
	for key in style_buttons.keys():
		UIKit.set_button_active(style_buttons[key], key == cur)

func _set_bg(hex: String) -> void:
	if not Color.html_is_valid(hex):
		return
	var now := UIKit.BG.to_html(false).to_upper()
	if now == hex.trim_prefix("#").to_upper():
		return
	Game.set_setting("bg_color", "#" + hex.trim_prefix("#"))
	UIKit.BG = Color(hex)
	get_tree().reload_current_scene()

func _set_language(lang: String) -> void:
	if Loc.language == lang:
		return
	Loc.set_language(lang)
	Game.goto_scene("res://scenes/settings.tscn")

func _toggle(key: String) -> void:
	var v := not bool(Game.settings.get(key, false))
	Game.set_setting(key, v)
	_sync_buttons()

func _play_preview() -> void:
	var style := str(Game.settings.get("sfx_style", "wood"))
	var path := "res://assets/sfx/%s/hit_perfect.wav" % style
	if not FileAccess.file_exists(path):
		path = "res://assets/sfx/hit_perfect.wav"
	var st: AudioStream = null
	if ResourceLoader.exists(path):
		st = load(path)
	if st == null:
		st = Karazip.audio_from_bytes(FileAccess.get_file_as_bytes(path), path)
	if st != null:
		preview.stream = st
		preview.volume_db = linear_to_db(maxf(float(Game.settings.get("hit_volume", 0.7)) * float(Game.settings.get("volume", 0.8)), 0.0001))
		preview.play()

## ---------- 存档管理 ----------

func _export_save_dialog() -> void:
	if Game.save_locked:
		_show_plain_message(Game.save_notice)
		return
	var dlg := FileDialog.new()
	dlg.title = Loc.t("settings.export_save")
	dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.use_native_dialog = true
	dlg.add_filter("*.karasave", Loc.t("settings.save_file_filter"))
	dlg.current_file = "KarasuWorld-%s.karasave" % Time.get_date_string_from_system().replace("-", "")
	dlg.file_selected.connect(func(path: String) -> void:
		dlg.queue_free()
		_do_export(path)
	)
	dlg.canceled.connect(func() -> void: dlg.queue_free())
	add_child(dlg)
	dlg.popup_centered_ratio(0.8)

func _do_export(path: String) -> void:
	var r := Game.export_save(path)
	if bool(r.get("ok", false)):
		_show_plain_message(Loc.t("settings.export_ok") % str(r.get("path", "")))
	else:
		_show_plain_message(Loc.t("settings.export_fail") % str(r.get("message", "")))

func _confirm_import_save() -> void:
	if Game.save_locked:
		_show_plain_message(Game.save_notice)
		return
	var box := _modal_box()
	UIKit.tag(box, Loc.t("settings.save_data"), 11, UIKit.ACCENT)
	UIKit.label(box, Loc.t("settings.import_confirm_title"), 24, UIKit.TEXT)
	UIKit.hairline(box)
	UIKit.tag(box, Loc.t("settings.import_confirm_body"), 12, UIKit.DIM)
	var row := UIKit.hbox(box, 12)
	var b_no := UIKit.button(row, Loc.t("mystery.no"), Vector2(0, 46), 15)
	b_no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_no.pressed.connect(_clear_modal)
	var b_yes := UIKit.primary_button(row, Loc.t("mystery.yes"), Vector2(0, 46), 15)
	b_yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_yes.pressed.connect(func() -> void:
		_clear_modal()
		_import_save_dialog()
	)

func _import_save_dialog() -> void:
	var dlg := FileDialog.new()
	dlg.title = Loc.t("settings.import_save")
	dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.use_native_dialog = true
	dlg.add_filter("*.karasave", Loc.t("settings.save_file_filter"))
	dlg.file_selected.connect(func(path: String) -> void:
		dlg.queue_free()
		_do_import(path)
	)
	dlg.canceled.connect(func() -> void: dlg.queue_free())
	add_child(dlg)
	dlg.popup_centered_ratio(0.8)

func _do_import(path: String) -> void:
	var r := Game.import_save(path)
	if not bool(r.get("ok", false)):
		_show_plain_message(Loc.t("settings.import_fail") % str(r.get("message", "")))
		return
	_show_plain_message(Loc.t("settings.import_ok"), func() -> void:
		Game.goto_scene("res://scenes/settings.tscn")
	)

## ---------- 神秘小按钮 ----------

func _clear_modal() -> void:
	if _modal != null and is_instance_valid(_modal):
		_modal.queue_free()
	_modal = null

func _modal_box(width := 560.0) -> VBoxContainer:
	_clear_modal()
	_modal = Control.new()
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal.add_child(center)

	var panel := UIKit.panel(center)
	panel.custom_minimum_size = Vector2(width, 0)
	var box := UIKit.vbox(panel, 14)
	return box

func _open_mystery() -> void:
	var box := _modal_box()
	UIKit.tag(box, Loc.t("mystery.tag"), 11, UIKit.ACCENT)
	UIKit.label(box, Loc.t("mystery.title"), 26, UIKit.TEXT)
	UIKit.hairline(box)
	UIKit.tag(box, Loc.t("mystery.hint"), 12, UIKit.DIM)

	var b_feedback := UIKit.button(box, Loc.t("mystery.feedback"), Vector2(0, 46), 15)
	b_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_feedback.pressed.connect(func() -> void: _show_message(Loc.t("mystery.feedback_todo")))

	var b_sponsor := UIKit.primary_button(box, Loc.t("mystery.sponsor"), Vector2(0, 46), 15)
	b_sponsor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_sponsor.pressed.connect(_show_sponsor_confirm)

	var b_close := UIKit.button(box, Loc.t("mystery.close"), Vector2(0, 40), 14)
	b_close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_close.pressed.connect(_clear_modal)

func _show_plain_message(text: String, on_close := Callable()) -> void:
	var box := _modal_box()
	UIKit.label(box, text, 18, UIKit.TEXT)
	UIKit.hairline(box)
	var b_ok := UIKit.primary_button(box, Loc.t("mystery.ok"), Vector2(0, 44), 15)
	b_ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ok.pressed.connect(func() -> void:
		_clear_modal()
		if on_close.is_valid():
			on_close.call()
	)

func _show_message(text: String) -> void:
	var box := _modal_box()
	UIKit.label(box, text, 20, UIKit.TEXT)
	UIKit.hairline(box)
	var b_ok := UIKit.primary_button(box, Loc.t("mystery.ok"), Vector2(0, 44), 15)
	b_ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ok.pressed.connect(_open_mystery)

func _show_sponsor_confirm() -> void:
	var box := _modal_box()
	UIKit.tag(box, Loc.t("mystery.tag"), 11, UIKit.ACCENT)
	UIKit.label(box, Loc.t("mystery.sponsor_confirm"), 24, UIKit.TEXT)
	UIKit.hairline(box)

	var row := UIKit.hbox(box, 12)
	var b_yes := UIKit.button(row, Loc.t("mystery.yes"), Vector2(0, 46), 15)
	b_yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# “是”返回神秘小按钮主菜单，不再原地重弹同一个问题
	b_yes.pressed.connect(_open_mystery)
	var b_no := UIKit.primary_button(row, Loc.t("mystery.no"), Vector2(0, 46), 15)
	b_no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_no.pressed.connect(_show_qr)

func _show_qr() -> void:
	var box := _modal_box(600.0)
	UIKit.tag(box, Loc.t("mystery.tag"), 11, UIKit.ACCENT)
	UIKit.label(box, Loc.t("mystery.qr_title"), 26, UIKit.TEXT)
	UIKit.hairline(box)

	var tex: Texture2D = null
	if ResourceLoader.exists(QR_PATH):
		tex = load(QR_PATH)
	if tex == null:
		var img := Image.load_from_file(ProjectSettings.globalize_path(QR_PATH))
		if img != null:
			tex = ImageTexture.create_from_image(img)
	if tex != null:
		var qr := TextureRect.new()
		qr.texture = tex
		qr.custom_minimum_size = Vector2(288, 288)
		qr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		qr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		qr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		qr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(qr)
	else:
		UIKit.tag(box, Loc.t("mystery.qr_missing"), 12, UIKit.DANGER)

	UIKit.tag(box, Loc.t("mystery.qr_hint"), 12, UIKit.DIM)
	var b_close := UIKit.button(box, Loc.t("mystery.close"), Vector2(0, 40), 14)
	b_close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_close.pressed.connect(_clear_modal)

## 返回来源：从章节地图进来就回地图，从选曲进来就回选曲
func _on_back() -> void:
	Game.goto_scene(Game.go_back_scene())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _modal != null and is_instance_valid(_modal):
			_clear_modal()
		else:
			_on_back()
		accept_event()
