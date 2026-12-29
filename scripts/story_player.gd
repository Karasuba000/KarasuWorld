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

## ---------------- 立绘 ----------------
## 立绘全部是 1330×1773 的透明底 PNG，统一按视口高度缩放，叠差分不会跳大小
const CHARA_DIR := "res://assets/story/chara/"
## 角色名（含正文里的全名与简称）→ 角色键
const CHARA_ALIASES := {
	"铃": "suzu", "稻荷崎铃": "suzu", "崎铃": "suzu", "suzu": "suzu",
	"霜凌": "shuangling", "稻荷霜凌": "shuangling", "shuangling": "shuangling",
	"鸦羽": "yayu", "鸟居鸦羽": "yayu", "yayu": "yayu",
	"白穗": "baisui", "主祭神": "baisui", "baisui": "baisui",
}
## 角色键 → 动作名 → 图片文件名（不带 chara_ 前缀与 .png）
## 表情差分与动作位共用同一套槽位：写 <立绘><铃><笑> 即可只换表情不换站位
const CHARA_POSES := {
	"suzu": {
		"主": "suzu", "账本": "suzu_ledger", "账册": "suzu_reading", "茶": "suzu_tea", "扇": "suzu_fan",
		"笑": "suzu_smile", "沉": "suzu_somber", "闭眼": "suzu_eyes",
	},
	"shuangling": {
		"主": "shuangling", "提灯": "shuangling_lantern", "擦弓": "shuangling_wipe", "拉帽": "shuangling_hood",
		"笑": "shuangling_smile", "沉": "shuangling_somber", "闭眼": "shuangling_eyes",
	},
	"yayu": {
		"主": "yayu", "扒窗": "yayu_window", "油豆腐": "yayu_tofu", "茶壶": "yayu_teapot",
		"笑": "yayu_smile", "沉": "yayu_somber", "闭眼": "yayu_eyes",
	},
	"baisui": {
		"主": "baisui", "屋脊": "baisui_roof", "背影": "baisui_back", "回望": "baisui_glance",
		"笑": "baisui_smile", "沉": "baisui_somber",
	},
}
const SPRITE_SLOTS := {"左": 0.26, "中": 0.5, "右": 0.74}
## 纵向档位：高 = 坐高处（屋脊、台阶），缩小并上抬；低 = 坐低处（地板、矮凳）
const SPRITE_VERTS := {
	"高": {"scale": 0.78, "lift": 0.10},
	"低": {"scale": 1.0, "lift": -0.04},
	"平": {"scale": 1.0, "lift": 0.0},
}
## 立绘高度占视口比例；底边贴到对话框底沿，避免从框下露出一条裙边
const SPRITE_HEIGHT_RATIO := 0.84
## 特写档位：顶对齐放大，让脸真正读得出来。1.15 倍时脸只有 120px 左右，1.45 倍才够看
const SPRITE_CLOSEUP_SCALE := 1.45
## 对话框下沿的绝对像素偏移（与 _panel.offset_bottom 保持一致）
const DIALOG_BOTTOM_OFFSET := -44.0
## 非说话人压暗到这个颜色，说话人恢复原色
const SPRITE_DIM := Color(0.55, 0.58, 0.68, 0.95)
const SPRITE_FADE := 0.18
## 场景切换的黑屏转场：淡出 → 黑场停留 → 淡入
const BG_FADE_OUT := 0.16
const BG_HOLD_BLACK := 0.12
const BG_FADE_IN := 0.32

## 自动播放：读完一句后停多久再进下一句（按字数加权，长句留足阅读时间）
const AUTO_BASE_DELAY := 1.30
const AUTO_PER_CHAR := 0.028
## 跳过：每句之间只留这么一点缝，免得像死机
const SKIP_STEP_GAP := 0.05
## 记录上限，防止超长章节吃内存
const HISTORY_MAX := 240
## 断点：每隔这么久把「读到哪」落一次盘。句句写存档会卡，全靠退出时写又怕被强杀
const RESUME_FLUSH_INTERVAL := 2.5
## 工具条：触控目标不小于 44px，六个按钮按 84 宽排一列（1280 基准下不挤）
const TOOL_BTN_SIZE := Vector2(84, 44)
const TOOL_BTN_FONT := 14
## 安全区内缩：桌面为 0，手机刘海/挖孔处按实际 inset 再往里退
const SAFE_PAD := 24.0
## 立绘微演出：呼吸幅度（相对视口高度）、周期、说话人往画面中线侧偏的比例
const SPRITE_BREATH := 0.0045
const SPRITE_BREATH_PERIOD := 3.6
const SPRITE_FOCUS_SHIFT := 0.016

@export_file("*.txt") var story_file := ""
@export var auto_start := true
## 头部参数没有写跳过间隙时使用
@export var fallback_skip_gap := DEFAULT_SKIP_GAP
## 暂停菜单里那个「返回」按钮的文案：独立剧情页接进来时换成回剧情列表
@export var exit_button_text := "story.back_to_chapter"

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
## 断点用：当前显示的那一条在 entries 里的下标（-1 = 还没进正文）
var _cur_index := -1
## 存档键（章节 key），由章节列表页写入；为空时断点与已读都不落盘
var resume_key := ""
## 当前地点原文（断点恢复要重放）
var _loc_spec := ""
## 每个立绘当前的 动作/槽位/档位，断点恢复靠它把舞台摆回去
var _sprite_state: Dictionary = {}
var _speaker_key := ""
var _resume_dirty := false
var _resume_flush_t := 0.0
## 已读：sig -> true；sig = hash(说话人|正文)，正文改字不会把读过的句子误判成新的
var _seen_buf: Dictionary = {}
var _seen_dirty := false
## 跳过撞到没读过的句子时的一句提示
var _notice := ""
var _notice_t := 0.0
var _breath_t := 0.0
var _dialog_bottom := DIALOG_BOTTOM_OFFSET
var _safe := Vector4.ZERO
## 音频：BGM 走独立总线可单独调音量，SE 与打字音共用一条
var _bgm: AudioStreamPlayer
var _se: AudioStreamPlayer
var _tick: AudioStreamPlayer
var _bgm_spec := ""
var _tick_accum := 0.0

