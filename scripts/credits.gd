extends Control

## 制作人员名单（STAFF ROLL）
## 两种入口：设置里手动观看；六首魔王曲全部通关后由结算页自动接进来。
## 版式按片尾字幕的老规矩：黑场、上下渐隐、职责右对齐 + 姓名左对齐、匀速慢滚，
## 最后在“你”上停住再淡出——不是把名单一次性糊在屏幕上。

const SCREEN_W := 1280.0
const SCREEN_H := 720.0
const SPEED := 58.0          ## 像素/秒（720p 下约等于片尾常用的 3px/帧）
const PRE_HOLD := 1.4        ## 开场：标题停在下方不动
const START_OFFSET := 450.0  ## 开场时卷轴已经探进画面这么多，标题不会从纯黑里蹦出来
const END_HOLD := 2.8        ## “你”停在画面中央后停住
const EDGE := 116.0          ## 上下渐隐高度
const INPUT_LOCK := 0.7      ## 进场后短暂锁输入，防止上一次点击把片尾直接跳掉

const ROLES := [
	["总制作", "鸦羽"],
	["开场影像", "Furrinist"],
	["音乐", "暮夜小黑cat"],
	["部分音乐 / 系统曲", "鸦羽"],
	["编曲", "暮夜小黑cat / 鸦羽"],
	["素材整理 / 系统", "鸦羽"],
	["代码搭建", "鸦羽"],
	["技术指导", "鸦羽"],
	["UI 设计", "鸦羽"],
	["冒烟测试", "鸦羽"],
	["难度定级", "鸦羽"],
	["谱面制作", "鸦羽"],
	["文案编写", "鸦羽"],
	["绘画 / 曲绘", "爆炒耀耀"],
]

const THANKS := [
	"星澄",
	"鸦羽",
	"暮夜小黑cat",
	"爆炒耀耀",
	"糖糖很",
	"清风",
	"琴都弹断了（喵喵喵）",
	"龙学长",
	"待晴幸来",
]

var stage: Control
var roll: VBoxContainer
var fade_top: TextureRect
var fade_bottom: TextureRect
var skip_btn: Button
var progress: ColorRect
var black: ColorRect
var clear_card: ColorRect
var ambience: AudioStreamPlayer
var you_label: Label

var content_h := 0.0
var target := 0.0
var progress_px := 0.0
var t := 0.0
var hold_t := 0.0
var start_delay := 0.0
var started := false
var leaving := false
var _auto := false
var _entered_ms := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_entered_ms = Time.get_ticks_msec()
	_auto = Game.credits_auto
	if _auto:
		Game.mark_credits_seen()

	UIKit.bg_rect(self)
	UIKit.grid_bg(self, 96, 0.018)
	_build_stage()
	_build_roll()
	await _finish_layout()
	_build_edges()
	_build_hud()
	_build_black()
	_setup_audio()

	if _auto:
		_play_clear_card()
	else:
		started = true
	_fade_from_black()

# ---------------- 结构 ----------------

func _build_stage() -> void:
	stage = Control.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.clip_contents = true
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)

	roll = VBoxContainer.new()
	roll.add_theme_constant_override("separation", 0)
	roll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(roll)

