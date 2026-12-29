extends Control

## 选歌界面（2026-11-30 改版）
## 左侧固定：曲绘（右上角挂最高评级徽章，点开看历史最高纪录）→ 难度行 → 开始键
## 右侧：普通上下列表。滚轮 / ↑↓ / 上下拖动，压在中线的那一行就是选中
## 空格开始。没有外框、没有旋转，就是直上直下的列表

const DIFF_NAMES := {"ez": "EZ", "hd": "HD", "in": "IN", "ex": "EX"}
const BOSS_RED := Color("#FF3040")
const ROW_H := 84.0
const ROW_INNER := 72.0
const COVER_W := 620.0
const COVER_H := 520.0

## ---------- 列表控件 ----------
class SongList extends Control:
	signal picked(index: int)

	var rows: Array = []
	var row_h := 84.0
	var row_inner := 72.0
	var row_nodes: Array = []
	var index := 0
	var line_color: Color = UIKit.ACCENT
	var offset := 0.0:
		set(v):
			offset = v
			_place()
	var _tween: Tween
	var _dragging := false
	var _drag_y := 0.0
	var _drag_base := 0.0
	var _down_y := 0.0
	var _moved := false
	var _anim_t := 0.0
	var _anim_off := false
	var _scan: Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_ALL

	## 中线：屏幕纵向正中（不是列表自身正中，避免底栏把中线拉偏）
	func _line_y() -> float:
		var vh := get_viewport_rect().size.y
		if vh <= 0.0:
			return size.y * 0.5
		return vh * 0.5 - global_position.y

	func _draw() -> void:
		var w := size.x
		var cy := _line_y()
		# 中线跟着极慢的呼吸涨落一点点，静止画面里有个"心跳"
		var breath := 0.30 + 0.06 * sin(_anim_t * 1.15)
		draw_line(Vector2(12, cy), Vector2(w - 12, cy), Color(line_color, breath), 1.0)
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, cy - 6), Vector2(12, cy), Vector2(0, cy + 6)
		]), Color(line_color, 0.75))
		# 选中行底下跑一道扫描：像谱面光标沿着这一行划过去，2.6 秒一轮。
		# 这条线画在 _scan 覆盖层里（见 _ensure_scan）：SongList 自己先画、行后画，
		# 直接画在这儿会被行面板整个盖住，什么都看不见。

	func _process(delta: float) -> void:
		if _anim_off:
			return
		_anim_t += delta
		queue_redraw()
		if _scan != null and is_instance_valid(_scan):
			_scan.queue_redraw()

	## 扫描线覆盖层：必须排在所有行后面（更晚绘制＝更靠前），才画得在行上面
	func _ensure_scan() -> void:
		if _scan != null and is_instance_valid(_scan):
			move_child(_scan, get_child_count() - 1)
			return
		_scan = Control.new()
		_scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_scan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_scan.draw.connect(_draw_scan)
		add_child(_scan)

	func _draw_scan() -> void:
		if _anim_off or _scan == null:
			return
		if index < 0 or index >= row_nodes.size():
			return
		var r: Control = row_nodes[index]
		if not is_instance_valid(r) or r.size.y <= 2.0:
			return
		var ry := r.position.y + r.size.y - 2.5
		var rx := r.position.x
		var rw := r.size.x
		var p := fmod(_anim_t / 2.6, 1.0)
		var sx := rx + rw * p
		_scan.draw_line(Vector2(rx, ry), Vector2(sx - 34.0, ry), Color(line_color, 0.12), 1.0)
		_scan.draw_line(Vector2(sx - 34.0, ry), Vector2(sx, ry), Color(line_color, 0.62), 1.8)
		# 尾巴上一个亮点，让扫描看得出"往哪边走"
		_scan.draw_circle(Vector2(sx, ry), 2.2, Color(line_color, 0.75))

	func set_rows(data: Array) -> void:
		rows = data
		index = 0
		offset = 0.0
		_build()
		_place()
		queue_redraw()
		if rows.is_empty():
			picked.emit(0)

	func _build() -> void:
		for c in row_nodes:
			if is_instance_valid(c):
				remove_child(c)
				c.queue_free()
		row_nodes.clear()
		for i in rows.size():
			var row := _make_row(i, rows[i])
			add_child(row)
			row_nodes.append(row)
		refresh_styles()
		_ensure_scan()

	func _make_row(i: int, data: Dictionary) -> PanelContainer:
		var row := PanelContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.clip_contents = true
		var accent: Color = data.get("row_accent", UIKit.ACCENT)
		row.add_theme_stylebox_override("panel", UiRowStyle.make(false, accent))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		row.add_child(h)

		var idx := Label.new()
		idx.text = "%02d" % (i + 1)
		idx.custom_minimum_size = Vector2(34, 0)
		idx.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		idx.add_theme_font_size_override("font_size", 13)
		idx.add_theme_color_override("font_color", UIKit.DIM)
		h.add_child(idx)

		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)

		var redacted := bool(data.get("redact", false))
		var title := Label.new()
		title.text = "榄旂帇娈嬪搷" if redacted else Loc.t(str(data.get("title", "未命名")))
		title.add_theme_font_size_override("font_size", 23)
		title.add_theme_color_override("font_color", UIKit.TEXT)
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(title)

		var meta := Label.new()
		meta.text = "" if redacted else Loc.t(str(data.get("meta", "")))
		meta.add_theme_font_size_override("font_size", 13)
		meta.add_theme_color_override("font_color", UIKit.DIM)
		meta.clip_text = true
		v.add_child(meta)

		var tag := Label.new()
		tag.text = "" if redacted else Loc.t(str(data.get("tag", "")))
		tag.add_theme_font_size_override("font_size", 12)
		var tag_color: Color = data.get("tag_color", UIKit.GOLD if str(data.get("tag", "")) == "自制" else UIKit.DIM)
		tag.add_theme_color_override("font_color", tag_color)
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(tag)

		if bool(data.get("redact", false)):
			# 整行封死：黑底 + 会游移的红框方块，盖住序号、曲名、meta 和标签。
			var blocks := BossCorruption.new()
			blocks.mode = BossCorruption.Mode.ROW
			blocks.animated = false
			blocks.density = 0.85
			blocks.configure(abs(hash("redact:%d:%s" % [i, str(data.get("title", ""))])), BossCorruption.Mode.ROW, 0.85)
			blocks.z_index = 4
			blocks.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(blocks)
		return row

	func refresh_styles() -> void:
		for i in row_nodes.size():
			var row = row_nodes[i]
			if not is_instance_valid(row):
				continue
			var data: Dictionary = rows[i] if i < rows.size() else {}
			var accent: Color = data.get("row_accent", UIKit.ACCENT)
			row.add_theme_stylebox_override("panel", UiRowStyle.make(i == index, accent))
			var hh = row.get_child(0)
			var vv = hh.get_child(1)
			var title = vv.get_child(0)
			var title_color: Color = accent if i == index else data.get("title_color", UIKit.TEXT)
			title.add_theme_color_override("font_color", title_color)
		if index >= 0 and index < rows.size():
			line_color = rows[index].get("row_accent", UIKit.ACCENT)
		queue_redraw()

	func _place() -> void:
		if row_nodes.is_empty():
			return
		var h := row_h
		var cy := _line_y()
		var w := maxf(size.x - 24.0, 120.0)
		for i in row_nodes.size():
			var row = row_nodes[i]
			if not is_instance_valid(row):
				continue
			row.size = Vector2(w, row_inner)
			row.position = Vector2(12.0, cy - row_inner * 0.5 + float(i) * h - offset)
			row.visible = row.position.y > -row_inner * 2.0 and row.position.y < size.y + row_inner

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_place()
			queue_redraw()

	func go(i: int, animate := true) -> void:
		if rows.is_empty():
			return
		i = clampi(i, 0, rows.size() - 1)
		var changed := i != index
		index = i
		# 换行时扫描从头跑一遍，手感上"光标落到新的一行"
		_anim_t = 0.0
		var t := float(i) * row_h
		if animate:
			if _tween != null and _tween.is_valid():
				_tween.kill()
			_tween = create_tween()
			_tween.tween_property(self, "offset", t, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			offset = t
			_place()
		refresh_styles()
		if changed:
			picked.emit(i)

	func step(d: int) -> void:
		go(index + d)

	func _snap() -> void:
		go(int(roundf(offset / row_h)))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				step(-1)
				accept_event()
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				step(1)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					grab_focus()
					_dragging = true
					_moved = false
					_drag_y = mb.position.y
					_down_y = mb.position.y
					_drag_base = offset
					if _tween != null and _tween.is_valid():
						_tween.kill()
				else:
					if _dragging:
						_dragging = false
						if _moved:
							_snap()
						else:
							_click_at(mb.position.y)
				accept_event()
		elif event is InputEventMouseMotion and _dragging:
			var mm := event as InputEventMouseMotion
			if absf(mm.position.y - _down_y) > 6.0:
				_moved = true
			var hi := float(maxi(rows.size() - 1, 0)) * row_h
			offset = clampf(_drag_base - (mm.position.y - _drag_y), 0.0, hi)
			var live_i := clampi(int(roundf(offset / row_h)), 0, maxi(rows.size() - 1, 0))
			if live_i != index:
				index = live_i
				refresh_styles()
				queue_redraw()
				picked.emit(index)

	func _click_at(y: float) -> void:
		if rows.is_empty():
			return
		var i := int(roundf((y - _line_y() + row_inner * 0.5 + offset) / row_h))
		go(clampi(i, 0, rows.size() - 1))

class UiRowStyle:
	static func make(selected: bool, accent: Color = UIKit.ACCENT) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(accent, 0.12) if selected else Color(UIKit.PANEL, 0.55)
		sb.border_color = Color(accent, 0.9) if selected else Color(UIKit.LINE, 0.7)
		sb.set_border_width_all(1)
		if selected:
			sb.border_width_left = 3
		sb.content_margin_left = 14
		sb.content_margin_right = 18
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		sb.anti_aliasing = false
		return sb

## ---------- 状态 ----------
var songs_in_pack: Array = []
var sel := 0
var sel_diff := ""
var song_list
var cover_panel: PanelContainer
var cover_art: Control
var cover_tex: TextureRect
var cover_ph: VBoxContainer
var cover_corrupt: BossCorruption
var badge: Button
var profile_chip: Button
var profile_avatar: TextureRect
var profile_initial: Label
var profile_name: Label
var profile_id: Label
var diff_row: HBoxContainer
var btn_start: Button
var start_corrupt: BossCorruption
var boss_gate_open := false
var boss_cleared := false
var boss_red := false
var hint_line: Label
var toast: Label
var import_dialog: FileDialog
var export_dialog: FileDialog
var btn_export: Button
var export_song: Dictionary = {}
var record_pop: Control
var record_box: VBoxContainer
var _starting := false
var _boss_intro_layer: Control
var _boss_intro_corrupt: BossCorruption

## ---------- 歌曲预览 / 曲绘可视化 ----------
var preview_player: AudioStreamPlayer
var preview_analyzer
var preview_bars: PreviewBars
var preview_panel: PanelContainer
var preview_panel_song: Label
var preview_panel_labels: Dictionary = {}
var preview_panel_sliders: Dictionary = {}
var preview_song_id := ""
var preview_tune: Dictionary = {}
var preview_elapsed := 0.0
var preview_playing := false
var preview_base_db := -9.0
var preview_start_at := 0.0
var preview_levels: Array = []
var preview_energy := 0.0
var morse_sigil
var cover_scale := 1.0
var _noise_rng := RandomNumberGenerator.new()
var _noise_filter := 0.0
var _noise_active := false
var _noise_playback
var _preview_stream_cache := {}

class PreviewBars extends Control:
	var levels: Array = []
	var color: Color = Color("#FF3040")
	var active := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func _draw() -> void:
		if not active or size.x <= 0.0 or size.y <= 0.0:
			return
		var n := 48
		var pad := 8.0
		var gap := 2.0
		var bw := maxf(2.0, (size.x - pad * 2.0 - gap * float(n - 1)) / float(n))
		var max_h := clampf(size.y * 0.18, 28.0, 110.0)
		var base_y := size.y - pad
		# 无底板：频条直接叠在曲绘上，背景保持全透明
		for i in n:
			var v: float = float(levels[i]) if i < levels.size() else 0.0
			v = pow(clampf(v, 0.0, 1.0), 0.65)
			var bh := maxf(2.0, v * max_h)
			var x := pad + float(i) * (bw + gap)
			draw_rect(Rect2(x, base_y - bh, bw, bh), Color(color, 0.36 + v * 0.56))
			if v > 0.45:
				draw_rect(Rect2(x, base_y - bh - 2.0, bw, 1.5), Color(1, 1, 1, 0.55))
		draw_line(Vector2(pad - 6.0, base_y + 2.0), Vector2(size.x - pad + 6.0, base_y + 2.0), Color(color, 0.55), 1.0)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	AchToast.result_mode = false
	UIKit.bg_rect(self)
	UIKit.grid_bg(self, 96, 0.02)
	# 底层"活气"：网格里有几条线在极慢地漂，加一条巡逻的横向轨道。
	# 插到最前（先画），UI 全压在它上面，所以不会有任何可点区域被挡到。
	var amb: Control = preload("res://scripts/ambient_fx.gd").new()
	add_child(amb)
	amb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(amb, 0)
	amb._motion = clampf(float(Game.settings.get("field_motion", 0.7)), 0.0, 1.0)

	var root_v := UIKit.vbox(self, 8)
	root_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_v.offset_left = 36
	root_v.offset_right = -36
	root_v.offset_top = 20
	root_v.offset_bottom = -20

	# ---------- 顶栏 ----------
	var pack: String = Game.current_pack
	var head := UIKit.hbox(root_v, 10)
	UIKit.label(head, Game.pack_title(pack), 27, UIKit.TEXT)
	UIKit.label(head, Game.pack_subtitle(pack), 14, UIKit.DIM)
	var head_spacer := Control.new()
	head_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(head_spacer)

	var header_buttons: Array = []
	var is_single_pack := pack == Game.PACK_SINGLES
	var is_custom_pack := pack == Game.PACK_CUSTOM
	if is_single_pack:
		var btn_gacha := UIKit.icon_button(head, "sparkles", "抽卡", 42.0, 25.0)
		btn_gacha.tooltip_text = "试运营单曲池：使用 Kcoin 抽取官方单曲。"
		btn_gacha.pressed.connect(_open_gacha)
		header_buttons.append(btn_gacha)
		var btn_custom := UIKit.icon_button(head, "folder-open", "自定义", 42.0, 25.0)
		btn_custom.tooltip_text = "切换至自定义曲目：导入与自建曲目均在此处。"
		btn_custom.pressed.connect(func() -> void: _switch_pack(Game.PACK_CUSTOM))
		header_buttons.append(btn_custom)
	if is_custom_pack:
		var btn_new := UIKit.icon_button(head, "plus", "新建曲目", 42.0, 25.0)
		btn_new.tooltip_text = "选择本地音频，设定难度与等级后进入编辑器制作谱面。"
		btn_new.pressed.connect(func() -> void:
			Game.editor_entry = "new"
			_open_sub("res://scenes/editor.tscn")
		)
		header_buttons.append(btn_new)
		var btn_import := UIKit.icon_button(head, "upload", "导入", 42.0, 25.0)
		btn_import.tooltip_text = "选择一个或多个 .karazip；也可以直接把曲包拖进窗口。"
		btn_import.pressed.connect(func() -> void: _open_import())
		header_buttons.append(btn_import)
		btn_export = UIKit.icon_button(head, "download", "导出", 42.0, 25.0)
		btn_export.tooltip_text = "仅导出自定义 / 导入曲目；官方曲目不可导出。"
		btn_export.pressed.connect(_open_export)
		header_buttons.append(btn_export)
		var btn_edit := UIKit.icon_button(head, "pencil", "编辑器", 42.0, 25.0)
		btn_edit.pressed.connect(func() -> void:
			Game.editor_entry = ""
			_open_sub("res://scenes/editor.tscn")
		)
		header_buttons.append(btn_edit)
		var btn_official := UIKit.icon_button(head, "music", "官方单曲", 42.0, 25.0)
		btn_official.tooltip_text = "返回单曲精选集：官方试运营曲目可在该处抽卡解锁。"
		btn_official.pressed.connect(func() -> void: _switch_pack(Game.PACK_SINGLES))
		header_buttons.append(btn_official)
	var btn_ach := UIKit.icon_button(head, "trophy", "成就", 42.0, 25.0)
	btn_ach.tooltip_text = "查看已解锁的成就。"
	btn_ach.pressed.connect(func() -> void: _open_sub("res://scenes/achievements.tscn"))
	header_buttons.append(btn_ach)
	var btn_col := UIKit.icon_button(head, "archive", "收集品", 42.0, 25.0)
	btn_col.tooltip_text = "《龙陨》档案图鉴"
	btn_col.pressed.connect(func() -> void: _open_sub("res://scenes/collectibles.tscn"))
	header_buttons.append(btn_col)
	if is_single_pack:
		var btn_all_col := UIKit.icon_button(head, "layers", "全收集", 42.0, 25.0)
		btn_all_col.tooltip_text = "一次性收录全部卷宗与虚无碎片。"
		btn_all_col.pressed.connect(func() -> void: _unlock_all_collectibles(btn_all_col))
		header_buttons.append(btn_all_col)
	var btn_set := UIKit.icon_button(head, "settings", "设置", 42.0, 25.0)
	btn_set.pressed.connect(func() -> void: _open_sub("res://scenes/settings.tscn"))
	header_buttons.append(btn_set)
	var btn_back := UIKit.icon_button(head, "chevron-left", "章节选择", 42.0, 25.0)
	btn_back.pressed.connect(_back_to_map)
	header_buttons.append(btn_back)
	for b in header_buttons:
		(b as Button).focus_mode = Control.FOCUS_NONE

	toast = UIKit.label(root_v, "", 14, UIKit.ACCENT)
	toast.visible = false

	var sep := ColorRect.new()
	sep.color = Color(UIKit.LINE, 0.9)
	sep.custom_minimum_size = Vector2(0, 1)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(sep)

	# ---------- 主体 ----------
	var body := UIKit.hbox(root_v, 24)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var left := UIKit.vbox(body, 10)
	left.custom_minimum_size = Vector2(COVER_W, 0)
	left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	var cover_sb := StyleBoxFlat.new()
	cover_sb.bg_color = Color(UIKit.PANEL, 0.9)
	cover_sb.border_color = Color(UIKit.LINE, 0.85)
	cover_sb.set_border_width_all(1)
	cover_sb.set_content_margin_all(0)
	cover_panel = PanelContainer.new()
	cover_panel.add_theme_stylebox_override("panel", cover_sb)
	left.add_child(cover_panel)
	cover_panel.custom_minimum_size = Vector2(COVER_W, COVER_H)
	cover_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var cover_slot := Control.new()
	cover_slot.custom_minimum_size = Vector2(COVER_W, COVER_H)
	cover_slot.clip_contents = true
	cover_panel.add_child(cover_slot)

	cover_art = Control.new()
	cover_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover_art.clip_contents = false
	cover_slot.add_child(cover_art)

	var cover_bg := ColorRect.new()
	cover_bg.color = Color(0.05, 0.07, 0.08)
	cover_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover_art.add_child(cover_bg)

	cover_tex = TextureRect.new()
	cover_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cover_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover_art.add_child(cover_tex)

	cover_ph = UIKit.vbox(cover_art, 4)
	cover_ph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover_ph.alignment = BoxContainer.ALIGNMENT_CENTER
	UIKit.label(cover_ph, "曲绘", 30, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)

	cover_corrupt = BossCorruption.new()
	cover_corrupt.mode = BossCorruption.Mode.COVER
	cover_corrupt.animated = true
	cover_corrupt.visible = false
	cover_corrupt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover_art.add_child(cover_corrupt)

	preview_bars = PreviewBars.new()
	preview_bars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview_bars.visible = false
	cover_art.add_child(preview_bars)


	badge = Button.new()
	badge.text = "—"
	badge.focus_mode = Control.FOCUS_NONE
	badge.add_theme_font_size_override("font_size", 28)
	badge.tooltip_text = "点击查看该曲目在此难度下的历史最高纪录。"
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.offset_left = -98
	badge.offset_top = 14
	badge.offset_right = -14
	badge.offset_bottom = 98
	badge.pressed.connect(func() -> void: _show_record())
	cover_slot.add_child(badge)
	_style_badge(UIKit.DIM)
	_build_profile_chip(cover_slot)

	var right := UIKit.vbox(body, 4)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var list_holder := Control.new()
	list_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(list_holder)
	song_list = SongList.new()
	song_list.row_h = ROW_H
	song_list.row_inner = ROW_INNER
	song_list.clip_contents = true
	song_list.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	list_holder.add_child(song_list)
	song_list.picked.connect(func(i: int) -> void: _on_pick(i, true))

	# ---------- 底部：难度选择 + 开始键（贴屏幕下沿） ----------
	var bottom := UIKit.hbox(root_v, 12)
	bottom.size_flags_vertical = Control.SIZE_SHRINK_END
	diff_row = UIKit.hbox(bottom, 8)
	diff_row.custom_minimum_size = Vector2(COVER_W, 50)
	diff_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	btn_start = UIKit.primary_button(bottom, "▶ 开始", Vector2(96, 50), 17)
	btn_start.focus_mode = Control.FOCUS_NONE
	btn_start.tooltip_text = "也可按空格键或回车键开始。"
	btn_start.pressed.connect(_start)

	start_corrupt = BossCorruption.new()
	start_corrupt.mode = BossCorruption.Mode.BUTTON
	start_corrupt.density = 1.5
	start_corrupt.animated = false
	start_corrupt.visible = false
	start_corrupt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	btn_start.add_child(start_corrupt)

	var bot_sp := Control.new()
	bot_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(bot_sp)

	hint_line = UIKit.label(bottom, "", 12, UIKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	hint_line.custom_minimum_size = Vector2(430, 0)
	hint_line.visible = false

	import_dialog = FileDialog.new()
	import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	import_dialog.add_filter("*.karazip", "曲包")
	import_dialog.title = "导入曲包（可多选，导入后归入自定义曲目）"
	import_dialog.size = Vector2i(760, 520)
	import_dialog.files_selected.connect(_on_import_files_selected)
	add_child(import_dialog)

	export_dialog = FileDialog.new()
	export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	export_dialog.access = FileDialog.ACCESS_FILESYSTEM
	export_dialog.add_filter("*.karazip", "曲包")
	export_dialog.title = "导出非官方曲包（官方曲目不可导出）"
	export_dialog.size = Vector2i(760, 520)
	export_dialog.file_selected.connect(_on_export_selected)
	add_child(export_dialog)
	get_window().files_dropped.connect(_on_files_dropped)

	_build_record_popup()
	_setup_preview()
	_setup_morse_sigil()
	_build_preview_panel()
	_rebuild()
	song_list.grab_focus()
	set_process(true)

## ---------- 歌曲预览 ----------

func _setup_preview() -> void:
	Game.ensure_analyzer_bus("Preview")
	preview_player = AudioStreamPlayer.new()
	preview_player.name = "SongPreview"
	preview_player.bus = "Preview"
	preview_player.volume_db = preview_base_db
	preview_player.finished.connect(_on_preview_stream_finished)
	add_child(preview_player)
	preview_analyzer = Game.analyzer_instance("Preview")
	preview_levels.resize(48)
	preview_levels.fill(0.0)

func _setup_morse_sigil() -> void:
	morse_sigil = preload("res://scripts/morse_sigil.gd").new()
	morse_sigil.visible = false
	morse_sigil.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	morse_sigil.offset_left = -154
	morse_sigil.offset_right = -28
	morse_sigil.offset_top = -148
	morse_sigil.offset_bottom = -104
	morse_sigil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	morse_sigil.z_index = 58
	add_child(morse_sigil)

func _hide_morse() -> void:
	if morse_sigil == null:
		return
	morse_sigil.visible = false
	morse_sigil.set_paused(true)

func _sync_morse_for(song: Dictionary) -> void:
	if morse_sigil == null:
		return
	var code := Game.star_boss_letter(str(song.get("id", "")))
	if code.is_empty() or not Game.is_boss(song):
		_hide_morse()
		return
	# 谱面预览的白噪音可以无限播放，所以这里可以严格等满 3 分钟。
	morse_sigil.configure(code, float(song.get("bpm", 120.0)), 180.0)
	morse_sigil.visible = true
	morse_sigil.set_paused(false)

func _tick_morse(delta: float) -> void:
	if morse_sigil == null:
		return
	if not morse_sigil.visible:
		morse_sigil.set_paused(true)
		return
	morse_sigil.tick(delta)

func _preview_stream_for(song: Dictionary) -> AudioStream:
	var key := str(song.get("id", "")) + "|" + str(song.get("audio", ""))
	if _preview_stream_cache.has(key):
		return _preview_stream_cache[key]
	var st: AudioStream = null
	var entry := str(song.get("audio", ""))
	if entry == "":
		return null
	if str(song.get("source", "")) == "karazip":
		st = Karazip.load_audio(str(song.get("karazip", "")), entry)
	else:
		var path := str(song.get("dir", "")).path_join(entry)
		if FileAccess.file_exists(path):
			st = Karazip.audio_from_bytes(FileAccess.get_file_as_bytes(path), entry)
	if st != null:
		_preview_stream_cache[key] = st
	return st

func _start_white_noise() -> void:
	# 魔王曲未通关时用实时生成的滤波白噪音，没有固定长度，可以一直播下去
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.35
	preview_player.stream = gen
	preview_player.volume_db = -80.0
	preview_player.play()
	_noise_playback = preview_player.get_stream_playback()
	_noise_filter = 0.0
	_noise_rng.randomize()
	_noise_active = true
	_fill_noise_buffer()

func _fill_noise_buffer() -> void:
	if not _noise_active or _noise_playback == null:
		return
	var avail: int = _noise_playback.get_frames_available()
	if avail <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(avail)
	for i in avail:
		var white := _noise_rng.randf_range(-1.0, 1.0)
		_noise_filter = _noise_filter * 0.44 + white * 0.56
		var s := clampf(_noise_filter * 0.58, -1.0, 1.0)
		buf[i] = Vector2(s, s)
	_noise_playback.push_buffer(buf)

func _is_locked_song(song: Dictionary) -> bool:
	return Game.current_pack == Game.PACK_SINGLES and not Game.is_single_owned(str(song.get("id", "")))

func _start_preview(song: Dictionary) -> void:
	_stop_preview()
	if song.is_empty():
		return
	if _is_locked_song(song):
		# 未解锁的官方单曲不播试听，连频谱条也不动
		_hide_morse()
		preview_playing = false
		if preview_bars != null:
			preview_bars.active = false
			preview_bars.visible = false
			preview_bars.queue_redraw()
		return
	preview_song_id = str(song.get("id", ""))
	preview_tune = Game.preview_tuning(preview_song_id)
	preview_elapsed = 0.0
	preview_energy = 0.0
	for i in preview_levels.size():
		preview_levels[i] = 0.0

	var is_boss := Game.is_boss(song)
	var boss_noise := is_boss and not Game.boss_any_cleared(song)
	_sync_morse_for(song)
	if preview_bars != null:
		# 所有曲目都显示贴边频条：魔王曲未通关 / About death 红档用红色，其余沿用界面强调色
		preview_bars.active = true
		preview_bars.visible = true
		preview_bars.color = BOSS_RED if (Game.boss_ui_red(song) or Game.song_red_skin(song)) else UIKit.ACCENT
		preview_bars.queue_redraw()

	var st: AudioStream = null
	var start_at := 0.0
	if boss_noise:
		preview_base_db = -16.0
		preview_start_at = 0.0
		_start_white_noise()
		preview_playing = true
		_sync_preview_panel()
		return
	else:
		st = _preview_stream_for(song)
		preview_base_db = -9.0
		var song_len := maxf(0.1, float(song.get("duration", 0.0)))
		start_at = clampf(float(preview_tune.get("start", 10.0)), 0.0, maxf(0.0, song_len - 1.0))
	if st == null:
		preview_playing = false
		return
	preview_start_at = start_at
	preview_player.stream = st
	preview_player.volume_db = -80.0
	preview_player.play(start_at)
	preview_playing = true
	_sync_preview_panel()

func _stop_preview() -> void:
	_hide_morse()
	preview_playing = false
	preview_elapsed = 0.0
	preview_energy = 0.0
	_noise_active = false
	_noise_playback = null
	_noise_filter = 0.0
	if preview_player != null:
		preview_player.stop()
	if preview_bars != null:
		var keep_bars := not songs_in_pack.is_empty()
		preview_bars.active = keep_bars
		preview_bars.visible = keep_bars
		preview_bars.queue_redraw()
	for i in preview_levels.size():
		preview_levels[i] = 0.0

func _restart_preview() -> void:
	if songs_in_pack.is_empty():
		return
	_start_preview(songs_in_pack[sel])

## 预览循环：到试听时长（或音频提前结束）就回到起点，不自动停止
func _loop_preview() -> void:
	if preview_player == null or not preview_playing or _noise_active:
		return
	preview_elapsed = 0.0
	preview_player.volume_db = -80.0
	preview_player.play(preview_start_at)

func _on_preview_stream_finished() -> void:
	# 设定起点靠近歌曲结尾时，音频会先于试听时长播完，这里直接接回循环
	if not _noise_active:
		_loop_preview()

func _tick_preview(delta: float) -> void:
	if preview_player == null:
		return
	if not preview_playing:
		for i in preview_levels.size():
			preview_levels[i] = lerpf(float(preview_levels[i]), 0.0, 0.18)
		preview_energy = lerpf(preview_energy, 0.0, 0.16)
		if preview_bars != null:
			preview_bars.levels = preview_levels
			preview_bars.queue_redraw()
		return
	preview_elapsed += delta
	var length := maxf(1.0, float(preview_tune.get("length", 7.0)))
	if _noise_active:
		_fill_noise_buffer()
	else:
		if preview_elapsed >= length:
			_loop_preview()
			return
	var fade_on := bool(preview_tune.get("fade", true))
	var vol := 1.0
	if fade_on:
		var fin := maxf(0.05, float(preview_tune.get("fade_in", 0.8)))
		var fout := maxf(0.05, float(preview_tune.get("fade_out", 1.2)))
		if preview_elapsed < fin:
			vol = preview_elapsed / fin
		elif not _noise_active:
			if preview_elapsed > length - fout:
				vol = maxf(0.0, (length - preview_elapsed) / fout)
	preview_player.volume_db = preview_base_db + linear_to_db(maxf(0.0001, vol))

	if preview_analyzer == null:
		preview_analyzer = Game.analyzer_instance("Preview")
	var total := 0.0
	for i in preview_levels.size():
		var v := 0.0
		if preview_analyzer != null:
			var n := preview_levels.size()
			var lo := 35.0 * pow(14000.0 / 35.0, float(i) / float(n))
			var hi := 35.0 * pow(14000.0 / 35.0, float(i + 1) / float(n))
			var mag: Vector2 = preview_analyzer.get_magnitude_for_frequency_range(lo, hi)
			v = clampf(mag.length() * 55.0, 0.0, 1.0)
			# 低频给多一点重量，读起来更像“音乐在动”而不是随机噪点
			if i < n * 0.35:
				v = minf(1.0, v * 1.3)
		preview_levels[i] = lerpf(float(preview_levels[i]), v, 0.22)
		total += float(preview_levels[i])
	preview_energy = total / maxf(1.0, float(preview_levels.size()))
	if preview_bars != null:
		preview_bars.levels = preview_levels
		preview_bars.queue_redraw()

func _tick_cover(delta: float) -> void:
	if cover_art == null:
		return
	cover_art.pivot_offset = cover_art.size * 0.5
	var target := 1.0
	if preview_playing and ((cover_tex != null and cover_tex.visible and cover_tex.texture != null) or (cover_corrupt != null and cover_corrupt.visible)):
		target = 1.0 + minf(1.0, preview_energy * 3.5) * 0.028
	cover_scale = lerpf(cover_scale, target, 1.0 - exp(-delta * 9.0))
	cover_art.scale = Vector2(cover_scale, cover_scale)

func _process(delta: float) -> void:
	_tick_preview(delta)
	_tick_morse(delta)
	_tick_cover(delta)

func _exit_tree() -> void:
	_stop_preview()

## ---------- 开发者 F11 预览调试面板 ----------

func _build_preview_panel() -> void:
	if not Game.is_author():
		return
	preview_panel = PanelContainer.new()
	preview_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	preview_panel.offset_left = -438.0
	preview_panel.offset_top = -336.0
	preview_panel.offset_right = -22.0
	preview_panel.offset_bottom = -22.0
	preview_panel.z_index = 80
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.04, 0.045, 0.97)
	sb.border_color = Color(BOSS_RED, 0.72)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(14)
	preview_panel.add_theme_stylebox_override("panel", sb)
	add_child(preview_panel)
	var v := UIKit.vbox(preview_panel, 7)
	var head := UIKit.hbox(v, 8)
	UIKit.label(head, "PREVIEW TUNING", 11, BOSS_RED)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	UIKit.label(head, "F11", 11, UIKit.DIM)
	preview_panel_song = UIKit.label(v, "", 13, UIKit.TEXT)
	UIKit.label(v, "开发者版：调整本次试听的起点和淡入淡出，参数按曲目保存。", 11, UIKit.DIM)
	_add_preview_slider(v, "start", "起点", 0.0, 60.0, 0.1, "s")
	_add_preview_slider(v, "fade_in", "淡入", 0.0, 3.0, 0.1, "s")
	_add_preview_slider(v, "fade_out", "淡出", 0.0, 3.0, 0.1, "s")
	_add_preview_slider(v, "length", "时长", 2.0, 15.0, 0.5, "s")
	var fade_btn := CheckButton.new()
	fade_btn.text = Loc.t("menu.enable_fade_in_out")
	fade_btn.focus_mode = Control.FOCUS_NONE
	fade_btn.add_theme_font_size_override("font_size", 12)
	fade_btn.toggled.connect(func(on: bool) -> void:
		preview_tune["fade"] = on
		_commit_preview_tuning(false)
	)
	v.add_child(fade_btn)
	preview_panel_sliders["fade"] = fade_btn
	var foot := UIKit.hbox(v, 8)
	var replay := UIKit.button(foot, "重新试听", Vector2(142, 34), 12)
	replay.pressed.connect(func() -> void: _commit_preview_tuning(true))
	var close := UIKit.button(foot, "收起", Vector2(102, 34), 12)
	close.pressed.connect(func() -> void: preview_panel.visible = false)
	preview_panel.visible = false

func _add_preview_slider(parent: Node, key: String, title: String, lo: float, hi: float, step: float, unit: String) -> void:
	var row := UIKit.hbox(parent, 8)
	var name := UIKit.label(row, title, 11, UIKit.DIM)
	name.custom_minimum_size = Vector2(52, 0)
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(240, 22)
	UIKit.style_slider(slider)
	row.add_child(slider)
	var val := UIKit.label(row, "", 11, UIKit.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size = Vector2(52, 0)
	preview_panel_sliders[key] = slider
	preview_panel_labels[key] = val
	slider.value_changed.connect(func(x: float) -> void:
		preview_tune[key] = x
		_update_preview_label(key, x, unit)
	)
	slider.drag_ended.connect(func(_changed: bool) -> void: _commit_preview_tuning(true))

func _update_preview_label(key: String, value: float, unit: String = "s") -> void:
	if preview_panel_labels.has(key):
		(preview_panel_labels[key] as Label).text = ("%.1f%s" % [value, unit])

func _sync_preview_panel() -> void:
	if preview_panel == null:
		return
	var song := {}
	if not songs_in_pack.is_empty():
		song = songs_in_pack[sel]
	if preview_panel_song != null:
		preview_panel_song.text = Loc.t(str(song.get("title", ""))) + ("  ·  " + Loc.t("menu.white_noise_preview") if Game.is_boss(song) and not Game.boss_any_cleared(song) else "  ·  " + Loc.t("menu.track_preview"))
	for key in preview_panel_sliders.keys():
		if key == "fade":
			(preview_panel_sliders[key] as CheckButton).set_pressed_no_signal(bool(preview_tune.get("fade", true)))
		else:
			var slider: HSlider = preview_panel_sliders[key]
			var val := float(preview_tune.get(key, 0.0))
			slider.set_value_no_signal(val)
			_update_preview_label(key, val)

func _commit_preview_tuning(replay: bool) -> void:
	if preview_song_id == "":
		return
	preview_tune["fade"] = bool(preview_tune.get("fade", true))
	Game.set_preview_tuning(preview_song_id, preview_tune)
	if replay:
		_start_preview(songs_in_pack[sel])

func _toggle_preview_panel() -> void:
	if preview_panel == null:
		return
	preview_panel.visible = not preview_panel.visible
	if preview_panel.visible:
		_sync_preview_panel()

## ---------- 列表数据 ----------

func _rebuild() -> void:
	songs_in_pack = Game.songs_of_pack(Game.current_pack)
	var single_pack := Game.current_pack == Game.PACK_SINGLES
	var rows: Array = []
	for s in songs_in_pack:
		var song_id := str(s.get("id", ""))
		var is_builtin := _is_builtin(s)
		var is_boss := Game.is_boss(s)
		var is_trial := bool(s.get("trial", false)) and not is_boss
		var locked := single_pack and not Game.is_single_owned(song_id)
		var cleared := is_boss and Game.boss_any_cleared(s)
		var red_skin := Game.song_red_skin(s)
		var red := (is_boss and not cleared) or red_skin
		var meta := str(
			Loc.t(str(s.get("artist", Loc.t("menu.unknown")))), "  ·  BPM ", s.get("bpm", 120),
			"  ·  ", ChartLoader.difficulty_list(s).size(), " ", Loc.t("menu.diffs")
		)
		if is_boss:
			meta = "SYSTEM  ·  BPM " + str(int(round(float(s.get("bpm", 128.0))))) + "  ·  ??? " + Loc.t("menu.diffs")
		if locked:
			meta = Loc.t("menu.official_single_unlock_via_gacha")
		var tag_text := "已通关" if cleared else ("魔王曲" if is_boss else ("内置" if is_builtin else "自制"))
		if is_trial:
			tag_text = "试运营"
		if single_pack:
			tag_text = "未解锁" if locked else "已解锁"
		rows.append({
			"title": str(s.get("title", "未命名")),
			"meta": meta,
			"tag": tag_text,
			"row_accent": BOSS_RED if red else (Color(UIKit.GOLD, 0.55) if locked else UIKit.ACCENT),
			"tag_color": BOSS_RED if red else (UIKit.GOLD if locked else (UIKit.ACCENT if single_pack else (UIKit.ACCENT if is_trial else (UIKit.GOLD if tag_text == "自制" else UIKit.DIM)))),
			"title_color": BOSS_RED if (red and not locked) else (Color(UIKit.TEXT, 0.52) if locked else UIKit.TEXT),
			"redact": is_boss and not cleared,
			"locked": locked,
		})
	sel_diff = ""
	song_list.set_rows(rows)
	if songs_in_pack.is_empty():
		song_list.set_rows([{
			"title": "暂无曲目" if Game.current_pack == Game.PACK_CUSTOM else "卡池为空",
			"meta": "请使用右上角「新建曲目」或「导入」添加曲目。" if Game.current_pack == Game.PACK_CUSTOM else "请检查 singles 曲包。",
			"tag": "",
			"row_accent": Color(UIKit.DIM, 0.5),
			"tag_color": UIKit.DIM,
			"title_color": Color(UIKit.TEXT, 0.55),
			"redact": false,
		}])
	if not songs_in_pack.is_empty():
		var default_i := 0
		var matched := false
		# 优先回到上次停的那首，其次才是这个曲包的默认曲
		var want := str(Game.menu_pick.get(Game.current_pack, ""))
		if want != "":
			for i in songs_in_pack.size():
				if str(songs_in_pack[i].get("id", "")) == want:
					default_i = i
					matched = true
					break
		var def := Game.system_default_song(Game.current_pack)
		if not matched and not def.is_empty():
			for i in songs_in_pack.size():
				if str(songs_in_pack[i].get("id", "")) == str(def.get("id", "")):
					default_i = i
					break
		sel = default_i
		song_list.go(default_i, false)
		_on_pick(default_i, false)

	if songs_in_pack.is_empty():
		_stop_preview()
		cover_tex.texture = null
		cover_ph.visible = true
		if cover_corrupt != null:
			cover_corrupt.visible = false
		badge.text = "—"
		badge.disabled = true
		btn_start.disabled = true
		btn_start.visible = false
		diff_row.visible = false
		_clear_diff_row()
		_refresh_start_state()
		hint_line.text = "当前曲包暂无曲目，请使用右上角「新建曲目」或「导入」添加。" if Game.current_pack == Game.PACK_CUSTOM else "当前曲包暂无曲目。"
		_refresh_export_btn()
	else:
		btn_start.visible = true
		diff_row.visible = true
		_refresh_start_state()
		_refresh_hint()

func _is_builtin(song: Dictionary) -> bool:
	if Game.current_pack == Game.PACK_CUSTOM:
		return false
	var src := str(song.get("source", "dir"))
	if src == "dir":
		return true
	if src == "new":
		return false
	var zp := str(song.get("karazip", ""))
	if zp == "":
		return false
	if zp.begins_with("res://"):
		return true
	if zp.begins_with("user://"):
		return false
	return zp.begins_with(ProjectSettings.globalize_path("res://"))

func _on_pick(i: int, play_sound := true) -> void:
	if songs_in_pack.is_empty():
		_stop_preview()
		return
	if play_sound:
		Game.play_list_switch()
	sel = clampi(i, 0, songs_in_pack.size() - 1)
	var song: Dictionary = songs_in_pack[sel]
	Game.menu_pick[Game.current_pack] = str(song.get("id", ""))
	boss_gate_open = Game.is_boss(song) and Game.boss_gate_open(song)
	boss_cleared = Game.is_boss(song) and Game.boss_any_cleared(song)
	boss_red = Game.boss_ui_red(song) or Game.song_red_skin(song)
	_load_cover(song)
	_build_diff_row(song)
	_refresh_badge()
	_apply_boss_panel_style()
	_refresh_hint()
	if _is_locked_song(song):
		_stop_preview()
	else:
		_start_preview(song)
	_refresh_export_btn()

## ---------- 曲绘 ----------

func _load_cover(song: Dictionary) -> void:
	if _is_locked_song(song):
		# 未解锁：不露真实曲绘，只留一个「未解锁」占位
		cover_tex.texture = null
		cover_tex.visible = false
		cover_corrupt.visible = false
		cover_ph.visible = true
		_set_cover_lock_text(true)
		return
	_set_cover_lock_text(false)
	var is_boss := Game.is_boss(song)
	if is_boss:
		# 魔王曲不露出真实曲绘，直接铺红框方块场
		cover_tex.texture = null
		cover_tex.visible = false
		cover_ph.visible = false
		cover_corrupt.visible = true
		cover_corrupt.configure(abs(hash(str(song.get("id", "")))), BossCorruption.Mode.COVER, 1.0)
		return
	cover_tex.visible = true
	cover_corrupt.visible = false
	var tex: Texture2D = null
	var cover := str(song.get("cover", ""))
	if cover != "":
		if str(song.get("source", "")) == "karazip":
			tex = _cover_from_zip(str(song.get("karazip", "")), cover)
		else:
			var path := str(song.get("dir", "")).path_join(cover)
			if FileAccess.file_exists(path):
				var img := Image.load_from_file(path)
				if img != null:
					tex = ImageTexture.create_from_image(img)
	cover_tex.texture = tex
	cover_ph.visible = tex == null

func _set_cover_lock_text(locked: bool) -> void:
	if cover_ph == null or cover_ph.get_child_count() < 2:
		return
	var title := cover_ph.get_child(0) as Label
	var sub := cover_ph.get_child(1) as Label
	if title != null:
		title.text = Loc.t("common.locked") if locked else Loc.t("menu.jacket")
		title.add_theme_color_override("font_color", UIKit.GOLD if locked else UIKit.DIM)
	if sub != null:
		sub.text = Loc.t("menu.jacket_unlocked_via_gacha") if locked else Loc.t("menu.no_jacket_for_this_track_yet_showing_a_p")

func _apply_boss_panel_style() -> void:
	if cover_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#150A0C", 0.92) if boss_red else Color(UIKit.PANEL, 0.9)
	sb.border_color = Color(BOSS_RED, 0.86) if boss_red else Color(UIKit.LINE, 0.85)
	sb.set_border_width_all(1 if not boss_red else 2)
	sb.set_content_margin_all(0)
	cover_panel.add_theme_stylebox_override("panel", sb)

func _cover_from_zip(zip_path: String, entry: String) -> Texture2D:
	var rd := ZIPReader.new()
	if rd.open(zip_path) != OK:
		return null
	if not rd.file_exists(entry):
		rd.close()
		return null
	var bytes := rd.read_file(entry)
	rd.close()
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	match entry.get_extension().to_lower():
		"png":
			err = img.load_png_from_buffer(bytes)
		"jpg", "jpeg":
			err = img.load_jpg_from_buffer(bytes)
		"webp":
			err = img.load_webp_from_buffer(bytes)
	if err != OK:
		return null
	return ImageTexture.create_from_image(img)

## ---------- 难度 ----------

func _clear_diff_row() -> void:
	for c in diff_row.get_children():
		diff_row.remove_child(c)
		c.queue_free()
	sel_diff = ""

func _build_diff_row(song: Dictionary) -> void:
	var keep := sel_diff
	_clear_diff_row()
	var diffs: Dictionary = song.get("difficulties", {})
	var available: Array = []
	for diff in ChartLoader.difficulty_list(song):
		if diffs.has(diff):
			available.append(str(diff))
	var first_unlocked := ""
	for diff in available:
		var d = diffs[diff]
		var tag := str(DIFF_NAMES.get(diff, diff.to_upper()))
		var level := ""
		if d is Dictionary and d.has("level"):
			level = " Lv." + str(int(float(d["level"])))
		var unlocked := true
		if Game.is_boss(song):
			unlocked = Game.boss_diff_unlocked(song, diff)
			if unlocked and first_unlocked == "":
				first_unlocked = diff
		var b := UIKit.button(diff_row, (tag + level) if unlocked else "", Vector2(0, 50), 15)
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("diff", diff)
		b.set_meta("locked", not unlocked)
		if unlocked:
			b.pressed.connect(func() -> void: _select_diff(diff))
		else:
			b.disabled = true
			_add_corrupt_to(b, str(song.get("id", "")) + "_" + diff, 1.25)
	if keep != "" and available.has(keep) and (not Game.is_boss(song) or Game.boss_diff_unlocked(song, keep)):
		sel_diff = keep
	elif first_unlocked != "":
		sel_diff = first_unlocked
	elif not Game.is_boss(song) and not available.is_empty():
		sel_diff = str(available[0])
	else:
		sel_diff = ""
	_refresh_diff_state()

func _add_corrupt_to(b: Button, seed_text: String, density: float) -> BossCorruption:
	var ov := BossCorruption.new()
	ov.name = "Corrupt"
	ov.mode = BossCorruption.Mode.BUTTON
	ov.density = density
	ov.animated = false
	ov.seed_value = abs(hash(seed_text))
	b.add_child(ov)
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return ov

func _select_diff(diff: String) -> void:
	if songs_in_pack.is_empty():
		return
	var song: Dictionary = songs_in_pack[sel]
	if Game.is_boss(song) and not Game.boss_diff_unlocked(song, diff):
		return
	sel_diff = diff
	_refresh_diff_state()

func _refresh_diff_state() -> void:
	var song: Dictionary = songs_in_pack[sel] if not songs_in_pack.is_empty() else {}
	var red_skin := boss_red or Game.song_red_skin(song)
	for c in diff_row.get_children():
		var b := c as Button
		if b == null:
			continue
		var locked := bool(b.get_meta("locked", false))
		_style_diff_button(b, str(b.get_meta("diff", "")) == sel_diff and not locked, locked, red_skin)
		var ov := b.get_node_or_null("Corrupt") as BossCorruption
		if ov != null:
			ov.visible = locked
	_refresh_badge()
	_refresh_start_state()
	_refresh_hint()

func _style_diff_button(b: Button, active: bool, locked: bool, red_skin: bool) -> void:
	if locked:
		var sb := UIKit._sb(UIKit.PANEL, Color(BOSS_RED, 0.55), 0)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("disabled", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_color_override("font_disabled_color", Color(0, 0, 0, 0))
		return
	if red_skin:
		var normal := UIKit._sb(UIKit.PANEL, Color(BOSS_RED, 0.55 if not active else 0.92), 0)
		var hover := UIKit._sb(Color(BOSS_RED, 0.10), BOSS_RED, 0)
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("disabled", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", UIKit._sb(Color(BOSS_RED, 0.22), BOSS_RED, 0))
		var col := Color(BOSS_RED, 0.96) if active else Color(BOSS_RED, 0.62)
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_hover_color", BOSS_RED)
		b.add_theme_color_override("font_pressed_color", UIKit.TEXT)
		return
	UIKit._skin_button(b, false)
	UIKit.set_button_active(b, active)

func _refresh_start_state() -> void:
	if start_corrupt == null or btn_start == null:
		return
	if songs_in_pack.is_empty():
		btn_start.disabled = true
		btn_start.visible = false
		btn_start.text = ""
		start_corrupt.visible = false
		return
	btn_start.visible = true
	var song: Dictionary = songs_in_pack[sel]
	if _is_locked_song(song):
		start_corrupt.visible = false
		btn_start.disabled = false
		btn_start.text = "抽卡解锁"
		_style_start_single_locked()
		return
	btn_start.custom_minimum_size = Vector2(96, 50)
	var boss := Game.is_boss(song)
	if boss:
		var gate := Game.boss_gate_open(song)
		var diff_ok := sel_diff != "" and Game.boss_diff_unlocked(song, sel_diff)
		if not gate or not diff_ok:
			btn_start.disabled = true
			btn_start.text = ""
			start_corrupt.visible = true
			start_corrupt.density = 1.6
			start_corrupt.configure(abs(hash(str(song.get("id", "")) + "_start")), BossCorruption.Mode.BUTTON, 1.6)
			_style_start_locked()
			return
		start_corrupt.visible = false
		btn_start.disabled = false
		btn_start.text = Loc.t("menu.start")
		if boss_red:
			_style_start_red()
		else:
			UIKit._skin_button(btn_start, true)
		return
	start_corrupt.visible = false
	btn_start.disabled = false
	btn_start.text = Loc.t("menu.start")
	if boss_red or Game.song_red_skin(song):
		_style_start_red()
	else:
		UIKit._skin_button(btn_start, true)

func _refresh_hint() -> void:
	if hint_line == null:
		return
	if songs_in_pack.is_empty():
		return
	var song: Dictionary = songs_in_pack[sel]
	if _is_locked_song(song):
		hint_line.text = Loc.t("menu.this_official_single_is_locked_use_gacha")
		return
	if not Game.is_boss(song):
		hint_line.text = Loc.t("menu.pick_a_difficulty_at_the_bottom_press_sp")
		return
	if not Game.boss_gate_open(song):
		hint_line.text = Loc.t("menu.locked_clear_this_chapter_s_gate_track_a")
	elif boss_cleared:
		hint_line.text = Loc.t("menu.cleared_all_difficulties_are_unlocked_an")
	elif sel_diff != "" and Game.boss_diff_unlocked(song, sel_diff):
		hint_line.text = Loc.t("menu.low_mid_unlocked_clear_mid_to_unlock_hig")
	else:
		hint_line.text = Loc.t("menu.high_special_are_still_locked_raise_the_")

func _style_start_locked() -> void:
	var sb := UIKit._sb(UIKit.PANEL, Color(BOSS_RED, 0.55), 0)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		btn_start.add_theme_stylebox_override(state, sb)
	btn_start.add_theme_color_override("font_color", Color(0, 0, 0, 0))
	btn_start.add_theme_color_override("font_hover_color", Color(0, 0, 0, 0))
	btn_start.add_theme_color_override("font_pressed_color", Color(0, 0, 0, 0))
	btn_start.add_theme_color_override("font_disabled_color", Color(0, 0, 0, 0))

func _style_start_single_locked() -> void:
	btn_start.custom_minimum_size = Vector2(124, 50)
	var normal := UIKit._sb(Color(UIKit.GOLD, 0.10), Color(UIKit.GOLD, 0.72), 0)
	var hover := UIKit._sb(Color(UIKit.GOLD, 0.20), UIKit.GOLD, 0)
	var pressed := UIKit._sb(Color(UIKit.GOLD, 0.30), UIKit.GOLD, 0)
	btn_start.add_theme_stylebox_override("normal", normal)
	btn_start.add_theme_stylebox_override("hover", hover)
	btn_start.add_theme_stylebox_override("pressed", pressed)
	btn_start.add_theme_stylebox_override("focus", normal)
	btn_start.add_theme_stylebox_override("disabled", normal)
	btn_start.add_theme_color_override("font_color", UIKit.GOLD)
	btn_start.add_theme_color_override("font_hover_color", UIKit.TEXT)
	btn_start.add_theme_color_override("font_pressed_color", UIKit.TEXT)
	btn_start.add_theme_color_override("font_disabled_color", Color(UIKit.GOLD, 0.5))

func _style_start_red() -> void:
	var normal := UIKit._sb(Color(BOSS_RED, 0.14), BOSS_RED, 0)
	var hover := UIKit._sb(Color(BOSS_RED, 0.26), BOSS_RED, 0)
	var pressed := UIKit._sb(Color(BOSS_RED, 0.42), BOSS_RED, 0)
	btn_start.add_theme_stylebox_override("normal", normal)
	btn_start.add_theme_stylebox_override("hover", hover)
	btn_start.add_theme_stylebox_override("pressed", pressed)
	btn_start.add_theme_stylebox_override("focus", normal)
	btn_start.add_theme_stylebox_override("disabled", normal)
	btn_start.add_theme_color_override("font_color", BOSS_RED)
	btn_start.add_theme_color_override("font_hover_color", UIKit.TEXT)
	btn_start.add_theme_color_override("font_pressed_color", UIKit.TEXT)
	btn_start.add_theme_color_override("font_disabled_color", Color(BOSS_RED, 0.5))

func _best_label(best: Dictionary) -> String:
	if bool(best.get("ap", false)):
		return "AP"
	if bool(best.get("fc", false)):
		return "FC"
	var g := str(best.get("grade", "")).to_upper()
	return g

func _refresh_badge() -> void:
	if songs_in_pack.is_empty():
		badge.text = "—"
		badge.disabled = true
		badge.visible = false
		return
	var current: Dictionary = songs_in_pack[sel]
	if _is_locked_song(current):
		badge.visible = false
		badge.disabled = true
		return
	if Game.is_boss(current) and not Game.boss_gate_open(current):
		badge.visible = false
		badge.disabled = true
		return
	badge.visible = true
	if sel_diff == "":
		badge.text = "—"
		badge.disabled = true
		badge.add_theme_color_override("font_color", UIKit.DIM)
		return
	var song: Dictionary = songs_in_pack[sel]
	var best: Dictionary = Game.best_score(str(song.get("id", "")), sel_diff)
	badge.disabled = false
	if best.is_empty():
		badge.text = "—"
		badge.add_theme_color_override("font_color", UIKit.DIM)
		_style_badge(UIKit.DIM)
		badge.tooltip_text = "本曲暂无纪录，完成一局后将在此显示。"
		return
	var label := _best_label(best)
	badge.text = label if label != "" else "?"
	var badge_color: Color = UIKit.GOLD if bool(best.get("ap", false)) else Judge.grade_color(str(best.get("grade", "F")))
	badge.add_theme_color_override("font_color", badge_color)
	_style_badge(badge_color)
	badge.tooltip_text = str(
		"历史最高：", label, " · ", int(float(best.get("score", 0))), "（点击查看详情）"
	)

func _build_profile_chip(parent: Control) -> void:
	profile_chip = Button.new()
	profile_chip.text = ""
	profile_chip.focus_mode = Control.FOCUS_NONE
	profile_chip.tooltip_text = "账号 · 点击修改名称与头像"
	profile_chip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	profile_chip.offset_left = 14
	profile_chip.offset_top = 14
	profile_chip.offset_right = 274
	profile_chip.offset_bottom = 72
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.025, 0.035, 0.04, 0.88)
	normal.border_color = Color(UIKit.LINE, 0.95)
	normal.set_border_width_all(1)
	normal.set_content_margin_all(0)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.04, 0.075, 0.07, 0.96)
	hover.border_color = Color(UIKit.ACCENT, 0.9)
	var pressed := normal.duplicate()
	pressed.bg_color = Color(UIKit.ACCENT, 0.12)
	pressed.border_color = UIKit.ACCENT
	profile_chip.add_theme_stylebox_override("normal", normal)
	profile_chip.add_theme_stylebox_override("hover", hover)
	profile_chip.add_theme_stylebox_override("pressed", pressed)
	profile_chip.add_theme_stylebox_override("focus", hover)
	profile_chip.pressed.connect(func() -> void: _open_sub("res://scenes/account.tscn"))
	parent.add_child(profile_chip)

	var row := UIKit.hbox(profile_chip, 9)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_top = 8
	row.offset_right = -10
	row.offset_bottom = -8
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var avatar_box := PanelContainer.new()
	avatar_box.custom_minimum_size = Vector2(38, 38)
	var avatar_sb := StyleBoxFlat.new()
	avatar_sb.bg_color = Color(0.02, 0.03, 0.035)
	avatar_sb.border_color = Color(UIKit.LINE, 0.9)
	avatar_sb.set_border_width_all(1)
	avatar_sb.set_content_margin_all(0)
	avatar_box.add_theme_stylebox_override("panel", avatar_sb)
	avatar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(avatar_box)
	profile_avatar = TextureRect.new()
	profile_avatar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	profile_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	profile_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	profile_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar_box.add_child(profile_avatar)
	profile_initial = UIKit.label(avatar_box, "旅", 17, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	profile_initial.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	profile_initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	profile_initial.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var info := UIKit.vbox(row, 1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	profile_name = UIKit.label(info, "", 14, UIKit.TEXT)
	profile_name.clip_text = true
	profile_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	profile_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	profile_id = UIKit.label(info, "", 10, UIKit.DIM)
	profile_id.clip_text = true
	profile_id.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	profile_id.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var arrow := UIKit.label(row, "›", 18, Color(UIKit.ACCENT, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh_profile_chip()

func _refresh_profile_chip() -> void:
	if profile_name == null:
		return
	profile_name.text = Game.account_name()
	profile_id.text = "ID · " + Game.account_id()
	var tex: Texture2D = Game.account_avatar_texture()
	if tex != null:
		profile_avatar.texture = tex
		profile_avatar.visible = true
		profile_initial.visible = false
	else:
		profile_avatar.visible = false
		profile_initial.visible = true
		profile_initial.text = Game.account_name().left(1)

func _style_badge(c: Color) -> void:
	var base := StyleBoxFlat.new()
	base.bg_color = Color(0, 0, 0, 0.62)
	base.border_color = Color(c, 0.95)
	base.set_border_width_all(1)
	base.set_content_margin_all(0)
	var hover: StyleBoxFlat = base.duplicate()
	hover.bg_color = Color(0, 0, 0, 0.4)
	badge.add_theme_stylebox_override("normal", base)
	badge.add_theme_stylebox_override("hover", hover)
	badge.add_theme_stylebox_override("pressed", hover)
	badge.add_theme_stylebox_override("disabled", base)

func _start() -> void:
	if _starting or songs_in_pack.is_empty():
		return
	var song: Dictionary = songs_in_pack[sel]
	if _is_locked_song(song):
		_open_gacha()
		return
	if sel_diff == "":
		return
	_stop_preview()
	if Game.is_boss(song) and (not Game.boss_gate_open(song) or not Game.boss_diff_unlocked(song, sel_diff)):
		hint_line.text = Loc.t("menu.locked_clear_this_chapter_s_gate_track_f")
		return
	# 首次进入魔王：先演假魔王开场。已经看过 / 假谱缺失就照旧直接进真魔王。
	if Game.is_boss(song) and not Game.boss_intro_seen(song):
		var fake := Game.fake_boss_song(song, sel_diff)
		if not fake.is_empty():
			_start_boss_intro(song, fake)
			return
	_starting = true
	Game.last_play = {"song": song, "diff": sel_diff}
	Game.goto_scene("res://scenes/play.tscn")

## 开始键被红块重新占领 → 曲绘方块爆发铺满 → 黑场切进假魔王。
func _start_boss_intro(song: Dictionary, fake: Dictionary) -> void:
	_starting = true
	btn_start.disabled = true
	start_corrupt.visible = true
	start_corrupt.density = 2.4
	start_corrupt.configure(abs(hash(str(song.get("id", "")) + "_intro_start")), BossCorruption.Mode.BUTTON, 2.4)
	start_corrupt.fill_screen(26, 0.24, 0.86)
	if cover_corrupt != null:
		cover_corrupt.density = 1.3
		cover_corrupt.configure(abs(hash(str(song.get("id", "")) + "_intro_cover")), BossCorruption.Mode.COVER, 1.3)

	# 先让玩家看到「开始键被红块盖住」约 0.22 秒，再把整屏红块推上来。
	var tw := create_tween()
	tw.tween_interval(0.22)
	tw.tween_callback(func() -> void: _spawn_boss_intro_layer(song))
	tw.tween_interval(0.16)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_boss_intro_corrupt):
			_boss_intro_corrupt.fill_screen(58, 0.18, 0.62)
	)
	tw.tween_interval(0.18)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_boss_intro_corrupt):
			_boss_intro_corrupt.fill_screen(92, 0.22, 0.86)
	)
	tw.tween_interval(0.22)
	tw.tween_callback(func() -> void: _enter_fake_boss(song, fake))

func _spawn_boss_intro_layer(song: Dictionary) -> void:
	_boss_intro_layer = Control.new()
	_boss_intro_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss_intro_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_boss_intro_layer.z_index = 100
	add_child(_boss_intro_layer)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_intro_layer.add_child(bg)

	_boss_intro_corrupt = BossCorruption.new()
	_boss_intro_corrupt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss_intro_corrupt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_intro_corrupt.animated = true
	_boss_intro_corrupt.configure(abs(hash(str(song.get("id", "")) + "_intro_screen")), BossCorruption.Mode.COVER, 2.6)
	_boss_intro_corrupt.fill_screen(34, 0.10, 0.38)
	_boss_intro_layer.add_child(_boss_intro_corrupt)

func _enter_fake_boss(song: Dictionary, fake: Dictionary) -> void:
	Game.last_play = {
		"song": fake,
		"diff": sel_diff,
		"fake_boss": true,
		"next_song": song.duplicate(true),
		"next_diff": sel_diff,
	}
	Game.goto_scene("res://scenes/play.tscn")

## ---------- 历史最高纪录 ----------

func _build_record_popup() -> void:
	record_pop = Control.new()
	record_pop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	record_pop.visible = false
	record_pop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(record_pop)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			record_pop.visible = false
	)
	record_pop.add_child(dim)

	var wrap := CenterContainer.new()
	wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	record_pop.add_child(wrap)

	var panel := UIKit.panel(wrap, UIKit.PANEL_HI)
	panel.custom_minimum_size = Vector2(540, 0)
	record_box = UIKit.vbox(panel, 10)

func _show_record() -> void:
	if songs_in_pack.is_empty() or sel_diff == "":
		return
	for c in record_box.get_children():
		record_box.remove_child(c)
		c.queue_free()
	var song: Dictionary = songs_in_pack[sel]
	var best: Dictionary = Game.best_score(str(song.get("id", "")), sel_diff)

	UIKit.label(record_box, "历史最高纪录", 21, UIKit.ACCENT)
	UIKit.label(record_box, str(song.get("title", "")) + "  ·  " + str(DIFF_NAMES.get(sel_diff, sel_diff.to_upper())), 14, UIKit.DIM)
	UIKit.hairline(record_box, UIKit.LINE)

	if best.is_empty():
		UIKit.label(record_box, "暂无纪录。完成一局后，此处将显示最高分。", 15, UIKit.DIM)
	else:
		var row1 := UIKit.hbox(record_box, 20)
		var grade_color: Color = UIKit.GOLD if bool(best.get("ap", false)) else Judge.grade_color(str(best.get("grade", "F")))
		UIKit.label(row1, _best_label(best), 38, grade_color)
		UIKit.label(row1, str(int(float(best.get("score", 0)))), 28, UIKit.TEXT)
		var counts: Dictionary = best.get("counts", {})
		_record_line("准确率", "%.2f%%" % (float(best.get("acc", 0.0)) * 100.0))
		_record_line("最大连击", "%d / %d" % [int(float(best.get("combo", 0))), int(float(best.get("total", 0)))])
		_record_line("P / G / M", "%d / %d / %d" % [
			int(counts.get("perfect", 0)), int(counts.get("good", 0)), int(counts.get("miss", 0))
		])
		var note: Array = []
		if bool(best.get("ap", false)):
			note.append("ALL PERFECT")
		elif bool(best.get("fc", false)):
			note.append("FULL COMBO")
		if not note.is_empty():
			_record_line("成就", " · ".join(note))

	UIKit.hairline(record_box, UIKit.LINE)
	var foot := UIKit.hbox(record_box, 0)
	var foot_sp := Control.new()
	foot_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(foot_sp)
	var close := UIKit.icon_button(foot, "x", "关闭", 40.0, 25.0)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func() -> void:
		record_pop.visible = false
		record_pop.modulate = Color.WHITE
	)
	record_pop.visible = true
	Game.page_in(record_pop, 0.18)