var _bg_rect: ColorRect
var _bg_tex: TextureRect
## 立绘层：每个角色一个 TextureRect，按槽位（左/中/右）横排
var _char_layer: Control
var _sprites: Dictionary = {}
var _sprite_slots: Dictionary = {}
var _sprite_verts: Dictionary = {}
var _title_label: Label
var _location_label: Label
var _top_bar: HBoxContainer
var _btn_auto: Button
var _btn_skip: Button
var _btn_log: Button
var _btn_hide: Button
var _btn_sound: Button
var _log_panel: PanelContainer
var _log_dim: ColorRect
var _log_scroll: ScrollContainer
var _log_box: VBoxContainer
var _history: Array = []
var _auto := false
var _auto_t := 0.0
var _skipping := false
var _skip_t := 0.0
var _ui_hidden := false
var _log_open := false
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
	_build_audio()
	_apply_safe_area()
	_update_tool_buttons()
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

	# 顶部渐隐暗带：背景图左上角若是亮天光，12/13 号灰字章节名会读不出来。
	# 这是一条不依赖具体插图的兜底，压暗只到 132px，不影响主体画面。
	var scrim := TextureRect.new()
	scrim.set_anchors_preset(Control.PRESET_TOP_WIDE)
	scrim.offset_left = 0
	scrim.offset_right = 0
	scrim.offset_top = 0
	scrim.offset_bottom = 132
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.set_color(0, Color(0.0, 0.0, 0.0, 0.70))
	grad.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	grad.set_offset(0, 0.0)
	grad.set_offset(1, 1.0)
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.fill_from = Vector2(0.0, 0.0)
	grad_tex.fill_to = Vector2(0.0, 1.0)
	grad_tex.width = 4
	grad_tex.height = 128
	scrim.texture = grad_tex
	add_child(scrim)

	# 立绘层压在上面这条暗带之上：暗带只负责让标题可读，不该把角色的脸压暗
	_char_layer = Control.new()
	_char_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_char_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_char_layer)
	resized.connect(_on_resized)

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

	# 顶部工具条：自动 / 跳过 / 记录 / 隐藏 / 声音 / 暂停
	_top_bar = HBoxContainer.new()
	_top_bar.anchor_left = 1.0
	_top_bar.anchor_right = 1.0
	_top_bar.anchor_top = 0.0
	_top_bar.anchor_bottom = 0.0
	_top_bar.offset_left = -620
	_top_bar.offset_right = -36
	_top_bar.offset_top = 28
	_top_bar.offset_bottom = 62
	_top_bar.add_theme_constant_override("separation", 8)
	_top_bar.alignment = BoxContainer.ALIGNMENT_END
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top_bar)

	_btn_auto = UIKit.icon_button(_top_bar, "play", "story.auto", 44.0, 25.0)
	_btn_auto.focus_mode = Control.FOCUS_NONE
	_btn_auto.pressed.connect(_toggle_auto)
	_btn_skip = UIKit.icon_button(_top_bar, "skip-forward", "story.skip", 44.0, 25.0)
	_btn_skip.focus_mode = Control.FOCUS_NONE
	_btn_skip.pressed.connect(_toggle_skip)
	_btn_log = UIKit.icon_button(_top_bar, "scroll-text", "story.log", 44.0, 25.0)
	_btn_log.focus_mode = Control.FOCUS_NONE
	_btn_log.pressed.connect(_open_log)
	_btn_hide = UIKit.icon_button(_top_bar, "eye-off", "story.hide", 44.0, 25.0)
	_btn_hide.focus_mode = Control.FOCUS_NONE
	_btn_hide.pressed.connect(_toggle_ui_hidden)
	_btn_sound = UIKit.icon_button(_top_bar, "volume-2", "story.sound", 44.0, 25.0)
	_btn_sound.focus_mode = Control.FOCUS_NONE
	_btn_sound.pressed.connect(_toggle_sound)

	_pause_btn = UIKit.icon_button(_top_bar, "pause", "story.pause", 44.0, 25.0)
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
	sb.bg_color = Color(0.035, 0.045, 0.062, 0.97)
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
	_hint_label.text = _loc("story.hint_next")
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

	# 对话记录：压在选择板之上、暂停遮罩之下。点暗面或 ESC 关闭
	_log_dim = ColorRect.new()
	_log_dim.color = Color(0.0, 0.0, 0.0, 0.72)
	_log_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_log_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_log_dim.visible = false
	_log_dim.z_index = 94
	_log_dim.gui_input.connect(_on_log_dim_input)
	add_child(_log_dim)

	_log_panel = PanelContainer.new()
	_log_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_log_panel.anchor_left = 0.10
	_log_panel.anchor_right = 0.90
	_log_panel.anchor_top = 0.11
	_log_panel.anchor_bottom = 0.89
	_log_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_log_panel.visible = false
	_log_panel.z_index = 95
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color(0.030, 0.040, 0.056, 0.99)
	lsb.border_width_left = 1
	lsb.border_width_right = 1
	lsb.border_width_top = 1
	lsb.border_width_bottom = 1
	lsb.border_color = Color(UIKit.LINE, 0.95)
	lsb.content_margin_left = 28.0
	lsb.content_margin_right = 28.0
	lsb.content_margin_top = 22.0
	lsb.content_margin_bottom = 18.0
	_log_panel.add_theme_stylebox_override("panel", lsb)
	add_child(_log_panel)

	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 10)
	_log_panel.add_child(lvb)

	UIKit.tag(lvb, "STORY // LOG")
	UIKit.label(lvb, "story.log_title", 22, UIKit.TEXT)
	UIKit.hairline(lvb, UIKit.LINE, true)

	_log_scroll = ScrollContainer.new()
	_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UIKit.style_scroll(_log_scroll)
	lvb.add_child(_log_scroll)

	_log_box = VBoxContainer.new()
	_log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_box.add_theme_constant_override("separation", 14)
	_log_scroll.add_child(_log_box)

	UIKit.hairline(lvb, UIKit.LINE, true)
	var ltip := UIKit.label(lvb, "story.log_tip", 12, Color(UIKit.DIM, 0.85), HORIZONTAL_ALIGNMENT_RIGHT)
	ltip.mouse_filter = Control.MOUSE_FILTER_IGNORE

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
	var ptitle := UIKit.label(pvb, "story.paused_title", 26, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	ptitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pnote := UIKit.label(pvb, "story.paused_note", 14, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	pnote.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var prule := UIKit.hairline(pvb, UIKit.LINE, true)
	prule.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var resume_btn := UIKit.primary_button(pvb, "story.paused_continue", Vector2(320, 46), 17)
	resume_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume_btn.focus_mode = Control.FOCUS_NONE
	resume_btn.pressed.connect(_set_paused.bind(false))
	var restart_btn := UIKit.button(pvb, "story.paused_restart", Vector2(320, 42), 15)
	restart_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart_btn.focus_mode = Control.FOCUS_NONE
	restart_btn.pressed.connect(_restart_from_pause)
	var exit_btn := UIKit.button(pvb, exit_button_text, Vector2(320, 42), 15)
	exit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exit_btn.focus_mode = Control.FOCUS_NONE
	exit_btn.pressed.connect(_exit_from_pause)
	var ptip := UIKit.label(pvb, "story.paused_esc", 12, Color(UIKit.DIM, 0.80), HORIZONTAL_ALIGNMENT_CENTER)
	ptip.mouse_filter = Control.MOUSE_FILTER_IGNORE


# ---------------- 音频：BGM / 音效 / 打字音 ----------------

## 剧情用音频：<音乐> 找 music/bgm 目录，<音效> 找 sfx 目录；写全路径也行
const AUDIO_ROOTS := ["res://assets/audio/bgm/", "res://assets/story/bgm/", "res://assets/audio/story/"]
const SE_ROOTS := ["res://assets/sfx/", "res://assets/audio/se/", "res://assets/story/se/"]
const AUDIO_EXTS := [".ogg", ".wav", ".mp3"]


func _build_audio() -> void:
	_ensure_buses()
	_bgm = AudioStreamPlayer.new()
	_bgm.name = "StoryBGM"
	_bgm.bus = "BGM"
	_bgm.volume_db = -6.0
	add_child(_bgm)
	_se = AudioStreamPlayer.new()
	_se.name = "StorySE"
	_se.bus = "SE"
	add_child(_se)
	_tick = AudioStreamPlayer.new()
	_tick.name = "StoryTick"
	_tick.bus = "SE"
	_tick.volume_db = -19.0
	_tick.stream = _make_tick_stream()
	add_child(_tick)


func _ensure_buses() -> void:
	var g := _game()
	if g != null and g.has_method("apply_audio"):
		g.call("apply_audio")
	for bn in ["BGM", "SE"]:
		if AudioServer.get_bus_index(bn) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bn)
			AudioServer.set_bus_send(idx, "Master")


## 打字音：45ms 的软木嗒，程序合成，不占包体
func _make_tick_stream() -> AudioStreamWAV:
	var rate := 44100
	var frames := int(rate * 0.045)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5441434B
	for i in frames:
		var t := float(i) / float(rate)
		var env := exp(-t * 120.0)
		var body := sin(TAU * 2350.0 * t) * 0.45 + rng.randf_range(-1.0, 1.0) * 0.55
		var s := clampf(body * env * 0.3, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(s * 32767.0), -32768, 32767))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	st.data = data
	return st


