extends Control

## 试运营抽卡大厅：只处理「官方单曲精选集」。
## 自定义/导入曲目在 PACK_CUSTOM，不进这个池子。

const PURPLE := Color("#B44DFF")
const BLUE := Color("#5AA8FF")
const RED := Color("#FF3B4D")

var kcoin_label: Label
var fragment_label: Label
var pity_label: Label
var rates_label: Label
var pool_box: VBoxContainer
var result_grid: GridContainer
var status_label: Label
var btn_single: Button
var btn_ten: Button
var btn_exchange: Button
var _busy := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.bg_rect(self)
	UIKit.grid_bg(self, 96, 0.02)

	var root := UIKit.vbox(self, 10)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 36
	root.offset_right = -36
	root.offset_top = 20
	root.offset_bottom = -20

	_build_header(root)

	var sep := ColorRect.new()
	sep.color = Color(UIKit.LINE, 0.9)
	sep.custom_minimum_size = Vector2(0, 1)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(sep)

	var body := UIKit.hbox(root, 24)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_left(body)
	_build_right(body)

	_refresh()
	_show_results(Game.gacha_last_results)


func _build_header(parent: Node) -> void:
	var head := UIKit.hbox(parent, 12)
	UIKit.label(head, "单曲精选集", 27, UIKit.TEXT)
	UIKit.label(head, "SINGLES · 试运营抽卡", 14, UIKit.DIM)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	kcoin_label = UIKit.label(head, "KCOIN  0", 15, UIKit.GOLD)
	fragment_label = UIKit.label(head, "残页  0", 13, UIKit.DIM)
	var back := UIKit.button(head, "返回选曲", Vector2(100, 40), 14)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(_back)


