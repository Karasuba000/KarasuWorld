extends Control

## 收集品卷宗：先看卷宗架 → 选一个包 → 包内条目 → 阅读（首次阅读到账 1000 Kc）

var title_lbl: Label
var count_lbl: Label
var kc_lbl: Label
var back_btn: Button
var toast: Label

var shelf_view: Control
var shelf_holder: VBoxContainer
var shelf_hint: Label

var pkg_view: Control
var pkg_holder: VBoxContainer
var pkg_title: Label
var pkg_meta: Label
var pkg_epigraph: Label
var pkg_note: Label
var pkg_progress: Label
var pkg_track_btn: Button

var detail_layer: Control
var detail_title: Label
var detail_title_mask: Control
var detail_title_corr: BossCorruption
var detail_sub: Label
var detail_text: Label
var detail_scroll: ScrollContainer
var glitch_panel: Control

var current_pkg := ""

## 白穗隐藏关：虚无碎片槽位上那块红方块，连点五次进最终 BOSS
const WHITE_TAPS := 5
var _white_taps := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.bg_rect(self)
	UIKit.grid_bg(self, 96, 0.02)
	UIKit.frame_ticks(self, 26)
	_build_header()
	_build_shelf()
	_build_pkg()
	_build_detail()
	_show_shelf()


func _build_header() -> void:
	var head := UIKit.hbox(self, 12)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_left = 40
	head.offset_right = -40
	head.offset_top = 28
	head.offset_bottom = 68
	title_lbl = UIKit.label(head, "收集品", 30, UIKit.TEXT)
	count_lbl = UIKit.tag(head, "", 11, UIKit.DIM)
	kc_lbl = UIKit.tag(head, "", 11, UIKit.GOLD)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)

	back_btn = UIKit.button(head, "返回", Vector2(96, 38), 14)
	back_btn.focus_mode = Control.FOCUS_NONE
	if not back_btn.pressed.is_connected(_on_back):
		back_btn.pressed.connect(_on_back)

	var line := ColorRect.new()
	line.color = Color(UIKit.LINE, 0.9)
	line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	line.offset_left = 40
	line.offset_right = -40
	line.offset_top = 78
	line.offset_bottom = 79
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)


func _build_shelf() -> void:
	shelf_view = Control.new()
	shelf_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shelf_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shelf_view)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 40
	scroll.offset_right = -40
	scroll.offset_top = 94
	scroll.offset_bottom = -48
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_thin_scroll(scroll)
	shelf_view.add_child(scroll)

	shelf_holder = VBoxContainer.new()
	shelf_holder.add_theme_constant_override("separation", 14)
	shelf_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(shelf_holder)


func _build_pkg() -> void:
	pkg_view = Control.new()
	pkg_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pkg_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pkg_view.visible = false
	add_child(pkg_view)

	var top := UIKit.vbox(pkg_view, 6)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 44
	top.offset_right = -44
	top.offset_top = 92
	top.offset_bottom = 206

	var row := UIKit.hbox(top, 10)
	pkg_title = UIKit.label(row, "", 26, UIKit.TEXT)
	pkg_meta = UIKit.tag(row, "", 11, UIKit.DIM)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	pkg_progress = UIKit.tag(row, "", 11, UIKit.ACCENT)
	pkg_track_btn = UIKit.button(row, "设为追读", Vector2(110, 34), 13)
	pkg_track_btn.focus_mode = Control.FOCUS_NONE
	pkg_track_btn.pressed.connect(_on_track)

	pkg_epigraph = UIKit.label(top, "", 14, Color(UIKit.TEXT, 0.82))
	pkg_epigraph.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pkg_note = UIKit.label(top, "", 12, UIKit.DIM)
	pkg_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var line := ColorRect.new()
	line.color = Color(UIKit.LINE, 0.7)
	line.custom_minimum_size = Vector2(0, 1)
	top.add_child(line)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 40
	scroll.offset_right = -40
	scroll.offset_top = 216
	scroll.offset_bottom = -40
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_thin_scroll(scroll)
	pkg_view.add_child(scroll)

	pkg_holder = VBoxContainer.new()
	pkg_holder.add_theme_constant_override("separation", 10)
	pkg_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pkg_holder)


