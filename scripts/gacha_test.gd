extends Control

## 抽卡演出测试场景
## 数据墙 → 白卡 → 龙爪撕纸 → 黑墨铺满 → 法阵 → 物品槽/字幕
## 1280×720 设计。水墨主体（龙爪 / 墨溅 / 法阵）用 assets/gacha 下的贴图，
## 其余（数据墙、纸、法阵刻度、光斑）仍用 _draw 画；贴图缺失时自动退回矢量画法。

const BG := Color("#05070A")
const PAPER := Color("#F2EFE6")
const INK := Color("#050505")
const BLUE := Color("#4DA6FF")
const PURPLE := Color("#B44DFF")
const GOLD := Color("#FFD34D")
const RED := Color("#FF3B4D")
const TEXT := Color("#F2F6F7")
const DIM := Color("#7C8A90")

const T_WHITE_START := 1.00
const T_CLAW_START := 3.00
const T_CLAW_END := 3.58
const T_INK_START := 3.58
const T_INK_END := 4.28
const T_CIRCLE_START := 4.28
const T_TEN_GROW := 0.42

const INK_CENTER := Vector2(1000, 650)

const TEX_CLAW := "res://assets/gacha/claw_ink.png"
const TEX_INK := "res://assets/gacha/ink_splash.png"
const TEX_CIRCLE := "res://assets/gacha/magic_circle.png"
const TEX_MARKS := "res://assets/gacha/claw_marks.png"

var _tex_claw: Texture2D
var _tex_ink: Texture2D
var _tex_circle: Texture2D
var _tex_marks: Texture2D
var _tex_tried := false
var _glow_layer: Control

const LANES := [
	{"y": 118.0, "h": 112.0, "dir": -1.0, "speed": 132.0, "seed": 1.7},
	{"y": 300.0, "h": 120.0, "dir": 1.0, "speed": 186.0, "seed": 4.2},
	{"y": 492.0, "h": 112.0, "dir": -1.0, "speed": 238.0, "seed": 8.9},
]

## 爪痕：三道爪子从白卡正中往外挠开，每道爪落下一组平行窄缝（不是一根光带）。
## 画法跟魔王曲曲绘一套语言——单色细线、套着的细方框、黑地被划开的切口。
const SCAR_HUB := Vector2(640.0, 340.0)
const SCAR_GROUPS := [
	{"ang": -0.70, "len": 640.0, "curve": 26.0, "w": 10.5, "gap": 40.0, "delay": 0.00},
	{"ang": 0.34, "len": 700.0, "curve": -22.0, "w": 11.5, "gap": 44.0, "delay": 0.07},
	{"ang": 2.70, "len": 620.0, "curve": 20.0, "w": 10.0, "gap": 38.0, "delay": 0.03},
]

const AUDIO := {
	"data_sci": "data_sci_fi.ogg",
	"data_deep": "data_deep.ogg",
	"data_thud": "data_thud.ogg",
	"paper_1": "paper_tear_01.ogg",
	"paper_2": "paper_tear_02.ogg",
	"paper_3": "paper_tear_03.ogg",
	"paper_4": "paper_tear_04.ogg",
	"paper_5": "paper_tear_05.ogg",
	"slash": "slash_sharp.ogg",
	"deep": "deep_whoosh_3.ogg",
	"swish": "swish_short.ogg",
	"magic_boom": "magic_whir_boom.ogg",
	"magic_sparkle": "magic_sparkle.ogg",
	"magic_whoosh": "magic_whoosh.ogg",
	"bells": "level_up_bells.ogg",
}

var t := 0.0
var playing := true
var rarity := "gold"
var _pending: Dictionary = {}
var _ten_results: Array = []
var _ten_mode := false
var _ten_phase := "intro"
var _ten_cursor := 0
var _ten_circle_t := 0.0
var _skip_btn: Button
var _summary_root: Control
var _finished := false

var _players: Dictionary = {}
var _played: Dictionary = {}
var _paper_variant := 1

var title: Label
var hint: Label
var rarity_label: Label
var item_label: Label
var subtitle: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pending = Game.gacha_pending_result.duplicate(true) if Game.gacha_pending_result is Dictionary else {}
	var ten: Array = Game.gacha_pending_results.duplicate(true) if Game.gacha_pending_results is Array else []
	if ten.size() > 1:
		var rank := {"red": 4, "gold": 3, "purple": 2, "blue": 1}
		for i in ten.size():
			var d: Dictionary = ten[i]
			d["_order"] = i
		ten.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ra := int(rank.get(str(a.get("rarity", "blue")), 1))
			var rb := int(rank.get(str(b.get("rarity", "blue")), 1))
			if ra == rb:
				return int(a.get("_order", 0)) < int(b.get("_order", 0))
			return ra > rb
		)
		_ten_results = ten
		_ten_mode = true
		_ten_phase = "intro"
		_ten_cursor = 0
		_ten_circle_t = 0.0
		_pending = {}
		rarity = str(_ten_results[0].get("rarity", "blue"))
		mouse_filter = Control.MOUSE_FILTER_STOP
	elif not _pending.is_empty():
		rarity = str(_pending.get("rarity", "gold"))
		mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	_setup_audio()
	_build_ui()
	_make_glow_layer()
	if _ten_mode:
		title.text = "GACHA / 十连结果"
		hint.text = "点击继续 · 可跳过并查看全部结果"
	elif not _pending.is_empty():
		title.text = "GACHA / 抽取结果"
		hint.text = "抽卡演出"
	set_process(true)
	queue_redraw()
	_ensure_tex()
	if _glow_layer != null:
		_glow_layer.queue_redraw()


func _setup_audio() -> void:
	for key in AUDIO:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://assets/audio/gacha/" + AUDIO[key])
		p.volume_db = {
			"data_sci": -16.0,
			"data_deep": -12.0,
			"data_thud": -4.0,
			"paper_1": -4.0,
			"paper_2": -4.0,
			"paper_3": -4.0,
			"paper_4": -4.0,
			"paper_5": -4.0,
			"slash": -8.0,
			"deep": -12.0,
			"swish": -16.0,
			"magic_boom": -6.0,
			"magic_sparkle": -12.0,
			"magic_whoosh": -10.0,
			"bells": -14.0,
		}.get(key, -8.0)
		add_child(p)
		_players[key] = p


