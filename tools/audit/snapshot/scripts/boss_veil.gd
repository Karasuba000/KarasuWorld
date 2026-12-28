extends Control
class_name BossVeil

## 第 2 章终局 Boss「温室」的轨道封锁。
## 它不是一个普通遮罩：把一条轨道当成一张斜放在桌面上的纸，
## 用与曲绘一致的「黑底 + 红框方块」盖住整条轨道；方块按轨道透视压成四边形。
## 被盖住的轨道由 play.gd 自动演奏，玩家不需要也不应该再按这一轨。

const RED := Color("#FF3040")
const TOP_SCALE := 0.42
const LINE_RATIO := 0.68

var lane := 0
var alpha := 0.0
var slant := true
var seed_value := 20261208
var _blocks: Array = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	_reseed()

func configure(p_lane: int, p_alpha := 0.0, p_slant := true, p_seed := 20261208) -> void:
	lane = clampi(p_lane, 0, 3)
	alpha = clampf(p_alpha, 0.0, 1.0)
	slant = p_slant
	seed_value = p_seed
	_reseed()
	queue_redraw()

func set_cover(p_lane: int, p_alpha: float) -> void:
	var changed := p_lane != lane or not is_equal_approx(p_alpha, alpha)
	lane = clampi(p_lane, 0, 3)
	alpha = clampf(p_alpha, 0.0, 1.0)
	visible = alpha > 0.001
	if changed:
		queue_redraw()

func set_slant(p_slant: bool) -> void:
	slant = p_slant
	queue_redraw()

func _reseed() -> void:
	_rng.seed = seed_value
	_blocks.clear()
	# 大块先铺底，小块补细节；横向拉长、纵向压扁，读起来像斜放在桌面上的纸。
	for i in 26:
		_blocks.append(_new_block(false))
	for i in 34:
		_blocks.append(_new_block(true))
	queue_redraw()

func _new_block(small: bool) -> Dictionary:
	var w := _rng.randf_range(0.30, 0.76) if not small else _rng.randf_range(0.10, 0.30)
	var h := _rng.randf_range(0.024, 0.062) if not small else _rng.randf_range(0.008, 0.026)
	return {
		"x": _rng.randf_range(-0.10, 1.04 - w),
		"y": _rng.randf_range(-0.03, 0.98 - h),
		"w": w,
		"h": h,
		"skew": _rng.randf_range(-0.018, 0.018),
	}

func _scale_at(y: float, line_y: float) -> float:
	if not slant or line_y <= 0.0:
		return 1.0
	var hy := _horizon(line_y)
	return maxf((y - hy) / maxf(line_y - hy, 0.001), 0.04)

func _horizon(line_y: float) -> float:
	return -line_y * TOP_SCALE / maxf(1.0 - TOP_SCALE, 0.001)

func _x_at(base_x: float, y: float, line_y: float, center: float) -> float:
	return center + (base_x - center) * _scale_at(y, line_y)

func _quad(x0: float, x1: float, y0: float, y1: float, lane_w: float, line_y: float, center: float) -> PackedVector2Array:
	var bx0 := float(lane) * lane_w + x0 * lane_w
	var bx1 := float(lane) * lane_w + x1 * lane_w
	return PackedVector2Array([
		Vector2(_x_at(bx0, y0, line_y, center), y0),
		Vector2(_x_at(bx1, y0, line_y, center), y0),
		Vector2(_x_at(bx1, y1, line_y, center), y1),
		Vector2(_x_at(bx0, y1, line_y, center), y1),
	])

func _draw() -> void:
	if alpha <= 0.001 or size.x <= 1.0 or size.y <= 1.0:
		return
	var w := size.x
	var h := size.y
	var lane_w := w / 4.0
	var line_y := h * LINE_RATIO
	var center := w * 0.5
	var a := alpha

	# 整条轨道先压黑：音符、长条和键位板都会被盖住。
	var base := _quad(0.0, 1.0, 0.0, h, lane_w, line_y, center)
	draw_colored_polygon(base, Color(0.004, 0.006, 0.008, 0.975 * a))
	# 一点点红色底噪，避免纯黑把透视边吃掉。
	draw_colored_polygon(base, Color(RED, 0.025 * a))

	for b in _blocks:
		var x0 := float(b["x"])
		var y0 := float(b["y"])
		var x1 := x0 + float(b["w"])
		var y1 := y0 + float(b["h"])
		if y1 <= 0.0 or y0 >= 1.0:
			continue
		var skew := float(b.get("skew", 0.0)) * lane_w
		var bx0 := float(lane) * lane_w
		var yy0 := clampf(y0, 0.0, 1.0) * h
		var yy1 := clampf(y1, 0.0, 1.0) * h
		var q := PackedVector2Array([
			Vector2(_x_at(bx0 + x0 * lane_w + skew, yy0, line_y, center), yy0),
			Vector2(_x_at(bx0 + x1 * lane_w + skew, yy0, line_y, center), yy0),
			Vector2(_x_at(bx0 + x1 * lane_w - skew * 0.55, yy1, line_y, center), yy1),
			Vector2(_x_at(bx0 + x0 * lane_w - skew * 0.55, yy1, line_y, center), yy1),
		])
		draw_colored_polygon(q, Color(0.01, 0.012, 0.015, 0.94 * a))
		var edge := PackedVector2Array([q[0], q[1], q[2], q[3], q[0]])
		draw_polyline(edge, Color(RED, 0.92 * a), 1.0, true)

	# 轨道两侧的封锁边，强化「整条被盖住」而不是一块浮动贴图。
	var left := PackedVector2Array([
		Vector2(_x_at(float(lane) * lane_w, 0.0, line_y, center), 0.0),
		Vector2(_x_at(float(lane) * lane_w, h, line_y, center), h),
	])
	var right := PackedVector2Array([
		Vector2(_x_at(float(lane + 1) * lane_w, 0.0, line_y, center), 0.0),
		Vector2(_x_at(float(lane + 1) * lane_w, h, line_y, center), h),
	])
	draw_line(left[0], left[1], Color(RED, 0.78 * a), 1.5, true)
	draw_line(right[0], right[1], Color(RED, 0.78 * a), 1.5, true)
