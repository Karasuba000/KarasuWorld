extends Control

## 成就存档页：只读 Game.ach，按稀有度配色；隐藏成就未解锁时显示为 ？？？

var grid: GridContainer
var count_lbl: Label
var toast: Label
var filter := "all"          ## all / got / locked
var filter_buttons := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.bg_rect(self)
	UIKit.grid_bg(self, 96, 0.02)
	UIKit.frame_ticks(self, 26)
	_build_header()
	_build_body()
	Ach.check_loose()
	_rebuild()


func _build_header() -> void:
	var head := UIKit.hbox(self, 12)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_left = 40
	head.offset_right = -40
	head.offset_top = 28
	head.offset_bottom = 68
	UIKit.label(head, "成就", 30, UIKit.TEXT)
	count_lbl = UIKit.tag(head, "", 11, UIKit.DIM)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)

	for item in [["all", "全部"], ["got", "已解锁"], ["locked", "未解锁"]]:
		var key := str(item[0])
		var b := UIKit.button(head, str(item[1]), Vector2(92, 38), 14)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			filter = key
			_rebuild()
		)
		filter_buttons[key] = b

	var b_back := UIKit.button(head, "返回", Vector2(96, 38), 14)
	b_back.focus_mode = Control.FOCUS_NONE
	b_back.pressed.connect(_on_back)

	var line := ColorRect.new()
	line.color = Color(UIKit.LINE, 0.9)
	line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	line.offset_left = 40
	line.offset_right = -40
	line.offset_top = 78
	line.offset_bottom = 79
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)

func _build_body() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 40
	scroll.offset_right = -40
	scroll.offset_top = 94
	scroll.offset_bottom = -56
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UIKit.style_scroll(scroll)
	add_child(scroll)

	grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)

	toast = UIKit.tag(self, "已解锁的成就会在曲目结算时提示；此处仅用于查看存档记录。", 11, UIKit.DIM)
	toast.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	toast.offset_left = 40
	toast.offset_top = -40
	toast.offset_bottom = -18

func _rebuild() -> void:
	for b in grid.get_children():
		b.queue_free()
	for k in filter_buttons:
		UIKit.set_button_active(filter_buttons[k], str(k) == filter)

	# 已解锁的按时间倒序排在最前，其余按稀有度倒序
	var got: Array = []
	var locked: Array = []
	for id in Ach.LIST:
		if Game.ach.has(id):
			got.append(id)
		else:
			locked.append(id)
	got.sort_custom(func(a, b):
		return int(Game.ach[a].get("at", 0)) > int(Game.ach[b].get("at", 0))
	)
	locked.sort_custom(func(a, b):
		return int(Ach.LIST[a].get("r", 0)) > int(Ach.LIST[b].get("r", 0))
	)

	var total := Ach.LIST.size()
	count_lbl.text = "已解锁 %d / %d" % [got.size(), total]

	var list: Array = []
	if filter == "got":
		list = got
	elif filter == "locked":
		list = locked
	else:
		list = got + locked

	if list.is_empty():
		UIKit.label(grid, "暂无成就记录。", 16, UIKit.DIM)
		return
	for id in list:
		_add_card(str(id))

func _add_card(id: String) -> void:
	var data: Dictionary = Ach.LIST[id]
	var unlocked := Game.ach.has(id)
	var hidden := bool(data.get("hidden", false)) and not unlocked
	var card := UIKit.panel(grid, UIKit.PANEL if unlocked else UIKit.PANEL)
	card.custom_minimum_size = Vector2(0, 96)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	card.add_child(pad)

	var box := UIKit.vbox(pad, 6)

	var rar := int(data.get("r", 0))
	var top := UIKit.hbox(box, 8)
	if rar == Ach.R_RAINBOW and unlocked:
		var dot_tex := TextureRect.new()
		dot_tex.texture = Ach.rainbow_texture()
		dot_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		dot_tex.stretch_mode = TextureRect.STRETCH_SCALE
		dot_tex.custom_minimum_size = Vector2(10, 10)
		dot_tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(dot_tex)
	else:
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(8, 8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = Ach.color_of(rar if unlocked else Ach.R_BLUE)
		dot.modulate.a = 1.0 if unlocked else 0.28
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(dot)
	var name_txt := "？？？" if hidden else str(data.get("name", id))
	UIKit.label(top, name_txt, 19, UIKit.TEXT if unlocked else Color(UIKit.DIM, 0.85))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	UIKit.tag(top, Ach.rarity_cn(rar), 11, Ach.color_of(rar))

	var tag_txt := "HIDDEN" if hidden else str(data.get("tag", ""))
	UIKit.tag(box, tag_txt, 11, Color(UIKit.ACCENT, 0.9) if unlocked else UIKit.DIM)

	if unlocked:
		var at := int(Game.ach[id].get("at", 0))
		var dt := Time.get_datetime_string_from_unix_time(at, true)
		UIKit.tag(box, dt.replace("T", "  "), 11, UIKit.DIM)
		if rar == Ach.R_RAINBOW:
			var rb := TextureRect.new()
			rb.texture = Ach.rainbow_texture()
			rb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rb.stretch_mode = TextureRect.STRETCH_SCALE
			rb.custom_minimum_size = Vector2(0, 2)
			rb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(rb)
		else:
			var bar := ColorRect.new()
			bar.custom_minimum_size = Vector2(0, 2)
			bar.color = Color(Ach.color_of(rar), 0.55)
			box.add_child(bar)
	else:
		UIKit.tag(box, "未解锁", 11, Color(UIKit.DIM, 0.8))

## 返回来源：从章节地图进来就回地图，从选曲进来就回选曲
func _on_back() -> void:
	Game.goto_scene(Game.go_back_scene())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back()
		accept_event()