func _play_tick() -> void:
	if _tick == null:
		return
	_tick.pitch_scale = randf_range(0.94, 1.06)
	_tick.play()


func _resolve_audio(spec: String, roots: Array) -> String:
	var s := spec.strip_edges()
	if s == "":
		return ""
	if ResourceLoader.exists(s):
		return s
	for root in roots:
		for ext in AUDIO_EXTS:
			var p := "%s%s%s" % [str(root), s, str(ext)]
			if ResourceLoader.exists(p):
				return p
	return ""


## <音乐><文件名> 循环播放并淡入；<音乐><停> 淡出。同名曲重复指令不重播
func _play_bgm(spec: String) -> void:
	if _bgm == null:
		return
	var s := spec.strip_edges()
	if s == "" or s == "停" or s == "stop" or s == "无":
		_bgm_spec = ""
		_fade_out_bgm()
		return
	var path := _resolve_audio(s, AUDIO_ROOTS)
	if path == "":
		push_warning("StoryPlayer: 找不到 BGM: " + s)
		return
	if path == _bgm_spec and _bgm.playing:
		return
	var res: Resource = load(path)
	if not (res is AudioStream):
		push_warning("StoryPlayer: BGM 不是音频流: " + path)
		return
	var stream := res as AudioStream
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	_bgm_spec = path
	_bgm.stream = stream
	_bgm.volume_db = -40.0
	_bgm.play()
	var tw := create_tween()
	tw.tween_property(_bgm, "volume_db", -6.0, 0.9)