func _build_ui() -> void:
	title = _make_label("GACHA / 抽卡演出", Vector2(42, 30), Vector2(520, 30), 16, Color(TEXT, 0.62))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.add_theme_constant_override("outline_size", 2)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))

	rarity_label = _make_label("稀有度 / 金", Vector2(900, 30), Vector2(340, 30), 14, Color(GOLD, 0.9))
	rarity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	item_label = _make_label("单曲", Vector2(540, 300), Vector2(200, 80), 28, TEXT)
	item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item_label.add_theme_color_override("font_shadow_color", Color(GOLD, 0.35))
	item_label.add_theme_constant_override("shadow_offset_x", 0)
	item_label.add_theme_constant_override("shadow_offset_y", 2)
	item_label.modulate.a = 0.0

	subtitle = _make_label("获得单曲《The Blooming》", Vector2(140, 618), Vector2(1000, 44), 24, Color(TEXT, 0.96))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_constant_override("outline_size", 2)
	subtitle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	subtitle.modulate.a = 0.0

	hint = _make_label("1 金 / 2 紫 / 3 蓝 / 4 红 / R 重播 / ESC 退出", Vector2(42, 674), Vector2(680, 22), 12, Color(DIM, 0.75))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	if _ten_mode:
		_skip_btn = UIKit.button(self, "跳过 · 查看全部结果", Vector2(186, 34), 13)
		_skip_btn.position = Vector2(1052, 68)
		_skip_btn.size = Vector2(186, 34)
		_skip_btn.focus_mode = Control.FOCUS_NONE
		_skip_btn.pressed.connect(_show_summary)


func _make_label(text_value: String, pos: Vector2, box: Vector2, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text_value
	l.position = pos
	l.size = box
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _process(delta: float) -> void:
	if not playing:
		return
	t += delta
	if _ten_mode:
		if _ten_phase == "intro" and t >= T_CIRCLE_START:
			_enter_ten_circle(0)
		elif _ten_phase == "circle":
			_ten_circle_t = minf(1.0, _ten_circle_t + delta / T_TEN_GROW)
		_trigger_audio()
		_update_ui()
		queue_redraw()
		if _glow_layer != null:
			_glow_layer.queue_redraw()
		return
	_trigger_audio()
	_update_ui()
	queue_redraw()
	if _glow_layer != null:
		_glow_layer.queue_redraw()
	if t >= _end_time():
		playing = false
		_finished = true
		if not _pending.is_empty():
			hint.text = "点击或按空格键继续"
		_update_ui()


func _input(event: InputEvent) -> void:
	if _ten_mode:
		var on_skip: bool = (event is InputEventMouseButton or event is InputEventScreenTouch) and _skip_btn != null and _skip_btn.visible and _skip_btn.get_global_rect().has_point(event.position)
		if on_skip:
			return
		var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		var touch: bool = event is InputEventScreenTouch and event.pressed
		var confirm: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_ESCAPE]
		var skip_key: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_S, KEY_ESCAPE]
		if _ten_phase == "summary":
			if click or touch or confirm:
				_finish()
			return
		if skip_key:
			_show_summary()
			return
		if click or touch or confirm:
			if _ten_phase == "intro":
				t = T_CIRCLE_START
				_enter_ten_circle(0)
			elif _ten_cursor < _ten_results.size() - 1:
				_enter_ten_circle(_ten_cursor + 1)
			else:
				_show_summary()
		return
	if _has_pending():
		var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		var confirm: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_ESCAPE]
		if click or confirm:
			if playing:
				# 第一下跳过剩余演出，第二下才返回
				t = _end_time()
				playing = false
				_finished = true
				hint.text = "点击或按空格键继续"
				_update_ui()
				queue_redraw()
			else:
				_finish()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				_set_rarity("gold")
			KEY_2:
				_set_rarity("purple")
			KEY_3:
				_set_rarity("blue")
			KEY_4:
				_set_rarity("red")
			KEY_R:
				_replay()
			KEY_ESCAPE:
				get_tree().quit()


func _has_pending() -> bool:
	return _ten_mode or not _pending.is_empty()


func _finish() -> void:
	var to := str(Game.gacha_return_scene)
	if to == "":
		to = "res://scenes/gacha.tscn"
	Game.gacha_pending_result = {}
	Game.gacha_pending_results = []
	Game.gacha_return_scene = "res://scenes/gacha.tscn"
	Game.goto_scene(to)


func _set_rarity(value: String) -> void:
	rarity = value
	_replay()


func _replay() -> void:
	for p in _players.values():
		(p as AudioStreamPlayer).stop()
	t = 0.0
	playing = true
	_played.clear()
	_paper_variant = randi_range(1, 5)
	set_process(true)
	_update_ui()
	queue_redraw()


func _end_time() -> float:
	return _circle_end() + 1.40


func _circle_end() -> float:
	match rarity:
		"red":
			return 6.45
		"gold":
			return 6.10
		"blue":
			return 5.35
		_:
			return 5.55


func _ten_index() -> int:
	return _ten_cursor


func _ten_hint() -> String:
	var n := _ten_results.size()
	var i := clampi(_ten_cursor + 1, 1, maxi(1, n))
	if _ten_cursor >= n - 1:
		return "点击查看本次结果 · %d / %d" % [i, n]
	return "点击继续 · %d / %d" % [i, n]


func _ten_result(index := -1) -> Dictionary:
	if _ten_results.is_empty():
		return {}
	var i := clampi(_ten_cursor if index < 0 else index, 0, _ten_results.size() - 1)
	return _ten_results[i]


func _sync_ten_rarity() -> void:
	if not _ten_mode:
		return
	rarity = str(_ten_result().get("rarity", "blue"))


func _enter_ten_circle(index: int) -> void:
	if not _ten_mode or _ten_results.is_empty():
		return
	_ten_phase = "circle"
	_ten_cursor = clampi(index, 0, _ten_results.size() - 1)
	_ten_circle_t = 0.0
	_sync_ten_rarity()
	_play("magic_sparkle")
	if _ten_cursor == 0:
		_play("magic_boom")
		_play("magic_whoosh")
	else:
		_play("swish")
	if rarity == "gold" or rarity == "red":
		_play("bells")
	_update_ui()
	queue_redraw()


func _show_summary() -> void:
	if not _ten_mode or _ten_phase == "summary":
		return
	_ten_phase = "summary"
	_ten_circle_t = 1.0
	playing = false
	_finished = true
	_sync_ten_rarity()
	if _skip_btn != null:
		_skip_btn.visible = false
	for l in [title, rarity_label, item_label, subtitle, hint]:
		if l != null:
			l.visible = false
	_build_summary()
	hint.text = "点击或按空格键返回大厅"
	hint.modulate.a = 0.75
	_update_ui()
	queue_redraw()