func _build_detail() -> void:
	detail_layer = Control.new()
	detail_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	detail_layer.visible = false
	add_child(detail_layer)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.025, 0.86)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	detail_layer.add_child(dim)

	var panel := UIKit.panel(detail_layer, UIKit.PANEL)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -400
	panel.offset_right = 400
	panel.offset_top = -320
	panel.offset_bottom = 320

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 28)
	pad.add_theme_constant_override("margin_right", 28)
	pad.add_theme_constant_override("margin_top", 24)
	pad.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(pad)

	var box := UIKit.vbox(pad, 8)
	detail_title = UIKit.label(box, "", 22, UIKit.TEXT)
	detail_title_mask = _corrupt_strip(box, Vector2(520, 44), "void_detail_title", 1.4)
	detail_title_mask.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	detail_title_mask.visible = false
	detail_title_corr = detail_title_mask.get_child(0) as BossCorruption
	detail_sub = UIKit.label(box, "", 12, UIKit.DIM)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_thin_scroll(scroll)
	box.add_child(scroll)
	detail_scroll = scroll
	detail_text = UIKit.label(scroll, "", 15, Color(UIKit.TEXT, 0.92))
	detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_build_glitch(box)

	var row := UIKit.hbox(box, 10)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	var b_close := UIKit.primary_button(row, "关闭", Vector2(140, 44), 16)
	b_close.focus_mode = Control.FOCUS_NONE
	b_close.pressed.connect(_close_detail)

	toast = UIKit.tag(self, "", 12, UIKit.GOLD)
	toast.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	toast.offset_left = 40
	toast.offset_top = -40
	toast.offset_bottom = -18
	toast.visible = false


## 黑底 + 会游移的红框方块，盖住名字。和选歌页魔王曲用的是同一层。
func _corrupt_strip(parent: Node, min_size: Vector2, key: String, density := 0.9) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = min_size
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var corr := BossCorruption.new()
	corr.configure(abs(hash(key)), BossCorruption.Mode.ROW, density)
	corr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(corr)
	return holder


func _build_glitch(parent: VBoxContainer) -> void:
	glitch_panel = Control.new()
	glitch_panel.custom_minimum_size = Vector2(0, 440)
	glitch_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	glitch_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glitch_panel.visible = false
	parent.add_child(glitch_panel)

	var corr := BossCorruption.new()
	corr.configure(abs(hash("void_redacted_page")), BossCorruption.Mode.COVER, 1.25)
	corr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glitch_panel.add_child(corr)


func _start_glitch() -> void:
	glitch_panel.visible = true
	detail_scroll.visible = false


func _stop_glitch() -> void:
	if glitch_panel != null:
		glitch_panel.visible = false
	if detail_scroll != null:
		detail_scroll.visible = true


func _show_shelf() -> void:
	current_pkg = ""
	shelf_view.visible = true
	pkg_view.visible = false
	title_lbl.text = "收集品"
	back_btn.text = "返回"
	_rebuild()


func _open_package(pid: String) -> void:
	current_pkg = pid
	shelf_view.visible = false
	pkg_view.visible = true
	var p := Collect.package(pid)
	title_lbl.text = Collect.void_label() if Collect.is_void_package(pid) else str(p.get("name", pid))
	back_btn.text = "卷宗架"
	_rebuild()


func _close_detail() -> void:
	_stop_glitch()
	detail_layer.visible = false


func _on_back() -> void:
	if detail_layer.visible:
		_close_detail()
		return
	if current_pkg != "":
		_show_shelf()
		return
	Game.goto_scene(Game.go_back_scene())


func _on_track() -> void:
	if current_pkg == "":
		return
	if Collect.set_track(current_pkg):
		_show_toast("已设为追读 · 后续收集品将归入此处")
		_rebuild()


func _rebuild() -> void:
	if current_pkg == "":
		_rebuild_shelf()
	else:
		_rebuild_package()