func _build_roll() -> void:
	_add_spacer(58)

	UIKit.label(roll, "乌 羽 世 界", 52, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_tag_c("K A R A S U W O R L D   ·   S T A F F   R O L L", 10, Color(UIKit.DIM, 0.85))
	_tag_c("D E M O   B U I L D", 10, Color(UIKit.ACCENT, 0.9))
	_add_spacer(26)
	_rule(180, Color(UIKit.LINE, 1.0), 1)
	_add_spacer(62)

	_section("C R E D I T S", "制作人员名单")
	_add_spacer(18)
	for row in ROLES:
		_credit_row(str(row[0]), str(row[1]))
		_add_spacer(12)
	_add_spacer(58)

	_section("A S S E T S   &   E N G I N E", "素材与引擎")
	_add_spacer(14)
	_tag_c("Godot Engine 4.7.2  ·  MIT License", 11, Color(UIKit.DIM, 0.9))
	_tag_c("UI / 抽卡音效  ·  CC0 1.0", 11, Color(UIKit.DIM, 0.9))
	_tag_c("开场影像  ·  ©2026 Furrinist", 11, Color(UIKit.DIM, 0.9))
	_tag_c("曲目版权归各曲目作者所有", 10, Color(UIKit.DIM, 0.8))
	_add_spacer(74)

	_section("S P E C I A L   T H A N K S", "感谢名单")
	_add_spacer(18)
	_thanks_grid(THANKS)
	_add_spacer(116)

	_tag_c("以及正在游玩本作的——", 14, Color(UIKit.DIM, 0.95))
	_add_spacer(8)
	you_label = UIKit.label(roll, "你", 104, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_add_spacer(4)
	_rule(74, Color(UIKit.ACCENT, 0.9), 2)
	_add_spacer(26)
	UIKit.label(roll, "感谢游玩", 26, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_tag_c("T H A N K   Y O U   F O R   P L A Y I N G", 10, Color(UIKit.DIM, 0.8))
	_add_spacer(34)
	var ver := str(ProjectSettings.get_setting("application/config/version", ""))
	_tag_c(Loc.t("common.karasuworld") + "  ·  " + ver, 10, Color(UIKit.DIM, 0.55))
	_add_spacer(160)

func _finish_layout() -> void:
	await get_tree().process_frame
	var min_size := roll.get_combined_minimum_size()
	roll.size = Vector2(SCREEN_W, min_size.y)
	content_h = min_size.y
	await get_tree().process_frame
	var you_y := you_label.position.y + you_label.size.y * 0.5
	# 滚到“你”正好落在画面中线；起点已经探进画面 START_OFFSET
	target = maxf(SCREEN_H * 0.5 - START_OFFSET + you_y, 0.0)
	roll.position = Vector2(0.0, SCREEN_H - START_OFFSET)

func _section(tag: String, title: String) -> void:
	_tag_c(tag, 10, Color(UIKit.ACCENT, 0.95))
	_add_spacer(6)
	UIKit.label(roll, title, 19, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)

func _credit_row(role: String, name_text: String) -> void:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	roll.add_child(center)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 30)
	center.add_child(h)

	var r := UIKit.label(h, role, 14, Color(UIKit.DIM, 0.92), HORIZONTAL_ALIGNMENT_RIGHT)
	r.custom_minimum_size = Vector2(200, 34)
	r.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var n := UIKit.label(h, name_text, 21, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	n.custom_minimum_size = Vector2(112, 34)
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _thanks_grid(names: Array) -> void:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	roll.add_child(center)
	var v := UIKit.vbox(center, 12)
	v.custom_minimum_size = Vector2(528, 0)
	var rows := int(ceil(float(names.size()) / 2.0))
	for row in rows:
		var hr := UIKit.hbox(v, 48)
		hr.alignment = BoxContainer.ALIGNMENT_CENTER
		for c in 2:
			var idx := row * 2 + c
			var text := str(names[idx]) if idx < names.size() else ""
			var l := UIKit.label(hr, text, 18, Color(UIKit.TEXT, 0.92), HORIZONTAL_ALIGNMENT_CENTER)
			l.custom_minimum_size = Vector2(240, 30)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _tag_c(text: String, size: int, color: Color) -> Label:
	return UIKit.label(roll, text, size, color, HORIZONTAL_ALIGNMENT_CENTER)

func _add_spacer(height: float) -> void:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, height)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	roll.add_child(s)

func _rule(width: float, color: Color, thickness: float) -> void:
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	roll.add_child(c)
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size = Vector2(width, thickness)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(line)

# ---------------- 覆盖层 ----------------

func _build_edges() -> void:
	fade_top = _edge_rect(false)
	fade_bottom = _edge_rect(true)

func _edge_rect(from_bottom: bool) -> TextureRect:
	var grad := Gradient.new()
	if from_bottom:
		grad.set_color(0, Color(UIKit.BG, 0.0))
		grad.set_color(1, Color(UIKit.BG, 1.0))
	else:
		grad.set_color(0, Color(UIKit.BG, 1.0))
		grad.set_color(1, Color(UIKit.BG, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 4
	tex.height = 128
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.z_index = 10
	add_child(tr)
	if from_bottom:
		tr.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		tr.offset_top = -EDGE
	else:
		tr.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		tr.offset_bottom = EDGE
	return tr

func _build_hud() -> void:
	var tag := UIKit.tag(self, "KARASUWORLD  /  STAFF ROLL", 9, Color(UIKit.DIM, 0.55))
	tag.position = Vector2(30, 20)
	tag.z_index = 20

	progress = ColorRect.new()
	progress.color = Color(UIKit.ACCENT, 0.75)
	progress.position = Vector2(0, SCREEN_H - 2.0)
	progress.size = Vector2(0, 2)
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.z_index = 21
	add_child(progress)

	skip_btn = UIKit.icon_button(self, "skip-forward", "跳过", 44.0, 25.0)
	skip_btn.focus_mode = Control.FOCUS_NONE
	skip_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	skip_btn.offset_left = -140
	skip_btn.offset_top = -58
	skip_btn.offset_right = -28
	skip_btn.offset_bottom = -20
	skip_btn.add_theme_color_override("font_color", Color(UIKit.DIM, 0.95))
	skip_btn.z_index = 21
	skip_btn.pressed.connect(_skip)

func _build_black() -> void:
	black = ColorRect.new()
	black.color = Color(0, 0, 0, 1)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.z_index = 60
	add_child(black)

func _fade_from_black() -> void:
	var tw := create_tween()
	tw.tween_property(black, "color:a", 0.0, 0.85).set_trans(Tween.TRANS_SINE)

func _setup_audio() -> void:
	var path := "res://assets/sfx/boot/boot_amb_deep_wind.ogg"
	if not ResourceLoader.exists(path):
		return
	var st = load(path)
	if st == null:
		return
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	ambience = AudioStreamPlayer.new()
	ambience.stream = st
	ambience.volume_db = -23.0
	add_child(ambience)
	ambience.play()

# ---------------- 通关卡 ----------------

func _play_clear_card() -> void:
	stage.modulate.a = 0.0
	clear_card = ColorRect.new()
	clear_card.color = UIKit.BG
	clear_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clear_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear_card.z_index = 40
	add_child(clear_card)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear_card.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)

	UIKit.label(v, "K A R A S U W O R L D   ·   D E M O   C L E A R", 10, Color(UIKit.DIM, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	UIKit.label(v, "CLEAR", 92, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	var line := ColorRect.new()
	line.color = Color(UIKit.ACCENT, 0.9)
	line.custom_minimum_size = Vector2(220, 2)
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(line)
	UIKit.label(v, "Demo 版 · 通关", 18, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	UIKit.label(v, "感谢你的游玩", 13, Color(UIKit.DIM, 0.9), HORIZONTAL_ALIGNMENT_CENTER)

	start_delay = 3.2
	started = true
	# 只淡文字，黑底留到最后再撤；否则 CLEAR 会和片尾标题叠在一起
	var tw := create_tween()
	tw.tween_interval(2.5)
	tw.tween_property(center, "modulate:a", 0.0, 0.65)
	tw.tween_callback(func() -> void:
		if is_instance_valid(clear_card):
			clear_card.queue_free()
			clear_card = null
	)
	tw.tween_property(stage, "modulate:a", 1.0, 0.55)

# ---------------- 滚动 ----------------

func _process(delta: float) -> void:
	if not started or leaving:
		return
	if start_delay > 0.0:
		start_delay = maxf(start_delay - delta, 0.0)
		return

	t += delta
	if t < PRE_HOLD:
		return

	var f := 1.0
	var mt := t - PRE_HOLD
	if mt < 1.2:
		f = lerpf(0.45, 1.0, smoothstep(0.0, 1.0, mt / 1.2))
	var remain := target - progress_px
	if remain < 150.0:
		f = minf(f, lerpf(0.58, 1.0, clampf(remain / 150.0, 0.0, 1.0)))

	progress_px = minf(progress_px + SPEED * f * delta, target)
	roll.position.y = SCREEN_H - START_OFFSET - progress_px
	if target > 0.0:
		progress.size.x = SCREEN_W * clampf(progress_px / target, 0.0, 1.0)

	if progress_px >= target - 0.05:
		hold_t += delta
		if hold_t >= END_HOLD:
			_exit()

func _skip() -> void:
	if leaving:
		return
	if Time.get_ticks_msec() - _entered_ms < int(INPUT_LOCK * 1000.0):
		return
	# 还在通关卡上：先跳过这张卡，别把整段片尾一起跳掉
	if start_delay > 0.0:
		start_delay = 0.0
		if clear_card != null and is_instance_valid(clear_card):
			clear_card.queue_free()
			clear_card = null
		stage.modulate.a = 1.0
		return
	_exit()

func _exit() -> void:
	if leaving:
		return
	leaving = true
	var tw := create_tween()
	tw.tween_property(black, "color:a", 1.0, 0.75).set_trans(Tween.TRANS_SINE)
	if ambience != null:
		tw.parallel().tween_property(ambience, "volume_db", -60.0, 0.75)
	tw.tween_interval(0.05)
	tw.tween_callback(func() -> void:
		Game.credits_auto = false
		Game.goto_scene(Game.credits_return)
	)

func _input(event: InputEvent) -> void:
	if leaving:
		return
	var pressed := false
	if event is InputEventKey:
		var k := event as InputEventKey
		pressed = k.pressed and not k.echo
	elif event is InputEventMouseButton:
		pressed = (event as InputEventMouseButton).pressed
	elif event is InputEventScreenTouch:
		pressed = (event as InputEventScreenTouch).pressed
	if pressed:
		_skip()