func _fade_out_bgm() -> void:
	if _bgm == null or not _bgm.playing:
		return
	var tw := create_tween()
	tw.tween_property(_bgm, "volume_db", -60.0, 0.7)
	tw.tween_callback(_bgm.stop)


## <音效><文件名> 播一次
func _play_se(spec: String) -> void:
	if _se == null:
		return
	var path := _resolve_audio(spec.strip_edges(), SE_ROOTS)
	if path == "":
		push_warning("StoryPlayer: 找不到音效: " + spec)
		return
	var res: Resource = load(path)
	if not (res is AudioStream):
		return
	_se.stream = res as AudioStream
	_se.pitch_scale = randf_range(0.97, 1.03)
	_se.play()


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
	_cur_index = -1
	_lock_t = 0.0
	_pause_t = 0.0
	_resume_flush_t = 0.0
	_notice_t = 0.0
	state = State.IDLE
	_set_paused(false)
	_load_seen()
	_apply_resume_state()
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
	if paused:
		# 暂停往往就是玩家要走了，先把进度落盘
		_flush_progress()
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
	start_scratch()


func _exit_from_pause() -> void:
	_set_paused(false)
	_flush_progress()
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
	var raw_bgm := story.get_meta_value(["音乐", "背景音乐", "bgm", "music"], "")
	if raw_bgm != "":
		_play_bgm(raw_bgm)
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
	_clear_sprites()
	_hide_choices()
	_history.clear()
	_close_log()
	_auto = false
	_skipping = false
	_ui_hidden = false
	_apply_ui_hidden()
	_update_tool_buttons()


func _process(delta: float) -> void:
	if _paused:
		return
	_process_sprites(delta)
	if _notice_t > 0.0:
		_notice_t = maxf(0.0, _notice_t - delta)
	_resume_flush_t += delta
	if _resume_flush_t >= RESUME_FLUSH_INTERVAL:
		_resume_flush_t = 0.0
		_flush_progress()
	if _log_open or _ui_hidden:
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
		# 每三个字给一声，字速越高越密；不逐字响，太吵
		_tick_accum += delta * type_speed
		if _tick_accum >= 3.0 and not _ui_hidden:
			_tick_accum = 0.0
			_play_tick()
		if _typing_pos >= float(_typing_len):
			_complete_typing(false)
		elif _text_label != null:
			_text_label.visible_characters = int(_typing_pos)
	# 自动 / 跳过：都只在“整句已显示且点击间隔已过”之后推进
	if state == State.WAITING and _lock_t <= 0.0:
		if _skipping:
			_skip_t += delta
			if _skip_t >= SKIP_STEP_GAP:
				_skip_t = 0.0
				try_advance()
		elif _auto:
			_auto_t += delta
			if _auto_t >= _auto_wait():
				_auto_t = 0.0
				try_advance()
	_update_hint()


func _step() -> void:
	while cursor < entries.size():
		var e: Dictionary = entries[cursor]
		cursor += 1
		var etype := str(e.get("type", ""))
		if etype == "line":
			_cur_index = cursor - 1
			_show_line(e)
			return
		if etype == "choice":
			var opts: Array = [e]
			while cursor < entries.size() and str(entries[cursor].get("type", "")) == "choice":
				opts.append(entries[cursor])
				cursor += 1
			_cur_index = cursor - opts.size()
			_mark_resume()
			_flush_progress()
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
			"bgm":
				_play_bgm(str(args[0]) if not args.is_empty() else "")
				_dispatch_command(raw_name, args)
			"se":
				_play_se(str(args[0]) if not args.is_empty() else "")
				_dispatch_command(raw_name, args)
			"sprite":
				_apply_sprite(args)
				_dispatch_command(raw_name, args)
			_:
				_dispatch_command(raw_name, args)
	_finish()


# ---------------- 立绘 ----------------

## <立绘><角色><动作><位置>
##   <立绘><铃><账本>          账本那一格动作，位置不变
##   <立绘><铃><账本><左>      同时指定槽位
##   <立绘><铃><退场>          单个角色退场
##   <立绘><清空>              全部退场
func _apply_sprite(args: Array) -> void:
	if _char_layer == null:
		return
	var who := str(args[0]).strip_edges() if args.size() > 0 else ""
	if who == "":
		return
	if who == "清空" or who == "clear" or who == "全部":
		_clear_sprites()
		return
	var key := str(CHARA_ALIASES.get(who, ""))
	if key == "":
		push_warning("StoryPlayer: 未知立绘角色: " + who)
		return
	var pose := str(args[1]).strip_edges() if args.size() > 1 else "主"
	if pose == "退场" or pose == "离场" or pose == "-":
		_remove_sprite(key)
		return
	var slot := str(args[2]).strip_edges() if args.size() > 2 else str(_sprite_slots.get(key, "中"))
	var vert := str(args[3]).strip_edges() if args.size() > 3 else str(_sprite_verts.get(key, "平"))
	if slot == "":
		slot = str(_sprite_slots.get(key, "中"))
	if vert == "":
		vert = str(_sprite_verts.get(key, "平"))
	var path := _pose_path(key, pose)
	if path == "":
		push_warning("StoryPlayer: 未知立绘动作: %s / %s" % [who, pose])
		return
	var node: TextureRect = _sprites.get(key)
	var is_new := node == null
	if node == null:
		node = TextureRect.new()
		node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_char_layer.add_child(node)
		_sprites[key] = node
	var res: Resource = load(path)
	if not (res is Texture2D):
		push_warning("StoryPlayer: 立绘无法加载: " + path)
		return
	var swapped := not is_new and node.texture != null and node.texture != res
	node.texture = res as Texture2D
	_sprite_slots[key] = slot
	_sprite_verts[key] = vert
	_sprite_state[key] = {"pose": pose, "slot": slot, "vert": vert}
	_layout_sprites()
	_highlight_speaker(str(_current_entry.get("name", "")))
	if is_new:
		node.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(node, "modulate:a", 1.0, SPRITE_FADE)
	elif swapped:
		# 同一角色换姿势：新图淡入，不做硬切；旧图不残影，免得两套衣服叠在一起
		var a0 := node.modulate.a
		var dim := node.modulate
		node.modulate = Color(dim.r, dim.g, dim.b, 0.0)
		var tw2 := create_tween()
		tw2.tween_property(node, "modulate", Color(dim.r, dim.g, dim.b, maxf(a0, 0.0)), SPRITE_FADE)


