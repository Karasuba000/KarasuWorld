extends Control

## 结算界面：糊掉的游戏画面当背景 → 边框亮起 → 灰色填充 → 成绩淡入
## 三个阶段由 _tick_reveal 按时间推进，便于无头自检按固定 dt 检查顺序

const PANEL_W := 620.0
const RIGHT_W := 360.0
const PANEL_GAP := 1.0
const PANEL_H := 580.0
const SEQ_BORDER := 0.34     ## 边框亮起
const SEQ_FILL := 0.40       ## 灰色填充（从顶部往下填）
const SEQ_CONTENT := 0.36    ## 成绩淡入
const FILL_COLOR := Color("#2C3237")
const BORDER_W := 2.0

## 右侧判定时间轴：纵轴=歌曲时间，横向=四轨，MISS 用红叉，命中用薄荷/金色。
class TimelineView extends Control:
	signal hover_changed(index: int)

	const TOP := 28.0
	const BOTTOM := 16.0
	const TIME_W := 50.0
	const LANE_X0 := 92.0
	const LANE_STEP := 58.0
	const MINT := Color("#1FF0C0")
	const GOLD := Color("#FFD24A")
	const RED := Color("#FF3B4D")
	const DIM := Color("#7C8A90")

	var events: Array = []
	var duration := 0.0
	var hovered := -1

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_exited.connect(func() -> void:
			hovered = -1
			queue_redraw()
			hover_changed.emit(-1)
		)

	func set_data(data: Array, dur: float) -> void:
		events = data
		duration = maxf(dur, 0.0)
		hovered = -1
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			_hover_at((event as InputEventMouseMotion).position)

	func _hover_at(pos: Vector2) -> void:
		if events.is_empty() or duration <= 0.0:
			return
		var best := -1
		var best_d := 13.0
		var top := TOP
		var h := maxf(size.y - TOP - BOTTOM, 1.0)
		for i in events.size():
			var e: Dictionary = events[i]
			var y: float = top + clampf(float(e.get("t", 0.0)) / duration, 0.0, 1.0) * h
			var x: float = LANE_X0 + float(int(e.get("lane", 0))) * LANE_STEP
			var d := maxf(absf(pos.y - y), absf(pos.x - x) * 0.45)
			if d < best_d:
				best_d = d
				best = i
		if best != hovered:
			hovered = best
			queue_redraw()
			hover_changed.emit(best)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var top := TOP
		var bottom := maxf(h - BOTTOM, top + 1.0)
		var plot_h := bottom - top
		var font := ThemeDB.fallback_font
		# 时间竖轴 + 轨道竖线
		draw_line(Vector2(TIME_W, top), Vector2(TIME_W, bottom), Color(1, 1, 1, 0.28), 1.0)
		for lane in 4:
			var x := LANE_X0 + float(lane) * LANE_STEP
			draw_line(Vector2(x, top), Vector2(x, bottom), Color(1, 1, 1, 0.07), 1.0)
			draw_string(font, Vector2(x - 3.0, top - 9.0), str(lane + 1), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color(1, 1, 1, 0.38))
		if duration <= 0.0 or events.is_empty():
			draw_string(font, Vector2(TIME_W + 10.0, top + 22.0), "NO TIMELINE DATA", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(DIM, 0.8))
			return
		# 5 条时间刻度
		for i in 5:
			var t := duration * float(i) / 4.0
			var y := top + plot_h * float(i) / 4.0
			draw_line(Vector2(TIME_W, y), Vector2(w - 8.0, y), Color(1, 1, 1, 0.055), 1.0)
			draw_string(font, Vector2(0.0, y + 3.0), _fmt(t), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color(DIM, 0.9))
		# 每个判定：命中是短线，MISS 是红叉
		for i in events.size():
			var e: Dictionary = events[i]
			var y := top + clampf(float(e.get("t", 0.0)) / duration, 0.0, 1.0) * plot_h
			var x := LANE_X0 + float(int(e.get("lane", 0))) * LANE_STEP
			var grade := str(e.get("grade", "perfect"))
			if grade == "miss":
				draw_line(Vector2(x - 5.0, y - 3.5), Vector2(x + 5.0, y + 3.5), Color(RED, 0.95), 1.5)
				draw_line(Vector2(x - 5.0, y + 3.5), Vector2(x + 5.0, y - 3.5), Color(RED, 0.95), 1.5)
			else:
				var col := MINT if grade == "perfect" else GOLD
				var half := 5.0 if str(e.get("type", "tap")) == "hold" else 3.5
				draw_rect(Rect2(x - half, y - 1.0, half * 2.0, 2.0), Color(col, 0.9), true)
			if i == hovered:
				draw_line(Vector2(TIME_W, y), Vector2(w - 6.0, y), Color(MINT, 0.45), 1.0)
				draw_rect(Rect2(x - 7.0, y - 7.0, 14.0, 14.0), Color(MINT, 0.95), false, 1.0)

	func _fmt(t: float) -> String:
		var total := int(maxf(t, 0.0))
		return "%d:%02d" % [total / 60, total % 60]