func _build_summary() -> void:
	if _summary_root != null:
		return
	_summary_root = Control.new()
	_summary_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_summary_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_summary_root)

	var bg := ColorRect.new()
	bg.color = Color(0.004, 0.006, 0.008, 0.95)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summary_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summary_root.add_child(center)
	var box := UIKit.vbox(center, 9)
	box.alignment = BoxContainer.ALIGNMENT_CENTER

	UIKit.label(box, "十连结果", 28, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	UIKit.label(box, "本次获得", 12, DIM, HORIZONTAL_ALIGNMENT_CENTER)

	var counts := {"red": 0, "gold": 0, "purple": 0, "blue": 0}
	var fragments_got := 0
	for r in _ten_results:
		var key := str(r.get("rarity", "blue"))
		counts[key] = int(counts.get(key, 0)) + 1
		fragments_got += int(r.get("fragments", 0))
	var stats := "红 %d   ·   金 %d   ·   紫 %d   ·   蓝 %d   ·   残页 +%d" % [counts["red"], counts["gold"], counts["purple"], counts["blue"], fragments_got]
	UIKit.label(box, stats, 14, GOLD, HORIZONTAL_ALIGNMENT_CENTER)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)

	for i in _ten_results.size():
		var r: Dictionary = _ten_results[i]
		var rarity_key := str(r.get("rarity", "blue"))
		var col := _rarity_color_for(rarity_key)
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(196, 150)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(col, 0.09)
		sb.border_color = Color(col, 0.62)
		sb.set_border_width_all(1)
		sb.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", sb)
		grid.add_child(card)

		var v := UIKit.vbox(card, 2)
		var head := UIKit.hbox(v, 4)
		UIKit.label(head, "%02d" % (i + 1), 10, DIM)
		UIKit.label(head, str(r.get("slot", "物品")), 13, col)
		var line := UIKit.label(v, str(r.get("display", "获得未知物品")), 11, Color(TEXT, 0.92))
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var frag := int(r.get("fragments", 0))
		var extra := "首次获得"
		if bool(r.get("duplicate", false)):
			extra = "重复获得 · 残页 +%d" % frag
		elif frag > 0:
			extra = "残页 +%d" % frag
		UIKit.label(v, extra, 10, Color(col, 0.86))

	UIKit.label(box, "点击或按空格键返回大厅", 13, Color(DIM, 0.9), HORIZONTAL_ALIGNMENT_CENTER)


func _rarity_color_for(value: String) -> Color:
	match value:
		"red":
			return RED
		"gold":
			return GOLD
		"purple":
			return PURPLE
		_:
			return BLUE


func _trigger_audio() -> void:
	_sync_ten_rarity()
	if not _played.has("data_sci") and t >= 0.0:
		_played["data_sci"] = true
		_play("data_sci")
	if not _played.has("data_deep") and t >= 0.12:
		_played["data_deep"] = true
		_play("data_deep")
	if not _played.has("data_out") and t >= 0.78:
		_played["data_out"] = true
		_play("data_thud")
	if not _played.has("claw") and t >= T_CLAW_START:
		_played["claw"] = true
		_play("paper_" + str(_paper_variant))
		_play("slash")
	if not _played.has("ink") and t >= T_INK_START - 0.03:
		_played["ink"] = true
		_play("deep")
		_play("swish")
	if not _played.has("magic") and not _ten_mode and t >= T_CIRCLE_START - 0.12:
		_played["magic"] = true
		_play("magic_boom")
		_play("magic_sparkle")
		_play("magic_whoosh")
	if not _ten_mode and (rarity == "gold" or rarity == "red") and not _played.has("bells") and t >= T_CIRCLE_START + (0.30 if rarity == "red" else 0.38):
		_played["bells"] = true
		_play("bells")


func _play(key: String) -> void:
	if _players.has(key):
		(_players[key] as AudioStreamPlayer).play()


func _update_ui() -> void:
	_sync_ten_rarity()
	var show_hud := t < T_WHITE_START or (_has_pending() and not playing)
	title.modulate.a = 0.62 if show_hud else 0.0
	hint.modulate.a = 0.75 if show_hud else 0.0
	if _ten_mode and playing:
		hint.text = _ten_hint()
	if _skip_btn != null:
		_skip_btn.visible = _ten_mode and _ten_phase != "summary"

	var circle_t: float = _ten_circle_t if _ten_mode else clampf((t - T_CIRCLE_START) / maxf(0.001, _circle_end() - T_CIRCLE_START), 0.0, 1.0)
	var col := _rarity_color()
	var rarity_cn := "红"
	if rarity == "gold":
		rarity_cn = "金"
	elif rarity == "purple":
		rarity_cn = "紫"
	elif rarity == "blue":
		rarity_cn = "蓝"
	if _ten_mode:
		rarity_label.text = "%02d / %02d  ·  稀有度 / %s" % [_ten_index() + 1, _ten_results.size(), rarity_cn]
	else:
		rarity_label.text = "稀有度 / " + rarity_cn
	rarity_label.add_theme_color_override("font_color", Color(col, 0.92))
	rarity_label.modulate.a = smoothstep(0.0, 0.35, circle_t)

	if _ten_mode:
		var r := _ten_result()
		item_label.text = str(r.get("slot", "物品"))
		subtitle.text = str(r.get("display", "获得未知物品"))
	elif not _pending.is_empty():
		item_label.text = str(_pending.get("slot", "物品"))
		subtitle.text = str(_pending.get("display", "获得未知物品"))
	else:
		match rarity:
			"red":
				item_label.text = "单曲"
				subtitle.text = "获得单曲《About death》"
			"gold":
				item_label.text = "单曲"
				subtitle.text = "获得单曲《The Blooming》"
			"blue":
				item_label.text = "残页"
				subtitle.text = "获得残页 ×5"
			_:
				item_label.text = "收集品"
				subtitle.text = "获得收集品《龙陨 · 上》"
	item_label.add_theme_color_override("font_color", Color(TEXT, 0.98))
	item_label.add_theme_color_override("font_shadow_color", Color(col, 0.38))
	item_label.modulate.a = smoothstep(0.52, 0.82, circle_t)

	subtitle.add_theme_color_override("font_color", Color(col, 0.98))
	subtitle.modulate.a = smoothstep(0.62, 0.94, circle_t)