func _rebuild_shelf() -> void:
	for c in shelf_holder.get_children():
		c.queue_free()
	count_lbl.text = "已收录 %d / %d" % [Collect.owned_count(), Collect.total()]
	kc_lbl.text = "Kcoin %d" % Game.kcoin

	var head := UIKit.hbox(shelf_holder, 10)
	UIKit.label(head, "卷宗架", 18, UIKit.TEXT)
	var track_id := Collect.track()
	var tp := Collect.package(track_id)
	var tname := str(tp.get("name", ""))
	if tname != "":
		UIKit.tag(head, "追读中 · 《%s》" % tname, 11, UIKit.ACCENT)

	var hint := "选择一个卷宗设为追读，普通曲目掉落的收集品将归入该卷宗。\n通关魔王曲后，将按难度把碎片收入最底层槽位。"
	UIKit.label(shelf_holder, hint, 13, UIKit.DIM)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shelf_holder.add_child(grid)

	for p in Collect.packages():
		if Collect.is_void_package(str(p.get("id", ""))):
			continue
		_add_package_card(grid, p)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	shelf_holder.add_child(gap)
	_add_void_slot(shelf_holder)


## 最底层单独一个槽：上沿白色小字「虚无碎片」，槽名本身是乱码
func _add_void_slot(parent: VBoxContainer) -> void:
	var p := Collect.package(Collect.VOID_PACKAGE)
	if p.is_empty():
		return
	var got := Collect.package_owned(Collect.VOID_PACKAGE)

	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 126)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	UIKit._skin_button(b, false)
	parent.add_child(b)

	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pad)

	var box := UIKit.vbox(pad, 4)
	var top := UIKit.hbox(box, 10)
	UIKit.label(top, Collect.void_label(), 12, Color(1, 1, 1, 0.96))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	UIKit.tag(top, "已收入 %d 片" % got, 11, UIKit.DIM)

	var name_mask := _corrupt_strip(box, Vector2(360, 44), "void_slot_name", 1.4)
	name_mask.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var epi := UIKit.label(box, str(p.get("epigraph", "")), 12, Color(UIKit.DIM, 0.72))
	epi.clip_text = true
	var hint := UIKit.label(box, "历代魔王残响 · 只显示已收入的部分", 11, Color(UIKit.DIM, 0.58))

	b.pressed.connect(func() -> void: _open_package(Collect.VOID_PACKAGE))


## 五次点击那块红方块 → 进白穗关。点不满就什么都不发生。
func _on_white_square_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_on_white_tap()


func _on_white_tap() -> void:
	_white_taps += 1
	if _white_taps < WHITE_TAPS:
		return
	_white_taps = 0
	# 白穗（血日观测）：走正常关卡流程，只是换一份隐藏曲目 + 特殊按键
	var hidden := Game.load_dir_song("res://songs/_boss_riyue")
	if hidden.is_empty():
		push_warning("白穗曲目缺失: res://songs/_boss_riyue")
		return
	Game.last_play = {
		"song": hidden,
		"diff": "in",
	}
	Game.goto_scene("res://scenes/play.tscn")


func _add_package_card(parent: GridContainer, p: Dictionary) -> void:
	var pid := str(p.get("id", ""))
	var unlocked := Collect.package_unlocked(pid)
	var got := Collect.package_owned(pid)
	var tot := Collect.package_total(pid)
	var tracking := Collect.track() == pid

	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 158)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	UIKit._skin_button(b, false)
	parent.add_child(b)

	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 18)
	pad.add_theme_constant_override("margin_right", 18)
	pad.add_theme_constant_override("margin_top", 14)
	pad.add_theme_constant_override("margin_bottom", 14)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pad)

	var box := UIKit.vbox(pad, 6)
	var top := UIKit.hbox(box, 8)
	UIKit.tag(top, str(p.get("region", "")), 11, UIKit.ACCENT if unlocked else UIKit.DIM)
	UIKit.tag(top, str(p.get("kind", "")), 11, UIKit.DIM)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	if tracking:
		UIKit.tag(top, "追读中", 11, UIKit.ACCENT)

	var name_lbl := UIKit.label(box, str(p.get("name", pid)), 22, UIKit.TEXT if unlocked else Color(UIKit.DIM, 0.8))
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var epi := UIKit.label(box, str(p.get("epigraph", "")), 13, Color(UIKit.TEXT, 0.7) if unlocked else Color(UIKit.DIM, 0.7))
	epi.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	epi.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var bottom := UIKit.hbox(box, 8)
	UIKit.tag(bottom, "%d / %d" % [got, tot], 11, UIKit.GOLD if got > 0 else UIKit.DIM)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(sp2)
	if not unlocked:
		UIKit.tag(bottom, "未开封 · " + Collect.package_hint(pid), 10, Color(UIKit.DIM, 0.8))
	elif got == tot:
		UIKit.tag(bottom, "已读完", 11, UIKit.DIM)
	else:
		UIKit.tag(bottom, "可读", 11, UIKit.ACCENT)

	b.pressed.connect(func() -> void:
		if unlocked:
			_open_package(pid)
		else:
			_show_toast(Collect.package_hint(pid))
	)


