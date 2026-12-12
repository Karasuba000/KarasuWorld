extends Control

## 谱面编辑器（v1）
## - 载入曲库曲目（目录 / karazip）或从音频新建，编辑 EZ·HD 两套谱面
## - 节拍网格 + 吸附、左键放置、右键删除、滚轮平移、Ctrl+滚轮缩放
## - 空格试听 / 拖动时间轴定位，保存为 .karazip

const SNAP_OPTIONS := [
	["1/1", 4.0], ["1/2", 2.0], ["1/4", 1.0],
	["1/8", 0.5], ["1/16", 0.25], ["1/32", 0.125], ["1/64", 0.0625],
]
const RULER_H := 54.0      ## 刻度条：上半时间文字，下半波形
const FX_TRACK_H := 42.0      ## 特效轨：时间轴下方单独一条，特效按「起止」画成条
const LANE_H_MIN := 46.0
const DEFAULT_PPS := 150.0
const MIN_PPS := 30.0
const MAX_PPS := 900.0
const NOTE_HIT_PX := 9.0

# ---------------- 草稿：自动保存 + 试玩往返 ----------------
## 草稿包和当前画面状态分开存：包是标准 karazip（音频/谱面/特效），
## JSON 只放编辑器自己的界面状态（难度、播放头、吸附、工具、竖屏…）
const DRAFT_PACK := "user://_editor_draft.karazip"
const DRAFT_STATE := "user://_editor_draft.json"
const AUTOSAVE_SEC := 15.0

var song: Dictionary = {}
var diff := "ez"
var notes_by_diff := {"ez": [], "hd": []}
var effects_by_diff := {"ez": [], "hd": []}
## HMS：每个难度独立一份 {spaces: Array, tracks: Array}；旧谱面为空，由适配层补默认参考系。
var motion_by_diff := {"ez": {}, "hd": {}}
var motion_revision := 0
var motion_eval_cache: MotionEvaluator
var motion_eval_rev := -1
var motion_current_space := "chart"
var motion_syncing := false
var motion_btn: Button
var motion_box: VBoxContainer
var motion_space_list: ItemList
var motion_kf_list: ItemList
var motion_interp_option: OptionButton
var motion_x_spin: SpinBox
var motion_y_spin: SpinBox
var motion_rot_spin: SpinBox
var motion_scale_x_spin: SpinBox
var motion_scale_y_spin: SpinBox
var motion_skew_spin: SpinBox
## 谱面特效类型（对照 Rhythm Doctor 编辑器事件）
const FX_TYPES := [
	["shake", "震撼"], ["flash", "闪白"], ["zoom", "缩放"], ["rotate", "旋转"],
	["blackout", "黑场"], ["glitch", "花屏"], ["flip", "翻转"], ["invert", "反色"],
	["camera", "镜头平移"], ["bass_drop", "低音坠"], ["dialogue", "对话框"],
	["text", "大字"], ["notify", "通知"], ["vignette", "暗角"], ["window", "窗口抖动"],
	["edge", "边缘红光"],
]
## 血日关数值：[键, 显示名, 最小, 最大, 默认, 步长]
const HP_FIELDS := [
	["start", "起始", 0.0, 200.0, 100.0, 1.0],
	["max", "上限", 1.0, 200.0, 100.0, 1.0],
	["hit", "命中回血", 0.0, 5.0, 0.45, 0.05],
	["miss", "漏击扣血", -20.0, 0.0, -2.2, 0.1],
	["forbidden_press", "误触扣血", -60.0, 0.0, -12.0, 1.0],
	["forbidden_pass", "漏接扣血", -20.0, 0.0, -0.6, 0.1],
	["drain", "流失 / 秒", 0.0, 3.0, 0.12, 0.02],
	["edge_strength", "红光强度", 0.02, 1.0, 0.38, 0.02],
	["edge_duration", "红光淡出", 0.1, 8.0, 2.4, 0.1],
]
const HP_EVENT_LABEL := {"add": "加/减", "set": "设为", "drain": "流失", "max": "上限"}
var audio: AudioStreamPlayer
var audio_stream: AudioStream
## 白穗专用：A + 白噪 + B 三轨拼接试听，以及血日关数据
const SPLICE_XF := 0.9
var audio2: AudioStreamPlayer
var sp_noise: AudioStreamPlayer
var splice_a := 0.0
var splice_noise := 0.0
var seg_phase := "a"          ## a / n / b
var seg_ms := 0
var seg_base := 0.0
var noise_started := false
var is_special := false       ## 当前打开的是隐藏曲目（_boss_riyue）
var hp_cfg := {}
var hp_events: Array = []
var hp_spins := {}
var hp_event_type: OptionButton
var hp_event_value: SpinBox
var hp_event_list: ItemList
var hp_section: VBoxContainer
var audio_bytes := PackedByteArray()
var audio_entry := ""
var cover_bytes := PackedByteArray()
var cover_entry := ""
var duration := 0.0
## 波形缓存：官方曲包预生成的峰值，编辑时直接读，不实时采集 PCM
var wave_peaks := PackedFloat32Array()
var wave_duration := 0.0
var wave_loaded := false
var playing := false
var cursor_time := 0.0
var view_start := 0.0
var pps := DEFAULT_PPS
var snap_idx := 2
var levels := {"ez": 3, "hd": 8, "in": 12}
## 当前曲目启用的难度（顺序 = 显示顺序）；新曲目可在向导里自定义 1~3 个
var diff_ids: Array = ["ez", "hd"]
var diff_names := {"ez": "EZ 轻松", "hd": "HD 疾走", "in": "IN 狂想"}
var dirty := false
var source_path := ""
var save_path := ""

## 自动保存 / 草稿
var autosave_enabled := true
var autosave_t := 0.0
var autosave_btn: Button
var draft_note := ""        ## 状态栏里的“草稿 hh:mm”
var draft_reason := ""      ## auto / playtest / back

## 编辑状态
var tool := "tap"                 ## tap / hold / catch
var fx_sel := -1                  ## 当前选中的特效（在 effects_by_diff[diff] 里的下标）
var fx_syncing := false           ## 回填控件时防止信号反写
var fx_drag := ""                 ## new / move / resize_l / resize_r
var fx_drag_t0 := 0.0             ## 拖拽开始时的「起始时间」
var fx_drag_dur := 0.8            ## 拖拽开始时的时长
var fx_drag_grab := 0.0           ## 抓取点相对起始时间的偏移
var view_scale := 1.4             ## 轨道整体绘制比例（不改判定）
var scroll_y := 0.0               ## 轨道区垂直滚动
var hold_pending := {}            ## 两次点击放长条：已点的头 {t, lane}
var drag_head := Vector2.ZERO     ## 左键拖拽起点（轨道坐标）
var drag_current := Vector2.ZERO
var dragging := false

## 竖屏预览 + 手动输入（边听边按，按下即放置，长按成条）
var portrait := false             ## true = 时间轴竖直向下，像游玩界面
var recording := false            ## 手动输入开关
var rec_pending := {}             ## lane -> 按下时的谱面时间
var v_pps := 170.0                ## 竖屏每秒像素
var v_top := 34.0                 ## 竖屏时间轴顶部留白
var v_drag := false               ## 竖屏里拖长条
var v_drag_t := 0.0
var v_drag_lane := -1
var v_rec_lane := -1              ## 鼠标/单指录制时按住的轨道
var view_btn: Button
var rec_btn: Button

var canvas: Control
var h_bar: HScrollBar      ## 时间轴横向滚动条（手机端没有滚轮，靠它翻页）
var v_bar: VScrollBar      ## 轨道竖向滚动条（绘制比例放大后四条轨会超出画面）
var _syncing_bars := false
var select_all := false    ## 全选：Ctrl+A / 「全选」按钮，按 Delete 一键清空
var box_selecting := false
var box_start := Vector2.ZERO
var box_end := Vector2.ZERO
var sel_keys: Dictionary = {}
var clip_notes: Array = []
var undo_stack: Array = []
var redo_stack: Array = []
var _undo_last: Dictionary = {}
var _undo_mark_ms := 0
var status: Label
var title_edit: LineEdit
var artist_edit: LineEdit
var id_edit: LineEdit
var bpm_spin: SpinBox
var level_option: OptionButton
var approach_spin: SpinBox
var perfect_spin: SpinBox
var good_spin: SpinBox
var snap_option: OptionButton
var fx_type_option: OptionButton
var fx_text_edit: LineEdit
var fx_dur_spin: SpinBox
var fx_str_spin: SpinBox
var song_option: OptionButton
var diff_row: HBoxContainer
var diff_buttons := {}
var count_label: Label
var time_label: Label
var save_label: Label
var toast: Label
var file_dialog: FileDialog
var scale_slider: HSlider
var scale_value: Label
var info_btn: Button
var info_box: VBoxContainer
var fx_btn: Button
var fx_box: VBoxContainer
var tool_buttons := {}
## 进入向导 / 新建流程
var wiz_layer: ColorRect
var wiz_body: VBoxContainer
var pending_new := false
var new_diff_rows: Array = []
var new_diff_count: OptionButton

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.bg_rect(self)
	autosave_enabled = bool(Game.get_setting("editor_autosave", true))
	_build_ui()
	_motion_refresh_spaces()
	_ensure_audio_player()
	_refresh_song_option()
	_build_wizard_layer()
	# 从设置里的「白穗谱面编辑器」进来：直接打开隐藏曲目，不弹选择向导
	var target := Game.editor_target
	Game.editor_target = ""
	if target != "":
		var ts: Dictionary = Game.load_dir_song(target)
		if not ts.is_empty() and load_song(ts):
			_update_meta_fields()
			_update_status()
			return
	# 有草稿就先恢复：试玩回来、或者上次没保存就退出，都从这份草稿接上
	if _restore_draft():
		return
	var entry := Game.editor_entry
	Game.editor_entry = ""
	if entry == "new":
		_start_new_flow()
	else:
		_show_picker()
	_update_meta_fields()
	_update_status()

# ---------------- UI ----------------