func _rarity_color() -> Color:
	match rarity:
		"red":
			return RED
		"gold":
			return GOLD
		"blue":
			return BLUE
		_:
			return PURPLE


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)

	if _ten_mode and _ten_phase == "summary":
		return
	if _ten_mode and _ten_phase == "circle":
		_sync_ten_rarity()
		_draw_magic_circle(_ten_circle_t)
		if rarity == "red":
			_draw_red_flare(_ten_circle_t)
			_draw_crt_overlay()
		elif rarity == "gold":
			_draw_gold_flare(_ten_circle_t)
			_draw_crt_overlay()
		return

	if t < T_WHITE_START:
		_draw_data_wall()
	elif t < T_CIRCLE_START:
		var card_scale := 0.92 + 0.08 * smoothstep(T_WHITE_START, T_WHITE_START + 0.18, t)
		_draw_white_card(card_scale)
		if t >= T_CLAW_START:
			var claw_t: float = clampf((t - T_CLAW_START) / (T_CLAW_END - T_CLAW_START), 0.0, 1.0)
			_draw_scar(claw_t)
		if t >= T_INK_START:
			var ink_t: float = clampf((t - T_INK_START) / (T_INK_END - T_INK_START), 0.0, 1.0)
			_draw_darken(ink_t)
	else:
		var circle_t: float = clampf((t - T_CIRCLE_START) / maxf(0.001, _circle_end() - T_CIRCLE_START), 0.0, 1.0)
		_draw_magic_circle(circle_t)
		if rarity == "red":
			_draw_red_flare(circle_t)
			_draw_crt_overlay()
		elif rarity == "gold":
			_draw_gold_flare(circle_t)
			_draw_crt_overlay()


func _draw_data_wall() -> void:
	var phase: float = clampf(t / T_WHITE_START, 0.0, 1.0)
	var alpha := 1.0 - smoothstep(0.82, 1.0, phase)
	if alpha <= 0.01:
		return

	for lane in LANES:
		var y: float = lane["y"]
		var h: float = lane["h"]
		var dir: float = lane["dir"]
		var speed: float = lane["speed"]
		var seed_value: float = lane["seed"]
		var rush := 1.0 + 3.8 * smoothstep(0.55, 0.82, phase)
		var scroll := (t * rush) * speed * dir
		var x := -320.0 + fposmod(scroll, 336.0)
		var index := 0
		while x < size.x + 320.0:
			var w := 86.0 + 126.0 * _hash01(seed_value + index * 1.37)
			var rect := Rect2(x, y, w, h)
			draw_rect(rect, Color(0.018, 0.032, 0.046, alpha), true)
			draw_rect(rect, Color(BLUE, 0.78 * alpha), false, 1.4)
			draw_line(Vector2(x + 10, y + h * 0.5), Vector2(x + w - 10, y + h * 0.5), Color(BLUE, 0.10 * alpha), 1.0)
			# 零散的数据块
			var bx := x + 14.0 + 24.0 * _hash01(seed_value + index * 2.11)
			var by := y + 20.0 + 54.0 * _hash01(seed_value + index * 3.73)
			draw_rect(Rect2(bx, by, 18.0 + 38.0 * _hash01(seed_value + index * 4.19), 3.0), Color(BLUE, 0.25 * alpha), true)
			x += w + 20.0 + 46.0 * _hash01(seed_value + index * 5.31)
			index += 1

	# 中心锁定线
	draw_line(Vector2(0, 360), Vector2(size.x, 360), Color(BLUE, 0.38 * alpha), 1.0)
	draw_line(Vector2(0, 360), Vector2(size.x, 360), Color(BLUE, 0.10 * alpha), 5.0)

	# 轻微扫描线
	for i in range(12):
		var yy := fposmod(t * 90.0 + i * 61.0, size.y)
		draw_line(Vector2(0, yy), Vector2(size.x, yy), Color(BLUE, 0.035 * alpha), 1.0)