func _pose_path(key: String, pose: String) -> String:
	var poses: Dictionary = CHARA_POSES.get(key, {})
	var stem := ""
	if poses.has(pose):
		stem = str(poses[pose])
	elif pose.begins_with("chara_"):
		stem = pose.substr(6)
	else:
		return ""
	var path := "%schara_%s.png" % [CHARA_DIR, stem]
	return path if ResourceLoader.exists(path) else ""


func _remove_sprite(key: String) -> void:
	var node: TextureRect = _sprites.get(key)
	if node == null:
		return
	_sprites.erase(key)
	_sprite_slots.erase(key)
	_sprite_verts.erase(key)
	_sprite_state.erase(key)
	var tw := create_tween()
	tw.tween_property(node, "modulate:a", 0.0, SPRITE_FADE)
	tw.tween_callback(node.queue_free)


func _clear_sprites() -> void:
	for key in _sprites.keys():
		var node: TextureRect = _sprites[key]
		if node != null and is_instance_valid(node):
			node.queue_free()
	_sprites.clear()
	_sprite_slots.clear()
	_sprite_verts.clear()
	_sprite_state.clear()
	_speaker_key = ""


## 按槽位把每个立绘横排：统一高度、底边贴视口底部（下半截会被对话框盖住，属正常）
func _layout_sprites() -> void:
	if _char_layer == null:
		return
	var vp := size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1280, 720)
	var h := vp.y * SPRITE_HEIGHT_RATIO
	for key in _sprites.keys():
		var node: TextureRect = _sprites[key]
		if node == null or not is_instance_valid(node):
			continue
		var vert: Dictionary = SPRITE_VERTS.get(str(_sprite_verts.get(key, "平")), SPRITE_VERTS["平"])
		var scale := float(vert.get("scale", 1.0))
		var lift := float(vert.get("lift", 0.0))
		var tex := node.texture
		var hh := h * scale
		var w := hh
		if tex != null and tex.get_height() > 0:
			w = hh * float(tex.get_width()) / float(tex.get_height())
		node.size = Vector2(w, hh)
		var slot := str(_sprite_slots.get(key, "中"))
		var ratio := float(SPRITE_SLOTS.get(slot, 0.5))
		if str(_sprite_verts.get(key, "平")) == "特写":
			# 特写：顶对齐放大，让脸占到屏幕的六分之一以上，表情差才看得出来。
			# 不能用底边贴对话框那套几何，放大后头会被顶出画面。
			var hh2 := vp.y * SPRITE_CLOSEUP_SCALE
			var w2 := hh2
			var t2 := node.texture
			if t2 != null and t2.get_height() > 0:
				w2 = hh2 * float(t2.get_width()) / float(t2.get_height())
			node.size = Vector2(w2, hh2)
			var tx2 := vp.x * ratio - w2 * 0.5
			var ty2 := vp.y * 0.02
			node.position = Vector2(tx2, ty2)
			node.set_meta("base_x", tx2)
			node.set_meta("base_y", ty2)
			continue
		var cx := vp.x * ratio
		# 说话人往画面中线侧偏一点：三人并排时才看得出谁在说
		var shift := 0.0
		if key == _speaker_key and not is_equal_approx(ratio, 0.5):
			shift = SPRITE_FOCUS_SHIFT * vp.x * signf(0.5 - ratio)
		var tx := cx - w * 0.5 + shift
		var ty := vp.y + _dialog_bottom - hh - vp.y * lift
		node.position = Vector2(tx, ty)
		node.set_meta("base_x", tx)
		node.set_meta("base_y", ty)


## 呼吸：位置上下浮动几个像素。不用缩放，缩放会牵动底边位置，人物像在踮脚
func _process_sprites(delta: float) -> void:
	if _sprites.is_empty():
		return
	_breath_t = fmod(_breath_t + delta, SPRITE_BREATH_PERIOD)
	var amp := size.y * SPRITE_BREATH
	var off := -absf(sin(_breath_t / SPRITE_BREATH_PERIOD * PI)) * amp
	var k := clampf(delta * 9.0, 0.0, 1.0)
	for key in _sprites.keys():
		var node: TextureRect = _sprites[key]
		if node == null or not is_instance_valid(node):
			continue
		var bx := float(node.get_meta("base_x", node.position.x))
		var by := float(node.get_meta("base_y", node.position.y))
		var shift := 0.0
		if key == _speaker_key:
			var ratio := float(SPRITE_SLOTS.get(str(_sprite_slots.get(key, "中")), 0.5))
			if not is_equal_approx(ratio, 0.5):
				shift = SPRITE_FOCUS_SHIFT * size.x * signf(0.5 - ratio)
		node.position.x = lerpf(node.position.x, bx + shift, k)
		node.position.y = by + off