func _build_ui() -> void:
	var root := UIKit.vbox(self, 8)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 18
	root.offset_right = -18
	root.offset_top = 12
	root.offset_bottom = -12

	# 顶栏
	var head := UIKit.hbox(root, 8)
	UIKit.label(head, "谱面编辑器", 24, UIKit.TEXT)
	song_option = OptionButton.new()
	song_option.custom_minimum_size = Vector2(170, 40)
	song_option.add_theme_font_size_override("font_size", 14)
	song_option.item_selected.connect(_on_song_selected)
	head.add_child(song_option)
	var b_new := UIKit.button(head, "新建", Vector2(80, 40), 14)
	b_new.tooltip_text = "从音频文件新建曲目（WAV / OGG / MP3）"
	b_new.pressed.connect(func() -> void: file_dialog.popup_centered())
	var b_undo := UIKit.button(head, "撤销", Vector2(64, 40), 13)
	b_undo.tooltip_text = "撤销（Ctrl+Z）"
	b_undo.pressed.connect(_undo)
	var b_redo := UIKit.button(head, "重做", Vector2(64, 40), 13)
	b_redo.tooltip_text = "重做（Ctrl+Y）"
	b_redo.pressed.connect(_redo)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var b_play := UIKit.button(head, "试听", Vector2(76, 40), 14)
	b_play.tooltip_text = "播放 / 暂停（空格键）"
	b_play.pressed.connect(_toggle_play)
	var b_test := UIKit.button(head, "试玩", Vector2(76, 40), 14)
	b_test.tooltip_text = "生成临时曲包并进入当前谱面试玩（暂停后可返回编辑器）"
	b_test.pressed.connect(_playtest)
	autosave_btn = UIKit.button(head, "自动保存：开", Vector2(112, 40), 13)
	autosave_btn.tooltip_text = "编辑期间每 15 秒将当前谱面写入草稿；关闭后仅可手动保存（Ctrl+S）"
	autosave_btn.pressed.connect(_toggle_autosave)
	_update_autosave_btn()
	var b_save := UIKit.button(head, "保存", Vector2(76, 40), 14)
	b_save.tooltip_text = "保存（Ctrl+S）；修改内置曲目时可选择「覆盖原曲 / 另存至自定义曲目」"
	b_save.pressed.connect(_on_save_pressed)
	var b_back := UIKit.button(head, "返回", Vector2(76, 40), 14)
	b_back.pressed.connect(func() -> void: _back_to_menu())

	toast = UIKit.label(root, "", 13, UIKit.ACCENT)
	toast.visible = false

	# 主体：时间轴 + 右侧属性
	var body := UIKit.hbox(root, 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL

	canvas = Control.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.draw.connect(_draw_timeline)
	canvas.gui_input.connect(_on_canvas_input)
	canvas.resized.connect(func() -> void:
		_clamp_scroll()
		_queue_draw()
	)
	body.add_child(canvas)

	# 时间轴两根滚动条：横的翻时间、竖的翻四条轨。手机端拖它就等于拖页面
	h_bar = HScrollBar.new()
	h_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	h_bar.offset_top = -20.0
	h_bar.offset_bottom = 0.0
	h_bar.offset_right = -24.0
	h_bar.custom_minimum_size = Vector2(0, 20)
	h_bar.step = 0.01
	h_bar.value_changed.connect(_on_h_bar)
	canvas.add_child(h_bar)

	v_bar = VScrollBar.new()
	v_bar.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	v_bar.offset_left = -20.0
	v_bar.offset_right = 0.0
	v_bar.offset_top = RULER_H + FX_TRACK_H
	v_bar.offset_bottom = -22.0
	v_bar.custom_minimum_size = Vector2(20, 0)
	v_bar.step = 1.0
	v_bar.value_changed.connect(_on_v_bar)
	canvas.add_child(v_bar)

	var side := UIKit.vbox(body, 6)
	side.custom_minimum_size = Vector2(330, 0)
	_build_side(side)

	# 底栏
	var foot := UIKit.hbox(root, 12)
	time_label = UIKit.label(foot, "", 13, UIKit.DIM)
	count_label = UIKit.label(foot, "", 13, UIKit.DIM)
	status = UIKit.label(root, "", 12, UIKit.DIM)
	status.clip_text = true

	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.add_filter("*.wav,*.ogg,*.mp3", "音频文件")
	file_dialog.title = "选择音频文件（wav / ogg / mp3）"
	file_dialog.size = Vector2i(760, 520)
	file_dialog.file_selected.connect(_on_audio_selected)
	add_child(file_dialog)

	# 空格固定留给「试听」：编辑器里的按钮不抢键盘焦点
	for b in find_children("*", "Button", true, false):
		(b as Button).focus_mode = Control.FOCUS_NONE

func _build_side(side: VBoxContainer) -> void:
	# 面板可滚动：窗口变矮时控件不会被挤出屏幕
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(scroll)
	UIKit.style_scroll(scroll)
	var box := UIKit.vbox(scroll, 8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_section_title(box, "难度")
	diff_row = UIKit.hbox(box, 8)
	_build_diff_buttons()

	level_option = OptionButton.new()
	level_option.add_theme_font_size_override("font_size", 14)
	for i in range(1, 16):
		level_option.add_item("Lv." + str(i), i)
	level_option.select(2)
	level_option.item_selected.connect(func(i: int) -> void:
		levels[diff] = i + 1
		_touch()
	)
	_row(box, "等级", level_option)

	_section_title(box, "工具")
	var tool_row := UIKit.hbox(box, 8)
	for t in [["tap", "点按"], ["hold", "长条"], ["catch", "黄键"], ["forbid", "禁键"], ["fx", "特效"]]:
		var b := UIKit.button(tool_row, str(t[1]), Vector2(0, 36), 13)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE   # 别抢空格键，空格要留给「试听」
		var key: String = str(t[0])
		b.pressed.connect(func() -> void: _set_tool(key))
		tool_buttons[key] = b
	_set_tool(tool)

	# 批量：全选 / 一键清空当前难度
	var bulk_row := UIKit.hbox(box, 8)
	var b_sel_all := UIKit.button(bulk_row, "全选", Vector2(0, 32), 13)
	b_sel_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_sel_all.focus_mode = Control.FOCUS_NONE
	b_sel_all.tooltip_text = "全选当前难度的全部音符（Ctrl+A），再按 Delete 删除。"
	b_sel_all.pressed.connect(_select_all_notes)
	var b_del_all := UIKit.button(bulk_row, "删除全部", Vector2(0, 32), 13)
	b_del_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_del_all.focus_mode = Control.FOCUS_NONE
	b_del_all.tooltip_text = "清空当前难度的全部音符（不可撤销，请先保存）。"
	b_del_all.pressed.connect(_delete_all_notes)

	# 竖屏预览 / 手动输入
	var mode_row := UIKit.hbox(box, 8)
	view_btn = UIKit.button(mode_row, _view_btn_text(), Vector2(0, 34), 13)
	view_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view_btn.focus_mode = Control.FOCUS_NONE
	view_btn.tooltip_text = "将时间轴切换为竖排（四轨向下滚动），接近游玩界面。"
	view_btn.pressed.connect(func() -> void: _toggle_portrait())
	rec_btn = UIKit.button(mode_row, _rec_btn_text(), Vector2(0, 34), 13)
	rec_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rec_btn.focus_mode = Control.FOCUS_NONE
	rec_btn.tooltip_text = "边听边按：按 DFJK / 方向键放置音符，长按生成长条（黄键不录入）。"
	rec_btn.pressed.connect(func() -> void: _toggle_recording())

	# 特效：默认折叠，避免整栏堆得太满
	fx_btn = UIKit.button(box, "特效设置 ▸", Vector2(0, 34), 13)
	fx_btn.pressed.connect(func() -> void: _toggle_fx())
	fx_box = UIKit.vbox(box, 8)
	fx_box.visible = false

	fx_type_option = OptionButton.new()
	fx_type_option.add_theme_font_size_override("font_size", 13)
	for t in FX_TYPES:
		fx_type_option.add_item(Loc.t(str(t[1])))
	fx_type_option.selected = 0
	fx_type_option.item_selected.connect(func(_i: int) -> void: _apply_fx_controls())
	_row(fx_box, "类型", fx_type_option)

	fx_text_edit = LineEdit.new()
	fx_text_edit.add_theme_font_size_override("font_size", 13)
	fx_text_edit.custom_minimum_size = Vector2(0, 32)
	fx_text_edit.text = "乌羽世界"
	_row(fx_box, "文字", fx_text_edit)

	fx_dur_spin = _spin(0.2, 12.0, 0.8, 0.1)
	fx_dur_spin.value_changed.connect(func(_v: float) -> void: _apply_fx_controls())
	_row(fx_box, "持续（秒）", fx_dur_spin)
	fx_str_spin = _spin(0.05, 1.0, 0.6, 0.05)
	fx_str_spin.value_changed.connect(func(_v: float) -> void: _apply_fx_controls())
	_row(fx_box, "强度", fx_str_spin)
	var fx_hint := UIKit.label(fx_box,
		"在下方特效轨上按住并拖拽可绘制持续时长；拖动条身可移动，拖动两端可调整时长，右键删除。",
		11, UIKit.DIM)
	fx_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# ---------------- HMS 运动系统 ----------------
	motion_btn = UIKit.button(box, "运动系统 HMS ▸", Vector2(0, 34), 13)
	motion_btn.pressed.connect(func() -> void:
		motion_box.visible = not motion_box.visible
		motion_btn.text = "运动系统 HMS " + ("▾" if motion_box.visible else "▸")
	)
	motion_box = UIKit.vbox(box, 6)
	motion_box.visible = false

	var motion_hint := UIKit.label(motion_box,
		"层级：stage → chart → lane_N。旧谱面自动适配，不改判定。自由层可让音符离开原轨道，但判定 lane 保留。",
		11, UIKit.DIM)
	motion_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	motion_space_list = ItemList.new()
	motion_space_list.custom_minimum_size = Vector2(0, 112)
	motion_space_list.add_theme_font_size_override("font_size", 12)
	motion_space_list.item_selected.connect(_on_motion_space_selected)
	motion_box.add_child(motion_space_list)

	var motion_btns := UIKit.hbox(motion_box, 6)
	var b_free := UIKit.button(motion_btns, "新建自由层", Vector2(0, 32), 12)
	b_free.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_free.pressed.connect(_create_free_space)
	var b_del := UIKit.button(motion_btns, "删除", Vector2(0, 32), 12)
	b_del.pressed.connect(_delete_motion_space)

	var b_bind := UIKit.button(motion_box, "把当前参考系应用到选中音符", Vector2(0, 32), 12)
	b_bind.pressed.connect(_assign_motion_to_selected)

	var transform_row := UIKit.hbox(motion_box, 6)
	motion_x_spin = _spin(-1920, 1920, 0, 1)
	motion_y_spin = _spin(-1080, 1080, 0, 1)
	motion_x_spin.tooltip_text = "X（设计画布 1920×1080）"
	motion_y_spin.tooltip_text = "Y（设计画布 1920×1080）"
	transform_row.add_child(_labeled_spin("X", motion_x_spin))
	transform_row.add_child(_labeled_spin("Y", motion_y_spin))
	var transform_row2 := UIKit.hbox(motion_box, 6)
	motion_rot_spin = _spin(-3600, 3600, 0, 1)
	motion_rot_spin.tooltip_text = "旋转角度（UI 度，内部弧度）"
	motion_scale_x_spin = _spin(-10, 10, 1, 0.01)
	motion_scale_y_spin = _spin(-10, 10, 1, 0.01)
	motion_skew_spin = _spin(-89, 89, 0, 1)
	transform_row2.add_child(_labeled_spin("角度", motion_rot_spin))
	transform_row2.add_child(_labeled_spin("缩放X", motion_scale_x_spin))
	transform_row2.add_child(_labeled_spin("缩放Y", motion_scale_y_spin))
	transform_row2.add_child(_labeled_spin("斜切", motion_skew_spin))
	for sp in [motion_x_spin, motion_y_spin, motion_rot_spin, motion_scale_x_spin, motion_scale_y_spin, motion_skew_spin]:
		(sp as SpinBox).value_changed.connect(_on_motion_base_changed)

	var kf_row := UIKit.hbox(motion_box, 6)
	var b_kf_add := UIKit.button(kf_row, "在播放头加关键帧", Vector2(0, 32), 12)
	b_kf_add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_kf_add.pressed.connect(_motion_add_keyframe)
	var b_kf_del := UIKit.button(kf_row, "删关键帧", Vector2(0, 32), 12)
	b_kf_del.pressed.connect(_motion_delete_keyframe)

	motion_kf_list = ItemList.new()
	motion_kf_list.custom_minimum_size = Vector2(0, 88)
	motion_kf_list.add_theme_font_size_override("font_size", 11)
	motion_box.add_child(motion_kf_list)

	motion_interp_option = OptionButton.new()
	motion_interp_option.add_theme_font_size_override("font_size", 12)
	for t in ["Linear", "Ease", "Bezier"]:
		motion_interp_option.add_item(t)
	motion_interp_option.item_selected.connect(func(i: int) -> void:
		var track := _motion_ensure_track(motion_current_space)
		if track.is_empty():
			return
		track["interpolation"] = i
		_motion_touch()
	)
	_row(motion_box, "插值", motion_interp_option)

	_section_title(box, "视图")
	snap_option = OptionButton.new()
	snap_option.add_theme_font_size_override("font_size", 14)
	for i in SNAP_OPTIONS.size():
		snap_option.add_item(SNAP_OPTIONS[i][0], i)
	snap_option.selected = snap_idx
	snap_option.item_selected.connect(func(i: int) -> void:
		snap_idx = i
		_queue_draw()
		_update_status()
	)
	_row(box, "吸附", snap_option)

	# 绘制比例：轨道整体等比放大/缩小（不改判定）
	var draw_row := UIKit.hbox(box, 8)
	var dl := UIKit.label(draw_row, "绘制", 13, UIKit.DIM)
	dl.custom_minimum_size = Vector2(56, 0)
	scale_slider = HSlider.new()
	scale_slider.min_value = 0.8
	scale_slider.max_value = 2.0
	scale_slider.step = 0.05
	scale_slider.value = view_scale
	scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale_slider.custom_minimum_size = Vector2(0, 30)
	UIKit.style_slider(scale_slider)
	draw_row.add_child(scale_slider)
	scale_value = UIKit.label(draw_row, "x%.2f" % view_scale, 13, UIKit.TEXT)
	scale_value.custom_minimum_size = Vector2(52, 0)
	scale_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	scale_slider.value_changed.connect(func(v: float) -> void:
		view_scale = v
		scale_value.text = "x%.2f" % v
		_clamp_scroll()
		_queue_draw()
	)

	# 折叠：谱面信息
	info_btn = UIKit.button(box, "谱面信息 ▸", Vector2(0, 34), 13)
	info_btn.pressed.connect(func() -> void: _toggle_info())
	info_box = UIKit.vbox(box, 8)
	info_box.visible = false

	title_edit = _line_edit("title")
	_row(info_box, "曲名", title_edit)
	artist_edit = _line_edit("artist")
	_row(info_box, "作者", artist_edit)
	id_edit = _line_edit("id")
	_row(info_box, "ID", id_edit)

	bpm_spin = _spin(40, 400, 120, 0.1)
	_row(info_box, "BPM", bpm_spin)
	approach_spin = _spin(0.4, 4.0, 1.2, 0.1)
	_row(info_box, "下落时长（秒）", approach_spin)
	perfect_spin = _spin(20, 120, 80, 1)
	_row(info_box, "Perfect", perfect_spin)
	good_spin = _spin(60, 250, 140, 1)
	_row(info_box, "Good", good_spin)
	bpm_spin.value_changed.connect(func(_v: float) -> void:
		_touch()
		_queue_draw()
	)
	approach_spin.value_changed.connect(func(_v: float) -> void: _touch())
	perfect_spin.value_changed.connect(func(_v: float) -> void: _touch())
	good_spin.value_changed.connect(func(_v: float) -> void: _touch())

	# ---------------- 血日关（白穗专用面板） ----------------
	hp_section = UIKit.vbox(box, 6)
	_section_title(hp_section, "血日关 · 数值与事件")
	for f in HP_FIELDS:
		var key := str(f[0])
		var sp := _spin(float(f[2]), float(f[3]), float(hp_cfg.get(key, f[4])), float(f[5]))
		sp.value_changed.connect(_on_hp_spin.bind(key))
		_row(hp_section, str(f[1]), sp)
		hp_spins[key] = sp

	var ev_row := UIKit.hbox(hp_section, 6)
	hp_event_type = OptionButton.new()
	hp_event_type.add_theme_font_size_override("font_size", 13)
	var ev_types := ["add", "set", "drain", "max"]
	for typ in ev_types:
		hp_event_type.add_item(Loc.t(str(HP_EVENT_LABEL[typ])))
	ev_row.add_child(hp_event_type)
	hp_event_value = _spin(-50.0, 200.0, 10.0, 0.5)
	hp_event_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ev_row.add_child(hp_event_value)
	var b_ev_add := UIKit.button(ev_row, "加", Vector2(56, 32), 13)
	b_ev_add.pressed.connect(_add_hp_event)

	hp_event_list = ItemList.new()
	hp_event_list.custom_minimum_size = Vector2(0, 132)
	hp_event_list.add_theme_font_size_override("font_size", 12)
	hp_section.add_child(hp_event_list)
	var b_ev_del := UIKit.button(hp_section, "删除选中事件", Vector2(0, 32), 13)
	b_ev_del.pressed.connect(_del_hp_event)
	var hp_hint := UIKit.label(hp_section,
		"事件将添加至播放头：add 加/减、set 强制设为指定血量、drain 修改每秒流失、max 修改上限。\n边缘红光对应特效轨中的「边缘红光」，强度与时长控制淡入淡出。",
		11, UIKit.DIM)
	hp_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	UIKit.label(box, "左键放置 / 右键删除 / 长条可拖拽或连续点击两次\n空格键试听 · Ctrl+滚轮缩放 · Shift+滚轮上下移动", 12, UIKit.DIM)
	save_label = UIKit.label(box, "", 11, UIKit.DIM)
	save_label.clip_text = true

## ---------------- 血日关 ----------------

func _on_hp_spin(v: float, key: String) -> void:
	hp_cfg[key] = v
	_touch()

func _refresh_hp_ui() -> void:
	if hp_section == null:
		return
	hp_section.visible = is_special
	for k in hp_spins.keys():
		(hp_spins[k] as SpinBox).set_value_no_signal(float(hp_cfg.get(k, 0.0)))
	_refresh_hp_list()

func _refresh_hp_list() -> void:
	if hp_event_list == null:
		return
	hp_event_list.clear()
	for e in hp_events:
		var typ := str(e["type"])
		hp_event_list.add_item("%s   %s  %s" % [
			_fmt_time(float(e["t"])), Loc.t(str(HP_EVENT_LABEL.get(typ, typ))), str(e["value"])])

func _add_hp_event() -> void:
	if hp_event_type == null:
		return
	var idx := hp_event_type.selected
	if idx < 0:
		return
	var typ: String = str(["add", "set", "drain", "max"][clampi(idx, 0, 3)])
	var t := _snap_time(cursor_time)
	for e in hp_events:
		if absf(float(e["t"]) - t) < 0.001 and str(e["type"]) == typ:
			e["value"] = hp_event_value.value
			_touch()
			_refresh_hp_list()
			_queue_draw()
			return
	hp_events.append({"t": t, "type": typ, "value": hp_event_value.value})
	hp_events.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	_touch()
	_refresh_hp_list()
	_queue_draw()

func _del_hp_event() -> void:
	if hp_event_list == null:
		return
	var sel := hp_event_list.get_selected_items()
	if sel.is_empty():
		return
	var order := hp_events.duplicate()
	order.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	var start := int(sel[sel.size() - 1])
	var e: Dictionary = order[start] if start < order.size() else {}
	var idx := hp_events.find(e)
	if idx >= 0:
		hp_events.remove_at(idx)
		_touch()
		_refresh_hp_list()
		_queue_draw()

## 白穗这类隐藏曲目直接写回目录里的谱面文件，不走 karazip
func _save_special() -> bool:
	var entry := ChartLoader.chart_entry(song, diff)
	var dir := str(song.get("dir", ""))
	if entry == "" or dir == "":
		_show_toast("无可写回的谱面路径。", UIKit.DANGER)
		return false
	var path := dir.path_join(entry)
	var text := ChartLoader.chart_to_text(
		notes_by_diff[diff], float(song.get("bpm", 120.0)), 0.0,
		effects_by_diff[diff], hp_cfg, hp_events, [], motion_by_diff.get(diff, {}))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_show_toast("写入失败：" + path, UIKit.DANGER)
		return false
	f.store_string(text)
	f.close()
	dirty = false
	_show_toast("已写回 %s · %d 键 / %d 血事件" % [path.get_file(), (notes_by_diff[diff] as Array).size(), hp_events.size()], UIKit.ACCENT)
	_update_status()
	_update_footer()
	return true

## ---------------- HMS 运动系统 ----------------

func _motion_payload(d := "") -> Dictionary:
	var key := diff if d == "" else d
	if not motion_by_diff.has(key) or not (motion_by_diff[key] is Dictionary):
		motion_by_diff[key] = {"spaces": [], "tracks": []}
	var payload: Dictionary = motion_by_diff[key]
	if not (payload.get("spaces", null) is Array):
		payload["spaces"] = []
	if not (payload.get("tracks", null) is Array):
		payload["tracks"] = []
	return payload

func _motion_default_parent(id: String) -> String:
	if id == "stage":
		return ""
	if id == "chart":
		return "stage"
	if id.begins_with("lane_"):
		return "chart"
	return "chart"

func _motion_default_type(id: String) -> String:
	if id == "stage":
		return "stage"
	if id == "chart":
		return "chart"
	if id.begins_with("lane_"):
		return "lane"
	return "free"

func _motion_find_space(id: String) -> Dictionary:
	for item in _motion_payload().get("spaces", []):
		if item is Dictionary and str(item.get("id", "")) == id:
			return item
	return {}

func _motion_space_data(id: String) -> Dictionary:
	var found := _motion_find_space(id)
	if not found.is_empty():
		return found
	return {
		"id": id,
		"parent": _motion_default_parent(id),
		"type": _motion_default_type(id),
		"transform": {
			"position": [0.0, 0.0],
			"rotation": 0.0,
			"scale": [1.0, 1.0],
			"skew": 0.0,
		},
	}

func _motion_upsert_space(id: String) -> Dictionary:
	var found := _motion_find_space(id)
	if not found.is_empty():
		return found
	var made := _motion_space_data(id)
	(_motion_payload()["spaces"] as Array).append(made)
	return made

func _motion_space_ids() -> Array:
	var out: Array = ["stage", "chart", "lane_0", "lane_1", "lane_2", "lane_3"]
	for item in _motion_payload().get("spaces", []):
		if item is Dictionary:
			var id := str(item.get("id", ""))
			if id != "" and not out.has(id):
				out.append(id)
	return out

func _motion_space_label(id: String) -> String:
	var kind := _motion_default_type(id)
	match kind:
		"stage":
			return "[STAGE] stage"
		"chart":
			return "[CHART] chart"
		"lane":
			return "[LANE] " + id
		_:
			return "[FREE] " + id

func _motion_refresh_spaces() -> void:
	if motion_space_list == null:
		return
	motion_syncing = true
	motion_space_list.clear()
	var ids := _motion_space_ids()
	var select := 0
	for i in ids.size():
		var id := str(ids[i])
		motion_space_list.add_item(_motion_space_label(id))
		motion_space_list.set_item_metadata(i, id)
		if id == motion_current_space:
			select = i
	if not ids.has(motion_current_space) and not ids.is_empty():
		motion_current_space = str(ids[0])
	motion_space_list.select(select)
	motion_syncing = false
	_motion_refresh_fields()

func _motion_refresh_fields() -> void:
	if motion_x_spin == null:
		return
	var space := _motion_space_data(motion_current_space)
	var tr: Dictionary = space.get("transform", {})
	if not (tr is Dictionary):
		tr = {}
	var pos := _motion_vec2(tr.get("position", [0.0, 0.0]))
	var scl := _motion_vec2(tr.get("scale", [1.0, 1.0]))
	motion_syncing = true
	motion_x_spin.set_value_no_signal(pos.x)
	motion_y_spin.set_value_no_signal(pos.y)
	motion_rot_spin.set_value_no_signal(rad_to_deg(float(tr.get("rotation", 0.0))))
	motion_scale_x_spin.set_value_no_signal(scl.x)
	motion_scale_y_spin.set_value_no_signal(scl.y)
	motion_skew_spin.set_value_no_signal(rad_to_deg(float(tr.get("skew", 0.0))))
	motion_syncing = false
	var track := _motion_find_track(motion_current_space)
	motion_interp_option.select(int(track.get("interpolation", 0)) if not track.is_empty() else 0)
	_motion_refresh_keyframes()

func _motion_vec2(raw) -> Vector2:
	if raw is Array and raw.size() >= 2:
		return Vector2(float(raw[0]), float(raw[1]))
	return Vector2.ZERO

func _motion_current_transform_dict() -> Dictionary:
	return {
		"position": [snappedf(motion_x_spin.value, 0.001), snappedf(motion_y_spin.value, 0.001)],
		"rotation": snappedf(deg_to_rad(motion_rot_spin.value), 0.0001),
		"scale": [snappedf(motion_scale_x_spin.value, 0.0001), snappedf(motion_scale_y_spin.value, 0.0001)],
		"skew": snappedf(deg_to_rad(motion_skew_spin.value), 0.0001),
	}

func _on_motion_space_selected(index: int) -> void:
	if motion_syncing or motion_space_list == null:
		return
	var id := str(motion_space_list.get_item_metadata(index))
	motion_current_space = id
	_motion_refresh_fields()

func _on_motion_base_changed(_v: float) -> void:
	if motion_syncing:
		return
	var space := _motion_upsert_space(motion_current_space)
	space["transform"] = _motion_current_transform_dict()
	_motion_touch()

func _motion_touch() -> void:
	motion_revision += 1
	motion_eval_rev = -1
	_mark_dirty()
	_queue_draw()

func _motion_find_track(space_id: String) -> Dictionary:
	for item in _motion_payload().get("tracks", []):
		if item is Dictionary and str(item.get("target", item.get("target_id", ""))) == space_id:
			return item
	return {}

func _motion_ensure_track(space_id: String) -> Dictionary:
	var found := _motion_find_track(space_id)
	if not found.is_empty():
		return found
	var track := {
		"id": space_id + "_motion",
		"target": space_id,
		"interpolation": 0,
		"enabled": true,
		"keyframes": [],
	}
	(_motion_payload()["tracks"] as Array).append(track)
	return track

func _motion_refresh_keyframes() -> void:
	if motion_kf_list == null:
		return
	motion_kf_list.clear()
	var track := _motion_find_track(motion_current_space)
	if track.is_empty():
		return
	var keys: Array = track.get("keyframes", [])
	var sorted: Array = keys.duplicate(true)
	sorted.sort_custom(func(a, b): return float(a.get("t", 0.0)) < float(b.get("t", 0.0)))
	for i in sorted.size():
		var k: Dictionary = sorted[i]
		var tr: Dictionary = k.get("transform", {})
		var pos := _motion_vec2(tr.get("position", [0.0, 0.0]))
		motion_kf_list.add_item("%s  X%.0f Y%.0f" % [_fmt_time(float(k.get("t", 0.0))), pos.x, pos.y])
		motion_kf_list.set_item_metadata(i, float(k.get("t", 0.0)))

func _motion_add_keyframe() -> void:
	var track := _motion_ensure_track(motion_current_space)
	var keys: Array = track["keyframes"]
	var t := snappedf(maxf(cursor_time, 0.0), 0.001)
	var kept: Array = []
	for k in keys:
		if k is Dictionary and absf(float(k.get("t", 0.0)) - t) > 0.0005:
			kept.append(k)
	kept.append({"t": t, "transform": _motion_current_transform_dict()})
	kept.sort_custom(func(a, b): return float(a.get("t", 0.0)) < float(b.get("t", 0.0)))
	track["keyframes"] = kept
	_motion_touch()
	_motion_refresh_keyframes()

func _motion_delete_keyframe() -> void:
	var track := _motion_find_track(motion_current_space)
	if track.is_empty() or motion_kf_list == null or motion_kf_list.get_selected_items().is_empty():
		return
	var idx := int(motion_kf_list.get_selected_items()[0])
	if idx < 0:
		return
	var t := float(motion_kf_list.get_item_metadata(idx))
	var kept: Array = []
	for k in track.get("keyframes", []):
		if k is Dictionary and absf(float(k.get("t", 0.0)) - t) > 0.0005:
			kept.append(k)
	track["keyframes"] = kept
	_motion_touch()
	_motion_refresh_keyframes()

func _create_free_space() -> void:
	var n := 1
	while _motion_space_ids().has("free_%d" % n):
		n += 1
	var id := "free_%d" % n
	var space := {
		"id": id,
		"parent": "chart",
		"type": "free",
		"transform": {
			"position": [0.0, 0.0],
			"rotation": 0.0,
			"scale": [1.0, 1.0],
			"skew": 0.0,
		},
	}
	(_motion_payload()["spaces"] as Array).append(space)
	motion_current_space = id
	_motion_touch()
	_motion_refresh_spaces()
	_show_toast("已创建自由参考系 " + id + "，选中音符后可绑定。", UIKit.ACCENT)

func _delete_motion_space() -> void:
	if motion_current_space in ["stage", "chart", "lane_0", "lane_1", "lane_2", "lane_3"]:
		_show_toast("默认参考系不能删除。", UIKit.DIM)
		return
	var id := motion_current_space
	var spaces: Array = _motion_payload()["spaces"]
	for i in range(spaces.size() - 1, -1, -1):
		if spaces[i] is Dictionary and str(spaces[i].get("id", "")) == id:
			spaces.remove_at(i)
	var tracks: Array = _motion_payload()["tracks"]
	for i in range(tracks.size() - 1, -1, -1):
		if tracks[i] is Dictionary and str(tracks[i].get("target", "")) == id:
			tracks.remove_at(i)
	for n in notes_by_diff.get(diff, []):
		var motion = n.get("motion", {})
		if motion is Dictionary and str(motion.get("space", "")) == id:
			n.erase("motion")
	motion_current_space = "chart"
	_motion_touch()
	_motion_refresh_spaces()
	_show_toast("已删除 " + id + "，相关音符回到默认轨道。", UIKit.DIM)

func _assign_motion_to_selected() -> void:
	var picked := _selected_notes()
	if picked.is_empty():
		_show_toast("先框选或点选音符，再绑定参考系。", UIKit.DIM)
		return
	var id := motion_current_space
	for n in picked:
		if id == "lane_%d" % int(n.get("lane", 0)):
			n.erase("motion")
		else:
			n["motion"] = {"space": id}
	_motion_touch()
	_show_toast("已把 %d 个音符绑定到 %s（判定 lane 不变）。" % [picked.size(), id], UIKit.ACCENT)

func _motion_evaluator() -> MotionEvaluator:
	if motion_eval_cache != null and motion_eval_rev == motion_revision:
		return motion_eval_cache
	motion_eval_cache = MotionChartAdapter.build({"motion": _motion_payload()})
	motion_eval_rev = motion_revision
	return motion_eval_cache

func _motion_transform_for(note: Dictionary) -> Transform2D:
	var payload := _motion_payload()
	if (payload.get("spaces", []) as Array).is_empty() and (payload.get("tracks", []) as Array).is_empty():
		return Transform2D.IDENTITY
	return _motion_evaluator().evaluate_note_transform(note, float(note.get("t", 0.0)))

func _toggle_info() -> void:
	info_box.visible = not info_box.visible
	info_btn.text = "谱面信息 " + ("▾" if info_box.visible else "▸")

func _toggle_fx() -> void:
	fx_box.visible = not fx_box.visible
	fx_btn.text = "特效设置 " + ("▾" if fx_box.visible else "▸")

## 分组标题：一条短线 + 小字，把右侧栏切成几段，别堆成一坨
func _section_title(parent: Node, text: String) -> void:
	var l := UIKit.label(parent, text, 12, UIKit.ACCENT)
	var line := ColorRect.new()
	line.color = Color(UIKit.LINE, 0.85)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)

func _diff_label(d: String) -> String:
	return "%s Lv.%d" % [Loc.t(str(diff_names.get(d, str(d).to_upper()))), int(levels.get(d, 3))]

func _build_diff_buttons() -> void:
	if diff_row == null:
		return
	for c in diff_row.get_children():
		c.queue_free()
	diff_buttons.clear()
	for d in diff_ids:
		var b := UIKit.button(diff_row, _diff_label(d), Vector2(0, 36), 14)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		var id: String = str(d)
		b.pressed.connect(func() -> void: _switch_diff(id))
		diff_buttons[id] = b

func _set_tool(key: String) -> void:
	tool = key
	for k in tool_buttons.keys():
		UIKit.set_button_active(tool_buttons[k], k == key)
	hold_pending.clear()
	_queue_draw()

# ---------------- 竖屏预览 / 手动输入 ----------------

func _view_btn_text() -> String:
	return "竖屏预览：开" if portrait else "竖屏预览：关"

func _rec_btn_text() -> String:
	return "手动输入：开" if recording else "手动输入：关"

func _toggle_portrait() -> void:
	portrait = not portrait
	hold_pending.clear()
	rec_pending.clear()
	v_drag = false
	view_start = maxf(cursor_time - (0.6 if portrait else _view_span() * 0.25), 0.0)
	if view_btn != null:
		view_btn.text = _view_btn_text()
	_queue_draw()
	_update_status()

func _toggle_recording() -> void:
	recording = not recording
	rec_pending.clear()
	if rec_btn != null:
		rec_btn.text = _rec_btn_text()
	if recording:
		_show_toast("手动输入：开启 —— 播放中按 DFJK / 方向键放置音符，按住可生成长条（黄键不录入）。", UIKit.ACCENT)
	_queue_draw()

## 竖屏：中间一条竖着的四轨，时间自上而下
func _v_rect() -> Rect2:
	var w := canvas.size.x if canvas != null else 800.0
	var h := canvas.size.y if canvas != null else 600.0
	var sw := minf(w * 0.56, 460.0)
	return Rect2(Vector2((w - sw) * 0.5, v_top), Vector2(sw, maxf(h - v_top - 18.0, 60.0)))

func _v_lane_w() -> float:
	return _v_rect().size.x / 4.0

func _v_span() -> float:
	return maxf(_v_rect().size.y / maxf(v_pps, 1.0), 0.2)

## 和游玩同一个方向：未来在判定线上方，时间往前走 = 音符往下掉、掉到播放头就过线
func _v_play_y() -> float:
	return v_top + _v_rect().size.y * 0.66

func _v_y_at(t: float) -> float:
	return _v_play_y() - (t - cursor_time) * v_pps

func _v_time_at(y: float) -> float:
	return cursor_time + (_v_play_y() - y) / maxf(v_pps, 1.0)

func _v_lane_at_x(x: float) -> int:
	var r := _v_rect()
	if x < r.position.x or x > r.end.x:
		return -1
	return clampi(int((x - r.position.x) / _v_lane_w()), 0, 3)

func _v_fx_rect() -> Rect2:
	var r := _v_rect()
	return Rect2(Vector2(r.end.x + 12.0, r.position.y), Vector2(34.0, r.size.y))

## 录制时刻：播放中用音频时间，暂停时用播放头
func _rec_time() -> float:
	return _audio_time() if playing else cursor_time

func _rec_down(lane: int) -> void:
	if not recording or lane < 0 or lane > 3:
		return
	if rec_pending.has(lane):
		return
	var t := _snap_time(maxf(_rec_time(), 0.0))
	rec_pending[lane] = t
	if add_note(t, lane, "tap"):
		_queue_draw()
		_update_status()

func _rec_up(lane: int) -> void:
	if not rec_pending.has(lane):
		return
	var t0 := float(rec_pending[lane])
	rec_pending.erase(lane)
	var t1 := _snap_time(maxf(_rec_time(), t0 + 0.001))
	if t1 - t0 >= 0.12:
		# 按住不放 → 由点按升级成长条
		remove_note_at(t0, lane)
		add_note(t0, lane, "hold", t1)
	_queue_draw()
	_update_status()

## 一行「标签 + 控件」，控件占满剩余宽度
func _row(parent: Node, label_text: String, control: Control) -> HBoxContainer:
	var h := UIKit.hbox(parent, 8)
	var l := UIKit.label(h, label_text, 13, UIKit.DIM)
	l.custom_minimum_size = Vector2(56, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(control)
	return h

func _labeled_spin(text: String, control: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l := UIKit.label(v, text, 10, UIKit.DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(control)
	return v

func _line_edit(key: String) -> LineEdit:
	var e := LineEdit.new()
	e.add_theme_font_size_override("font_size", 13)
	e.custom_minimum_size = Vector2(0, 32)
	e.text_changed.connect(func(t: String) -> void:
		song[key] = t
		_touch()
	)
	return e

func _spin(min_v: float, max_v: float, val: float, step_v: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.value = val
	s.custom_minimum_size = Vector2(0, 32)
	return s

# ---------------- 曲目载入 ----------------

func _refresh_song_option() -> void:
	song_option.clear()
	for s in Game.songs:
		var zi := str(s.get("karazip", ""))
		var tag := Loc.t("editor.custom") + " · " if (str(s.get("source", "dir")) == "karazip" and not zi.begins_with("res://")) else Loc.t("editor.builtin") + " · "
		song_option.add_item(tag + str(s.get("title", "未命名")))
	if Game.songs.is_empty():
		song_option.add_item("（无曲目）")
		song_option.disabled = true
	else:
		song_option.disabled = false

func _on_song_selected(index: int) -> void:
	if index < 0 or index >= Game.songs.size():
		return
	load_song(Game.songs[index])

## 载入一首曲目（目录或 karazip），返回是否成功
func load_song(s: Dictionary) -> bool:
	if not _confirm_discard():
		return false
	_stop_audio()
	song = s.duplicate(true)
	diff_ids = ChartLoader.difficulty_list(song)
	if diff_ids.is_empty():
		diff_ids = ["ez", "hd"]
	notes_by_diff = {}
	effects_by_diff = {}
	motion_by_diff = {}
	for d in diff_ids:
		notes_by_diff[d] = []
		effects_by_diff[d] = []
		motion_by_diff[d] = {"spaces": [], "tracks": []}
	audio_bytes = PackedByteArray()
	audio_entry = str(s.get("audio", ""))
	cover_bytes = PackedByteArray()
	cover_entry = str(s.get("cover", ""))
	source_path = str(s.get("karazip", ""))
	duration = float(s.get("duration", 0.0))
	is_special = str(s.get("dir", "")).begins_with("res://songs/_boss")
	select_all = false
	splice_a = float(s.get("splice_a", 0.0))
	splice_noise = float(s.get("splice_noise", 0.0))
	seg_phase = "a"
	noise_started = false
	view_start = 0.0
	cursor_time = 0.0
	playing = false
	dirty = false
	scroll_y = 0.0
	hold_pending.clear()
	dragging = false

	if str(s.get("source", "dir")) == "karazip":
		var read := Karazip.read_all(source_path)
		if not bool(read["ok"]):
			_show_toast("曲包读取失败：" + str(read["error"]), UIKit.DANGER)
			return false
		var files: Dictionary = read["files"]
		if files.has(audio_entry):
			audio_bytes = files[audio_entry]
		if cover_entry != "" and files.has(cover_entry):
			cover_bytes = files[cover_entry]
	else:
		var dir := str(s.get("dir", ""))
		if audio_entry != "" and FileAccess.file_exists(dir.path_join(audio_entry)):
			audio_bytes = FileAccess.get_file_as_bytes(dir.path_join(audio_entry))
		if cover_entry != "" and FileAccess.file_exists(dir.path_join(cover_entry)):
			cover_bytes = FileAccess.get_file_as_bytes(dir.path_join(cover_entry))

	audio_stream = Karazip.audio_from_bytes(audio_bytes, audio_entry)
	if audio_stream == null:
		_show_toast("音频加载失败：" + audio_entry, UIKit.DANGER)
		return false
	if audio == null:
		_ensure_audio_player()
	audio.stream = audio_stream
	if is_special:
		_ensure_splice_audio()
	if duration <= 0.0:
		duration = audio_stream.get_length()
	_load_wave_cache()

	for d in diff_ids:
		var raw := ChartLoader.load_chart_raw(song, str(d))
		notes_by_diff[d] = raw["notes"] if bool(raw["ok"]) else []
		effects_by_diff[d] = raw.get("effects", []) if bool(raw["ok"]) else []
		motion_by_diff[d] = raw.get("motion", {"spaces": [], "tracks": []}) if bool(raw["ok"]) else {"spaces": [], "tracks": []}
		if bool(raw["ok"]) and str(d) == str(diff_ids[0]):
			# 谱面自带 bpm 时优先用它
			var cbpm := float(raw.get("bpm", 0.0))
			if cbpm > 0.0:
				song["bpm"] = cbpm
	diff = ""
	for d in diff_ids:
		if not (notes_by_diff[d] as Array).is_empty():
			diff = str(d)
			break
	if diff == "":
		diff = str(diff_ids[0])
	fx_sel = -1
	motion_current_space = "chart"
	motion_revision += 1
	motion_eval_rev = -1
	_motion_refresh_spaces()
	# 血日关：hp / hp_events 跟着谱面文件走（白穗专用）
	var hraw := ChartLoader.load_chart_raw(song, diff)
	hp_cfg = hraw.get("hp", {}) if hraw.get("hp", null) is Dictionary else {}
	hp_events = hraw.get("hp_events", [])
	if hp_cfg.is_empty():
		hp_cfg = (ChartLoader.HP_DEFAULTS as Dictionary).duplicate()
	for k in ChartLoader.EDGE_DEFAULTS.keys():
		if not hp_cfg.has(k):
			hp_cfg[k] = ChartLoader.EDGE_DEFAULTS[k]
	_refresh_hp_ui()
	levels = {}
	var loaded_diffs: Dictionary = song.get("difficulties", {})
	for d in diff_ids:
		var dd = loaded_diffs.get(d, {})
		var lv: int = int({"ez": 3, "hd": 8, "in": 12}.get(str(d), 5))
		if dd is Dictionary:
			if dd.has("level"):
				lv = int(float(dd["level"]))
			if str(dd.get("name", "")) != "":
				diff_names[d] = str(dd["name"])
		levels[d] = lv
	_build_diff_buttons()
	_update_meta_fields()
	_queue_draw()
	_update_status()
	_update_footer()
	save_path = _default_save_path()
	# 外部入口（白穗 / 向导恢复）直接 load_song 时，把顶栏下拉同步到当前曲目
	if song_option != null and not is_special:
		var want_id := str(song.get("id", ""))
		for i in Game.songs.size():
			if str((Game.songs[i] as Dictionary).get("id", "")) == want_id:
				song_option.select(i)
				break
	# 隐藏曲目不在曲库里，顶栏直接标成它自己的名字
	if is_special:
		song_option.clear()
		song_option.add_item("隐藏 · " + str(s.get("title", "白穗")))
		song_option.disabled = true
	_show_toast("已载入：" + str(s.get("title", "")), UIKit.ACCENT)
	_reset_undo()
	return true

## 读取 assets/waveforms/<id>.json。只做只读缓存，不参与判定；
## 时长与当前曲目差超过 1 秒就判为同名不同曲，宁可不画也不画错。
func _load_wave_cache() -> void:
	wave_peaks = PackedFloat32Array()
	wave_duration = 0.0
	wave_loaded = false
	var id := str(song.get("id", "")).strip_edges()
	if id == "" or id.contains("/") or id.contains("\\") or id.contains(".."):
		return
	var path := "res://assets/waveforms/%s.json" % id
	if not FileAccess.file_exists(path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return
	var cache_dur := float(parsed.get("duration", 0.0))
	if absf(cache_dur - duration) > 1.0:
		return
	var raw = parsed.get("peaks", [])
	if not (raw is Array) or (raw as Array).is_empty():
		return
	var peaks := PackedFloat32Array()
	peaks.resize((raw as Array).size())
	for i in (raw as Array).size():
		peaks[i] = clampf(float(raw[i]), 0.0, 1.0)
	wave_peaks = peaks
	wave_duration = cache_dur
	wave_loaded = true

func _default_save_path() -> String:
	var id := str(song.get("id", "song")).strip_edges()
	if id == "":
		id = "song"
	return Game.writable_songs_dir().path_join(id + ".karazip")

func _update_meta_fields() -> void:
	if title_edit != null:
		title_edit.text = str(song.get("title", ""))
	if artist_edit != null:
		artist_edit.text = str(song.get("artist", ""))
	if id_edit != null:
		id_edit.text = str(song.get("id", ""))
	if bpm_spin != null:
		bpm_spin.value = float(song.get("bpm", 120.0))
	if approach_spin != null:
		approach_spin.value = float(song.get("approach", 1.2))
	var w := Judge.windows_for_song(song)
	if perfect_spin != null:
		perfect_spin.value = float(w["perfect_ms"])
	if good_spin != null:
		good_spin.value = float(w["good_ms"])
	var diffs: Dictionary = song.get("difficulties", {})
	if level_option != null:
		level_option.select(clampi(int(levels.get(diff, 3)) - 1, 0, 14))
	_update_diff_buttons()

func _update_diff_buttons() -> void:
	for k in diff_buttons.keys():
		var b: Button = diff_buttons[k]
		b.text = _diff_label(str(k))
		b.add_theme_color_override("font_color", UIKit.ACCENT if str(k) == diff else UIKit.DIM)

func _switch_diff(d: String) -> void:
	if d == diff or not notes_by_diff.has(d):
		return
	if level_option != null:
		levels[diff] = int(level_option.selected) + 1
	diff = d
	hold_pending.clear()
	select_all = false
	fx_sel = -1
	motion_current_space = "chart"
	motion_revision += 1
	motion_eval_rev = -1
	_motion_refresh_spaces()
	_update_meta_fields()
	_queue_draw()
	_update_status()
	_update_footer()

# ---------------- 音频 ----------------

func _ensure_audio_player() -> void:
	if audio != null:
		return
	audio = AudioStreamPlayer.new()
	audio.volume_db = -6.0
	audio.finished.connect(_on_audio_finished)
	add_child(audio)
	Game.apply_mute()

## 白穗的另外两轨：B 曲 + 白噪（跟 play.gd 同一套拼接时间轴）
func _ensure_splice_audio() -> void:
	if not is_special:
		return
	if audio2 == null:
		audio2 = AudioStreamPlayer.new()
		audio2.volume_db = -6.0
		add_child(audio2)
		var bpath := str(song.get("dir", "")).path_join(str(song.get("audio2", "")))
		if FileAccess.file_exists(bpath):
			audio2.stream = load(bpath)
	if sp_noise == null:
		sp_noise = AudioStreamPlayer.new()
		sp_noise.volume_db = -7.0
		sp_noise.stream = _make_noise()
		add_child(sp_noise)

func _make_noise() -> AudioStreamWAV:
	var rate := 44100
	var frames := rate * 2
	var data := PackedByteArray()
	data.resize(frames * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261205
	var prev := 0.0
	for i in frames:
		var v := rng.randf_range(-1.0, 1.0) * 0.30 + prev * 0.52
		prev = v
		var s := int(clampf(v, -1.0, 1.0) * 32000.0)
		for c in 2:
			var o := (i * 2 + c) * 2
			data[o] = s & 0xFF
			data[o + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = frames
	return wav

func _b_start() -> float:
	return splice_a + splice_noise

func _toggle_play() -> void:
	if audio_stream == null:
		_show_toast("无可播放的音频。", UIKit.GOLD)
		return
	if playing:
		_stop_audio()
		return
	if audio == null:
		_ensure_audio_player()
	if is_special:
		_ensure_splice_audio()
	playing = true
	noise_started = false
	_start_segment(cursor_time)
	_queue_draw()

## 从 t 开始放：按拼接段落选轨
func _start_segment(t: float) -> void:
	_stop_sources()
	if not is_special or splice_a <= 0.01:
		seg_phase = "a"
		audio.stream = audio_stream
		audio.play(clampf(t, 0.0, maxf(audio_stream.get_length() - 0.02, 0.0)))
		return
	if t < splice_a - 0.02:
		seg_phase = "a"
		audio.stream = audio_stream
		audio.play(clampf(t, 0.0, maxf(audio_stream.get_length() - 0.02, 0.0)))
	elif t < _b_start() - 0.02:
		seg_phase = "n"
		seg_base = t
		seg_ms = Time.get_ticks_msec()
		if sp_noise != null and sp_noise.stream != null:
			sp_noise.play(fmod(t - splice_a, 2.0))
	elif audio2 != null and audio2.stream != null:
		seg_phase = "b"
		audio2.play(clampf(t - _b_start(), 0.0, maxf(audio2.stream.get_length() - 0.02, 0.0)))
	else:
		seg_phase = "b"

func _stop_sources() -> void:
	for p in [audio, audio2, sp_noise]:
		if p != null and (p as AudioStreamPlayer).playing:
			(p as AudioStreamPlayer).stop()

func _stop_audio() -> void:
	if playing:
		cursor_time = _audio_time()
	playing = false
	_stop_sources()
	_queue_draw()

func _on_audio_finished() -> void:
	if is_special and seg_phase == "a":
		cursor_time = splice_a
		_start_segment(splice_a + 0.01)
		return
	if is_special and seg_phase == "b":
		cursor_time = duration
		playing = false
		_queue_draw()
		return
	playing = false
	cursor_time = duration
	_queue_draw()

func _audio_time() -> float:
	if not playing:
		return cursor_time
	if is_special and splice_a > 0.01:
		match seg_phase:
			"a":
				if audio == null or not audio.playing:
					return cursor_time
				var ta := audio.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
				return clampf(ta, 0.0, minf(splice_a, maxf(duration, 0.0)))
			"n":
				return clampf(seg_base + float(Time.get_ticks_msec() - seg_ms) / 1000.0, 0.0, _b_start())
			_:
				if audio2 == null or not audio2.playing:
					return cursor_time
				var tb := audio2.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
				return clampf(_b_start() + tb, 0.0, maxf(duration, 0.0))
	if audio == null or not audio.playing:
		return cursor_time
	var t := audio.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	return clampf(t, 0.0, maxf(duration, 0.0))

# ---------------- 时间轴绘制 ----------------

func _process(delta: float) -> void:
	if playing:
		cursor_time = _audio_time()
		# 拼接段落切换（A → 白噪 → B）
		if is_special and splice_a > 0.01:
			if seg_phase == "a" and cursor_time >= splice_a - 0.03:
				_start_segment(splice_a + 0.01)
			elif seg_phase == "n" and cursor_time >= _b_start() - 0.03:
				_start_segment(_b_start() + 0.01)
			elif seg_phase == "b" and cursor_time >= duration - 0.05:
				_stop_audio()
		_follow_playhead()
		_update_footer()
		canvas.queue_redraw()
	_tick_autosave(delta)

func _follow_playhead() -> void:
	if portrait:
		return   # 竖屏播放头固定，谱面从上面掉下来
	var span := _view_span()
	if cursor_time > view_start + span * 0.82 or cursor_time < view_start:
		view_start = maxf(cursor_time - span * 0.25, 0.0)

func _view_span() -> float:
	return maxf(canvas.size.x / pps, 0.1) if canvas != null else 1.0

func _queue_draw() -> void:
	if canvas != null:
		canvas.queue_redraw()
	_sync_bars()

## 滚动条与内部状态双向同步：拖条 → 改 view_start / scroll_y；改状态 → 条子跟着走
func _sync_bars() -> void:
	if canvas == null:
		return
	var row_h := _lane_row_height()
	_syncing_bars = true
	if h_bar != null:
		h_bar.max_value = maxf(duration, 1.0)
		h_bar.page = maxf(_view_span(), 0.2)
		h_bar.set_value_no_signal(clampf(view_start, 0.0, maxf(duration, 1.0)))
	if v_bar != null:
		var visible := maxf(canvas.size.y - RULER_H - FX_TRACK_H, 1.0)
		var total := maxf(row_h * 4.0, visible)
		v_bar.max_value = total
		v_bar.page = visible
		v_bar.set_value_no_signal(clampf(scroll_y, 0.0, maxf(total - visible, 0.0)))
	_syncing_bars = false

func _on_h_bar(v: float) -> void:
	if _syncing_bars:
		return
	view_start = maxf(v, 0.0)
	if canvas != null:
		canvas.queue_redraw()

func _on_v_bar(v: float) -> void:
	if _syncing_bars:
		return
	scroll_y = maxf(v, 0.0)
	if canvas != null:
		canvas.queue_redraw()

func _snapshot() -> Dictionary:
	return {
		"notes": notes_by_diff.duplicate(true),
		"fx": effects_by_diff.duplicate(true),
		"motion": motion_by_diff.duplicate(true),
		"hp": hp_events.duplicate(true),
		"hp_cfg": hp_cfg.duplicate(true),
	}

func _reset_undo() -> void:
	undo_stack.clear()
	redo_stack.clear()
	_undo_last = _snapshot()
	_undo_mark_ms = 0

## 所有谱面改动统一走这里：上一份快照进撤销栈。350ms 内的连续改动合并成一步（拖拽不会塞满栈）。
func _mark_dirty() -> void:
	if _undo_last.is_empty():
		_undo_last = _snapshot()
	elif Time.get_ticks_msec() - _undo_mark_ms > 350:
		undo_stack.append(_undo_last)
		if undo_stack.size() > 80:
			undo_stack.pop_front()
	_undo_last = _snapshot()
	redo_stack.clear()
	_undo_mark_ms = Time.get_ticks_msec()
	dirty = true

func _apply_snapshot(s: Dictionary) -> void:
	notes_by_diff = (s.get("notes", {}) as Dictionary).duplicate(true)
	effects_by_diff = (s.get("fx", {}) as Dictionary).duplicate(true)
	motion_by_diff = (s.get("motion", {}) as Dictionary).duplicate(true)
	hp_events = (s.get("hp", []) as Array).duplicate(true)
	hp_cfg = (s.get("hp_cfg", {}) as Dictionary).duplicate(true)
	motion_revision += 1
	motion_eval_rev = -1
	_motion_refresh_spaces()
	fx_sel = -1
	select_all = false
	hold_pending.clear()
	_refresh_hp_ui()
	_queue_draw()
	_update_status()
	_update_footer()

func _undo() -> void:
	if undo_stack.is_empty():
		_show_toast("没有可撤销的操作。", UIKit.DIM)
		return
	redo_stack.append(_snapshot())
	_apply_snapshot(undo_stack.pop_back())
	_undo_last = _snapshot()
	_undo_mark_ms = Time.get_ticks_msec()
	dirty = true
	_show_toast("已撤销。", UIKit.ACCENT)

func _redo() -> void:
	if redo_stack.is_empty():
		_show_toast("没有可重做的操作。", UIKit.DIM)
		return
	undo_stack.append(_snapshot())
	_apply_snapshot(redo_stack.pop_back())
	_undo_last = _snapshot()
	_undo_mark_ms = Time.get_ticks_msec()
	dirty = true
	_show_toast("已重做。", UIKit.ACCENT)

func _note_key(n: Dictionary) -> String:
	return "%.6f|%d|%s|%.6f" % [
		float(n.get("t", 0.0)), int(n.get("lane", 0)),
		str(n.get("type", "tap")), float(n.get("end", 0.0)),
	]

func _selected_notes() -> Array:
	var out: Array = []
	for n in notes_by_diff.get(diff, []):
		if sel_keys.has(_note_key(n)):
			out.append(n)
	return out

func _delete_selected() -> void:
	var arr: Array = notes_by_diff.get(diff, [])
	if sel_keys.is_empty():
		return
	var before := arr.size()
	arr.assign(arr.filter(func(n: Dictionary) -> bool: return not sel_keys.has(_note_key(n))))
	sel_keys.clear()
	box_selecting = false
	_mark_dirty()
	_queue_draw()
	_update_status()
	_update_footer()
	_show_toast("已删除 %d 个选中音符。" % (before - arr.size()), UIKit.DANGER)

func _copy_selected() -> void:
	var picked := _selected_notes()
	if picked.is_empty() and select_all:
		picked = (notes_by_diff.get(diff, []) as Array).duplicate(true)
	if picked.is_empty():
		_show_toast("先框选或全选音符，再复制。", UIKit.DIM)
		return
	picked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))
	var base := float(picked[0]["t"])
	clip_notes.clear()
	for n in picked:
		var c: Dictionary = n.duplicate(true)
		c["t"] = float(c["t"]) - base
		clip_notes.append(c)
	_show_toast("已复制 %d 个音符。" % clip_notes.size(), UIKit.ACCENT)

func _paste_clipboard() -> void:
	if clip_notes.is_empty():
		_show_toast("剪贴板为空。", UIKit.DIM)
		return
	var at := cursor_time
	if cursor_time <= 0.01:
		at = _snap_time(view_start)
	var n_add := 0
	for c in clip_notes:
		var t := _snap_time(at + float(c.get("t", 0.0)))
		var lane := int(c.get("lane", 0))
		var typ := str(c.get("type", "tap"))
		var end := _snap_time(at + float(c.get("end", 0.0))) if typ == "hold" else 0.0
		if add_note(t, lane, typ, end):
			n_add += 1
	sel_keys.clear()
	for c in clip_notes:
		var t := _snap_time(at + float(c.get("t", 0.0)))
		var lane := int(c.get("lane", 0))
		var typ := str(c.get("type", "tap"))
		var cend := _snap_time(at + float(c.get("end", 0.0))) if typ == "hold" else 0.0
		sel_keys["%.6f|%d|%s|%.6f" % [t, lane, typ, cend]] = true
	_queue_draw()
	_update_status()
	_update_footer()
	_show_toast("已粘贴 %d 个音符。" % n_add, UIKit.ACCENT)

func _finish_box_select() -> void:
	var arr: Array = notes_by_diff.get(diff, [])
	var x0 := minf(box_start.x, box_end.x)
	var x1 := maxf(box_start.x, box_end.x)
	var y0 := minf(box_start.y, box_end.y)
	var y1 := maxf(box_start.y, box_end.y)
	var t0 := view_start + x0 / pps
	var t1 := view_start + x1 / pps
	sel_keys.clear()
	for n in arr:
		var nx := (float(n["t"]) - view_start) * pps
		var row := _lane_row_height()
		var ny := RULER_H + FX_TRACK_H - scroll_y + int(n["lane"]) * row + row / 2.0
		var hit := nx >= x0 - 5 and nx <= x1 + 5 and ny >= y0 - 8 and ny <= y1 + 8
		if not hit and str(n.get("type", "tap")) == "hold":
			var ex := (float(n.get("end", n["t"])) - view_start) * pps
			hit = ex >= x0 - 5 and ex <= x1 + 5 and ny >= y0 - 8 and ny <= y1 + 8
		if hit:
			sel_keys[_note_key(n)] = true
	select_all = false
	box_selecting = false
	_queue_draw()
	_update_status()
	_show_toast("已选中 %d 个音符（Ctrl+C 复制 / Delete 删除）。" % sel_keys.size(), UIKit.ACCENT)

## 全选（Ctrl+A / 按钮）：只标记，按 Delete 才真删
func _select_all_notes() -> void:
	var arr: Array = notes_by_diff.get(diff, [])
	if arr.is_empty():
		_show_toast("当前难度暂无音符。", UIKit.DIM)
		return
	select_all = true
	sel_keys.clear()
	_show_toast("已全选 %d 个音符，按 Delete 删除。" % arr.size(), UIKit.ACCENT)
	_queue_draw()
	_update_status()

func _delete_all_notes() -> void:
	var arr: Array = notes_by_diff.get(diff, [])
	if arr.is_empty():
		_show_toast("当前难度暂无音符。", UIKit.DIM)
		return
	var n := arr.size()
	arr.clear()
	hold_pending.clear()
	select_all = false
	sel_keys.clear()
	_mark_dirty()
	_show_toast("已清空 %d 个音符。" % n, UIKit.DANGER)
	_queue_draw()
	_update_status()
	_update_footer()

func _beat_len() -> float:
	var bpm := maxf(float(song.get("bpm", 120.0)), 20.0)
	return 60.0 / bpm

func _snap_step() -> float:
	return _beat_len() * float(SNAP_OPTIONS[clampi(snap_idx, 0, SNAP_OPTIONS.size() - 1)][1])

func _snap_time(t: float) -> float:
	var s := _snap_step()
	if s <= 0.0:
		return t
	return roundf(t / s) * s

func _lane_row_height() -> float:
	var base := (maxf(canvas.size.y, 0.0) - RULER_H - FX_TRACK_H) / 4.0
	if base <= 0.0:
		base = LANE_H_MIN
	return maxf(base * view_scale, 32.0)

## 轨道按比例放大后可能超出画布，用垂直滚动兜住
func _clamp_scroll() -> void:
	if canvas == null:
		return
	var total := _lane_row_height() * 4.0
	var visible := maxf(canvas.size.y - RULER_H - FX_TRACK_H, 0.0)
	scroll_y = clampf(scroll_y, 0.0, maxf(total - visible, 0.0))

func _draw_wave_band(w: float) -> void:
	# 纯装饰：对称峰值包络 + 中心线 + 拍线底纹。只读缓存，不碰音频线程。
	var top := 16.0
	var bottom := 53.0
	var center := 34.5
	var half := 18.0
	if wave_peaks.is_empty() or wave_duration <= 0.01:
		if duration > 0.0:
			canvas.draw_string(ThemeDB.fallback_font, Vector2(w - 126, 13),
				Loc.t("editor.wave_missing"), HORIZONTAL_ALIGNMENT_RIGHT, 120, 10,
				Color(UIKit.DIM, 0.55))
		return
	canvas.draw_rect(Rect2(0, top, w, bottom - top), Color(1, 1, 1, 0.012))
	canvas.draw_line(Vector2(0, top), Vector2(w, top), Color(1, 1, 1, 0.04), 1.0)
	canvas.draw_line(Vector2(0, bottom), Vector2(w, bottom), Color(1, 1, 1, 0.045), 1.0)
	# 拍线底纹：与下方轨道同一条时间轴，但更淡
	var beat := _beat_len()
	var gt := _snap_time(view_start)
	var guard := 0
	while gt <= view_start + _view_span() and guard < 2000:
		var gx := (gt - view_start) * pps
		canvas.draw_line(Vector2(gx, top), Vector2(gx, bottom), Color(1, 1, 1, 0.032), 1.0)
		gt += beat
		guard += 1
	var n := wave_peaks.size()
	var top_pts := PackedVector2Array()
	var bot_pts := PackedVector2Array()
	var in_top := PackedVector2Array()
	var in_bot := PackedVector2Array()
	var x := 0.0
	while x <= w:
		var t := view_start + x / pps
		if t >= 0.0 and t <= wave_duration:
			var idx := clampi(int(t / wave_duration * n), 0, n - 1)
			var amp := clampf(pow(wave_peaks[idx], 0.40) * 1.15, 0.012, 1.0)
			var h := amp * half
			top_pts.append(Vector2(x, center - h))
			bot_pts.append(Vector2(x, center + h))
			in_top.append(Vector2(x, center - h * 0.56))
			in_bot.append(Vector2(x, center + h * 0.56))
		x += 2.0
	if top_pts.size() >= 3:
		var outer := PackedVector2Array()
		outer.append_array(top_pts)
		for i in range(bot_pts.size() - 1, -1, -1):
			outer.append(bot_pts[i])
		canvas.draw_colored_polygon(outer, Color("#3F8F88", 0.34))
		var inner := PackedVector2Array()
		inner.append_array(in_top)
		for i in range(in_bot.size() - 1, -1, -1):
			inner.append(in_bot[i])
		canvas.draw_colored_polygon(inner, Color("#9BF2E4", 0.26))
		canvas.draw_polyline(top_pts, Color("#79E6D6", 0.62), 1.0)
		canvas.draw_polyline(bot_pts, Color("#79E6D6", 0.62), 1.0)
	canvas.draw_line(Vector2(0, center), Vector2(w, center), Color("#B9FFF3", 0.22), 1.0)

func _draw_portrait_wave(r: Rect2) -> void:
	if wave_peaks.is_empty() or wave_duration <= 0.01:
		return
	var cx := r.position.x - 30.0
	var n := wave_peaks.size()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var in_l := PackedVector2Array()
	var in_r := PackedVector2Array()
	var y := r.position.y
	while y <= r.end.y:
		var t := _v_time_at(y)
		if t >= 0.0 and t <= wave_duration:
			var idx := clampi(int(t / wave_duration * n), 0, n - 1)
			var amp := clampf(pow(wave_peaks[idx], 0.40) * 1.15, 0.012, 1.0) * 20.0
			left.append(Vector2(cx - amp, y))
			right.append(Vector2(cx + amp, y))
			in_l.append(Vector2(cx - amp * 0.56, y))
			in_r.append(Vector2(cx + amp * 0.56, y))
		y += 2.0
	if left.size() >= 3:
		var outer := PackedVector2Array()
		outer.append_array(left)
		for i in range(right.size() - 1, -1, -1):
			outer.append(right[i])
		canvas.draw_colored_polygon(outer, Color("#3F8F88", 0.34))
		var inner := PackedVector2Array()
		inner.append_array(in_l)
		for i in range(in_r.size() - 1, -1, -1):
			inner.append(in_r[i])
		canvas.draw_colored_polygon(inner, Color("#9BF2E4", 0.24))
		canvas.draw_polyline(left, Color("#79E6D6", 0.52), 1.0)
		canvas.draw_polyline(right, Color("#79E6D6", 0.52), 1.0)
	canvas.draw_line(Vector2(cx, r.position.y), Vector2(cx, r.end.y), Color("#B9FFF3", 0.16), 1.0)

func _draw_timeline() -> void:
	if portrait:
		_draw_portrait()
		return
	var w := canvas.size.x
	var h := canvas.size.y
	var beat := _beat_len()
	var step := _snap_step()
	var row_h := _lane_row_height()
	var lane_top := RULER_H + FX_TRACK_H - scroll_y
	canvas.draw_rect(Rect2(0, 0, w, h), Color("#050607"))

	# 轨道区（按比例缩放，可上下滚动）
	for i in 4:
		var y := lane_top + i * row_h
		if y > h or y + row_h < RULER_H + FX_TRACK_H:
			continue
		var y0 := maxf(y, RULER_H + FX_TRACK_H)
		var y1 := minf(y + row_h, h)
		var shade := Color(1, 1, 1, 0.02) if i % 2 == 0 else Color(0, 0, 0, 0.12)
		canvas.draw_rect(Rect2(0, y0, w, y1 - y0), shade)
		canvas.draw_line(Vector2(0, y), Vector2(w, y), Color(1, 1, 1, 0.06), 1.0)
		canvas.draw_string(ThemeDB.fallback_font, Vector2(6, y + row_h * 0.5 + 4), str(i + 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(UIKit.LANE_COLORS[i], 0.55))

	# 拍线 + 刻度文字
	var labels: Array = []
	var t0 := _snap_time(view_start)
	var t_end := view_start + _view_span()
	var t := t0
	var guard := 0
	while t <= t_end and guard < 4000:
		var x := (t - view_start) * pps
		var is_beat := absf(fmod(t + 0.0001, beat)) < 0.0005 or absf(fmod(t + 0.0001, beat) - beat) < 0.0005
		var is_bar := is_beat and absf(fmod(t / beat + 0.0001, 4.0)) < 0.001
		var col := Color(1, 1, 1, 0.035)
		var width := 1.0
		if is_beat:
			col = Color(1, 1, 1, 0.10)
		if is_bar:
			col = Color(1, 1, 1, 0.22)
			width = 2.0
			labels.append([x, _fmt_time(t)])
		canvas.draw_line(Vector2(x, RULER_H + FX_TRACK_H), Vector2(x, h), col, width)
		t += step
		guard += 1

	# 音符（点按 / 长条 / 黄键）
	var nh := minf(row_h * 0.46, 34.0)
	var nw := maxf(10.0 * view_scale, 8.0)
	for lane in 4:
		var y := lane_top + lane * row_h + row_h / 2.0
		if y < RULER_H + FX_TRACK_H - 24 or y > h + 24:
			continue
		for n in notes_by_diff[diff]:
			if int(n["lane"]) != lane:
				continue
			var x := (float(n["t"]) - view_start) * pps
			if x < -40 or x > w + 40:
				continue
			var col: Color = UIKit.LANE_COLORS[lane]
			var typ := str(n.get("type", "tap"))
			if sel_keys.has(_note_key(n)):
				canvas.draw_rect(Rect2(x - nw * 1.2, y - nh * 1.4, nw * 2.4, nh * 2.8),
					Color(UIKit.ACCENT, 0.95), false, 1.5)
			if select_all:
				# 全选态：每颗音符外面套一个红框，一眼看出「这些都会被删」
				canvas.draw_rect(Rect2(x - nw * 1.2, y - nh * 1.4, nw * 2.4, nh * 2.8),
					Color("#FF2B3A", 0.85), false, 1.0)
			if bool(n.get("forbidden", false)):
				# 不能按的特殊键：实心红块 + 白框 + 中间白杠
				var fh := maxf(nh * 0.9, 12.0)
				canvas.draw_rect(Rect2(x - nw / 2.0, y - fh / 2.0, nw, fh), Color("#FF2B3A"))
				canvas.draw_rect(Rect2(x - nw / 2.0, y - fh / 2.0, nw, fh), Color(1, 1, 1, 0.92), false, 1.0)
				canvas.draw_line(Vector2(x - nw * 0.32, y), Vector2(x + nw * 0.32, y), Color(1, 1, 1, 0.85), 1.0)
				continue
			if typ == "hold" and n.has("end"):
				var ex := (float(n["end"]) - view_start) * pps
				var bw := maxf(6.0 * view_scale, 5.0)
				canvas.draw_rect(Rect2(x, y - bw / 2.0, maxf(ex - x, bw), bw), Color(UIKit.HOLD, 0.28))
				canvas.draw_line(Vector2(x, y - bw / 2.0), Vector2(ex, y - bw / 2.0), Color(UIKit.HOLD, 0.55), 1.0)
				canvas.draw_line(Vector2(x, y + bw / 2.0), Vector2(ex, y + bw / 2.0), Color(UIKit.HOLD, 0.55), 1.0)
				canvas.draw_line(Vector2(x, y), Vector2(ex, y), Color(1, 1, 1, 0.35), 1.0)
				canvas.draw_line(Vector2(ex, y - bw), Vector2(ex, y + bw), Color(1, 1, 1, 0.85), 2.0)
				canvas.draw_rect(Rect2(x - nw / 2.0, y - nh / 2.0, nw, nh), col)
			elif typ == "catch":
				var cw := nw * 1.6
				canvas.draw_rect(Rect2(x - cw / 2.0, y - nh / 2.0, cw, nh), UIKit.HOLD)
				canvas.draw_rect(Rect2(x - cw / 2.0, y - nh / 2.0, cw, nh), Color(0, 0, 0, 0.7), false, 1.0)
			else:
				canvas.draw_rect(Rect2(x - nw / 2.0, y - nh / 2.0, nw, nh), col)
				canvas.draw_rect(Rect2(x - nw / 2.0, y - nh / 2.0, nw * 0.3, nh), Color(1, 1, 1, 0.35))

	# HMS 视觉预览：有 motion 的音符在原轨道旁画一颗变换后的幽灵，
	# 判定/编辑命中仍以原 lane + time 为准，避免“看起来在这里、判定在别处”。
	var motion_payload := _motion_payload()
	if not (motion_payload.get("spaces", []) as Array).is_empty() or not (motion_payload.get("tracks", []) as Array).is_empty():
		for n in notes_by_diff[diff]:
			if not (n.get("motion", {}) is Dictionary) or (n.get("motion", {}) as Dictionary).is_empty():
				continue
			var mlane := int(n.get("lane", 0))
			var mx := (float(n.get("t", 0.0)) - view_start) * pps
			var my := lane_top + mlane * row_h + row_h / 2.0
			if mx < -60 or mx > w + 60:
				continue
			var mt := _motion_transform_for(n)
			if mt.is_equal_approx(Transform2D.IDENTITY):
				continue
			var ghost_col: Color = UIKit.LANE_COLORS[mlane]
			canvas.draw_line(Vector2(mx, my), Vector2(mx + mt.origin.x, my + mt.origin.y), Color(UIKit.ACCENT, 0.22), 1.0)
			canvas.draw_set_transform(Vector2(mx + mt.origin.x, my + mt.origin.y), mt.get_rotation(), mt.get_scale())
			canvas.draw_rect(Rect2(-nw / 2.0, -nh / 2.0, nw, nh), Color(ghost_col, 0.5))
			canvas.draw_rect(Rect2(-nw / 2.0, -nh / 2.0, nw, nh), Color(UIKit.ACCENT, 0.8), false, 1.0)
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 框选矩形
	if box_selecting:
		var br := Rect2(
			Vector2(minf(box_start.x, box_end.x), minf(box_start.y, box_end.y)),
			Vector2(absf(box_end.x - box_start.x), absf(box_end.y - box_start.y)))
		canvas.draw_rect(br, Color(UIKit.ACCENT, 0.10))
		canvas.draw_rect(br, Color(UIKit.ACCENT, 0.85), false, 1.0)

	# 长条拖拽预览 / 两次点击的已选头
	if dragging and tool == "hold":
		var lane := clampi(int((drag_head.y - RULER_H + scroll_y) / row_h), 0, 3)
		var y := lane_top + lane * row_h + row_h / 2.0
		var x1 := drag_head.x
		var x2 := drag_current.x
		if absf(x2 - x1) > 2.0:
			canvas.draw_rect(Rect2(minf(x1, x2), y - nh / 3.0, absf(x2 - x1), nh * 0.66), Color(UIKit.HOLD, 0.18))
			canvas.draw_line(Vector2(minf(x1, x2), y), Vector2(maxf(x1, x2), y), Color(UIKit.HOLD, 0.7), 1.0)
	if not hold_pending.is_empty():
		var lane := int(hold_pending["lane"])
		var y := lane_top + lane * row_h + row_h / 2.0
		var x := (float(hold_pending["t"]) - view_start) * pps
		canvas.draw_rect(Rect2(x - nw, y - nh, nw * 2.0, nh * 2.0), Color(UIKit.ACCENT, 0.0), false, 1.0)

	# ---------- 特效轨（判定：起点 t、时长 duration，直接画成条） ----------
	canvas.draw_rect(Rect2(0, RULER_H, w, FX_TRACK_H), Color("#0A0E11"))
	canvas.draw_line(Vector2(0, RULER_H + FX_TRACK_H), Vector2(w, RULER_H + FX_TRACK_H), Color(1, 1, 1, 0.12), 1.0)
	canvas.draw_string(ThemeDB.fallback_font, Vector2(6, RULER_H + 12), "FX", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(UIKit.ACCENT, 0.7))
	var fx_list: Array = effects_by_diff[diff]
	for i in fx_list.size():
		var e: Dictionary = fx_list[i]
		var x0 := (float(e["t"]) - view_start) * pps
		var x1 := x0 + maxf(float(e.get("duration", 0.4)), 0.05) * pps
		if x1 < -20.0 or x0 > w + 20.0:
			continue
		var col := _fx_color(str(e["type"]))
		var y0 := RULER_H + 15.0
		var y1 := RULER_H + FX_TRACK_H - 4.0
		var sel := i == fx_sel
		canvas.draw_rect(Rect2(x0, y0, maxf(x1 - x0, 6.0), y1 - y0), Color(col, 0.42 if sel else 0.26))
		canvas.draw_rect(Rect2(x0, y0, maxf(x1 - x0, 6.0), y1 - y0), col if sel else Color(col, 0.7), false, 2.0 if sel else 1.0)
		# 两端把手
		canvas.draw_rect(Rect2(x0 - 1.5, y0, 3.0, y1 - y0), Color(1, 1, 1, 0.5))
		canvas.draw_rect(Rect2(x1 - 1.5, y0, 3.0, y1 - y0), Color(1, 1, 1, 0.5))
		if x1 - x0 > 52.0:
			canvas.draw_string(ThemeDB.fallback_font, Vector2(x0 + 6, y0 + 14),
				_fx_label(str(e["type"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.85))
		if sel:
			canvas.draw_line(Vector2(x0, RULER_H + FX_TRACK_H), Vector2(x0, h), Color(col, 0.25), 1.0)
	# 正在拖出来的新特效
	if fx_drag == "new":
		var ncol := _fx_color(_fx_type_of_option())
		var ny0 := RULER_H + 15.0
		var ny1 := RULER_H + FX_TRACK_H - 4.0
		var nx0 := (fx_drag_t0 - view_start) * pps
		var nx1 := nx0 + maxf(fx_drag_dur, 0.05) * pps
		canvas.draw_rect(Rect2(nx0, ny0, nx1 - nx0, ny1 - ny0), Color(ncol, 0.18))
		canvas.draw_rect(Rect2(nx0, ny0, nx1 - nx0, ny1 - ny0), Color(ncol, 0.85), false, 1.0)

	# 刻度条（盖住滚动出的轨道）
	canvas.draw_rect(Rect2(0, 0, w, RULER_H), Color("#0B0F11"))
	_draw_wave_band(w)
	canvas.draw_line(Vector2(0, RULER_H), Vector2(w, RULER_H), Color(1, 1, 1, 0.15), 1.0)
	for e in labels:
		canvas.draw_string(ThemeDB.fallback_font, Vector2(float(e[0]) + 3, 13),
			str(e[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UIKit.DIM)

	# 播放头
	var px := (cursor_time - view_start) * pps
	if px >= -2 and px <= w + 2:
		canvas.draw_line(Vector2(px, 0), Vector2(px, h), UIKit.ACCENT, 2.0)
		canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(px - 6, 0), Vector2(px + 6, 0), Vector2(px, 9),
		]), UIKit.ACCENT)

	# 血日关：拼接分段 + 血量事件标记（只在白穗里画）
	if is_special and splice_a > 0.01:
		for st in [splice_a, _b_start()]:
			var sx := (float(st) - view_start) * pps
			if sx >= -2.0 and sx <= w + 2.0:
				canvas.draw_dashed_line(Vector2(sx, 0), Vector2(sx, h), Color(1, 1, 1, 0.28), 1.0, 5.0)
		for ev in hp_events:
			var ex := (float(ev["t"]) - view_start) * pps
			if ex < -8.0 or ex > w + 8.0:
				continue
			var ecol := Color("#4FD2C2")
			match str(ev["type"]):
				"set": ecol = Color("#FF8A3D")
				"drain": ecol = Color("#FF2B3A")
				"max": ecol = Color("#B07CFF")
			canvas.draw_colored_polygon(PackedVector2Array([
				Vector2(ex, RULER_H - 13), Vector2(ex + 5, RULER_H - 7),
				Vector2(ex, RULER_H - 1), Vector2(ex - 5, RULER_H - 7),
			]), ecol)

	# 轨道放大后超出画布时，右侧显示细滚动条（Shift+滚轮滚动）
	var total := row_h * 4.0
	var visible := h - RULER_H - FX_TRACK_H
	if total > visible + 1.0:
		var track := Rect2(w - 7.0, RULER_H + 3.0, 4.0, visible - 6.0)
		canvas.draw_rect(track, Color(1, 1, 1, 0.06))
		var thumb_h := maxf(track.size.y * (visible / total), 24.0)
		var max_s := maxf(total - visible, 1.0)
		var ty := track.position.y + (track.size.y - thumb_h) * clampf(scroll_y / max_s, 0.0, 1.0)
		canvas.draw_rect(Rect2(track.position.x, ty, 4.0, thumb_h), Color(UIKit.ACCENT, 0.55))

	# 空谱提示
	if notes_by_diff[diff].is_empty():
		canvas.draw_string(ThemeDB.fallback_font, Vector2(w / 2.0 - 96, h / 2.0),
			"左键点击放置音符", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(UIKit.DIM, 0.6))

# ---------------- 竖屏绘制 / 交互 ----------------

func _draw_portrait() -> void:
	if canvas == null:
		return
	var w := canvas.size.x
	var h := canvas.size.y
	canvas.draw_rect(Rect2(0, 0, w, h), Color("#050607"))
	var r := _v_rect()
	var lane_w := _v_lane_w()
	var top := r.position.y
	var bot := r.end.y

	# 四轨
	canvas.draw_rect(r, Color("#080B0E"))
	for i in 4:
		var lx := r.position.x + i * lane_w
		if i % 2 == 0:
			canvas.draw_rect(Rect2(lx, top, lane_w, r.size.y), Color(1, 1, 1, 0.025))
		canvas.draw_line(Vector2(lx, top), Vector2(lx, bot), Color(1, 1, 1, 0.10), 1.0)
		canvas.draw_string(ThemeDB.fallback_font, Vector2(lx + 6, top + 15), str(i + 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(UIKit.LANE_COLORS[i], 0.55))
	canvas.draw_line(Vector2(r.end.x, top), Vector2(r.end.x, bot), Color(1, 1, 1, 0.10), 1.0)
	_draw_portrait_wave(r)

	# 拍线
	var beat := _beat_len()
	var step := _snap_step()
	var t := _snap_time(maxf(_v_time_at(bot), 0.0))
	var guard := 0
	while t <= _v_time_at(top) + step and guard < 4000:
		var y := _v_y_at(t)
		var is_beat := absf(fmod(t + 0.0001, beat)) < 0.0005
		var is_bar := is_beat and absf(fmod(t / beat + 0.0001, 4.0)) < 0.001
		var col := Color(1, 1, 1, 0.035)
		var lw := 1.0
		if is_beat:
			col = Color(1, 1, 1, 0.10)
		if is_bar:
			col = Color(1, 1, 1, 0.22)
			lw = 2.0
			canvas.draw_string(ThemeDB.fallback_font, Vector2(r.position.x - 62.0, y - 4), _fmt_time(t),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UIKit.DIM)
		canvas.draw_line(Vector2(r.position.x - 4, y), Vector2(r.end.x + 4, y), col, lw)
		t += step
		guard += 1

	# 音符
	var nh := 12.0
	for n in notes_by_diff[diff]:
		var lane := int(n["lane"])
		var cx := r.position.x + lane * lane_w + lane_w * 0.5
		var y := _v_y_at(float(n["t"]))
		var typ := str(n.get("type", "tap"))
		var nw := lane_w * 0.52
		if typ == "hold" and n.has("end"):
			var y2 := _v_y_at(float(n["end"]))
			if minf(y, y2) > bot + 40.0 or maxf(y, y2) < top - 40.0:
				continue
			canvas.draw_rect(Rect2(cx - nw * 0.4, minf(y, y2), nw * 0.8, maxf(absf(y2 - y), 3.0)),
				Color(UIKit.HOLD, 0.28))
			canvas.draw_line(Vector2(cx - nw * 0.4, y2), Vector2(cx + nw * 0.4, y2),
				Color(UIKit.HOLD, 0.65), 1.0)
			canvas.draw_rect(Rect2(cx - nw / 2.0, y - nh / 2.0, nw, nh), Color(UIKit.LANE_COLORS[lane]))
		elif typ == "catch":
			if y < top - 20.0 or y > bot + 20.0:
				continue
			canvas.draw_rect(Rect2(cx - nw * 0.8, y - nh / 2.0, nw * 1.6, nh), UIKit.HOLD)
			canvas.draw_rect(Rect2(cx - nw * 0.8, y - nh / 2.0, nw * 1.6, nh), Color(0, 0, 0, 0.6), false, 1.0)
		else:
			if y < top - 20.0 or y > bot + 20.0:
				continue
			canvas.draw_rect(Rect2(cx - nw / 2.0, y - nh / 2.0, nw, nh), Color(UIKit.LANE_COLORS[lane]))
			canvas.draw_rect(Rect2(cx - nw / 2.0, y - nh / 2.0, nw * 0.28, nh), Color(1, 1, 1, 0.3))

	# 正在拖的长条
	if v_drag:
		var cx2 := r.position.x + v_drag_lane * lane_w + lane_w * 0.5
		var ya := _v_y_at(v_drag_t)
		var yb := _v_y_at(maxf(_v_time_at(drag_current.y), 0.0))
		canvas.draw_rect(Rect2(cx2 - lane_w * 0.2, minf(ya, yb), lane_w * 0.4, maxf(absf(yb - ya), 2.0)),
			Color(UIKit.HOLD, 0.22))

	# 特效条（右侧细条）
	var fr := _v_fx_rect()
	canvas.draw_rect(fr, Color("#0A0E11"))
	canvas.draw_string(ThemeDB.fallback_font, Vector2(fr.position.x + 2, top - 6), "FX",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(UIKit.ACCENT, 0.7))
	var fx_arr: Array = effects_by_diff[diff]
	for i in fx_arr.size():
		var e: Dictionary = fx_arr[i]
		var y0 := _v_y_at(float(e["t"]))
		var hh := maxf(float(e.get("duration", 0.4)), 0.05) * v_pps
		if y0 + hh < top or y0 > bot:
			continue
		var col := _fx_color(str(e["type"]))
		var sel := i == fx_sel
		# 时长往「未来」方向（上方）延伸，和音符下落方向一致
		canvas.draw_rect(Rect2(fr.position.x, y0 - hh, fr.size.x, hh), Color(col, 0.45 if sel else 0.24))
		canvas.draw_rect(Rect2(fr.position.x, y0 - hh, fr.size.x, hh), col, false, 2.0 if sel else 1.0)

	# 播放头
	var py := _v_play_y()
	if py >= top - 2.0 and py <= bot + 2.0:
		canvas.draw_line(Vector2(r.position.x - 10.0, py), Vector2(fr.end.x, py), UIKit.ACCENT, 2.0)
		canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(r.position.x - 2.0, py), Vector2(r.position.x - 12.0, py - 6.0),
			Vector2(r.position.x - 12.0, py + 6.0),
		]), UIKit.ACCENT)

	if recording:
		canvas.draw_string(ThemeDB.fallback_font, Vector2(r.position.x, top - 6), "● 手动输入",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UIKit.DANGER)
	if notes_by_diff[diff].is_empty():
		canvas.draw_string(ThemeDB.fallback_font, Vector2(r.position.x + lane_w * 0.5, top + 70.0),
			"点击 / 按键放置音符", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(UIKit.DIM, 0.7))

func _v_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var dir := -1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			if mb.ctrl_pressed:
				v_pps = clampf(v_pps * (1.15 if dir > 0.0 else 1.0 / 1.15), 40.0, 900.0)
			else:
				_seek_to(clampf(cursor_time + dir * _v_span() * 0.12, 0.0, maxf(duration, 0.0)))
			_queue_draw()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var t := _snap_time(maxf(_v_time_at(mb.position.y), 0.0))
				if _v_fx_rect().grow(6.0).has_point(mb.position):
					_v_fx_click(t)
					return
				var lane := _v_lane_at_x(mb.position.x)
				if lane < 0:
					return
				if recording:
					v_rec_lane = lane
					_rec_down(lane)
					return
				if tool == "hold":
					v_drag = true
					v_drag_t = t
					v_drag_lane = lane
					_queue_draw()
				else:
					_place_note(t, lane)
			else:
				if v_drag:
					v_drag = false
					var t2 := _snap_time(maxf(_v_time_at(mb.position.y), 0.0))
					if absf(t2 - v_drag_t) >= 0.12:
						add_note(minf(v_drag_t, t2), v_drag_lane, "hold", maxf(v_drag_t, t2))
					_queue_draw()
				elif v_rec_lane >= 0:
					_rec_up(v_rec_lane)
					v_rec_lane = -1
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var t3 := maxf(_v_time_at(mb.position.y), 0.0)
			if _v_fx_rect().grow(6.0).has_point(mb.position):
				_v_fx_delete(t3)
				return
			var lane3 := _v_lane_at_x(mb.position.x)
			if lane3 >= 0:
				_delete_note_near(_snap_time(t3), lane3)
				_queue_draw()
				_update_status()
			return
	elif ev is InputEventMouseMotion:
		drag_current = (ev as InputEventMouseMotion).position
		if v_drag:
			_queue_draw()

## 竖屏里点特效条：命中就选中，空白处就新建一条
func _v_fx_click(t: float) -> void:
	var arr: Array = effects_by_diff[diff]
	for i in range(arr.size() - 1, -1, -1):
		var e: Dictionary = arr[i]
		if t >= float(e["t"]) - 0.03 and t <= float(e["t"]) + float(e.get("duration", 0.4)) + 0.03:
			fx_sel = i
			_sync_fx_controls(e)
			_queue_draw()
			_update_status()
			return
	fx_sel = _add_effect(t, float(fx_dur_spin.value) if fx_dur_spin != null else 0.8)
	_queue_draw()

func _v_fx_delete(t: float) -> void:
	var arr: Array = effects_by_diff[diff]
	for i in range(arr.size() - 1, -1, -1):
		var e: Dictionary = arr[i]
		if t >= float(e["t"]) - 0.03 and t <= float(e["t"]) + float(e.get("duration", 0.4)) + 0.03:
			arr.remove_at(i)
			fx_sel = -1
			_mark_dirty()
			_queue_draw()
			_update_status()
			return

## 触屏：竖屏 + 录制时，每根手指按在一条轨道上（可以同时按多条）
func _input(event: InputEvent) -> void:
	if not portrait or not recording:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		var lane := _v_lane_at_x(st.position.x)
		if lane < 0:
			return
		if st.pressed:
			_rec_down(lane)
		else:
			_rec_up(lane)

func _fmt_time(t: float) -> String:
	var total_ms := int(roundf(maxf(t, 0.0) * 1000.0))
	var m := total_ms / 60000
	var s := (total_ms / 1000) % 60
	var ms := total_ms % 1000
	return "%02d:%02d.%03d" % [m, s, ms]

# ---------------- 交互 ----------------

func _on_canvas_input(ev: InputEvent) -> void:
	if portrait:
		_v_input(ev)
		return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var dir := -1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			if mb.ctrl_pressed:
				_zoom(dir)
			elif mb.shift_pressed:
				var visible := maxf(canvas.size.y - RULER_H - FX_TRACK_H, 0.0)
				var max_scroll := maxf(_lane_row_height() * 4.0 - visible, 0.0)
				scroll_y = clampf(scroll_y + dir * 48.0, 0.0, max_scroll)
				_queue_draw()
			else:
				view_start = maxf(view_start + dir * _view_span() * 0.15, 0.0)
				_queue_draw()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var pos := mb.position
				if pos.y <= RULER_H:
					_seek_to(view_start + pos.x / pps)
					return
				if pos.y <= RULER_H + FX_TRACK_H:
					_fx_press(pos)
					return
				if mb.shift_pressed:
					box_selecting = true
					box_start = pos
					box_end = pos
					sel_keys.clear()
					_queue_draw()
					return
				select_all = false
				if tool == "fx":
					_add_effect(_snap_time(view_start + pos.x / pps))
					return
				if tool == "hold":
					drag_head = pos
					drag_current = pos
					dragging = true
					_queue_draw()
				else:
					var lane := _lane_at(pos.y)
					_place_note(_snap_time(view_start + pos.x / pps), lane)
			elif box_selecting:
				box_end = mb.position
				_finish_box_select()
			elif fx_drag != "":
				_fx_release()
			elif dragging and tool == "hold":
				dragging = false
				var pos2: Vector2 = mb.position
				var lane2 := _lane_at(drag_head.y)
				var t1 := _snap_time(view_start + drag_head.x / pps)
				var t2 := _snap_time(view_start + pos2.x / pps)
				if absf(t2 - t1) >= 0.08:
					add_note(minf(t1, t2), lane2, "hold", maxf(t1, t2))
					hold_pending.clear()
				elif hold_pending.is_empty():
					hold_pending = {"t": t1, "lane": lane2}
				else:
					var ph_t := float(hold_pending["t"])
					var ph_lane := int(hold_pending["lane"])
					if absf(t1 - ph_t) >= 0.08:
						add_note(minf(ph_t, t1), ph_lane, "hold", maxf(ph_t, t1))
					hold_pending.clear()
				_queue_draw()
				_update_status()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if mb.position.y <= RULER_H + FX_TRACK_H:
				_fx_delete_at(mb.position.x)
				return
			if mb.position.y > RULER_H + FX_TRACK_H:
				_delete_note_near(view_start + mb.position.x / pps, _lane_at(mb.position.y))
			return
	elif ev is InputEventMouseMotion:
		var mp := (ev as InputEventMouseMotion).position
		drag_current = mp
		if fx_drag != "":
			_fx_motion(mp)
		elif box_selecting:
			box_end = mp
			_queue_draw()
		elif dragging:
			_queue_draw()

func _lane_at(y: float) -> int:
	var row := _lane_row_height()
	return clampi(int((y - RULER_H - FX_TRACK_H + scroll_y) / row), 0, 3)

# ---------------- 特效轨交互 ----------------

func _fx_type_of_option() -> String:
	return str(FX_TYPES[clampi(fx_type_option.selected, 0, FX_TYPES.size() - 1)][0])

func _fx_label(typ: String) -> String:
	for t in FX_TYPES:
		if str(t[0]) == typ:
			return str(t[1])
	return typ

## 在特效轨上命中最上面的一条：返回 [下标, 模式]，模式 = move / resize_l / resize_r
func _fx_hit(pos: Vector2) -> Array:
	var arr: Array = effects_by_diff[diff]
	for i in range(arr.size() - 1, -1, -1):
		var e: Dictionary = arr[i]
		var x0 := (float(e["t"]) - view_start) * pps
		var x1 := x0 + maxf(float(e.get("duration", 0.4)), 0.05) * pps
		if pos.x < x0 - 5.0 or pos.x > x1 + 5.0:
			continue
		if absf(pos.x - x0) <= 5.0:
			return [i, "resize_l"]
		if absf(pos.x - x1) <= 5.0:
			return [i, "resize_r"]
		return [i, "move"]
	return []

func _fx_press(pos: Vector2) -> void:
	var hit := _fx_hit(pos)
	if not hit.is_empty():
		fx_sel = int(hit[0])
		var e: Dictionary = (effects_by_diff[diff] as Array)[fx_sel]
		fx_drag = str(hit[1])
		fx_drag_t0 = float(e["t"])
		fx_drag_dur = float(e.get("duration", 0.4))
		fx_drag_grab = view_start + pos.x / pps - fx_drag_t0
		_sync_fx_controls(e)
		_queue_draw()
		_update_status()
		return
	fx_sel = -1
	# 特效轨就是用来加特效的：不管当前拿的是哪个工具，在空白处按住拖就能拉一条
	# 空白处按下：从点击处拖出一条新的持续特效（松手前只画预览）
	fx_drag = "new"
	fx_drag_t0 = maxf(_snap_time(view_start + pos.x / pps), 0.0)
	fx_drag_dur = maxf(float(fx_dur_spin.value), 0.2) if fx_dur_spin != null else 0.8
	_queue_draw()

func _fx_motion(pos: Vector2) -> void:
	if fx_drag == "new":
		var t_now := maxf(_snap_time(view_start + pos.x / pps), 0.0)
		fx_drag_t0 = minf(fx_drag_t0, t_now)
		fx_drag_dur = maxf(absf(t_now - fx_drag_t0), 0.1)
		_queue_draw()
		return
	if fx_sel < 0 or fx_sel >= (effects_by_diff[diff] as Array).size():
		return
	var e: Dictionary = (effects_by_diff[diff] as Array)[fx_sel]
	var t_cur := view_start + pos.x / pps
	match fx_drag:
		"move":
			e["t"] = maxf(_snap_time(t_cur - fx_drag_grab), 0.0)
		"resize_r":
			e["duration"] = clampf(_snap_time(t_cur) - float(e["t"]), 0.1, 12.0)
		"resize_l":
			var tail := float(e["t"]) + float(e.get("duration", 0.4))
			var nt := clampf(_snap_time(t_cur), 0.0, tail - 0.1)
			e["t"] = nt
			e["duration"] = clampf(tail - nt, 0.1, 12.0)
	_sync_fx_controls(e)
	_mark_dirty()
	_queue_draw()
	_update_footer()

func _fx_release() -> void:
	if fx_drag == "new":
		fx_sel = _add_effect(fx_drag_t0, fx_drag_dur)
	fx_drag = ""
	_fx_sort()
	_queue_draw()
	_update_status()

## 拖动后按时间重新排序，选中项跟着走
func _fx_sort() -> void:
	var arr: Array = effects_by_diff[diff]
	var sel: Dictionary = {}
	if fx_sel >= 0 and fx_sel < arr.size():
		sel = arr[fx_sel]
	arr.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	if not sel.is_empty():
		fx_sel = arr.find(sel)

func _fx_delete_at(x: float) -> void:
	var hit := _fx_hit(Vector2(x, RULER_H + FX_TRACK_H * 0.5))
	if hit.is_empty():
		return
	var arr: Array = effects_by_diff[diff]
	arr.remove_at(int(hit[0]))
	fx_sel = -1
	_mark_dirty()
	_queue_draw()
	_update_status()

## 选中一条特效时，把类型 / 时长 / 强度回填到右侧控件，接着改就行
func _sync_fx_controls(e: Dictionary) -> void:
	fx_syncing = true
	var typ := str(e.get("type", "shake"))
	for i in FX_TYPES.size():
		if str(FX_TYPES[i][0]) == typ:
			if fx_type_option != null:
				fx_type_option.select(i)
			break
	if fx_dur_spin != null:
		fx_dur_spin.value = clampf(float(e.get("duration", 0.4)), fx_dur_spin.min_value, fx_dur_spin.max_value)
	if fx_str_spin != null:
		fx_str_spin.value = clampf(float(e.get("strength", 0.5)), fx_str_spin.min_value, fx_str_spin.max_value)
	if fx_text_edit != null and e.has("text"):
		fx_text_edit.text = str(e["text"])
	fx_syncing = false

## 右侧控件改动时写回当前选中的特效
func _apply_fx_controls() -> void:
	if fx_syncing:
		return
	var arr: Array = effects_by_diff[diff]
	if fx_sel < 0 or fx_sel >= arr.size():
		return
	var e: Dictionary = arr[fx_sel]
	e["type"] = _fx_type_of_option()
	if fx_dur_spin != null:
		e["duration"] = clampf(snappedf(float(fx_dur_spin.value), 0.1), 0.1, 12.0)
	if fx_str_spin != null:
		e["strength"] = clampf(float(fx_str_spin.value), 0.05, 1.0)
	if str(e["type"]) in ["text", "dialogue", "notify"] and fx_text_edit != null:
		e["text"] = fx_text_edit.text
	_mark_dirty()
	_queue_draw()

func _zoom(delta: float) -> void:
	var anchor := view_start + _view_span() * 0.5
	pps = clampf(pps * (1.15 if delta > 0 else 1.0 / 1.15), MIN_PPS, MAX_PPS)
	view_start = maxf(anchor - _view_span() * 0.5, 0.0)
	_queue_draw()

func _seek_to(t: float) -> void:
	cursor_time = clampf(t, 0.0, maxf(duration, 0.0))
	if playing:
		_start_segment(cursor_time)
	else:
		_queue_draw()

## 在给定时间/轨道放音符（已吸附）；同位置已有音符则替换类型
func add_note(t: float, lane: int, type := "tap", end := 0.0) -> bool:
	lane = clampi(lane, 0, 3)
	if t < 0.0:
		return false
	var arr: Array = notes_by_diff[diff]
	for i in arr.size():
		if int(arr[i]["lane"]) == lane and absf(float(arr[i]["t"]) - t) < 0.001:
			var old: Dictionary = arr[i]
			if str(old.get("type", "tap")) == type:
				if type != "hold" or absf(float(old.get("end", 0.0)) - end) < 0.001:
					return false
			old["type"] = type
			if type == "hold":
				old["end"] = snappedf(maxf(end, t + 0.12), 0.001)
			else:
				old.erase("end")
			_mark_dirty()
			_update_footer()
			return true
	var note := {"t": snappedf(t, 0.001), "lane": lane, "type": type}
	if type == "hold":
		note["end"] = snappedf(maxf(end, t + 0.12), 0.001)
	arr.append(note)
	arr.sort_custom(func(a, b):
		if is_equal_approx(float(a["t"]), float(b["t"])):
			return int(a["lane"]) < int(b["lane"])
		return float(a["t"]) < float(b["t"]))
	_mark_dirty()
	_update_footer()
	return true

func remove_note_at(t: float, lane: int) -> bool:
	var arr: Array = notes_by_diff[diff]
	for i in arr.size():
		if int(arr[i]["lane"]) == lane and absf(float(arr[i]["t"]) - t) < 0.001:
			arr.remove_at(i)
			_mark_dirty()
			_update_footer()
			return true
	return false

func _place_note(t: float, lane: int) -> void:
	if tool == "forbid":
		_toggle_forbidden_at(t, lane)
		_queue_draw()
		_update_status()
		return
	var typ := tool if tool != "hold" else "tap"
	if add_note(t, lane, typ):
		_queue_draw()
		_update_status()

## 「不能按」的特殊按键：同位置已有音符就地把 forbidden 翻过来，没有就先放一个 tap
func _toggle_forbidden_at(t: float, lane: int) -> void:
	lane = clampi(lane, 0, 3)
	var arr: Array = notes_by_diff[diff]
	for n in arr:
		if int(n["lane"]) == lane and absf(float(n["t"]) - t) < 0.001:
			n["type"] = "tap"
			n.erase("end")
			if bool(n.get("forbidden", false)):
				n.erase("forbidden")
			else:
				n["forbidden"] = true
			_mark_dirty()
			_update_footer()
			_refresh_hp_list()
			return
	add_note(t, lane, "tap")
	for n in arr:
		if int(n["lane"]) == lane and absf(float(n["t"]) - t) < 0.001:
			n["forbidden"] = true
			n["type"] = "tap"
			n.erase("end")
			break
	_mark_dirty()
	_update_footer()

# ---------------- 谱面特效 ----------------

func _add_effect(t: float, dur := -1.0) -> int:
	var arr: Array = effects_by_diff[diff]
	var typ := _fx_type_of_option()
	var d := dur
	if d < 0.0:
		d = float(fx_dur_spin.value) if fx_dur_spin != null else 0.8
	d = clampf(snappedf(d, 0.1), 0.1, 12.0)
	var strength := float(fx_str_spin.value) if fx_str_spin != null else 0.6
	# 同一时刻、同类型已经有一条 → 直接选中它，不会叠出两条
	for i in arr.size():
		var e: Dictionary = arr[i]
		if str(e["type"]) == typ and absf(float(e["t"]) - t) < 0.001:
			fx_sel = i
			_queue_draw()
			return i
	var e_new := {
		"t": snappedf(maxf(t, 0.0), 0.001),
		"type": typ,
		"strength": clampf(strength, 0.05, 1.0),
		"duration": d,
	}
	if typ in ["text", "dialogue", "notify"]:
		e_new["text"] = fx_text_edit.text if fx_text_edit != null else "乌羽世界"
	arr.append(e_new)
	arr.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	fx_sel = arr.find(e_new)
	_mark_dirty()
	_queue_draw()
	_update_status()
	return fx_sel

func _delete_effect_near(t: float) -> bool:
	var arr: Array = effects_by_diff[diff]
	var best := -1
	var best_d := 10.0 / pps
	for i in arr.size():
		var d := absf(float(arr[i]["t"]) - t)
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		arr.remove_at(best)
		_mark_dirty()
		_queue_draw()
		_update_status()
		return true
	return false

func _fx_color(typ: String) -> Color:
	match typ:
		"flash", "invert":
			return UIKit.TEXT
		"zoom", "flip", "rotate":
			return UIKit.GOLD
		"blackout", "bass_drop", "window":
			return UIKit.DANGER
		"text", "dialogue", "notify":
			return Color("#5AA8FF")
		"edge":
			return Color("#FF7AA2")
		"vignette":
			return UIKit.DIM
		_:
			return UIKit.ACCENT

func _delete_note_near(t: float, lane: int) -> void:
	var arr: Array = notes_by_diff[diff]
	var best := -1
	var best_d := 10.0 / pps
	for i in arr.size():
		if int(arr[i]["lane"]) != lane:
			continue
		var d := absf(float(arr[i]["t"]) - t)
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		arr.remove_at(best)
		_mark_dirty()
		_queue_draw()
		_update_status()
		_update_footer()

## 删除当前播放头附近（±60ms）最近的音符，任意轨道
func _delete_note_at_cursor() -> void:
	var arr: Array = notes_by_diff[diff]
	var best := -1
	var best_d := 0.06
	for i in arr.size():
		var d := absf(float(arr[i]["t"]) - cursor_time)
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		arr.remove_at(best)
		_mark_dirty()
		_queue_draw()
		_update_status()
		_update_footer()

func _unhandled_key_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k == null or k.echo:
		return
	if _text_focused():
		return
	# 手动输入：按下/松开都收，按下即放置、按住不放就升级成长条（黄键不录）
	if recording:
		for lane in Game.LANE_KEYS:
			if k.keycode in Game.LANE_KEYS[lane] or k.physical_keycode in Game.LANE_KEYS[lane]:
				if k.pressed:
					_rec_down(int(lane))
				else:
					_rec_up(int(lane))
				accept_event()
				return
	if not k.pressed:
		return
	if k.keycode == KEY_SPACE:
		_toggle_play()
		accept_event()
	elif k.keycode == KEY_Z and k.ctrl_pressed and k.shift_pressed:
		_redo()
		accept_event()
	elif k.keycode == KEY_Z and k.ctrl_pressed:
		_undo()
		accept_event()
	elif k.keycode == KEY_Y and k.ctrl_pressed:
		_redo()
		accept_event()
	elif k.keycode == KEY_S and k.ctrl_pressed:
		_on_save_pressed()
		accept_event()
	elif k.keycode == KEY_A and k.ctrl_pressed:
		_select_all_notes()
		accept_event()
	elif k.keycode == KEY_C and k.ctrl_pressed:
		_copy_selected()
		accept_event()
	elif k.keycode == KEY_V and k.ctrl_pressed:
		_paste_clipboard()
		accept_event()
	elif k.keycode >= KEY_1 and k.keycode <= KEY_4:
		_set_tool(["tap", "hold", "catch", "forbid"][k.keycode - KEY_1])
	elif k.keycode == KEY_DELETE or k.keycode == KEY_BACKSPACE:
		if not sel_keys.is_empty():
			_delete_selected()
		elif select_all:
			_delete_all_notes()
		elif fx_sel >= 0 and fx_sel < (effects_by_diff[diff] as Array).size():
			(effects_by_diff[diff] as Array).remove_at(fx_sel)
			fx_sel = -1
			_mark_dirty()
			_queue_draw()
			_update_status()
		else:
			_delete_note_at_cursor()

func _text_focused() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is SpinBox or f is OptionButton

# ---------------- 保存 / 校验 ----------------

func _touch() -> void:
	_mark_dirty()

func build_manifest() -> Dictionary:
	var bpm := maxf(float(bpm_spin.value), 20.0) if bpm_spin != null else 120.0
	var judge := {
		"perfect_ms": float(perfect_spin.value) if perfect_spin != null else 45.0,
		"good_ms": float(good_spin.value) if good_spin != null else 100.0,
	}
	var diffs_meta := {}
	for d in diff_ids:
		diffs_meta[d] = {
			"chart": "charts/%s.json" % str(d),
			"level": int(levels.get(d, 3)),
			"name": str(diff_names.get(d, str(d).to_upper())),
		}
	var meta := {
		"id": str(song.get("id", "song")).strip_edges(),
		"title": str(song.get("title", "未命名")),
		"artist": str(song.get("artist", "")),
		"bpm": snappedf(bpm, 0.001),
		"duration": snappedf(duration, 0.001),
		"approach": snappedf(float(approach_spin.value) if approach_spin != null else 1.2, 0.001),
		"audio": audio_entry,
		"judge": judge,
		"difficulties": diffs_meta,
	}
	if meta["id"] == "":
		meta["id"] = "song"
	if cover_entry != "" and not cover_bytes.is_empty():
		meta["cover"] = cover_entry
	return {"song": meta}

func build_files() -> Dictionary:
	var bpm := float(bpm_spin.value) if bpm_spin != null else float(song.get("bpm", 120.0))
	var files := {}
	if not audio_bytes.is_empty():
		files[audio_entry] = audio_bytes
	for d in diff_ids:
		files["charts/%s.json" % str(d)] = ChartLoader.chart_to_text(
			notes_by_diff.get(d, []), bpm, 0.0, effects_by_diff.get(d, []),
			{}, [], [], motion_by_diff.get(d, {}))
	if not cover_bytes.is_empty() and cover_entry != "":
		files[cover_entry] = cover_bytes
	return files

## 保存到 path（默认曲库可写目录/<id>.karazip）；返回 {ok, path, error}
func save_package(path := "") -> Dictionary:
	if audio_bytes.is_empty() or audio_entry == "":
		_show_toast("缺少音频，无法保存。", UIKit.DANGER)
		return {"ok": false, "error": "no audio"}
	var out := path if path != "" else _default_save_path()
	if path == "" and id_edit != null:
		var id := id_edit.text.strip_edges()
		if id != "":
			out = Game.writable_songs_dir().path_join(id + ".karazip")
	var manifest := build_manifest()
	var files := build_files()
	var res := Karazip.save(out, manifest, files)
	if not bool(res["ok"]):
		_show_toast("保存失败：" + str(res["error"]), UIKit.DANGER)
		return res
	var check := Karazip.validate(out)
	if not bool(check["ok"]):
		_show_toast("曲包已写出，但校验失败：" + "；".join(PackedStringArray((check["errors"] as Array).slice(0, 2))), UIKit.DANGER)
		return {"ok": false, "error": "validate"}
	save_path = out
	dirty = false
	_clear_draft()      # 正式保存过了，草稿就没用了
	Game.refresh_songs()
	_refresh_song_option()
	song["karazip"] = out
	song["source"] = "karazip"
	song["audio"] = audio_entry
	song["judge"] = manifest["song"]["judge"]
	song["difficulties"] = manifest["song"]["difficulties"]
	save_label.text = "已保存：" + out.get_file()
	save_label.tooltip_text = out
	_show_toast("已保存：" + out.get_file(), UIKit.ACCENT)
	dirty = false
	_update_status()
	return {"ok": true, "path": out, "error": ""}

## 试玩：当前编辑先落成草稿（回来/中途退出都靠它接上），再进游玩场景
## 草稿包放 user:// 根目录，不在曲库扫描范围里，不会污染正式曲目
func _playtest() -> void:
	# 白穗：先写回，再按普通关卡流程试玩
	if is_special:
		_stop_audio()
		if not _save_special():
			return
		var s2: Dictionary = Game.load_dir_song(str(song.get("dir", "")))
		if s2.is_empty():
			_show_toast("试玩加载失败。", UIKit.DANGER)
			return
		Game.last_play = {"song": s2, "diff": diff}
		Game.goto_scene("res://scenes/play.tscn")
		return
	if audio_bytes.is_empty():
		_show_toast("缺少音频，无法试玩。", UIKit.DANGER)
		return
	_stop_audio()
	if not _write_draft("playtest"):
		_show_toast("试玩包生成失败，请检查音频与 BPM，或先手动保存。", UIKit.DANGER)
		return
	var song2 := Karazip.to_song_dict(DRAFT_PACK)
	if song2.is_empty():
		_show_toast("试玩包读取失败。", UIKit.DANGER)
		return
	Game.last_play = {"song": song2, "diff": diff, "from_editor": true}
	Game.goto_scene("res://scenes/play.tscn")

# ---------------- 新建 ----------------
func _on_audio_selected(path: String) -> void:
	var ext := path.get_extension().to_lower()
	if ext not in ["wav", "ogg", "mp3"]:
		_show_toast("仅支持 WAV / OGG / MP3 格式。", UIKit.DANGER)
		return
	_stop_audio()
	var bytes := FileAccess.get_file_as_bytes(path)
	var entry := "audio/" + path.get_file()
	var st := Karazip.audio_from_bytes(bytes, entry)
	if st == null:
		_show_toast("音频解码失败：" + path.get_file(), UIKit.DANGER)
		return
	song = {
		"id": "song_" + str(Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")),
		"title": path.get_file().get_basename(),
		"artist": "",
		"bpm": 120.0,
		"duration": st.get_length(),
		"approach": 1.2,
		"audio": entry,
		"judge": Judge.default_windows(),
		"difficulties": {"ez": {"chart": "charts/ez.json", "level": 3}, "hd": {"chart": "charts/hd.json", "level": 8}},
		"source": "new",
		"dir": "",
	}
	audio_bytes = bytes
	audio_entry = entry
	audio_stream = st
	cover_bytes = PackedByteArray()
	cover_entry = ""
	duration = st.get_length()
	notes_by_diff = {"ez": [], "hd": []}
	effects_by_diff = {"ez": [], "hd": []}
	levels = {"ez": 3, "hd": 8}
	diff_ids = ["ez", "hd"]
	diff = "ez"
	source_path = ""
	view_start = 0.0
	cursor_time = 0.0
	playing = false
	if audio == null:
		_ensure_audio_player()
	audio.stream = st
	save_path = _default_save_path()
	_mark_dirty()
	_build_diff_buttons()
	_update_meta_fields()
	_queue_draw()
	_update_status()
	_update_footer()
	_show_new_diff_page()

# ---------------- 状态 ----------------

func _update_status() -> void:
	if status == null:
		return
	var n: int = notes_by_diff[diff].size()
	var fx_arr: Array = effects_by_diff[diff]
	var sel_txt := ""
	if fx_sel >= 0 and fx_sel < fx_arr.size():
		var e: Dictionary = fx_arr[fx_sel]
		sel_txt = str(" · ", Loc.t("editor.selected"), " ", _fx_label(str(e["type"])), " @ ", _fmt_time(float(e["t"])),
			" / ", "%.1fs" % float(e.get("duration", 0.4)))
	status.text = str(
		Loc.t("editor.editing"), " ", diff.to_upper(), " · ", Loc.t("editor.notes"), " ", n,
		" · ", Loc.t("editor.effects"), " ", fx_arr.size(),
		" · ", Loc.t("editor.snap"), " ", str(SNAP_OPTIONS[snap_idx][0]),
		sel_txt,
		" · ", Loc.t("editor.unsaved") if dirty else Loc.t("editor.saved"),
		" · ", Loc.t(draft_note) if draft_note != "" else Loc.t("editor.no_draft"),
	)
	if save_label != null:
		if save_path == "":
			save_label.text = Loc.t("editor.not_saved")
			save_label.tooltip_text = ""
		else:
			save_label.text = Loc.t("editor.save_to") + str(save_path).get_file()
			save_label.tooltip_text = save_path

func _update_footer() -> void:
	if time_label == null:
		return
	time_label.text = str(_fmt_time(cursor_time), " / ", _fmt_time(duration))
	if count_label != null:
		var parts: Array = []
		for d in diff_ids:
			parts.append(str(str(d).to_upper(), " ", (notes_by_diff.get(d, []) as Array).size()))
		if is_special:
			var forb := 0
			for n in notes_by_diff.get(diff, []):
				if bool(n.get("forbidden", false)):
					forb += 1
			parts.append("禁键 %d" % forb)
			parts.append("血量事件 %d" % hp_events.size())
		count_label.text = " · ".join(PackedStringArray(parts))

func _show_toast(text: String, color := UIKit.ACCENT) -> void:
	if toast == null:
		return
	toast.text = text
	toast.add_theme_color_override("font_color", color)
	toast.visible = true

func _confirm_discard() -> bool:
	return true

func _back_to_menu() -> void:
	_stop_audio()
	# 没保存就离开：先留一份草稿，下次进编辑器能接上
	if dirty and not audio_bytes.is_empty():
		_write_draft("back")
	# 从章节地图进来就回章节地图，从选曲进来就回选曲
	Game.goto_scene(Game.go_back_scene())

# ---------------- 自动保存 / 草稿 ----------------

func _toggle_autosave() -> void:
	autosave_enabled = not autosave_enabled
	Game.set_setting("editor_autosave", autosave_enabled)
	autosave_t = 0.0
	_update_autosave_btn()
	if autosave_enabled:
		_show_toast("自动保存：开启 —— 改动后每 15 秒写入一次草稿。", UIKit.ACCENT)
	else:
		_show_toast("自动保存：关闭 —— 仅支持 Ctrl+S 或「保存」，退出前请手动保存。", UIKit.GOLD)
	_update_status()

func _update_autosave_btn() -> void:
	if autosave_btn == null:
		return
	autosave_btn.text = Loc.t("editor.autosave_on") if autosave_enabled else Loc.t("editor.autosave_off")
	autosave_btn.add_theme_color_override("font_color", UIKit.ACCENT if autosave_enabled else UIKit.DIM)

## 每帧计数：有改动且空闲时才写草稿（播放/手动输入时不写，免得卡一下）
func _tick_autosave(dt: float) -> void:
	if is_special:
		return   # 白穗直接改工程文件，不掺草稿
	if not autosave_enabled or playing or recording or not dirty or audio_bytes.is_empty():
		autosave_t = 0.0
		return
	autosave_t += dt
	if autosave_t < AUTOSAVE_SEC:
		return
	autosave_t = 0.0
	_write_draft("auto")

## 把当前编辑写成草稿（标准 karazip + 界面状态 JSON）；成功返回 true
func _write_draft(reason: String) -> bool:
	# 白穗关写回的是 chart_in.json，不走 karazip 草稿，免得污染普通编辑器的恢复状态
	if is_special:
		return false
	if audio_bytes.is_empty() or audio_entry == "":
		return false
	# Karazip.save 是 APPEND_CREATE，同一个路径重复写会叠条目，先删旧包
	if FileAccess.file_exists(DRAFT_PACK):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DRAFT_PACK))
	var res := Karazip.save(DRAFT_PACK, build_manifest(), build_files())
	if not bool(res["ok"]):
		return false
	var state := {
		"reason": reason,
		"saved_at": int(Time.get_unix_time_from_system()),
		"diff": diff,
		"cursor_time": cursor_time,
		"view_start": view_start,
		"scroll_y": scroll_y,
		"pps": pps,
		"snap_idx": snap_idx,
		"tool": tool,
		"portrait": portrait,
		"levels": levels.duplicate(true),
		"save_path": save_path,
		"source_path": source_path,
	}
	var f := FileAccess.open(DRAFT_STATE, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(state, "\t"))
	f.close()
	draft_reason = reason
	draft_note = "草稿 " + Time.get_time_string_from_system().substr(0, 5)
	_update_status()
	return true

## 草稿还在不在（包和状态都写成功才算）
func _draft_exists() -> bool:
	return FileAccess.file_exists(DRAFT_PACK) and FileAccess.file_exists(DRAFT_STATE)

func _clear_draft() -> void:
	for p in [DRAFT_PACK, DRAFT_STATE]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	draft_note = ""

## 打开编辑器时接上草稿：试玩回来、上次没保存就退出，都从这里恢复
func _restore_draft() -> bool:
	if not _draft_exists():
		return false
	var song2 := Karazip.to_song_dict(DRAFT_PACK)
	if song2.is_empty():
		_show_toast("草稿包读取失败，已丢弃。", UIKit.DANGER)
		_clear_draft()
		return false
	var st: Dictionary = {}
	var f := FileAccess.open(DRAFT_STATE, FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if parsed is Dictionary:
			st = parsed
	# 白穗（隐藏曲目）的草稿不许进普通编辑器：否则一开编辑器就变成 1079 键的 BOSS 谱面
	if bool(st.get("special", false)) or str(st.get("save_path", "")).contains("boss_riyue"):
		_clear_draft()
		return false
	if not load_song(song2):
		return false
	# 歌本身已经从草稿包里读出来了，这里只接界面状态
	diff = str(st.get("diff", diff))
	if not notes_by_diff.has(diff):
		diff = str(diff_ids[0]) if not diff_ids.is_empty() else "ez"
	motion_current_space = "chart"
	motion_revision += 1
	motion_eval_rev = -1
	_motion_refresh_spaces()
	var lv = st.get("levels", {})
	if lv is Dictionary:
		for d in lv.keys():
			if levels.has(d):
				levels[d] = int(lv[d])
	cursor_time = clampf(float(st.get("cursor_time", 0.0)), 0.0, maxf(duration, 0.0))
	if bool(st.get("portrait", false)) != portrait:
		_toggle_portrait()
	view_start = maxf(float(st.get("view_start", 0.0)), 0.0)
	scroll_y = float(st.get("scroll_y", 0.0))
	pps = clampf(float(st.get("pps", DEFAULT_PPS)), MIN_PPS, MAX_PPS)
	# 吸附固定从 1/4 音符（一拍）起步，旧存档里的下标不再沿用
	snap_idx = 2
	_set_tool(str(st.get("tool", tool)))
	draft_reason = str(st.get("reason", "auto"))
	var keep_path := str(st.get("save_path", ""))
	save_path = keep_path if keep_path != "" else _default_save_path()
	if snap_option != null:
		snap_option.selected = snap_idx
	if scale_slider != null and not is_equal_approx(scale_slider.value, view_scale):
		scale_slider.value = view_scale
	_mark_dirty()
	_clamp_scroll()
	_update_meta_fields()
	_update_status()
	_update_footer()
	_queue_draw()
	var when := "上次编辑"
	if draft_reason == "playtest":
		when = "试玩前的编辑"
	elif draft_reason == "back":
		when = "离开前的编辑"
	_show_toast("已恢复" + when + "（草稿尚未写入正式曲库，请及时保存）", UIKit.GOLD)
	return true

# ---------------- 进入向导：选已有 / 新建 → 定难度 ----------------

func _build_wizard_layer() -> void:
	if wiz_layer != null:
		return
	wiz_layer = ColorRect.new()
	wiz_layer.color = Color(0.004, 0.006, 0.008, 0.82)
	wiz_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wiz_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	wiz_layer.visible = false
	add_child(wiz_layer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wiz_layer.add_child(center)

	var panel := UIKit.panel(center, UIKit.PANEL, 12)
	panel.custom_minimum_size = Vector2(900, 580)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margin)
	wiz_body = UIKit.vbox(margin, 10)
	wiz_body.custom_minimum_size = Vector2(840, 520)

func _clear_wiz() -> void:
	if wiz_body == null:
		return
	for c in wiz_body.get_children():
		c.queue_free()

func _wiz_close() -> void:
	if wiz_layer != null:
		wiz_layer.visible = false
	if wiz_body != null:
		_clear_wiz()

func _show_picker() -> void:
	if wiz_layer == null:
		return
	_clear_wiz()
	wiz_layer.visible = true
	new_diff_rows.clear()

	UIKit.label(wiz_body, "开始编辑", 30, UIKit.TEXT)
	UIKit.label(wiz_body, "请选择已有曲目，或导入音频新建曲目，然后选择难度。", 14, UIKit.DIM)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 360)
	wiz_body.add_child(scroll)
	UIKit.style_scroll(scroll)
	var list := UIKit.vbox(scroll, 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	for pack in Game.CHAPTER_PACKS + [Game.PACK_CUSTOM, Game.PACK_SINGLES]:
		var items: Array = Game.songs_of_pack(str(pack))
		UIKit.label(list, str(Loc.t(Game.pack_title(str(pack))), "  ·  ", items.size(), " ", Loc.t("editor.track_unit")), 12, UIKit.ACCENT)
		if items.is_empty():
			UIKit.tag(list, "（当前曲包暂无曲目）")
			continue
		for s in items:
			var diff_n: int = ChartLoader.difficulty_list(s).size()
			var b := UIKit.button(list, str(
				Loc.t(str(s.get("title", "未命名"))), "    ·    ", Loc.t(str(s.get("artist", "未知"))),
				"    ·    ", diff_n, " ", Loc.t("editor.difficulty"), "    ·    ", roundi(float(s.get("duration", 0.0))), "s"),
				Vector2(0, 46), 15)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var song_copy: Dictionary = s
			b.pressed.connect(func() -> void: _show_diff_page(song_copy))

	var foot := UIKit.hbox(wiz_body, 10)
	var b_new := UIKit.primary_button(foot, "新建（导入音频）", Vector2(240, 50), 16)
	b_new.pressed.connect(func() -> void: _start_new_flow())
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)
	var b_back := UIKit.button(foot, "返回曲包", Vector2(132, 46), 14)
	b_back.pressed.connect(func() -> void: Game.goto_scene("res://scenes/boot.tscn"))

func _show_diff_page(s: Dictionary) -> void:
	_clear_wiz()
	wiz_layer.visible = true
	UIKit.label(wiz_body, str(s.get("title", "未命名")), 28, UIKit.TEXT)
	UIKit.label(wiz_body, str(
		str(s.get("artist", "未知")), " · ", str(s.get("bpm", 120)), " BPM · ",
		roundi(float(s.get("duration", 0.0))), "s"), 13, UIKit.DIM)
	UIKit.label(wiz_body, "选择一个难度进入时间轴。修改内置曲目不会影响原包，保存时可选择覆盖或另存。", 13, UIKit.DIM)

	var dh := UIKit.hbox(wiz_body, 10)
	var diffs: Dictionary = s.get("difficulties", {})
	for d in ChartLoader.difficulty_list(s):
		var dd = diffs.get(d, {})
		var nm := str(DIFF_NAMES_FALLBACK.get(d, str(d).to_upper()))
		var lv := 3
		if dd is Dictionary:
			if str(dd.get("name", "")) != "":
				nm = str(dd["name"])
			if dd.has("level"):
				lv = int(float(dd["level"]))
		var b := UIKit.button(dh, "%s  Lv.%d" % [Loc.t(nm), lv], Vector2(200, 76), 18)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var diff_id: String = str(d)
		var song_copy: Dictionary = s
		b.pressed.connect(func() -> void: _pick_existing(song_copy, diff_id))

	var foot := UIKit.hbox(wiz_body, 10)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)
	var b_back := UIKit.button(foot, "返回选择", Vector2(132, 44), 14)
	b_back.pressed.connect(func() -> void: _show_picker())

const DIFF_NAMES_FALLBACK := {"ez": "EZ 轻松", "hd": "HD 疾走", "in": "IN 狂想"}

func _pick_existing(s: Dictionary, d: String) -> void:
	if not load_song(s):
		return
	_wiz_close()
	_switch_diff(d)
	_show_toast("开始编辑：" + str(s.get("title", "")) + " · " + str(diff_names.get(d, d)), UIKit.ACCENT)

# ---------------- 新建：导入音频 → 自定义难度 ----------------

func _start_new_flow() -> void:
	pending_new = true
	file_dialog.popup_centered()
	UIKit.tag(wiz_body, "选择 WAV / OGG / MP3 音频，返回后设置难度数量与等级。", 12, UIKit.GOLD)

func _show_new_diff_page() -> void:
	_clear_wiz()
	new_diff_rows.clear()
	wiz_layer.visible = true

	UIKit.label(wiz_body, "新建曲目", 28, UIKit.TEXT)
	UIKit.label(wiz_body, str(
		str(song.get("title", "未命名")), " · 时长 ", "%.1f" % duration, " 秒 · BPM ",
		int(float(song.get("bpm", 120)))), 13, UIKit.DIM)
	UIKit.label(wiz_body, "难度可自行设置：档数、名称与等级。保存后将按此配置生成谱面。", 13, UIKit.DIM)

	var cnt_row := UIKit.hbox(wiz_body, 10)
	UIKit.label(cnt_row, "难度数量", 14, UIKit.DIM)
	new_diff_count = OptionButton.new()
	new_diff_count.add_theme_font_size_override("font_size", 15)
	new_diff_count.add_item("1 档")
	new_diff_count.add_item("2 档")
	new_diff_count.add_item("3 档")
	new_diff_count.selected = 1
	new_diff_count.custom_minimum_size = Vector2(160, 40)
	new_diff_count.item_selected.connect(func(_i: int) -> void: _refresh_new_rows())
	cnt_row.add_child(new_diff_count)
	UIKit.tag(cnt_row, "顺序依次为 EZ → HD → IN，名称可自行设定。", 11, UIKit.DIM)

	for i in 3:
		var row := UIKit.hbox(wiz_body, 10)
		UIKit.label(row, "第 %d 档" % (i + 1), 13, UIKit.DIM)
		var did: String = ["ez", "hd", "in"][i]
		var name_edit := LineEdit.new()
		name_edit.text = str(DIFF_NAMES_FALLBACK.get(did, did.to_upper()))
		name_edit.custom_minimum_size = Vector2(0, 40)
		name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_edit)
		var lv := _spin(1, 15, [3, 8, 12][i], 1)
		row.add_child(lv)
		new_diff_rows.append({"row": row, "edit": name_edit, "spin": lv})

	_refresh_new_rows()

	var foot := UIKit.hbox(wiz_body, 10)
	var b_ok := UIKit.primary_button(foot, "开始编辑", Vector2(220, 52), 17)
	b_ok.pressed.connect(func() -> void: _confirm_new_diffs())
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)
	var b_back := UIKit.button(foot, "重新选择音频", Vector2(140, 46), 14)
	b_back.pressed.connect(func() -> void: _start_new_flow())

func _refresh_new_rows() -> void:
	var count := 2
	if new_diff_count != null:
		count = new_diff_count.selected + 1
	for i in new_diff_rows.size():
		(new_diff_rows[i]["row"] as Control).visible = i < count

func _confirm_new_diffs() -> void:
	var ids := ["ez", "hd", "in"]
	var count := 2
	if new_diff_count != null:
		count = new_diff_count.selected + 1
	var meta := {}
	diff_ids = []
	diff_names = {}
	levels = {}
	notes_by_diff = {}
	effects_by_diff = {}
	for i in count:
		var id: String = ids[i]
		var nm: String = (new_diff_rows[i]["edit"] as LineEdit).text.strip_edges()
		if nm == "":
			nm = str(DIFF_NAMES_FALLBACK[id])
		var lv: int = int((new_diff_rows[i]["spin"] as SpinBox).value)
		diff_ids.append(id)
		diff_names[id] = nm
		levels[id] = lv
		notes_by_diff[id] = []
		effects_by_diff[id] = []
		meta[id] = {"chart": "charts/%s.json" % id, "level": lv, "name": nm}
	song["difficulties"] = meta
	diff = str(diff_ids[0])
	_build_diff_buttons()
	_update_meta_fields()
	_update_footer()
	_queue_draw()
	_mark_dirty()
	_wiz_close()
	_show_toast("难度已确定：共 %d 档，从 %s 开始绘制。" % [count, diff_names[diff]], UIKit.ACCENT)

# ---------------- 保存方式 ----------------

func _on_save_pressed() -> void:
	if is_special:
		_save_special()
		return
	if str(song.get("source", "")) == "new" or source_path == "":
		save_package()
		return
	_show_save_choice()

func _show_save_choice() -> void:
	_clear_wiz()
	wiz_layer.visible = true
	UIKit.label(wiz_body, "保存方式", 28, UIKit.TEXT)
	UIKit.label(wiz_body, "该曲目来自 " + str(source_path).get_file() + "。请选择覆盖原包或另存为新文件。", 13, UIKit.DIM)

	var overwrite_ok := source_path.begins_with("user://") or OS.has_feature("editor") or Game.is_author()
	var b_ow := UIKit.primary_button(wiz_body, "覆盖原包", Vector2(0, 50), 16)
	b_ow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ow.disabled = not overwrite_ok
	b_ow.tooltip_text = "" if overwrite_ok else "导出环境下内置包为只读，仅可另存。"
	b_ow.pressed.connect(func() -> void: _do_save(source_path))
	if not overwrite_ok:
		UIKit.tag(wiz_body, "当前为导出环境，内置包只读，仅可另存至自定义曲目。", 11, UIKit.GOLD)

	var b_as := UIKit.button(wiz_body, "另存到自定义曲目", Vector2(0, 50), 16)
	b_as.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_as.pressed.connect(func() -> void:
		var id := str(song.get("id", "song")).strip_edges()
		if id == "":
			id = "song"
		_do_save(Game.writable_songs_dir().path_join(id + ".karazip"))
	)
	var b_cancel := UIKit.button(wiz_body, "取消", Vector2(0, 44), 14)
	b_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_cancel.pressed.connect(func() -> void: _wiz_close())

func _do_save(path: String) -> void:
	_wiz_close()
	var res := save_package(path)
	if bool(res["ok"]):
		source_path = path

func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if audio != null:
			audio.stop()