func _build_left(parent: Node) -> void:
	var left := UIKit.vbox(parent, 10)
	left.custom_minimum_size = Vector2(470, 0)
	left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	var panel := _panel(left, Vector2(470, 0))
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := UIKit.vbox(panel, 8)
	UIKit.label(v, "本期卡池", 20, UIKit.TEXT)
	UIKit.label(v, "%d 首官方单曲 · 初始全部锁定" % Game.gacha_pool_ids().size(), 12, UIKit.DIM)
	pool_box = UIKit.vbox(v, 6)

	var note := UIKit.label(v, "自定义与导入曲目不在本卡池内，统一归入「自定义曲目」曲包。", 12, UIKit.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(420, 0)


func _build_right(parent: Node) -> void:
	var right := UIKit.vbox(parent, 12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var top := _panel(right, Vector2(0, 245))
	top.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var v := UIKit.vbox(top, 7)
	UIKit.label(v, "试运营抽卡", 22, UIKit.TEXT)
	rates_label = UIKit.label(v, "", 14, UIKit.TEXT)
	UIKit.label(v, "%d 抽内必出金色及以上单曲；每 10 抽至少 1 紫或金。" % Game.gacha_pity_max(), 12, UIKit.DIM)
	UIKit.label(v, "100 残页可兑换 1 个未拥有的收集品。", 12, UIKit.DIM)
	pity_label = UIKit.label(v, "", 13, UIKit.GOLD)

	var btns := UIKit.hbox(v, 12)
	btn_single = _pull_button(btns, "单抽", UIKit.GOLD)
	btn_single.pressed.connect(_on_single)
	btn_ten = _pull_button(btns, "十连", UIKit.ACCENT)
	btn_ten.pressed.connect(_on_ten)
	btn_exchange = _pull_button(btns, "残页兑换", PURPLE)
	btn_exchange.custom_minimum_size = Vector2(170, 54)
	btn_exchange.pressed.connect(_on_exchange)

	status_label = UIKit.label(v, "", 13, UIKit.DIM)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size = Vector2(0, 38)

	var res_panel := _panel(right, Vector2(0, 0))
	res_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var rv := UIKit.vbox(res_panel, 8)
	UIKit.label(rv, "抽卡记录", 16, UIKit.TEXT)
	result_grid = GridContainer.new()
	result_grid.columns = 2
	result_grid.add_theme_constant_override("h_separation", 10)
	result_grid.add_theme_constant_override("v_separation", 8)
	result_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(result_grid)


func _pull_button(parent: Node, text_value: String, color: Color) -> Button:
	var b := UIKit.button(parent, text_value, Vector2(210, 54), 18)
	b.focus_mode = Control.FOCUS_NONE
	_style_pull_button(b, color)
	return b


func _style_pull_button(b: Button, color: Color) -> void:
	b.add_theme_stylebox_override("normal", UIKit._sb(Color(color, 0.12), Color(color, 0.78), 0))
	b.add_theme_stylebox_override("hover", UIKit._sb(Color(color, 0.24), color, 0))
	b.add_theme_stylebox_override("pressed", UIKit._sb(Color(color, 0.34), color, 0))
	b.add_theme_stylebox_override("focus", UIKit._sb(Color(color, 0.12), Color(color, 0.78), 0))
	b.add_theme_stylebox_override("disabled", UIKit._sb(Color(UIKit.PANEL, 0.8), Color(UIKit.LINE, 0.8), 0))
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", UIKit.TEXT)
	b.add_theme_color_override("font_pressed_color", UIKit.TEXT)
	b.add_theme_color_override("font_disabled_color", Color(UIKit.DIM, 0.55))


func _panel(parent: Node, min_size: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = min_size
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UIKit.PANEL, 0.92)
	sb.border_color = Color(UIKit.LINE, 0.9)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(14)
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	return p


func _refresh() -> void:
	kcoin_label.text = "KCOIN  %d" % Game.kcoin
	fragment_label.text = "残页  %d" % Game.fragments
	rates_label.text = _rates_text()

	var max_pity := Game.gacha_pity_max()
	if Game.gacha_pity >= max_pity - 1:
		pity_label.text = "保底进度  %d / %d  ·  下一抽必为金色" % [Game.gacha_pity, max_pity]
		pity_label.add_theme_color_override("font_color", UIKit.GOLD)
	else:
		pity_label.text = "保底进度  %d / %d  ·  距保底还有 %d 抽" % [Game.gacha_pity, max_pity, max_pity - Game.gacha_pity]
		pity_label.add_theme_color_override("font_color", Color(UIKit.GOLD, 0.86))

	var pool := Game.gacha_pool_songs()
	for child in pool_box.get_children():
		pool_box.remove_child(child)
		child.queue_free()
	for i in pool.size():
		var song: Dictionary = pool[i]
		var sid := str(song.get("id", ""))
		var owned := Game.is_single_owned(sid)
		var is_red := Game.is_red_single(sid)
		var row := PanelContainer.new()
		row.custom_minimum_size = Vector2(0, 54)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(RED, 0.08) if is_red else Color(UIKit.PANEL_HI, 0.52)
		sb.border_color = Color(RED, 0.62 if not owned else 0.38) if is_red else (Color(UIKit.ACCENT, 0.34) if owned else Color(UIKit.GOLD, 0.46))
		sb.set_border_width_all(1)
		sb.set_content_margin_all(9)
		row.add_theme_stylebox_override("panel", sb)
		pool_box.add_child(row)

		var h := UIKit.hbox(row, 10)
		UIKit.label(h, "%02d" % (i + 1), 12, RED if is_red else UIKit.DIM)
		var v := UIKit.vbox(h, 2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIKit.label(v, str(song.get("title", "未命名")), 16, UIKit.TEXT if owned else Color(UIKit.TEXT, 0.62))
		var source_hint := "六星单曲 · 仅限红色稀有度" if is_red else "未解锁 · 可通过抽卡获得"
		var status_hint := ("已解锁 · " + ("六星单曲" if is_red else "官方单曲")) if owned else source_hint
		UIKit.label(v, status_hint, 11, RED if is_red else UIKit.DIM)
		UIKit.label(h, ("六星" if is_red else "已持有") if owned else "未解锁", 12, (RED if is_red else UIKit.ACCENT) if owned else (RED if is_red else UIKit.GOLD))

	var cost1 := Game.gacha_cost(1)
	var cost10 := Game.gacha_cost(10)
	btn_single.text = "单抽  %d" % cost1
	btn_ten.text = "十连  %d" % cost10
	btn_single.disabled = _busy or pool.is_empty() or Game.kcoin < cost1
	btn_ten.disabled = _busy or pool.is_empty() or Game.kcoin < cost10
	btn_exchange.text = "残页兑换 100"
	btn_exchange.disabled = _busy or Game.fragments < 100

	if status_label.text == "":
		if pool.is_empty():
			status_label.text = "卡池为空，请检查 singles 曲包与 trial_pool.json。"
		elif Game.kcoin < cost1:
			status_label.text = "Kcoin 不足。请在章节中游玩曲目获取 Kcoin 后再进行抽卡。"
		else:
			status_label.text = "单抽播放完整 8 秒演出；十连沿用同一开场，进入法阵后点击推进 10 次，亦可跳过并直接查看结算。"


func _show_results(results: Array) -> void:
	for child in result_grid.get_children():
		result_grid.remove_child(child)
		child.queue_free()
	if results.is_empty():
		UIKit.label(result_grid, "暂无抽卡记录。", 13, UIKit.DIM)
		Game.page_in(result_grid, 0.14)
		return
	for r in results:
		var rarity := str(r.get("rarity", "blue"))
		var col := _rarity_color(rarity)
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(300, 46)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(col, 0.08)
		sb.border_color = Color(col, 0.55)
		sb.set_border_width_all(1)
		sb.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", sb)
		result_grid.add_child(card)
		var h := UIKit.hbox(card, 8)
		UIKit.label(h, str(r.get("slot", "残页")), 12, col)
		var v := UIKit.vbox(h, 1)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var line := UIKit.label(v, str(r.get("display", "")), 12, UIKit.TEXT)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Game.page_in(result_grid, 0.16)


func _rates_text() -> String:
	var cfg := Game.gacha_pool_config()
	var rates: Dictionary = cfg.get("rates", {}) if cfg.get("rates", {}) is Dictionary else {}
	var red := int(round(float(rates.get("red", 0.01)) * 100.0))
	var gold := int(round(float(rates.get("gold", 0.03)) * 100.0))
	var purple := int(round(float(rates.get("purple", 0.15)) * 100.0))
	var blue := int(round(float(rates.get("blue", 0.81)) * 100.0))
	return "红 %d%% · 六星单曲   /   金 %d%% · 单曲   /   紫 %d%% · 收集品   /   蓝 %d%% · 残页 ×5" % [red, gold, purple, blue]


func _rarity_color(rarity: String) -> Color:
	match rarity:
		"red":
			return RED
		"gold":
			return UIKit.GOLD
		"purple":
			return PURPLE
		_:
			return BLUE


func _on_single() -> void:
	if _busy:
		return
	var res := Game.gacha_pull(1)
	if not bool(res.get("ok", false)):
		_set_status(str(res.get("error", "抽卡失败，请稍后重试。")), RED)
		_refresh()
		return
	var results: Array = res.get("results", [])
	Game.gacha_last_results = results
	if results.is_empty():
		_set_status("抽卡结果为空。", RED)
		return
	Game.gacha_pending_result = results[0]
	Game.gacha_pending_results = []
	Game.gacha_return_scene = "res://scenes/gacha.tscn"
	_busy = true
	Game.goto_scene("res://scenes/gacha_test.tscn")


func _on_ten() -> void:
	if _busy:
		return
	var res := Game.gacha_pull(10)
	if not bool(res.get("ok", false)):
		_set_status(str(res.get("error", "抽卡失败，请稍后重试。")), RED)
		_refresh()
		return
	var results: Array = res.get("results", [])
	if results.is_empty():
		_set_status("十连抽结果为空。", RED)
		return
	results = _sort_ten_results(results)
	Game.gacha_last_results = results
	Game.gacha_pending_result = {}
	Game.gacha_pending_results = results.duplicate(true)
	Game.gacha_return_scene = "res://scenes/gacha.tscn"
	_busy = true
	Game.goto_scene("res://scenes/gacha_test.tscn")


func _sort_ten_results(results: Array) -> Array:
	var ranked: Array = []
	var rank := {"red": 4, "gold": 3, "purple": 2, "blue": 1}
	for i in range(results.size()):
		var r: Dictionary = (results[i] as Dictionary).duplicate(true)
		r["_order"] = i
		ranked.append(r)
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(rank.get(str(a.get("rarity", "blue")), 1))
		var rb := int(rank.get(str(b.get("rarity", "blue")), 1))
		if ra == rb:
			return int(a.get("_order", 0)) < int(b.get("_order", 0))
		return ra > rb
	)
	for r in ranked:
		r.erase("_order")
	return ranked


func _on_exchange() -> void:
	if _busy:
		return
	var res := Game.gacha_exchange_fragment()
	if not bool(res.get("ok", false)):
		_set_status(str(res.get("error", "兑换失败，请稍后重试。")), RED)
		_refresh()
		return
	Game.gacha_last_results = [res]
	_show_results(Game.gacha_last_results)
	_refresh()
	_set_status(str(res.get("display", "兑换完成")), PURPLE)


func _set_status(text_value: String, color: Color) -> void:
	status_label.text = text_value
	status_label.add_theme_color_override("font_color", color)


func _back() -> void:
	_busy = false
	Game.current_pack = Game.PACK_SINGLES
	Game.back_scene = ""
	Game.goto_scene("res://scenes/menu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
			_back()