var rec := {}

## 这一把是不是从编辑器「试玩」来的：是的话多一个「返回编辑器」，也不显示重试的强调
var from_editor := false
var panel_w := PANEL_W + RIGHT_W + PANEL_GAP
var panel_h := PANEL_H

var t := 0.0
var border_alpha := 0.0
var fill_ratio := 0.0
var content_alpha := 0.0
var reveal_done := false

var bg_rect: TextureRect
var panel: Control
var fill: ColorRect
var content: CenterContainer
var border_box: Control
var buttons: Array = []
var timeline_view: TimelineView
var timeline_detail: Label
var timeline_events: Array = []
var timeline_duration := 0.0
var timeline_block: Control
## 首次通关魔王曲：结算看完后自动接制作人员名单
var credits_strip: Button
var credits_left := 0.0
var credits_armed := false
var credits_go := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	AchToast.result_mode = true
	if Game.last_result.is_empty():
		rec = {"title": "", "diff": "", "rec": {"score": 0, "acc": 1.0, "combo": 0,
			"counts": {"perfect": 0, "good": 0, "miss": 0}, "grade": "F"}}
	else:
		rec = Game.last_result
	from_editor = bool(Game.last_play.get("from_editor", false))
	if from_editor:
		panel_h = PANEL_H + 58.0   # 多一行「返回编辑器」，面板跟着加高，别把内容挤出边框
	_build_bg()
	_build_panel()
	_build_content()
	_build_credits_strip()
	_build_timeline_block()
	_build_border()
	_apply(0.0, 0.0, 0.0)

func _process(delta: float) -> void:
	_tick_reveal(delta)
	_tick_credits(delta)

# ---------------- 背景 ----------------

func _build_bg() -> void:
	if Game.result_bg != null:
		bg_rect = TextureRect.new()
		bg_rect.texture = Game.result_bg
		bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg_rect)
		var scrim := ColorRect.new()
		scrim.color = Color(0.02, 0.025, 0.03, 0.55)
		scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(scrim)
	else:
		UIKit.bg_rect(self)
		UIKit.grid_bg(self, 96, 0.02)
	UIKit.frame_ticks(self, 26)

# ---------------- 面板 ----------------

func _build_panel() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	panel = Control.new()
	panel.custom_minimum_size = Vector2(panel_w, panel_h)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panel)

	# 灰色填充层（从顶部往下长）
	fill = ColorRect.new()
	fill.color = Color(FILL_COLOR, 0.0)
	fill.position = Vector2.ZERO
	fill.size = Vector2(panel_w, 0.0)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(fill)

