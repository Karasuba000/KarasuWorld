extends Control

## 游玩界面的伪造联机 HUD：
## - 左上角：像素三角 + 随机波动的延迟读数（◢51ms）
## - 左下角：像素字体的英文系统提示 / 操作提示

const PIXEL_FONT_PATH := "res://assets/fonts/fusion-pixel-12px-monospaced-zh_hans.ttf"
const TIP_LINES := [
	"[SYS] LINK ESTABLISHED / KARASUBA-XII",
	"[TIP] HIT NOTES AT THE JUDGMENT LINE",
	"[TIP] HOLD NOTES UNTIL THE TAIL ENDS",
	"[TIP] DOUBLE NOTES: PRESS BOTH KEYS",
	"[TIP] LOST THE BEAT? WATCH THE PULSE",
	"[TIP] LOW FPS? TRY LITE NOTES IN SETTINGS",
	"[WARN] SIGNAL NOISE MAY DISTORT VISUALS",
]

var pixel_font: Font
var rng := RandomNumberGenerator.new()
var _t := 0.0
var _next_ping := 0.6
var _spike_hold := 0.0
var _ping := 51

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rng.randomize()
	pixel_font = load(PIXEL_FONT_PATH)
	if pixel_font is FontFile:
		(pixel_font as FontFile).antialiasing = TextServer.FONT_ANTIALIASING_NONE
		(pixel_font as FontFile).subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		_next_ping = rng.randf_range(0.35, 0.85)
	_ping = rng.randi_range(26, 58)

func _process(delta: float) -> void:
	_t += delta
	if _spike_hold > 0.0:
		_spike_hold -= delta
		if _spike_hold <= 0.0:
			_next_ping = 0.0
	if _t >= _next_ping:
		if rng.randf() < 0.12:
			_ping = rng.randi_range(118, 188)
			_spike_hold = 0.55
		elif rng.randf() < 0.38:
			_ping = rng.randi_range(70, 98)
		else:
			_ping = rng.randi_range(22, 58)
		_next_ping = _t + rng.randf_range(0.45, 1.30)
	queue_redraw()

func _draw() -> void:
	if pixel_font == null:
		return
	var w := size.x
	var hgt := size.y
	# 左上角延迟：低延迟偏蓝白，中等偏金，尖峰转红
	var col := Color(0.56, 0.84, 1.0, 0.92)
	if _ping >= 110:
		col = Color(1.0, 0.36, 0.32, 0.96)
	elif _ping >= 70:
		col = Color(1.0, 0.80, 0.40, 0.94)
	var px := 104.0
	var py := 32.0
	var tri := PackedVector2Array([
		Vector2(px, py - 10.0),
		Vector2(px + 11.0, py + 2.0),
		Vector2(px, py + 2.0),
	])
	draw_colored_polygon(tri, col)
	draw_string(pixel_font, Vector2(px + 17.0, py + 2.0), "%dms" % _ping, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)

	# 左下角：一堆英文提示，像素字体
	var lh := 16.0
	var fs := 13
	var x0 := 26.0
	var y0 := hgt - 24.0 - float(TIP_LINES.size() - 1) * lh
	for i in TIP_LINES.size():
		var line := str(TIP_LINES[i])
		var c := Color(0.52, 0.66, 0.78, 0.52)
		if line.begins_with("[SYS]"):
			c = Color(0.48, 0.76, 0.96, 0.60)
		elif line.begins_with("[WARN]"):
			c = Color(1.0, 0.78, 0.42, 0.52)
		draw_string(pixel_font, Vector2(x0, y0 + float(i) * lh), line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)