func _record_line(key: String, value: String) -> void:
	var h := UIKit.hbox(record_box, 16)
	var k := UIKit.label(h, key, 14, UIKit.DIM)
	k.custom_minimum_size = Vector2(210, 0)
	var v := UIKit.label(h, value, 16, UIKit.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL

## ---------- 输入 ----------

## 回章节地图：带着离开时的位置回去，而不是每次重新居中第一章
func _back_to_map() -> void:
	Game.boot_restore = true
	Game.back_scene = ""
	Game.goto_scene("res://scenes/boot.tscn")

## 从选曲页去子界面：记下来源，子界面的「返回」按原路回选曲页
func _open_sub(path: String) -> void:
	Game.back_scene = "res://scenes/menu.tscn"
	Game.goto_scene(path)

## 官方单曲 → 抽卡大厅；抽卡演出结束回大厅
func _open_gacha() -> void:
	Game.current_pack = Game.PACK_SINGLES
	Game.back_scene = "res://scenes/menu.tscn"
	Game.gacha_return_scene = "res://scenes/gacha.tscn"
	Game.goto_scene("res://scenes/gacha.tscn")

## 官方单曲 / 自定义曲目互切：同一套选曲界面，只换曲包
func _switch_pack(pack: String) -> void:
	if Game.current_pack == pack:
		return
	Game.current_pack = pack
	Game.menu_pick[pack] = Game.menu_pick.get(pack, "")
	Game.reload_scene_fx()

func _unhandled_input(event: InputEvent) -> void:
	if record_pop.visible:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		match k.keycode:
			KEY_F11:
				_toggle_preview_panel()
				accept_event()
			KEY_UP:
				song_list.step(-1)
				accept_event()
			KEY_DOWN:
				song_list.step(1)
				accept_event()
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				_start()
				accept_event()
			KEY_ESCAPE:
				if preview_panel.visible:
					preview_panel.visible = false
				else:
					_back_to_map()
				accept_event()

## ---------- 导入 / 导出 ----------

func _default_file_dir() -> String:
	var d := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if d == "":
		d = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if d == "":
		d = ProjectSettings.globalize_path("user://")
	return d

func _open_import() -> void:
	_stop_preview()
	var d := _default_file_dir()
	if d != "":
		import_dialog.current_dir = d
	import_dialog.popup_centered()

func _on_import_files_selected(paths: PackedStringArray) -> void:
	_import_paths(Array(paths))

func _on_files_dropped(files: PackedStringArray) -> void:
	var zips: Array = []
	for f in files:
		if Karazip.is_karazip(str(f)):
			zips.append(str(f))
	if zips.is_empty():
		return
	_import_paths(zips)

func _import_paths(paths: Array) -> void:
	if paths.is_empty():
		return
	var res := Game.import_karazips(paths)
	var imported: Array = res.get("imported", [])
	if imported.is_empty():
		var errs: Array = res.get("errors", [])
		_show_toast("导入失败：" + (str(errs[0]) if not errs.is_empty() else "没有可导入的曲包。"), UIKit.DANGER)
		return
	Game.current_pack = Game.PACK_CUSTOM
	_rebuild()
	var msg := "已导入 %d 个曲包，已归入自定义曲目。" % imported.size()
	if int(res.get("renamed", 0)) > 0:
		msg += " 重名文件已自动加序号。"
	_show_toast(msg, UIKit.ACCENT)

## 只有自定义曲包能导出；官方曲目连按钮都不会出现。
func _selected_custom_song() -> Dictionary:
	if Game.current_pack != Game.PACK_CUSTOM:
		return {}
	if songs_in_pack.is_empty() or sel < 0 or sel >= songs_in_pack.size():
		return {}
	return songs_in_pack[sel]

func _refresh_export_btn() -> void:
	if btn_export == null or not is_instance_valid(btn_export):
		return
	btn_export.disabled = _selected_custom_song().is_empty()
	btn_export.tooltip_text = "仅导出自定义 / 导入曲目；官方曲目不可导出。"

func _open_export() -> void:
	_stop_preview()
	export_song = _selected_custom_song()
	var guard := Game.custom_export_guard(export_song)
	if not bool(guard["ok"]):
		_show_toast(str(guard["error"]), UIKit.DANGER)
		return
	var d := _default_file_dir()
	if d != "":
		export_dialog.current_dir = d
	export_dialog.current_file = str(guard["path"]).get_file()
	export_dialog.popup_centered()

func _on_export_selected(path: String) -> void:
	var res := Game.export_custom_karazip(export_song, path)
	if bool(res["ok"]):
		_show_toast("已导出：" + str(res["path"]).get_file() + "，可直接发送给其他玩家。", UIKit.ACCENT)
	else:
		_show_toast("导出失败：" + str(res["error"]), UIKit.DANGER)
	export_song = {}


func _unlock_all_collectibles(btn: Button) -> void:
	var added := Collect.unlock_all()
	var total := Collect.total()
	var got := Collect.owned_count()
	_show_toast("已收齐收集品：%d / %d（本次新增 %d）" % [got, total, added])
	btn.text = "%d / %d" % [got, total]
	await get_tree().create_timer(2.4).timeout
	if is_instance_valid(btn):
		btn.text = "全收集"
	if is_instance_valid(toast):
		toast.visible = false

func _show_toast(text: String, color := UIKit.ACCENT) -> void:
	toast.text = text
	toast.add_theme_color_override("font_color", color)
	toast.visible = true
