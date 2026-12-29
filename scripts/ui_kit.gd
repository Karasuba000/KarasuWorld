class_name UIKit
extends RefCounted

## 统一视觉：蓝墨黑和纸底 + 墨蓝单一强调色（直角、1px 细线、纸白字）
## 取自「乌羽」本身：乌鸦墨羽、和纸纤维、蓝染墨——不用薄荷青霓虹、不做紫蓝渐变
## 魔王关 / About death 红档曲目在各自的选歌与游玩界面里单独切红，不做全局换肤

const BG_DEFAULT := Color("#000000")
static var BG := Color("#000000")
const PANEL := Color("#11151B")
const PANEL_HI := Color("#181D25")
const LINE := Color("#2A3340")
const ACCENT := Color("#4C8FDB")
const ACCENT_DIM := Color("#1E4673")
const TEXT := Color("#E9EDF2")
const DIM := Color("#8590A0")
const GOLD := Color("#D9A441")
const DANGER := Color("#E5484D")

## 四轨：月白 / 青磁 / 靛蓝 / 朱砂 —— 把黄色留给长条（黄键），避免和轨道色撞
const LANE_COLORS := [Color("#E9EDF2"), Color("#6FAE9F"), Color("#6E93C9"), Color("#D9583F")]
## 黄键（长条）专用色：山吹
const HOLD := Color("#E3B04B")
const HOLD_TAIL := Color("#FFFFFF")

const PAPER_TEX := "res://assets/tex/paper.jpg"

## 图标：Lucide（ISC 许可），assets/ui/icons 下是 24×24 描边 SVG，导入已放大 3 倍。
const ICON_DIR := "res://assets/ui/icons/"
static var _icon_cache: Dictionary = {}

static func icon(name: String) -> Texture2D:
	if _icon_cache.has(name):
		return _icon_cache[name]
	var path := ICON_DIR + name + ".svg"
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path)
	_icon_cache[name] = tex
	return tex