## 安全区：刘海/挖孔/圆角处不压字。桌面窗口的 safe area 等于整屏，算出来是 0
func _on_resized() -> void:
	_apply_safe_area()
	_layout_sprites()


func _apply_safe_area() -> void:
	if not is_inside_tree():
		return
	var l := 0.0
	var t := 0.0
	var r := 0.0
	var b := 0.0
	var win_size := DisplayServer.window_get_size()
	if win_size.x > 0 and win_size.y > 0 and size.x > 0.0 and size.y > 0.0:
		var safe := DisplayServer.get_display_safe_area()
		if safe.size.x > 0 and safe.size.y > 0:
			var wp := DisplayServer.window_get_position()
			var sx := size.x / float(win_size.x)
			var sy := size.y / float(win_size.y)
			l = maxf(0.0, float(safe.position.x - wp.x) * sx)
			t = maxf(0.0, float(safe.position.y - wp.y) * sy)
			r = maxf(0.0, float(wp.x + win_size.x - safe.position.x - safe.size.x) * sx)
			b = maxf(0.0, float(wp.y + win_size.y - safe.position.y - safe.size.y) * sy)
	_safe = Vector4(l, t, r, b)
	_dialog_bottom = DIALOG_BOTTOM_OFFSET - b
	if _top_bar != null:
		_top_bar.offset_left = -700.0 - r
		_top_bar.offset_right = -(36.0 + r)
		_top_bar.offset_top = 24.0 + t
		_top_bar.offset_bottom = 68.0 + t
	if _title_label != null:
		_title_label.offset_left = 64.0 + l
		_title_label.offset_top = 28.0 + t
	if _location_label != null:
		_location_label.offset_left = 64.0 + l
		_location_label.offset_top = 54.0 + t
	if _panel != null:
		_panel.offset_left = 72.0 + l
		_panel.offset_right = -(72.0 + r)
		_panel.offset_bottom = DIALOG_BOTTOM_OFFSET - b
	_layout_sprites()


## 说话人亮、其他人压暗；没有立绘的说话人（旁白）则全部恢复
func _highlight_speaker(speaker_name: String) -> void:
	var key := str(CHARA_ALIASES.get(speaker_name.strip_edges(), ""))
	_speaker_key = key
	for k in _sprites.keys():
		var node: TextureRect = _sprites[k]
		if node == null or not is_instance_valid(node):
			continue
		node.modulate = Color(1, 1, 1, 1) if key == "" or k == key else SPRITE_DIM


# ---------------- 工具条：自动 / 跳过 / 记录 / 隐藏 / 声音 ----------------

func _game() -> Node:
	return get_node_or_null("/root/Game")


## 本地化：走节点查找而不是全局单例名，这样 --script 自检模式里也能编译
func _loc(key: String) -> String:
	var n := get_node_or_null("/root/Loc")
	if n != null and n.has_method("t"):
		return str(n.call("t", key))
	return key


# ---------------- 进度：断点续读 / 已读标记 ----------------
# 存档里挂在 Game.story 下：_resume = {章节键: 快照}，_seen = {章节键: [sig…]}
# 用 sig = hash(说话人|正文) 而不是行号，正文插一句也不会把所有句子变成"没读过"

func _story_store() -> Dictionary:
	var g := _game()
	if g == null:
		return {}
	var st: Variant = g.get("story")
	if st is Dictionary:
		return st as Dictionary
	return {}


func _can_persist() -> bool:
	return not _story_store().is_empty()


func _resume_map() -> Dictionary:
	var st := _story_store()
	if st.is_empty():
		return {}
	var r: Variant = st.get("_resume")
	if not (r is Dictionary):
		st["_resume"] = {}
		r = st["_resume"]
	return r as Dictionary


func _seen_arr(chapter: String) -> Array:
	var st := _story_store()
	if st.is_empty():
		return []
	var m: Variant = st.get("_seen")
	if not (m is Dictionary):
		st["_seen"] = {}
		m = st["_seen"]
	var d: Dictionary = m
	var arr: Variant = d.get(chapter)
	if not (arr is Array):
		d[chapter] = []
		arr = d[chapter]
	return arr as Array


func _entry_sig(entry: Dictionary) -> String:
	return str(hash("%s|%s" % [str(entry.get("name", "")), str(entry.get("text", ""))]))


func _load_seen() -> void:
	_seen_buf.clear()
	if resume_key == "":
		return
	for h in _seen_arr(resume_key):
		_seen_buf[str(int(h))] = true


func is_seen(entry: Dictionary) -> bool:
	return _seen_buf.has(_entry_sig(entry))


func _mark_seen(entry: Dictionary) -> void:
	var sig := _entry_sig(entry)
	if _seen_buf.has(sig):
		return
	_seen_buf[sig] = true
	_seen_dirty = true
	if resume_key != "":
		_seen_arr(resume_key).append(int(sig))


## 断点快照：读到哪一条 + 舞台现状（背景/地点/立绘），恢复时照此把画面摆回去
func _snapshot() -> Dictionary:
	var sp := {}
	for k in _sprite_state.keys():
		var rec: Variant = _sprite_state[k]
		if rec is Dictionary:
			sp[k] = (rec as Dictionary).duplicate(true)
	return {
		"i": _cur_index,
		"sig": _entry_sig(_current_entry) if _cur_index >= 0 else "",
		"bg": _bg_spec,
		"loc": _loc_spec,
		"sp": sp,
	}


func _mark_resume() -> void:
	if resume_key == "" or _cur_index < 0:
		return
	_resume_dirty = true