func _rebuild_package() -> void:
	for c in pkg_holder.get_children():
		c.queue_free()
	var p := Collect.package(current_pkg)
	if p.is_empty():
		_show_shelf()
		return
	var is_void := Collect.is_void_package(current_pkg)
	var got := Collect.package_owned(current_pkg)
	var tot := Collect.package_total(current_pkg)
	count_lbl.text = "已收录 %d / %d" % [Collect.owned_count(), Collect.total()]
	kc_lbl.text = "Kcoin %d" % Game.kcoin

	pkg_title.text = Collect.void_label() if is_void else str(p.get("name", current_pkg))
	if is_void:
		pkg_meta.text = Collect.void_label()
		pkg_meta.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
		pkg_epigraph.text = str(p.get("epigraph", ""))
		pkg_note.text = str(p.get("note", ""))
		pkg_progress.text = "已收入 %d 片" % got
		pkg_track_btn.visible = false
		_rebuild_void_entries()
		return

	pkg_track_btn.visible = true
	pkg_meta.add_theme_color_override("font_color", UIKit.DIM)
	pkg_meta.text = "%s · %s" % [str(p.get("region", "")), str(p.get("kind", ""))]
	pkg_epigraph.text = str(p.get("epigraph", ""))
	pkg_note.text = str(p.get("note", ""))
	pkg_progress.text = "%d / %d" % [got, tot]

	var tracking := Collect.track() == current_pkg
	pkg_track_btn.disabled = tracking
	pkg_track_btn.text = "追读中" if tracking else "设为追读"
	UIKit.set_button_active(pkg_track_btn, tracking)

	var first_volume := true
	for v in Collect.volumes(current_pkg):
		var vid := str(v.get("id", ""))
		var es := Collect.volume_entries(current_pkg, vid)
		var vgot := Collect.volume_owned(current_pkg, vid)
		var done := vgot == es.size()

		if not first_volume:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 12)
			pkg_holder.add_child(gap)
		first_volume = false

		var vhead := UIKit.hbox(pkg_holder, 10)
		UIKit.label(vhead, "%s · %s" % [str(v.get("label", "")), str(v.get("name", ""))], 17, UIKit.TEXT)
		var vtag := "已收录 %d / %d" % [vgot, es.size()]
		var vcol := UIKit.ACCENT if done else UIKit.DIM
		UIKit.tag(vhead, vtag, 11, vcol)
		if done:
			UIKit.tag(vhead, "读完", 11, UIKit.ACCENT)

		var line := ColorRect.new()
		line.color = Color(UIKit.LINE, 0.6)
		line.custom_minimum_size = Vector2(0, 1)
		pkg_holder.add_child(line)

		for e in es:
			_add_entry_row(pkg_holder, e)


## 虚无碎片只列已收入的条目；未收入的不占位、不显示名字
func _rebuild_void_entries() -> void:
	var got := 0
	for e in Collect.package_entries(Collect.VOID_PACKAGE):
		if Collect.owned(str(e.get("id", ""))):
			_add_entry_row(pkg_holder, e)
			got += 1
	if got == 0:
		var box := UIKit.vbox(pkg_holder, 5)
		UIKit.label(box, "空槽位。", 20, Color(UIKit.TEXT, 0.78))
		UIKit.label(box, "通关魔王曲后，此处将增加一片。", 12, UIKit.DIM)