## 方形图标按钮：只有图标，文字进 tooltip（桌面对齐、手机长按可见）
## 图标用 TextureRect 叠在按钮上，而不是 Button.icon —— icon 的尺寸受主题常量影响，
## 一旦常量没生效就会把 72px 的图标按原尺寸塞进按钮里，只露出左上角一块。
static func icon_button(parent: Node, icon_name: String, tip := "", size := 44.0, px := 25.0, primary := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(size, size)
	b.tooltip_text = _loc(tip)
	b.add_theme_font_size_override("font_size", 14)
	var t := icon(icon_name)
	if t != null:
		_mount_icon(b, t, px, primary)
	else:
		# 没图标就用文字兜底，绝不出现空白按钮
		b.text = _loc(tip)
	_skin_button(b, primary)
	parent.add_child(b)
	return b


static func _mount_icon(b: Button, t: Texture2D, px: float, primary: bool) -> void:
	var tr := TextureRect.new()
	tr.name = "IconGlyph"
	tr.texture = t
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.anchor_left = 0.5
	tr.anchor_top = 0.5
	tr.anchor_right = 0.5
	tr.anchor_bottom = 0.5
	tr.offset_left = -px * 0.5
	tr.offset_top = -px * 0.5
	tr.offset_right = px * 0.5
	tr.offset_bottom = px * 0.5
	tr.self_modulate = BG if primary else TEXT
	b.add_child(tr)


## 换掉已挂上的图标（如静音/取消静音），不重建按钮
static func set_icon(b: Button, icon_name: String, px := 25.0) -> void:
	if b == null:
		return
	var old := b.get_node_or_null("IconGlyph")
	if old != null:
		old.queue_free()
	var t := icon(icon_name)
	if t == null:
		return
	_mount_icon(b, t, px, false)


## 把已有按钮改成图标：原文字转成 tooltip，避免功能变成"看不懂的图标"
static func to_icon(b: Button, icon_name: String, px := 25.0) -> Button:
	var t := icon(icon_name)
	if t == null or b == null:
		return b
	var keep := b.text
	if String(b.tooltip_text).strip_edges().is_empty():
		b.tooltip_text = keep
	b.text = ""
	_mount_icon(b, t, px, false)
	return b
static var _paper_tex: Texture2D = null

## class_name 脚本会在 autoload 注册前被全局类扫描编译，
## 这里不能在编译期直接写 Loc，改为运行时从 /root 取。
static func _loc(text: String) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return text
	var loc: Node = tree.root.get_node_or_null("Loc")
	if loc == null:
		return text
	return str(loc.call("t", text))

static func label(parent: Node, text: String, size := 18, color := TEXT, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = _loc(text)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	parent.add_child(l)
	return l

## 小号等宽感标签（用于编号、状态行）
static func tag(parent: Node, text: String, size := 11, color := DIM) -> Label:
	var l := label(parent, _loc(text).to_upper(), size, color)
	return l

## 用游戏内的「乱码」方块把一段文字整块盖死：黑底 + 红框方块，和第 5 关锁定曲目一致
static func redact_label(lbl: Label, key: String, density := 0.95) -> BossCorruption:
	var corr := BossCorruption.new()
	corr.mode = BossCorruption.Mode.ROW
	corr.animated = false
	corr.configure(abs(hash(key)), BossCorruption.Mode.ROW, density)
	corr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	corr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_child(corr)
	return corr

static func button(parent: Node, text: String, size := Vector2(260, 48), font_size := 18) -> Button:
	var b := Button.new()
	b.text = _loc(text)
	b.custom_minimum_size = size
	b.add_theme_font_size_override("font_size", font_size)
	_skin_button(b, false)
	parent.add_child(b)
	return b

## 主操作按钮：强调色填充、黑字
static func primary_button(parent: Node, text: String, size := Vector2(260, 52), font_size := 18) -> Button:
	var b := Button.new()
	b.text = _loc(text)
	b.custom_minimum_size = size
	b.add_theme_font_size_override("font_size", font_size)
	_skin_button(b, true)
	parent.add_child(b)
	return b

static func _skin_button(b: Button, primary: bool) -> void:
	if primary:
		b.add_theme_stylebox_override("normal", _sb(ACCENT, LINE, 0))
		b.add_theme_stylebox_override("hover", _sb(TEXT, ACCENT, 0))
		b.add_theme_stylebox_override("pressed", _sb(ACCENT_DIM, ACCENT, 0))
		b.add_theme_stylebox_override("focus", _sb(ACCENT, TEXT, 0))
		b.add_theme_color_override("font_color", BG)
		b.add_theme_color_override("font_hover_color", BG)
		b.add_theme_color_override("font_pressed_color", TEXT)
		b.add_theme_color_override("font_focus_color", BG)
		b.add_theme_color_override("icon_normal_color", BG)
		b.add_theme_color_override("icon_hover_color", BG)
		b.add_theme_color_override("icon_pressed_color", TEXT)
		b.add_theme_color_override("icon_focus_color", BG)
	else:
		b.add_theme_stylebox_override("normal", _sb(PANEL, LINE, 0))
		b.add_theme_stylebox_override("hover", _sb(Color(ACCENT, 0.10), ACCENT, 0))
		b.add_theme_stylebox_override("pressed", _sb(ACCENT, ACCENT, 0))
		b.add_theme_stylebox_override("focus", _sb(PANEL_HI, ACCENT, 0))
		b.add_theme_color_override("font_color", TEXT)
		b.add_theme_color_override("font_hover_color", ACCENT)
		b.add_theme_color_override("font_pressed_color", BG)
		b.add_theme_color_override("font_focus_color", TEXT)
		b.add_theme_color_override("icon_normal_color", TEXT)
		b.add_theme_color_override("icon_hover_color", ACCENT)
		b.add_theme_color_override("icon_pressed_color", BG)
		b.add_theme_color_override("icon_focus_color", TEXT)

static func panel(parent: Node, color := PANEL, _radius := 0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(color, LINE, 0))
	parent.add_child(p)
	return p

static func vbox(parent: Node, sep := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v

static func hbox(parent: Node, sep := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h

static func _paper() -> Texture2D:
	if _paper_tex == null:
		if ResourceLoader.exists(PAPER_TEX):
			_paper_tex = load(PAPER_TEX)
		else:
			var img := Image.new()
			if img.load(ProjectSettings.globalize_path(PAPER_TEX)) == OK:
				_paper_tex = ImageTexture.create_from_image(img)
	return _paper_tex

## 全屏和纸纤维纹理：平铺贴图，压得很淡，只给底色一点纸的颗粒，不抢内容
static func paper_bg(parent: Node, alpha := 0.022) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = "PaperGrain"
	tr.texture = _paper()
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_TILE
	tr.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	tr.modulate = Color(0.62, 0.66, 0.74, alpha)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
	return tr

static func bg_rect(parent: Node, color = null) -> ColorRect:
	if color == null:
		color = BG
	var r := ColorRect.new()
	r.color = color
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	paper_bg(parent)
	return r

## 1px 分隔线
static func hairline(parent: Node, color := LINE, horizontal := true) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if horizontal:
		r.custom_minimum_size = Vector2(0, 1)
	else:
		r.custom_minimum_size = Vector2(1, 0)
	parent.add_child(r)
	return r

## 全屏淡网格：给墨底一点纸格/稿纸的秩序感，不抢内容
static func grid_bg(parent: Node, step := 80, alpha := 0.035) -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var w := c.size.x
		var h := c.size.y
		var col := Color(0.78, 0.86, 0.96, alpha * 0.8)
		var x := 0.0
		while x <= w:
			c.draw_line(Vector2(x, 0), Vector2(x, h), col, 1.0)
			x += step
		var y := 0.0
		while y <= h:
			c.draw_line(Vector2(0, y), Vector2(w, y), col, 1.0)
			y += step
	)
	parent.add_child(c)
	return c

## 四角硬朗角标 + 细边框（HUD 取景框）
static func frame_ticks(parent: Node, inset := 24.0, color := Color(LINE, 0.9), accent := ACCENT, tick := 26.0) -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var w := c.size.x
		var h := c.size.y
		var l := inset
		var r := w - inset
		var t := inset
		var b := h - inset
		# 细边框（只画四条边，留出角标位置）
		c.draw_line(Vector2(l + tick, t), Vector2(r - tick, t), color, 1.0)
		c.draw_line(Vector2(l + tick, b), Vector2(r - tick, b), color, 1.0)
		c.draw_line(Vector2(l, t + tick), Vector2(l, b - tick), color, 1.0)
		c.draw_line(Vector2(r, t + tick), Vector2(r, b - tick), color, 1.0)
		# 四角强调色角标
		var ac := Color(accent, 0.85)
		c.draw_line(Vector2(l, t), Vector2(l + tick, t), ac, 2.0)
		c.draw_line(Vector2(l, t), Vector2(l, t + tick), ac, 2.0)
		c.draw_line(Vector2(r, t), Vector2(r - tick, t), ac, 2.0)
		c.draw_line(Vector2(r, t), Vector2(r, t + tick), ac, 2.0)
		c.draw_line(Vector2(l, b), Vector2(l + tick, b), ac, 2.0)
		c.draw_line(Vector2(l, b), Vector2(l, b - tick), ac, 2.0)
		c.draw_line(Vector2(r, b), Vector2(r - tick, b), ac, 2.0)
		c.draw_line(Vector2(r, b), Vector2(r, b - tick), ac, 2.0)
	)
	parent.add_child(c)
	return c

## 选中态按钮（模式切换 / 分段控件）
static func set_button_active(b: Button, active: bool) -> void:
	if active:
		b.add_theme_stylebox_override("normal", _sb(Color(ACCENT, 0.12), ACCENT, 0))
		b.add_theme_color_override("font_color", ACCENT)
	else:
		b.add_theme_stylebox_override("normal", _sb(PANEL, LINE, 0))
		b.add_theme_color_override("font_color", TEXT)

## 让 HSlider 变成硬边细线 + 方形滑块
static func style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.14)
	track.set_corner_radius_all(0)
	track.content_margin_top = 1
	track.content_margin_bottom = 1
	slider.add_theme_stylebox_override("slider", track)
	var filled := StyleBoxFlat.new()
	filled.bg_color = ACCENT
	filled.set_corner_radius_all(0)
	filled.content_margin_top = 1
	filled.content_margin_bottom = 1
	slider.add_theme_stylebox_override("grabber_area", filled)
	slider.add_theme_stylebox_override("grabber_area_highlight", filled)
	slider.add_theme_icon_override("grabber", square_tex(ACCENT, 10))
	slider.add_theme_icon_override("grabber_highlight", square_tex(TEXT, 10))

static func square_tex(color: Color, size := 10) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)

## 让滚动条也走硬边风格（细条 + 强调色 grabber）
static func style_scroll(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	if bar == null:
		return
	bar.custom_minimum_size = Vector2(6, 0)
	bar.add_theme_stylebox_override("scroll", _sb(Color(1, 1, 1, 0.03), Color(0, 0, 0, 0), 0))
	bar.add_theme_stylebox_override("grabber", _sb(Color(LINE, 0.95), Color(0, 0, 0, 0), 0))
	bar.add_theme_stylebox_override("grabber_highlight", _sb(ACCENT, Color(0, 0, 0, 0), 0))
	bar.add_theme_stylebox_override("grabber_pressed", _sb(ACCENT, Color(0, 0, 0, 0), 0))

static func _sb(color: Color, border: Color, radius := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.anti_aliasing = false
	return sb