func _draw_white_card(card_scale: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	var c := Vector2(640, 340)
	var s := 118.0 * card_scale
	var line_col := Color(0.06, 0.06, 0.07, 0.55)
	for dx in [-1, 1]:
		for dy in [-1, 1]:
			_draw_diamond(c + Vector2(dx * s, dy * s), s * 0.94, line_col, 1.1)

	# 中央卡背线框
	_draw_diamond(c, s * 0.98, Color(0.06, 0.06, 0.07, 0.78), 1.5)
	draw_line(c + Vector2(-s * 1.9, 0), c + Vector2(s * 1.9, 0), Color(0.06, 0.06, 0.07, 0.18), 1.0)
	draw_line(c + Vector2(0, -s * 1.9), c + Vector2(0, s * 1.9), Color(0.06, 0.06, 0.07, 0.18), 1.0)

	# 两秒停留期间的呼吸光，避免白卡完全静止
	var pulse := 0.5 + 0.5 * sin((t - T_WHITE_START) * 3.6)
	draw_circle(c, s * 0.44, Color(_rarity_color(), 0.035 + 0.025 * pulse))
	_draw_diamond(c, s * (0.64 + 0.008 * pulse), Color(_rarity_color(), 0.10 + 0.05 * pulse), 1.0)

	# 中央紫色菱形
	var gem_pulse := 1.0 + 0.025 * sin((t - T_WHITE_START) * 3.6)
	var gs := s * gem_pulse
	var gem := PackedVector2Array([
		c + Vector2(0, -gs * 0.56),
		c + Vector2(gs * 0.56, 0),
		c + Vector2(0, gs * 0.56),
		c + Vector2(-gs * 0.56, 0),
	])
	draw_colored_polygon(gem, Color(_rarity_color(), 0.94))
	var gem_inner := PackedVector2Array([
		c + Vector2(0, -gs * 0.28),
		c + Vector2(gs * 0.28, 0),
		c + Vector2(0, gs * 0.28),
		c + Vector2(-gs * 0.28, 0),
	])
	draw_colored_polygon(gem_inner, Color(0.98, 0.92, 1.0, 0.72))

	# 纸面细网格
	for i in range(1, 8):
		var xx := 640.0 - 420.0 + i * 105.0
		draw_line(Vector2(xx, 80), Vector2(xx, 660), Color(0.06, 0.06, 0.07, 0.045), 1.0)
	for i in range(1, 6):
		var yy := 100.0 + i * 92.0
		draw_line(Vector2(180, yy), Vector2(1100, yy), Color(0.06, 0.06, 0.07, 0.045), 1.0)


func _draw_diamond(c: Vector2, r: float, color: Color, width: float) -> void:
	var pts := PackedVector2Array([
		c + Vector2(0, -r),
		c + Vector2(r, 0),
		c + Vector2(0, r),
		c + Vector2(-r, 0),
		c + Vector2(0, -r),
	])
	draw_polyline(pts, color, width, true)


func _draw_scar(progress: float) -> void:
	var col := _rarity_color()
	var c := SCAR_HUB
	var core: float = clampf(progress * 3.4, 0.0, 1.0)

	# 中心那一点：纸被指甲顶住的第一下
	for i in range(3):
		draw_circle(c, (30.0 + 70.0 * float(i)) * core, Color(col, 0.022 * (1.0 - float(i) / 3.0)))

	for g in SCAR_GROUPS:
		var delay: float = float(g["delay"])
		var p: float = clampf((progress - delay) / maxf(0.001, 1.0 - delay), 0.0, 1.0)
		if p <= 0.0:
			continue
		var e: float = 1.0 - pow(1.0 - p, 2.6)
		var ang: float = float(g["ang"])
		var dir := Vector2(cos(ang), sin(ang))
		var nrm := Vector2(-dir.y, dir.x)
		var length: float = float(g["len"]) * e
		var gap: float = float(g["gap"])
		var w: float = float(g["w"])
		# 一道爪子留下的三道平行窄缝：中间最深最长，两侧短一点
		for k in range(3):
			var off: float = (float(k) - 1.0) * gap
			var kp: float = clampf(p - 0.05 * absf(float(k) - 1.0), 0.0, 1.0)
			if kp <= 0.0:
				continue
			var ke: float = 1.0 - pow(1.0 - kp, 2.8)
			var mid_slot := k == 1
			var ka := c + dir * 26.0 + nrm * off
			var kb := c + dir * (float(g["len"]) * ke * (1.0 if mid_slot else 0.80)) + nrm * (off * 1.14)
			_draw_scar_slit(ka, kb, float(g["curve"]) * (1.0 if mid_slot else 0.62),
				w * (1.0 if mid_slot else 0.68), kp, col)
		# 曲绘的母题：两道细长框套在裂口外面，跟着爪痕一起往外滑
		if p > 0.15 and length > 80.0:
			var slide: float = smoothstep(0.15, 1.0, p)
			_draw_thin_box(c + dir * length * 0.72, dir, nrm,
				Vector2(length * 0.17, 13.0 + 4.0 * slide), Color(col, 0.40 * (1.0 - 0.45 * slide)))
			_draw_thin_box(c + dir * length * 0.46, dir, nrm,
				Vector2(length * 0.11, 7.5), Color(col, 0.26 * (1.0 - 0.45 * slide)))


## 一道窄缝：彩色边缘 + 中间压暗的沟，像纸被划开后两侧渗色、缝里见黑
func _draw_scar_slit(a: Vector2, b: Vector2, curve: float, width: float, p: float, col: Color) -> void:
	var n := 36
	var spine := PackedVector2Array()
	var norms := PackedVector2Array()
	var widths := PackedFloat32Array()
	var path_len := a.distance_to(b)
	for i in range(n + 1):
		var tt: float = p * float(i) / float(n)
		var pt := _quad_point(a, b, curve, tt)
		var tangent := _quad_tangent(a, b, curve, tt).normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		var base: float = width * pow(sin(PI * clampf(tt, 0.0, 1.0)), 0.62)
		base *= 1.0 + 0.16 * sin(tt * 19.0 + width * 0.7) + 0.07 * sin(tt * 41.0 + 1.1)
		var head: float = smoothstep(0.0, 1.0, ((p - tt) * path_len) / maxf(0.001, width * 2.2))
		spine.append(pt)
		norms.append(normal)
		widths.append(maxf(0.2, base * head))

	if spine.size() < 3:
		return
	# 渗色的边
	_draw_slit_layer(spine, norms, widths, 1.30, Color(col, 0.26))
	# 主体
	_draw_slit_layer(spine, norms, widths, 1.00, Color(col, 0.92))
	# 缝里的暗沟：这一层是"切口"能不能成立的关键，没有它就只是彩色光条
	_draw_slit_layer(spine, norms, widths, 0.44, Color(0.015, 0.020, 0.026, 0.90))
	# 一侧的受光边
	var rim := PackedVector2Array()
	for i in range(spine.size()):
		rim.append(spine[i] + norms[i] * widths[i] * 0.98)
	draw_polyline(rim, Color(1.0, 1.0, 1.0, 0.26), 1.1, true)

	# 缝口外侧的碎屑：小方块，跟曲绘的细框呼应
	var tip: Vector2 = spine[spine.size() - 1]
	var tang := (spine[spine.size() - 1] - spine[spine.size() - 2]).normalized()
	var tnorm := Vector2(-tang.y, tang.x)
	for j in range(3):
		var side := -1.0 if j % 2 == 0 else 1.0
		var dist: float = 10.0 + 24.0 * _hash01(p * 17.0 + j * 2.3)
		var chip := tip - tang * dist + tnorm * side * (7.0 + 11.0 * _hash01(j * 5.7)) * smoothstep(0.3, 1.0, p)
		var sz: float = 1.4 + 2.0 * _hash01(j * 3.1 + p)
		draw_rect(Rect2(chip.x - sz * 0.5, chip.y - sz * 0.5, sz, sz), Color(col, 0.48 * (1.0 - 0.4 * p)), true)


func _draw_slit_layer(spine: PackedVector2Array, norms: PackedVector2Array, widths: PackedFloat32Array, mul: float, col: Color) -> void:
	var poly := PackedVector2Array()
	for i in range(spine.size()):
		poly.append(spine[i] + norms[i] * widths[i] * mul)
	for i in range(spine.size() - 1, -1, -1):
		poly.append(spine[i] - norms[i] * widths[i] * mul)
	draw_colored_polygon(poly, col)


## 沿裂缝方向摆一个细长方框（曲绘的母题）
func _draw_thin_box(center: Vector2, dir: Vector2, nrm: Vector2, half: Vector2, col: Color) -> void:
	var d := dir * half.x
	var m := nrm * half.y
	var pts := PackedVector2Array([
		center - d - m,
		center + d - m,
		center + d + m,
		center - d + m,
		center - d - m,
	])
	draw_polyline(pts, col, 1.4, true)


## 贴图只在第一次真正用到时加载；缺图直接返回 null，画法自动退回纯矢量
func _ensure_tex() -> void:
	if _tex_tried:
		return
	_tex_tried = true
	if ResourceLoader.exists(TEX_CLAW):
		_tex_claw = load(TEX_CLAW)
	if ResourceLoader.exists(TEX_INK):
		_tex_ink = load(TEX_INK)
	if ResourceLoader.exists(TEX_CIRCLE):
		_tex_circle = load(TEX_CIRCLE)
	if ResourceLoader.exists(TEX_MARKS):
		_tex_marks = load(TEX_MARKS)


## 法阵贴图（已转成透明底）画在程序绘制的环线下面，两片反向旋转叠出层次，
## 并按稀有度染色。贴图缺省时这一段直接跳过，不影响原来的矢量法阵。
func _draw_circle_texture(center: Vector2, radius: float, progress: float, spin: float, col: Color) -> void:
	_ensure_tex()
	if _tex_circle == null:
		return
	var grow: float = clampf(progress * 1.35, 0.0, 1.0)
	var dia: float = radius * 2.92 * (0.54 + 0.46 * grow)
	draw_set_transform(center, spin * 0.42, Vector2.ONE)
	draw_texture_rect(_tex_circle, Rect2(-dia * 0.5, -dia * 0.5, dia, dia), false, Color(col.r, col.g, col.b, 0.52 * grow))
	draw_set_transform(center, -spin * 0.80 + 0.6, Vector2.ONE)
	var d2: float = dia * 0.60
	draw_texture_rect(_tex_circle, Rect2(-d2 * 0.5, -d2 * 0.5, d2, d2), false, Color(col.r, col.g, col.b, 0.30 * grow))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _make_glow_layer() -> void:
	return


func _draw_glow_layer() -> void:
	return


func _circle_radius() -> float:
	match rarity:
		"red":
			return 304.0
		"gold":
			return 278.0
		"purple":
			return 254.0
		_:
			return 232.0


func _draw_claw_stroke(a: Vector2, b: Vector2, curve: float, width: float, p: float) -> void:
	var n := 48
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var path_len := a.distance_to(b)
	for i in range(n + 1):
		var tt := p * float(i) / float(n)
		var pt := _quad_point(a, b, curve, tt)
		var tangent := _quad_tangent(a, b, curve, tt).normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		var base := width * pow(sin(PI * clampf(tt, 0.0, 1.0)), 0.55)
		# 边缘不完全光滑：让宽度沿路径轻微起伏，形成纸被撕开的毛边
		base *= 1.0 + 0.10 * sin(tt * 19.0 + width * 0.11) + 0.05 * sin(tt * 37.0 + 1.7)
		var head := smoothstep(0.0, 1.0, ((p - tt) * path_len) / maxf(0.001, width * 3.7))
		var ww := base * head
		left.append(pt + normal * ww)
		right.append(pt - normal * ww)
		# 两侧交错的小毛刺，让边缘像被龙爪撕开，而不是光滑黑条
		# 细爪痕（width < 16）不加毛刺，否则 11px 的线上挂一排三角会变成"带倒钩的矛"
		if width >= 16.0 and i > 0 and i < n and tt < p - 0.015 and _hash01(tt * 41.0 + width * 0.7) > 0.80:
			var side := 1.0 if _hash01(tt * 17.0 + width) > 0.5 else -1.0
			var spike := (6.0 + 15.0 * _hash01(tt * 53.0 + width + i * 0.7)) * head
			var s1 := pt + normal * ww * side * 0.92 - tangent * 7.0
			var s2 := pt + normal * ww * side * 0.92 + tangent * 7.0
			var s3 := pt + normal * (ww + spike) * side
			draw_colored_polygon(PackedVector2Array([s1, s2, s3]), INK)

	var poly := PackedVector2Array()
	for v in left:
		poly.append(v)
	for i in range(right.size() - 1, -1, -1):
		poly.append(right[i])
	draw_colored_polygon(poly, INK)

	# 爪尖碎屑 + 一点弯钩，像指甲拖过去
	var tip := _quad_point(a, b, curve, p)
	var tip_tangent := _quad_tangent(a, b, curve, p).normalized()
	var tip_normal := Vector2(-tip_tangent.y, tip_tangent.x)
	var hook_side := 1.0 if _hash01(p * 13.0 + width) > 0.5 else -1.0
	var hook_len := (12.0 + 10.0 * _hash01(p * 71.0 + width)) * smoothstep(0.02, 0.20, p)
	var h1 := tip - tip_tangent * 4.0
	var h2 := tip + tip_tangent * 3.0
	var h3 := tip + tip_tangent * hook_len + tip_normal * hook_side * 7.0
	draw_colored_polygon(PackedVector2Array([h1, h2, h3]), INK)
	draw_circle(tip, 2.2, INK)
	for j in range(3):
		var ang := _hash01(p * 91.0 + j * 7.0) * TAU
		var dist := 5.0 + 10.0 * _hash01(p * 37.0 + j * 3.0)
		draw_circle(tip + Vector2(cos(ang), sin(ang)) * dist, 1.2 + 1.6 * _hash01(j * 5.0), Color(INK, 0.78))


func _quad_point(a: Vector2, b: Vector2, curve: float, tt: float) -> Vector2:
	var mid := (a + b) * 0.5
	var dir := (b - a).normalized()
	var normal := Vector2(-dir.y, dir.x)
	var ctrl := mid + normal * curve * 2.0
	var u := 1.0 - tt
	return a * u * u + ctrl * 2.0 * u * tt + b * tt * tt


func _quad_tangent(a: Vector2, b: Vector2, curve: float, tt: float) -> Vector2:
	var mid := (a + b) * 0.5
	var dir := (b - a).normalized()
	var normal := Vector2(-dir.y, dir.x)
	var ctrl := mid + normal * curve * 2.0
	return (ctrl - a) * 2.0 * (1.0 - tt) + (b - ctrl) * 2.0 * tt


## 暗下去：黑潮从中心往外压过来，把纸连同爪痕一起吞掉，剩一圈将熄的余烬，
## 余烬收掉之后就是法阵。这一段不画画面的"实体"，只画光被收走的过程。
func _draw_darken(progress: float) -> void:
	var c := SCAR_HUB
	var p: float = clampf(progress, 0.0, 1.0)
	var r: float = pow(p, 1.30) * 980.0
	if r <= 2.0:
		return
	var col := _rarity_color()
	var n := 108
	var edge := PackedVector2Array()
	for i in range(n + 1):
		var ang: float = TAU * float(i) / float(n)
		var wob: float = 1.0 + 0.075 * sin(ang * 3.0 + 0.8) + 0.045 * sin(ang * 7.0 - 1.4) + 0.028 * sin(ang * 13.0 + 2.7)
		wob += 0.030 * (_hash01(float(i) * 0.37 + 4.1) - 0.5)
		edge.append(c + Vector2(cos(ang), sin(ang)) * r * wob)

	# 黑潮本体：先把纸吞掉，边缘不规则才不会看成"一个圆"
	var poly := PackedVector2Array()
	for i in range(edge.size() - 1):
		poly.append(edge[i])
	draw_colored_polygon(poly, Color(0.012, 0.016, 0.021, 1.0))

	# 余烬的边：画在黑潮之上，压在边界线上，越往后越薄
	if p < 0.88:
		var fade: float = 1.0 - p / 0.88
		draw_polyline(edge, Color(col, 0.16 * fade), 46.0, true)
		draw_polyline(edge, Color(col, 0.55 * fade), 12.0, true)
		draw_polyline(edge, Color(1.0, 0.97, 0.88, 0.85 * fade), 2.2, true)
		# 再把黑潮按 0.985 缩一圈盖上去：余烬只能留在黑潮外面，才像"光被压在边上"
		var inner := PackedVector2Array()
		for i in range(edge.size()):
			inner.append(c + (edge[i] - c) * 0.985)
		draw_colored_polygon(inner, Color(0.012, 0.016, 0.021, 1.0))

	# 中心再压一层，把刚才那道爪痕的中心亮核彻底收干净
	draw_circle(c, r * 0.62, Color(0.010, 0.014, 0.019, 0.94))


func _draw_magic_circle(progress: float) -> void:
	var col := _rarity_color()
	var center := Vector2(640, 340)
	var layers := 2
	var radius := _circle_radius()
	# 六边形骨架最多两层：法阵贴图本身已经很密，再叠 5–6 层就成了一团乱麻
	if rarity == "gold" or rarity == "red":
		layers = 3

	# 极弱的底光，避免法阵浮在黑上
	draw_circle(center, radius * 1.20, Color(col, 0.022))
	draw_circle(center, radius * 0.96, Color(col, 0.018))

	var spin := (t - T_CIRCLE_START) * 0.28
	if _ten_mode:
		spin = float(_ten_cursor) * 0.92 + _ten_circle_t * 1.30

	# 真正的法阵：符文贴图两片反向旋转（矢量环线只是骨架）
	_draw_circle_texture(center, radius, progress, spin, col)
	for i in range(layers):
		var rr := radius * (0.54 + 0.095 * float(i))
		var rot := i * PI / 6.0 + spin * (1.0 if i % 2 == 0 else -1.0)
		var pts := _hex_points(center, rr, rot)
		_draw_partial_polyline(pts, progress, Color(col, 0.12), 7.0)
		_draw_partial_polyline(pts, progress, Color(col, 0.88), 2.0)

	# 外环 / 内环
	draw_arc(center, radius * 1.06, -PI / 2.0, -PI / 2.0 + TAU * progress, 160, Color(col, 0.90), 2.0, true)
	draw_arc(center, radius * 0.95, PI / 2.0, PI / 2.0 + TAU * progress, 160, Color(col, 0.50), 1.0, true)
	draw_arc(center, radius * 0.38, -PI / 2.0, -PI / 2.0 + TAU * progress, 128, Color(col, 0.85), 1.8, true)

	# 刻度
	for i in range(36):
		if float(i) / 36.0 > progress:
			break
		var ang := TAU * float(i) / 36.0 + spin * 0.35
		var r1 := radius * 0.985
		var r2 := radius * (1.025 if i % 3 == 0 else 1.012)
		draw_line(center + Vector2(cos(ang), sin(ang)) * r1, center + Vector2(cos(ang), sin(ang)) * r2, Color(col, 0.65), 1.2, true)

	# 中心物品槽
	draw_circle(center, radius * 0.30, Color("#06080B"))
	draw_arc(center, radius * 0.30, 0.0, TAU, 128, Color(col, 0.55), 1.4, true)
	draw_circle(center, radius * 0.045, Color(col, 0.78))

	# 粒子
	for i in range(18):
		var ang := TAU * _hash01(i * 4.13) + spin * 0.6
		var rr := radius * (0.62 + 0.5 * _hash01(i * 9.17))
		if progress < _hash01(i * 2.71):
			continue
		var pos := center + Vector2(cos(ang), sin(ang)) * rr
		draw_circle(pos, 1.0 + 2.2 * _hash01(i * 6.19), Color(col, 0.45))

	# 法阵点亮瞬间的一次很短的曝光
	var flash := 0.0
	if _ten_mode:
		flash = 1.0 - clampf(absf(_ten_circle_t - 0.70) / 0.18, 0.0, 1.0)
	else:
		flash = 1.0 - clampf(absf(t - (T_CIRCLE_START + 0.98)) / 0.20, 0.0, 1.0)
	if flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 1.0, 1.0, 0.055 * flash))
		draw_circle(center, radius * 1.12, Color(col, 0.10 * flash))