func _build_content() -> void:
	content = CenterContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_right = -(RIGHT_W + PANEL_GAP)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(content)
	var center := UIKit.vbox(content, 6)

	var title_lbl := UIKit.label(center, str(rec.get("title", "")), 22, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	if bool(rec.get("boss_hp", false)):
		UIKit.redact_label(title_lbl, "boss_result_title", 1.0)
	var diff_txt := str(Loc.t("result.difficulty"), " ", str(rec.get("diff", "")).to_upper())
	var r: Dictionary = rec["rec"]
	UIKit.label(center, diff_txt, 15, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	if bool(rec.get("practice", false)):
		UIKit.label(center, str(
			Loc.t("result.practice_mode"), " · ", "%.2fx" % float(rec.get("rate", 1.0)),
			" · ", Loc.t("result.no_score_saved"),
		), 14, UIKit.HOLD, HORIZONTAL_ALIGNMENT_CENTER)

	var grade := str(r.get("grade", "F"))
	UIKit.label(center, grade, 88, Judge.grade_color(grade), HORIZONTAL_ALIGNMENT_CENTER)

	# 全连 / 全 Perfect 标记
	var badges: Array = []
	if bool(r.get("ap", false)):
		badges.append("ALL PERFECT")
	elif bool(r.get("fc", false)):
		badges.append("FULL COMBO")
	if not badges.is_empty():
		UIKit.label(center, " · ".join(PackedStringArray(badges)), 18, UIKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)

	UIKit.label(center, str(Loc.t("result.score"), " ", r.get("score", 0)), 30, UIKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	UIKit.label(center, str(
		Loc.t("common.accuracy"), " ", _pct(r.get("acc", 0.0)),
		" · ", Loc.t("common.max_combo"), " ", r.get("combo", 0),
	), 18, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)

	var counts: Dictionary = r.get("counts", {})
	UIKit.label(center, str(
		"Perfect ", counts.get("perfect", 0),
		" · Good ", counts.get("good", 0),
		" · Miss ", counts.get("miss", 0),
	), 16, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)

	# 判定质量：早/晚与平均偏差（只统计命中音符）
	if int(r.get("total", 0)) > 0:
		var judge: Dictionary = r.get("judge", {})
		UIKit.label(center, str(
			Loc.t("common.early"), " ", r.get("early", 0), " · ", Loc.t("common.late"), " ", r.get("late", 0),
			" · ", Loc.t("result.avg_offset"), " ", _signed(float(r.get("avg_delta", 0.0))), "ms",
		), 15, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
		if not judge.is_empty():
			UIKit.label(center, str(
				Loc.t("result.judgment_window"), " ±", int(judge.get("perfect_ms", 45)), "/", int(judge.get("good_ms", 100)), "ms",
			), 13, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
		if r.has("speed"):
			var spd := float(r.get("speed", 1.0))
			var off := float(r.get("offset_ms", 0.0))
			var off_s := ("+" if off >= 0.0 else "") + str(int(round(off)))
			UIKit.label(center, str(
				Loc.t("result.run_settings_speed"), " ", "%.2fx" % spd,
				" · ", Loc.t("result.offset"), " ", off_s, "ms",
				" · ", Loc.t("result.slant"), " ", Loc.t("common.on") if bool(r.get("slant", true)) else Loc.t("common.off"),
			), 13, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)

	# 收集品 / Kcoin 结算
	var reward: Dictionary = Game.last_reward if Game.last_reward is Dictionary else {}
	if not reward.is_empty():
		var drop := str(reward.get("drop", ""))
		if drop != "":
			var ce: Dictionary = Collect.entry(drop)
			if Collect.is_void_entry(drop):
				_add_corrupt_drop(center, drop)
				UIKit.label(center, Loc.t("result.check_the_bottom_slots_on_the_collectibl"), 13, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
			else:
				UIKit.label(center, str(Loc.t("result.collected"), " · ", str(ce.get("title", drop)), " · ", str(ce.get("package_name", "卷宗"))), 17, UIKit.HOLD, HORIZONTAL_ALIGNMENT_CENTER)
				UIKit.label(center, Loc.t("result.read_it_in_the_collectibles_dossier_to_e"), 13, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			var kc := int(reward.get("kcoin", 0))
			UIKit.label(center, "Kcoin +%d" % kc, 18, UIKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	center.add_child(spacer)

	# 试玩结束：第一行给个明确的回编辑器入口，别让人从结算只能回曲库
	if from_editor:
		var b_back_edit := UIKit.primary_button(center, "返回编辑器", Vector2(320, 50), 17)
		b_back_edit.pressed.connect(func() -> void: Game.goto_scene("res://scenes/editor.tscn"))

	var row1 := UIKit.hbox(center, 10)
	row1.alignment = BoxContainer.ALIGNMENT_CENTER
	var b_retry := UIKit.button(row1, "重新开始", Vector2(190, 52), 17)
	b_retry.pressed.connect(func() -> void: Game.goto_scene("res://scenes/play.tscn"))
	var pending := Game.credits_pending
	var menu_w := 210.0 if pending else 190.0
	var b_menu := UIKit.button(row1, "继续  ›" if pending else "返回选曲", Vector2(menu_w, 52), 17)
	b_menu.pressed.connect(_on_menu_btn)

	var row2 := UIKit.hbox(center, 10)
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	var b_cal := UIKit.button(row2, "设置", Vector2(170, 48), 16)
	b_cal.pressed.connect(func() -> void: _open_sub("res://scenes/settings.tscn"))
	var b_edit := UIKit.button(row2, "谱面编辑器", Vector2(180, 48), 16)
	b_edit.pressed.connect(func() -> void: _open_sub("res://scenes/editor.tscn"))
	buttons = [b_retry, b_menu, b_cal, b_edit]

func _build_timeline_block() -> void:
	var block := Control.new()
	timeline_block = block
	block.position = Vector2(PANEL_W + PANEL_GAP, 0.0)
	block.size = Vector2(RIGHT_W, panel_h)
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(block)

	var bg := ColorRect.new()
	bg.position = Vector2.ZERO
	bg.size = block.size
	bg.color = Color(0.018, 0.026, 0.030, 0.94)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(bg)

	var sep := ColorRect.new()
	sep.position = Vector2(PANEL_W, 0.0)
	sep.size = Vector2(PANEL_GAP, panel_h)
	sep.color = Color(UIKit.LINE, 0.95)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(sep)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	block.add_child(margin)
	var v := UIKit.vbox(margin, 7)

	# 时间轴上方：玩家头像 + 名字 + ID
	var prow := UIKit.hbox(v, 10)
	var avatar_frame := PanelContainer.new()
	avatar_frame.custom_minimum_size = Vector2(52, 52)
	var av_sb := StyleBoxFlat.new()
	av_sb.bg_color = Color(0.015, 0.022, 0.026)
	av_sb.border_color = Color(UIKit.LINE, 0.95)
	av_sb.set_border_width_all(1)
	av_sb.set_content_margin_all(0)
	avatar_frame.add_theme_stylebox_override("panel", av_sb)
	prow.add_child(avatar_frame)
	var avatar := TextureRect.new()
	avatar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar_frame.add_child(avatar)
	var initial := UIKit.label(avatar_frame, Game.account_name().left(1), 21, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	initial.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	initial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = Game.account_avatar_texture()
	if tex != null:
		avatar.texture = tex
		initial.visible = false
	else:
		avatar.visible = false

	var pinfo := UIKit.vbox(prow, 0)
	pinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pname := UIKit.label(pinfo, Game.account_name(), 17, UIKit.TEXT)
	pname.clip_text = true
	pname.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var pid := UIKit.label(pinfo, "ID · " + Game.account_id(), 10, UIKit.DIM)
	pid.clip_text = true
	pid.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIKit.label(pinfo, "PLAYER", 9, Color(UIKit.DIM, 0.75))

	UIKit.hairline(v)
	var head := UIKit.hbox(v, 8)
	UIKit.label(head, "判定时间轴", 16, UIKit.TEXT)
	var hspacer := Control.new()
	hspacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hspacer)
	UIKit.label(head, "TIMELINE", 9, Color(UIKit.DIM, 0.75))

	var r: Dictionary = rec["rec"]
	var counts: Dictionary = r.get("counts", {})
	UIKit.label(v, str(
		"PERFECT ", counts.get("perfect", 0),
		" · GOOD ", counts.get("good", 0),
		" · MISS ", counts.get("miss", 0),
	), 10, UIKit.DIM)

	timeline_view = TimelineView.new()
	timeline_view.custom_minimum_size = Vector2(0, 238)
	timeline_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(timeline_view)

	var leg := UIKit.hbox(v, 10)
	UIKit.label(leg, "■ 命中", 10, UIKit.ACCENT)
	UIKit.label(leg, "■ GOOD", 10, UIKit.GOLD)
	UIKit.label(leg, "✕ MISS", 10, UIKit.DANGER)
	var lspacer := Control.new()
	lspacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leg.add_child(lspacer)
	UIKit.label(leg, "纵轴 = 时间", 9, Color(UIKit.DIM, 0.8))

	timeline_detail = UIKit.label(v, "将指针移至标记上以查看具体时间。", 10, UIKit.DIM)
	timeline_detail.clip_text = true
	timeline_detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var data = rec.get("timeline", [])
	timeline_events = data if data is Array else []
	timeline_duration = float(rec.get("duration", 0.0))
	if timeline_events.size() > 0 and timeline_duration <= 0.0:
		var last := 0.0
		for e in timeline_events:
			last = maxf(last, float(e.get("t", 0.0)))
		timeline_duration = last + 1.0
	timeline_view.set_data(timeline_events, timeline_duration)
	timeline_view.hover_changed.connect(_on_timeline_hover)
	if timeline_events.is_empty():
		timeline_detail.text = Loc.t("result.no_judgment_timeline_data_for_this_run")

func _build_credits_strip() -> void:
	if not Game.credits_pending:
		return
	var layer := CenterContainer.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	layer.offset_top = -64
	layer.offset_bottom = -16
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)

	credits_strip = Button.new()
	credits_strip.custom_minimum_size = Vector2(430, 44)
	credits_strip.focus_mode = Control.FOCUS_NONE
	credits_strip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	credits_strip.add_theme_font_size_override("font_size", 15)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.033, 0.94)
	sb.border_color = Color(UIKit.GOLD, 0.55)
	sb.set_border_width_all(1)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	credits_strip.add_theme_stylebox_override("normal", sb)
	var hov := sb.duplicate() as StyleBoxFlat
	hov.bg_color = Color(UIKit.GOLD, 0.10)
	hov.border_color = Color(UIKit.GOLD, 0.95)
	credits_strip.add_theme_stylebox_override("hover", hov)
	var prs := sb.duplicate() as StyleBoxFlat
	prs.bg_color = Color(UIKit.GOLD, 0.18)
	prs.border_color = Color(UIKit.GOLD, 0.95)
	credits_strip.add_theme_stylebox_override("pressed", prs)
	credits_strip.add_theme_color_override("font_color", UIKit.GOLD)
	credits_strip.add_theme_color_override("font_hover_color", UIKit.TEXT)
	credits_strip.add_theme_color_override("font_pressed_color", UIKit.TEXT)
	credits_strip.modulate = Color(1, 1, 1, 0)
	credits_strip.pressed.connect(_open_credits)
	layer.add_child(credits_strip)
	credits_left = 8.0
	_refresh_credits_strip()

func _tick_credits(dt: float) -> void:
	if credits_strip == null or not Game.credits_pending or credits_go:
		return
	if not reveal_done:
		return
	if not credits_armed:
		credits_armed = true
		credits_left = 8.0
		_refresh_credits_strip()
		var tw := create_tween()
		tw.tween_property(credits_strip, "modulate:a", 1.0, 0.35)
		return
	var before := int(ceil(credits_left))
	credits_left = maxf(credits_left - dt, 0.0)
	if int(ceil(credits_left)) != before:
		_refresh_credits_strip()
	if credits_left <= 0.0:
		_open_credits()

func _refresh_credits_strip() -> void:
	if credits_strip == null:
		return
	credits_strip.text = "第一章 · 通关   ·   制作人员名单   ▸   %d" % maxi(int(ceil(credits_left)), 0)

func _open_credits() -> void:
	if credits_go:
		return
	credits_go = true
	Game.open_credits("res://scenes/menu.tscn", true)

func _on_menu_btn() -> void:
	if Game.credits_pending:
		_open_credits()
	else:
		Game.goto_scene(Game.go_back_scene("res://scenes/menu.tscn"))

func _open_sub(path: String) -> void:
	Game.back_scene = "res://scenes/result.tscn"
	Game.goto_scene(path)

func _unhandled_input(event: InputEvent) -> void:
	# 结算页按返回 = 返回选曲（不是回第一章）；回到的是刚才那首
	if event.is_action_pressed("ui_cancel"):
		_on_menu_btn()
		accept_event()

func _on_timeline_hover(index: int) -> void:
	if timeline_detail == null:
		return
	if index < 0 or index >= timeline_events.size():
		timeline_detail.text = "将指针移至标记上以查看具体时间。"
		timeline_detail.add_theme_color_override("font_color", UIKit.DIM)
		return
	var e: Dictionary = timeline_events[index]
	var t := float(e.get("t", 0.0))
	var mins := int(t / 60.0)
	var sec := t - float(mins * 60)
	var grade := str(e.get("grade", "perfect"))
	var kind := str(e.get("type", "tap")).to_upper()
	timeline_detail.text = "%d:%04.1f  ·  LANE %d  ·  %s  ·  %s" % [mins, sec, int(e.get("lane", 0)) + 1, grade.to_upper(), kind]
	var col := UIKit.ACCENT
	if grade == "good":
		col = UIKit.GOLD
	elif grade == "miss":
		col = UIKit.DANGER
	timeline_detail.add_theme_color_override("font_color", col)


func _add_corrupt_drop(parent: VBoxContainer, drop: String) -> void:
	var row := UIKit.hbox(parent, 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	UIKit.label(row, "获得「%s」 ·" % Collect.void_label(), 17, UIKit.HOLD)
	var box := Control.new()
	box.custom_minimum_size = Vector2(230, 26)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(box)
	var corr := BossCorruption.new()
	corr.configure(abs(hash("void_result:" + drop)), BossCorruption.Mode.ROW, 0.9)
	corr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_child(corr)

func _build_border() -> void:
	border_box = Control.new()
	border_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	border_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	border_box.draw.connect(_draw_border)
	panel.add_child(border_box)

func _draw_border() -> void:
	var a := border_alpha
	if a <= 0.001:
		return
	var inset := (1.0 - a) * 26.0
	var w := panel_w - inset * 2.0
	var h := panel_h - inset * 2.0
	var rect := Rect2(Vector2(inset, inset), Vector2(w, h))
	var col := Color(UIKit.ACCENT, a)
	border_box.draw_rect(rect, col, false, BORDER_W)
	# 四角短强调线：边框“亮起”时先看到角，再连成整个框
	var tk := 22.0
	var thick := 3.0
	border_box.draw_line(rect.position, rect.position + Vector2(tk, 0), col, thick)
	border_box.draw_line(rect.position, rect.position + Vector2(0, tk), col, thick)
	border_box.draw_line(rect.position + Vector2(rect.size.x, 0), rect.position + Vector2(rect.size.x - tk, 0), col, thick)
	border_box.draw_line(rect.position + Vector2(rect.size.x, 0), rect.position + Vector2(rect.size.x, tk), col, thick)
	border_box.draw_line(rect.position + Vector2(0, rect.size.y), rect.position + Vector2(tk, rect.size.y), col, thick)
	border_box.draw_line(rect.position + Vector2(0, rect.size.y), rect.position + Vector2(0, rect.size.y - tk), col, thick)
	border_box.draw_line(rect.position + rect.size, rect.position + rect.size - Vector2(tk, 0), col, thick)
	border_box.draw_line(rect.position + rect.size, rect.position + rect.size - Vector2(0, tk), col, thick)
	# 灰色填充的前沿
	if fill_ratio > 0.001 and fill_ratio < 0.999:
		var y := inset + h * fill_ratio
		border_box.draw_rect(Rect2(inset, y - 1.0, w, 2.0), Color(UIKit.TEXT, 0.5))

# ---------------- 编排 ----------------

func _tick_reveal(dt: float) -> void:
	if reveal_done:
		return
	t += dt
	var pb := clampf(t / SEQ_BORDER, 0.0, 1.0)
	var pf := clampf((t - SEQ_BORDER) / SEQ_FILL, 0.0, 1.0)
	var pc := clampf((t - SEQ_BORDER - SEQ_FILL) / SEQ_CONTENT, 0.0, 1.0)
	_apply(pb, pf, pc)
	if pc >= 1.0:
		reveal_done = true

func _apply(border: float, fill_r: float, content_a: float) -> void:
	border_alpha = border
	fill_ratio = fill_r
	content_alpha = content_a
	if fill != null:
		fill.size = Vector2(panel_w, panel_h * fill_ratio)
		fill.color = Color(FILL_COLOR, 1.0 if fill_ratio > 0.0 else 0.0)
	if content != null:
		content.modulate = Color(1, 1, 1, content_a)
	if timeline_block != null:
		timeline_block.modulate = Color(1, 1, 1, content_a)
	for b in buttons:
		if b is Button:
			(b as Button).disabled = content_a < 0.999
	if credits_strip != null:
		credits_strip.modulate.a = content_a
		credits_strip.disabled = content_a < 0.999
	if border_box != null:
		border_box.queue_redraw()

func _pct(v: float) -> String:
	return str(roundf(v * 10000.0) / 100.0) + "%"

func _signed(v: float) -> String:
	return str("+", int(roundf(v))) if v >= 0.0 else str(int(roundf(v)))