func _flush_progress() -> void:
	if resume_key == "":
		return
	var need_save := false
	if _resume_dirty:
		if _can_persist():
			_resume_map()[resume_key] = _snapshot()
		_resume_dirty = false
		need_save = true
	if _seen_dirty:
		_seen_dirty = false
		need_save = true
	if not need_save:
		return
	var g := _game()
	if g != null and g.has_method("save_game"):
		g.call("save_game")


func clear_resume(persist := true) -> void:
	if resume_key == "":
		return
	var r := _resume_map()
	r.erase(resume_key)
	_resume_dirty = false
	if persist:
		var g := _game()
		if g != null and g.has_method("save_game"):
			g.call("save_game")


func has_resume() -> bool:
	if resume_key == "" or entries.is_empty():
		return false
	var r := _resume_map()
	var d: Variant = r.get(resume_key)
	if not (d is Dictionary):
		return false
	var i := int((d as Dictionary).get("i", -1))
	if i <= 0 or i >= entries.size():
		return false
	# 正文改过（sig 对不上）就当没有断点，免得落到错的句子上
	var sig := str(d.get("sig", ""))
	if sig != "" and sig != _entry_sig(entries[i]):
		return false
	return true


## 断点在 entries 里的下标；列表页用来显示"读到 N / M"
func resume_index() -> int:
	if not has_resume():
		return -1
	var d: Dictionary = _resume_map()[resume_key] as Dictionary
	return int(d.get("i", -1))


func _apply_resume_state() -> bool:
	if not has_resume():
		return false
	var d: Dictionary = _resume_map()[resume_key] as Dictionary
	var i := int(d.get("i", -1))
	var bg := str(d.get("bg", ""))
	if bg != "":
		_apply_bg([bg], false)
	var loc := str(d.get("loc", ""))
	if loc != "":
		_set_location(loc)
	var sp: Variant = d.get("sp", {})
	if sp is Dictionary:
		for k in (sp as Dictionary).keys():
			var rec: Variant = (sp as Dictionary)[k]
			if rec is Dictionary:
				var r: Dictionary = rec
				_apply_sprite([str(k), str(r.get("pose", "主")), str(r.get("slot", "中")), str(r.get("vert", "平"))])
	cursor = i
	return true


func start_scratch() -> void:
	clear_resume(true)
	start()


func _toggle_auto() -> void:
	_auto = not _auto
	if _auto:
		_skipping = false
	_auto_t = 0.0
	_update_tool_buttons()
	_update_hint()


func _toggle_skip() -> void:
	_skipping = not _skipping
	if _skipping:
		_auto = false
		_skip_t = 0.0
		if state == State.TYPING:
			_complete_typing(false)
	_update_tool_buttons()
	_update_hint()


func _auto_wait() -> float:
	return AUTO_BASE_DELAY + AUTO_PER_CHAR * float(maxi(_typing_len, 0))


func _toggle_ui_hidden() -> void:
	_ui_hidden = not _ui_hidden
	_apply_ui_hidden()


func _apply_ui_hidden() -> void:
	if _panel != null:
		_panel.visible = not _ui_hidden
	if _top_bar != null:
		_top_bar.visible = not _ui_hidden
	if _title_label != null:
		_title_label.visible = not _ui_hidden and _title_label.text != ""
	if _location_label != null:
		_location_label.visible = not _ui_hidden and _location_label.text != ""
	if _ui_hidden and _hint_label != null:
		_hint_label.visible = false


func _toggle_sound() -> void:
	var g := _game()
	if g != null and g.has_method("toggle_mute"):
		g.call("toggle_mute")
	else:
		AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
	_update_tool_buttons()


func _is_muted() -> bool:
	var g := _game()
	if g != null:
		var s: Variant = g.get("settings")
		if s is Dictionary:
			return bool((s as Dictionary).get("muted", false))
	return AudioServer.is_bus_mute(0)


func _update_tool_buttons() -> void:
	if _btn_auto != null:
		UIKit.set_button_active(_btn_auto, _auto)
		_btn_auto.tooltip_text = _loc("story.auto_on") if _auto else _loc("story.auto")
	if _btn_skip != null:
		UIKit.set_button_active(_btn_skip, _skipping)
		_btn_skip.tooltip_text = _loc("story.skip_on") if _skipping else _loc("story.skip")
	if _btn_hide != null:
		UIKit.set_button_active(_btn_hide, _ui_hidden)
	if _btn_sound != null:
		var muted := _is_muted()
		UIKit.set_icon(_btn_sound, "volume-x" if muted else "volume-2", 25.0)
		_btn_sound.tooltip_text = _loc("story.muted") if muted else _loc("story.sound")
		UIKit.set_button_active(_btn_sound, muted)


func _push_history(entry: Dictionary) -> void:
	_history.append({
		"name": str(entry.get("name", "")),
		"title": str(entry.get("title", "")),
		"text": str(entry.get("text", "")),
	})
	while _history.size() > HISTORY_MAX:
		_history.pop_front()


func _open_log() -> void:
	if _log_open:
		return
	_log_open = true
	_auto = false
	_skipping = false
	_update_tool_buttons()
	_rebuild_log()
	if _log_dim != null:
		_log_dim.visible = true
	if _log_panel != null:
		_log_panel.visible = true
	_scroll_log_to_bottom()
	_update_hint()


func _close_log() -> void:
	if not _log_open:
		return
	_log_open = false
	if _log_dim != null:
		_log_dim.visible = false
	if _log_panel != null:
		_log_panel.visible = false
	_update_hint()


func _on_log_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_close_log()
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_close_log()