func _hex_points(center: Vector2, radius: float, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(7):
		var ang := rot + TAU * float(i) / 6.0 - PI / 2.0
		pts.append(center + Vector2(cos(ang), sin(ang)) * radius)
	return pts


func _draw_partial_polyline(points: PackedVector2Array, progress: float, color: Color, width: float) -> void:
	if progress <= 0.0 or points.size() < 2:
		return
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	var budget := total * clampf(progress, 0.0, 1.0)
	var used := 0.0
	for i in range(1, points.size()):
		var seg := points[i - 1].distance_to(points[i])
		if used >= budget:
			break
		var frac := minf(1.0, (budget - used) / maxf(0.001, seg))
		draw_line(points[i - 1], points[i - 1].lerp(points[i], frac), color, width, true)
		used += seg


func _draw_gold_flare(p: float) -> void:
	var c := size * 0.5
	var lit := clampf(p, 0.0, 1.0)
	var fade := 1.0 - smoothstep(0.55, 1.0, lit)
	var gold := Color(1.0, 0.83, 0.40, 1.0)
	if fade > 0.01:
		var r := 238.0 + 104.0 * smoothstep(0.0, 1.0, lit)
		draw_arc(c, r, 0.0, TAU, 128, Color(gold.r, gold.g, gold.b, 0.30 * fade), 2.0, true)
		draw_arc(c, r + 18.0, 0.0, TAU, 128, Color(gold.r, gold.g, gold.b, 0.12 * fade), 1.0, true)
		for i in range(18):
			var a := TAU * float(i) / 18.0 + 0.35 + lit * 0.6
			var dir := Vector2(cos(a), sin(a))
			var inner := 220.0 + 22.0 * absf(sin(float(i) * 1.7))
			var outer := inner + (10.0 + 34.0 * absf(sin(float(i) * 2.1))) * fade
			var ca := 0.26 * fade * (0.45 + 0.55 * absf(sin(float(i) * 1.3)))
			draw_line(c + dir * inner, c + dir * outer, Color(gold.r, gold.g, gold.b, ca), 1.3, true)
	var pulse := 0.5 + 0.5 * sin(t * 2.2)
	draw_arc(c, 310.0 + 6.0 * pulse, 0.0, TAU, 128, Color(gold.r, gold.g, gold.b, 0.08 + 0.09 * pulse), 1.8, true)
	for i in range(12):
		var a2 := TAU * float(i) / 12.0 - 0.22 + t * 0.10
		var dir2 := Vector2(cos(a2), sin(a2))
		draw_line(c + dir2 * 302.0, c + dir2 * (326.0 + 12.0 * pulse), Color(gold.r, gold.g, gold.b, 0.05 + 0.07 * pulse), 1.0, true)
	var dust_a := 0.10 + 0.04 * sin(t * 2.4)
	for i in range(16):
		var a := float(i) * 2.399963 + 0.14 * t
		var rr := 150.0 + 112.0 * fposmod(float(i) * 0.37, 1.0) + 7.0 * sin(t * 0.8 + float(i) * 1.7)
		var pos := c + Vector2(cos(a), sin(a)) * rr
		var ds := 1.0 + 0.8 * absf(sin(t * 1.6 + float(i) * 2.2))
		draw_circle(pos, ds, Color(gold.r, gold.g, gold.b, dust_a))


func _draw_red_flare(p: float) -> void:
	var c := size * 0.5
	var lit := clampf(p, 0.0, 1.0)
	var fade := 1.0 - smoothstep(0.58, 1.0, lit)
	var red := Color(1.0, 0.23, 0.30, 1.0)
	if fade > 0.01:
		var r := 258.0 + 122.0 * smoothstep(0.0, 1.0, lit)
		draw_arc(c, r, 0.0, TAU, 144, Color(red.r, red.g, red.b, 0.34 * fade), 2.4, true)
		draw_arc(c, r + 20.0, 0.0, TAU, 144, Color(red.r, red.g, red.b, 0.15 * fade), 1.2, true)
		for i in range(24):
			var a := TAU * float(i) / 24.0 + 0.18 + lit * 0.8
			var dir := Vector2(cos(a), sin(a))
			var inner := 242.0 + 28.0 * absf(sin(float(i) * 1.9))
			var outer := inner + (14.0 + 44.0 * absf(sin(float(i) * 2.3))) * fade
			var ca := 0.30 * fade * (0.5 + 0.5 * absf(sin(float(i) * 1.1)))
			draw_line(c + dir * inner, c + dir * outer, Color(red.r, red.g, red.b, ca), 1.5, true)
	var pulse := 0.5 + 0.5 * sin(t * 2.8)
	draw_arc(c, 338.0 + 8.0 * pulse, 0.0, TAU, 144, Color(red.r, red.g, red.b, 0.10 + 0.12 * pulse), 2.2, true)
	draw_arc(c, 360.0 + 10.0 * pulse, 0.0, TAU, 144, Color(red.r, red.g, red.b, 0.05 + 0.08 * pulse), 1.2, true)
	for i in range(16):
		var a2 := TAU * float(i) / 16.0 - 0.22 - t * 0.14
		var dir2 := Vector2(cos(a2), sin(a2))
		draw_line(c + dir2 * 330.0, c + dir2 * (356.0 + 14.0 * pulse), Color(red.r, red.g, red.b, 0.06 + 0.10 * pulse), 1.2, true)
	var dust_a := 0.12 + 0.05 * sin(t * 3.0)
	for i in range(20):
		var a := float(i) * 2.399963 - 0.18 * t
		var rr := 160.0 + 128.0 * fposmod(float(i) * 0.41, 1.0) + 8.0 * sin(t * 0.9 + float(i) * 1.7)
		var pos := c + Vector2(cos(a), sin(a)) * rr
		var ds := 1.1 + 0.9 * absf(sin(t * 1.9 + float(i) * 2.2))
		draw_circle(pos, ds, Color(red.r, red.g, red.b, dust_a))


func _draw_crt_overlay() -> void:
	var start := T_CIRCLE_START + 0.65
	var finish := _circle_end() + 0.42
	var k := 0.0
	if _ten_mode:
		k = smoothstep(0.18, 0.38, _ten_circle_t)
		start = t - 0.8
	else:
		if t < start or t > finish:
			return
		k = smoothstep(start, start + 0.18, t) * (1.0 - smoothstep(finish - 0.20, finish, t))
	if k <= 0.01:
		return

	# 老电视扫描线
	for y in range(0, int(size.y), 3):
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0, 0, 0, 0.10 * k), 1.0)

	# 缓慢滚动的亮带
	var roll := fposmod((t - start) * 180.0, size.y + 120.0) - 60.0
	draw_rect(Rect2(0, roll, size.x, 52), Color(1.0, 1.0, 1.0, 0.025 * k))
	draw_rect(Rect2(0, roll + 52, size.x, 2), Color(0, 0, 0, 0.10 * k))

	# 横向撕裂：只给几道很薄的错位，不铺满
	for i in range(4):
		var by := fposmod(t * 95.0 + i * 173.0, size.y)
		var bh := 2.0 + 6.0 * _hash01(i * 11.3)
		var shift := (8.0 + 18.0 * _hash01(i * 5.7)) * sin(t * 31.0 + i) * k
		draw_rect(Rect2(shift, by, size.x, bh), Color(1.0, 1.0, 1.0, 0.035 * k))
		draw_rect(Rect2(-shift, by + bh, size.x, 1.0), Color(1.0, 0.0, 0.0, 0.06 * k))
		draw_rect(Rect2(shift * 0.5, by + bh + 1, size.x, 1.0), Color(0.0, 1.0, 1.0, 0.06 * k))

	# 外环的轻微 RGB 分离
	var center := Vector2(640, 340)
	var radius := 304.0 if rarity == "red" else 278.0
	draw_arc(center + Vector2(-2.5, 0), radius * 1.06, -PI / 2.0, -PI / 2.0 + TAU, 160, Color(1.0, 0.0, 0.0, 0.10 * k), 2.0, true)
	draw_arc(center + Vector2(2.5, 0), radius * 1.06, -PI / 2.0, -PI / 2.0 + TAU, 160, Color(0.0, 1.0, 1.0, 0.10 * k), 2.0, true)

	# 上下边缘压暗，像显像管
	draw_rect(Rect2(0, 0, size.x, 10), Color(0, 0, 0, 0.18 * k))
	draw_rect(Rect2(0, size.y - 10, size.x, 10), Color(0, 0, 0, 0.18 * k))


func _hash01(n: float) -> float:
	return fposmod(sin(n * 12.9898) * 43758.5453, 1.0)


## 截图/调试用：直接跳到某个时间点，不播音效
func debug_seek(time_value: float, rarity_value: String) -> void:
	rarity = rarity_value
	t = time_value
	playing = false
	set_process(false)
	_update_ui()
	if _ten_mode:
		hint.text = _ten_hint()
	queue_redraw()
	if _glow_layer != null:
		_glow_layer.queue_redraw()


## 截图/调试用：直接摆到十连的第 N 个法阵
func debug_ten(index: int, progress := 1.0) -> void:
	if not _ten_mode or _ten_results.is_empty():
		return
	_ten_phase = "circle"
	_ten_cursor = clampi(index, 0, _ten_results.size() - 1)
	_ten_circle_t = clampf(progress, 0.0, 1.0)
	playing = false
	_finished = false
	set_process(false)
	_sync_ten_rarity()
	_update_ui()
	hint.text = _ten_hint()
	queue_redraw()


## 截图/调试用：直接摆到十连结算
func debug_summary() -> void:
	if not _ten_mode:
		return
	_show_summary()
	set_process(false)