func _add_entry_row(parent: VBoxContainer, e: Dictionary) -> void:
	var id := str(e.get("id", ""))
	var is_owned := Collect.owned(id)
	var is_void := Collect.is_void_entry(id)
	var paid := false
	if is_owned:
		paid = int((Game.collect[id] as Dictionary).get("paid", 0)) != 0

	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 58)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not is_owned
	UIKit._skin_button(b, false)
	parent.add_child(b)

	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pad)

	var row := UIKit.hbox(pad, 10)
	var left := UIKit.vbox(row, 2)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := str(e.get("title", id)) if is_owned else "缺页"
	if is_void:
		var mask := _corrupt_strip(left, Vector2(230, 24), "void_row:" + id, 0.9)
		mask.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		mask.custom_minimum_size = Vector2(230, 24)
		# IN 那一条的方块没有别的用途，点它五次就是白穗的入口（点哪一块都算）
		if str(e.get("diff", "")).to_lower() == "in":
			mask.mouse_filter = Control.MOUSE_FILTER_STOP
			mask.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			mask.gui_input.connect(_on_white_square_input)
	else:
		var name_lbl := UIKit.label(left, title, 16, UIKit.TEXT if is_owned else Color(UIKit.DIM, 0.7))
		name_lbl.clip_text = true
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sub := ""
	if is_owned:
		if is_void:
			sub = "%s · %s" % [Collect.void_label(), str(e.get("diff", "")).to_upper()]
		else:
			sub = str(e.get("chapter_label", "")) if str(e.get("chapter_label", "")) != "" else str(e.get("volume_name", ""))
	else:
		sub = "未收录 · 曲目掉落"
	UIKit.label(left, sub, 11, UIKit.DIM)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)

	if is_owned:
		if is_void:
			UIKit.tag(row, "已收入", 11, UIKit.DIM)
		else:
			var state_txt := "已阅读" if paid else "待阅读 · +1000 Kcoin"
			var state_col := UIKit.DIM if paid else UIKit.GOLD
			UIKit.tag(row, state_txt, 11, state_col)
		b.pressed.connect(func() -> void: _open_entry(e))
	else:
		UIKit.tag(row, "缺页", 11, Color(UIKit.DIM, 0.65))


func _open_entry(e: Dictionary) -> void:
	var id := str(e.get("id", ""))
	var got := Collect.read(id)
	var is_void := Collect.is_void_entry(id)
	if is_void:
		detail_title.visible = false
		detail_title_mask.visible = true
		detail_title_corr.configure(abs(hash("void_popup:" + id)), BossCorruption.Mode.ROW, 0.95)
	else:
		detail_title.visible = true
		detail_title_mask.visible = false
		detail_title.text = str(e.get("title", id))
	var pname := str(e.get("package_name", ""))
	var vlabel := str(e.get("volume_label", ""))
	var sub := "《%s》" % pname if pname != "" else ""
	if is_void:
		sub = "%s · %s" % [Collect.void_label(), str(e.get("diff", "")).to_upper()]
	else:
		if vlabel != "":
			sub += " · " + vlabel
		if str(e.get("chapter_label", "")) != "":
			sub += " · " + str(e.get("chapter_label", ""))
	detail_sub.text = sub
	var is_glitch := bool(e.get("redacted", false))
	if is_glitch:
		detail_text.text = ""
		detail_scroll.visible = false
		_start_glitch()
	else:
		detail_text.text = str(e.get("text", ""))
		_stop_glitch()
	detail_layer.visible = true
	if got > 0:
		_show_toast("Kcoin +%d" % got)
	_rebuild()


func _show_toast(txt: String) -> void:
	toast.text = txt
	toast.visible = true
	get_tree().create_timer(2.4).timeout.connect(func() -> void: toast.visible = false)


## 细滚动条：默认样式自带 16px 内边距，放到本页会变成一块灰方块
func _thin_scroll(scroll: ScrollContainer) -> void:
	UIKit.style_scroll(scroll)
	var bar := scroll.get_v_scroll_bar()
	if bar == null:
		return
	bar.custom_minimum_size = Vector2(4, 0)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.02)
	track.content_margin_left = 1
	track.content_margin_right = 1
	bar.add_theme_stylebox_override("scroll", track)
	for key in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var g := StyleBoxFlat.new()
		g.bg_color = UIKit.ACCENT if key != "grabber" else Color(UIKit.LINE, 0.9)
		g.content_margin_left = 1
		g.content_margin_right = 1
		bar.add_theme_stylebox_override(key, g)

## ESC 走和「返回」相同的层级：详情 → 卷宗架 → 来源界面
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if glitch_panel != null and glitch_panel.visible:
			_stop_glitch()
		else:
			_on_back()
		accept_event()