func _rebuild_log() -> void:
	if _log_box == null:
		return
	for c in _log_box.get_children():
		_log_box.remove_child(c)
		c.queue_free()
	var start := maxi(0, _history.size() - 120)
	if _history.is_empty():
		UIKit.label(_log_box, "story.log_empty", 15, UIKit.DIM)
	else:
		for i in range(start, _history.size()):
			var h: Dictionary = _history[i]
			var row := VBoxContainer.new()
			row.add_theme_constant_override("separation", 2)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_log_box.add_child(row)
			var nm := str(h.get("name", ""))
			if nm == "" or nm == "旁白":
				# 旁白不挂名字行，只靠正文字号和颜色区分，记录读起来才不碎
				pass
			else:
				var head := nm
				var ttl := str(h.get("title", ""))
				if ttl != "":
					head += "  " + ttl
				UIKit.label(row, head, 12, UIKit.ACCENT)
			var body_color := UIKit.TEXT
			if nm == "" or nm == "旁白":
				body_color = Color(UIKit.TEXT, 0.82)
			var body := UIKit.label(row, str(h.get("text", "")), 16, body_color)
			body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_scroll.set_deferred("scroll_vertical", 1 << 20)
	call_deferred("_scroll_log_to_bottom")


## 记录打开时应停在最新一句，而不是逗留在最老的一行
func _scroll_log_to_bottom() -> void:
	if _log_scroll == null or not is_instance_valid(_log_scroll):
		return
	for i in 2:
		await get_tree().process_frame
	if _log_scroll == null or not is_instance_valid(_log_scroll):
		return
	var bar := _log_scroll.get_v_scroll_bar()
	if bar != null:
		_log_scroll.scroll_vertical = int(bar.max_value)


func _set_location(text: String) -> void:
	var t := text.strip_edges()
	_loc_spec = t
	if _location_label == null:
		return
	_location_label.text = ("// " + t) if t != "" else ""
	_location_label.visible = t != ""


func _show_choices(opts: Array) -> void:
	if _choice_panel == null or _choice_box == null:
		_finish()
		return
	_hide_choices()
	state = State.CHOOSING
	_lock_t = 0.0
	# 选项处不自动跳：跳过遇到分支就停，交给人选
	_skipping = false
	_auto = false
	_update_tool_buttons()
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
	var was_seen := is_seen(entry)
	_mark_seen(entry)
	_mark_resume()
	_lock_t = skip_gap
	if _name_label != null:
		_name_label.text = str(entry.get("name", ""))
		_name_label.visible = _name_label.text != ""
	_highlight_speaker(str(entry.get("name", "")))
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
	_push_history(entry)
	_auto_t = 0.0
	_skip_t = 0.0
	if _skipping and not was_seen:
		# 跳过只跳读过的：撞到没读过的句子就停下，把这一句完整交给玩家看
		_skipping = false
		_notice = _loc("story.skip_unseen_stop")
		_notice_t = 3.0
		_update_tool_buttons()
	if _skipping:
		# 跳过：直接把整句拍出来，下一步由 _process 以极短间隔推进
		_lock_t = SKIP_STEP_GAP
		_complete_typing(false)
		_update_hint()
		return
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
	_auto = false
	_skipping = false
	_update_tool_buttons()
	# 这一章读完了，断点没用了；不清会让列表页一直显示「继续」
	clear_resume()
	state = State.FINISHED
	_update_hint()
	story_finished.emit()


func _update_hint() -> void:
	if _hint_label != null:
		var show := not _paused and not _log_open and not _ui_hidden and not _auto and not _skipping
		_hint_label.visible = show and state == State.WAITING and _lock_t <= 0.0
		if _notice_t > 0.0:
			_hint_label.text = _notice
		elif _auto:
			_hint_label.text = _loc("story.hint_auto")
		elif _skipping:
			_hint_label.text = _loc("story.hint_skip")
		else:
			_hint_label.text = _loc("story.hint_next")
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

## 手动推进时先收掉自动/跳过（对齐 Ren'Py：afm_after_click 默认关，点击即退出自动）
func _cancel_auto_skip() -> void:
	if _auto or _skipping:
		_auto = false
		_skipping = false
		_update_tool_buttons()


func _gui_input(event: InputEvent) -> void:
	if _paused:
		return
	if _log_open:
		return
	if _ui_hidden:
		# 隐藏界面时点一下先恢复 UI，不推进剧情
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_toggle_ui_hidden()
			accept_event()
		elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
			_toggle_ui_hidden()
			accept_event()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_cancel_auto_skip()
			try_advance()
			accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_cancel_auto_skip()
			try_advance()
			accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not (event as InputEventKey).echo:
		var k := event as InputEventKey
		if k.keycode == KEY_ESCAPE:
			if _log_open:
				_close_log()
				get_viewport().set_input_as_handled()
			elif _ui_hidden:
				_toggle_ui_hidden()
				get_viewport().set_input_as_handled()
			elif _paused or (state != State.FINISHED and state != State.IDLE):
				_toggle_pause()
				get_viewport().set_input_as_handled()
			return
	if _paused or player_locked():
		return
	if event is InputEventKey and event.pressed and not (event as InputEventKey).echo:
		var k2 := event as InputEventKey
		if k2.keycode == KEY_SPACE or k2.keycode == KEY_ENTER or k2.keycode == KEY_KP_ENTER or event.is_action_pressed("ui_accept"):
			if try_advance():
				_cancel_auto_skip()
				get_viewport().set_input_as_handled()


## 外部可查询的“当前是否还允许输入推进”
func player_locked() -> bool:
	if _paused:
		return true
	if _log_open or _ui_hidden:
		return true
	return (state != State.TYPING and state != State.WAITING) or _lock_t > 0.0