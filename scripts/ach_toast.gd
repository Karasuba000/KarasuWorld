extends Node

const AchLib := preload("res://scripts/ach.gd")

## 成就提示：不接管输入，不挡判定。右上角滑入；结算页从下方升起。
## 队列落在存档里（Game.pending_ach），中途退出也不会丢提示。

var layer: CanvasLayer
var host: Control
var card: Control = null
var poll_t := 0.0
var result_mode := false

func _ready() -> void:
	layer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	host = Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(host)

func _process(delta: float) -> void:
	if card != null:
		return
	poll_t += delta
	if poll_t < 0.35:
		return
	poll_t = 0.0
	if Game.pending_ach.is_empty():
		return
	var id := str(Game.pending_ach[0])
	Game.pending_ach.remove_at(0)
	if not AchLib.LIST.has(id):
		return
	_show(id)

func _show(id: String) -> void:
	var data: Dictionary = AchLib.LIST[id]
	var rar := int(data.get("r", 0))
	var col := AchLib.color_of(rar)
	var hidden := bool(data.get("hidden", false))
	var is_result := false
	var cur := get_tree().current_scene
	if result_mode or (cur != null and cur.scene_file_path.ends_with("result.tscn")):
		is_result = true

	card = Control.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sz := Vector2(340, 52) if is_result else Vector2(300, 60)
	card.size = sz
	host.add_child(card)

	var panel := Panel.new()
	panel.size = sz
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	var edge := col
	if hidden:
		edge = Color("#5C6A70")
	sb.bg_color = Color(0.018, 0.024, 0.028, 0.97)
	sb.border_color = Color(edge.r, edge.g, edge.b, 0.35 if hidden else 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)
	panel.add_theme_stylebox_override("panel", sb)
	card.add_child(panel)

	var bar: Control
	if rar == AchLib.R_RAINBOW:
		var rb := TextureRect.new()
		rb.texture = AchLib.rainbow_texture()
		rb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rb.stretch_mode = TextureRect.STRETCH_SCALE
		rb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rb.size = Vector2(3, sz.y)
		bar = rb
	else:
		var cb := ColorRect.new()
		cb.color = edge
		cb.size = Vector2(3, sz.y)
		cb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar = cb
	panel.add_child(bar)

	var nm := Label.new()
	nm.text = "???" if hidden else str(data.get("name", ""))
	nm.add_theme_font_size_override("font_size", 20 if is_result else 18)
	nm.add_theme_color_override("font_color", Color(0.55, 0.6, 0.63) if hidden else col)
	nm.position = Vector2(18, 2 if is_result else 5)
	nm.size = Vector2(sz.x - 36, 28)
	panel.add_child(nm)

	var tg := Label.new()
	tg.text = "　未知记录" if hidden else "%s　·　%s" % [str(data.get("tag", "")), AchLib.rarity_cn(rar)]
	tg.add_theme_font_size_override("font_size", 10)
	tg.add_theme_color_override("font_color", Color("#7C8A90"))
	tg.position = Vector2(18, 28 if is_result else 33)
	tg.size = Vector2(sz.x - 36, 18)
	panel.add_child(tg)

	var vp := get_viewport().get_visible_rect().size
	var target := Vector2(vp.x - sz.x - 24, 24)
	var start := target + Vector2(22, 0)
	if is_result:
		target = Vector2((vp.x - sz.x) * 0.5, 2)
		start = target + Vector2(0, 20)
	card.position = start
	card.modulate.a = 0.0

	var tw := create_tween().set_parallel(true)
	tw.tween_property(card, "position", target, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate:a", 1.0, 0.16)
	tw.chain().tween_interval(1.7)
	tw.chain().tween_property(card, "modulate:a", 0.0, 0.22)
	tw.chain().tween_property(card, "position", target + Vector2(0, -8), 0.22)
	tw.chain().tween_callback(_finished)

	if hidden:
		_reveal_later(nm, tg, sb, bar, str(data.get("name", "")), str(data.get("tag", "")), col, rar)
	_mark_seen(id)

func _reveal_later(nm: Label, tg: Label, sb: StyleBoxFlat, bar: Control, real_name: String, real_tag: String, col: Color, rar: int) -> void:
	await get_tree().create_timer(0.9).timeout
	if not is_instance_valid(nm):
		return
	nm.text = real_name
	nm.add_theme_color_override("font_color", col)
	sb.border_color = Color(col.r, col.g, col.b, 0.5)
	if is_instance_valid(bar) and bar is ColorRect:
		(bar as ColorRect).color = col
	tg.text = "%s　·　%s" % [real_tag, AchLib.rarity_cn(rar)]

func _finished() -> void:
	if is_instance_valid(card):
		card.queue_free()
	card = null

func _mark_seen(id: String) -> void:
	if not Game.ach.has(id):
		return
	var rec: Dictionary = Game.ach[id]
	if int(rec.get("seen", 0)) == 1:
		return
	rec["seen"] = 1
	Game.ach[id] = rec
	Game.save_game()