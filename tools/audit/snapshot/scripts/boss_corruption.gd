extends Control
class_name BossCorruption

## 红框方块“腐蚀层”。
## COVER：整张曲绘位变成会自我覆盖、旧块逐渐缩小的方块场。
## ROW：选歌列表的整行封条，黑底 + 更均匀的方块，随行滚动、缓慢游移。
## BUTTON：在按钮/难度标签上盖一层独立方块，锁住文字。

enum Mode { COVER, ROW, BUTTON }

const RED := Color("#FF3040")
const RED_DIM := Color("#7A1C22")

@export var mode: Mode = Mode.COVER
var seed_value := 20261202
var density := 1.0
var animated := true

var _squares: Array = []
var _rng := RandomNumberGenerator.new()
var _elapsed := 0.0
var _spawn_acc := 0.0
var _redraw_acc := 0.0
var _mutate_acc := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_rng.seed = seed_value
	visibility_changed.connect(_sync_process)
	reset()
	_sync_process()

func configure(p_seed: int, p_mode: Mode, p_density := 1.0) -> void:
	seed_value = p_seed
	mode = p_mode
	density = p_density
	reset()

## 爆发式铺满：给过场用。一次补一批大/中方块，不依赖 _update_cover 的慢速 spawn。
func fill_screen(count: int, min_size := 0.12, max_size := 0.46) -> void:
	for i in maxi(count, 0):
		var sq := _new_cover_square(false)
		sq["x"] = _rng.randf_range(-0.02, 1.02)
		sq["y"] = _rng.randf_range(-0.02, 1.02)
		sq["s"] = _rng.randf_range(min_size, max_size)
		sq["age"] = _rng.randf_range(0.0, float(sq["life"]) * 0.35)
		_squares.append(sq)
	queue_redraw()

func reset() -> void:
	_squares.clear()
	_elapsed = 0.0
	_spawn_acc = 0.0
	_redraw_acc = 0.0
	_mutate_acc = 0.0
	_rng.seed = seed_value
	if mode == Mode.COVER:
		_seed_cover()
	elif mode == Mode.ROW:
		_seed_row()
	else:
		_seed_button()
	queue_redraw()

func _sync_process() -> void:
	set_process(animated and is_visible_in_tree())

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_elapsed += delta
	if mode == Mode.COVER:
		_update_cover(delta)
	elif mode == Mode.ROW:
		_update_row(delta)
	else:
		_update_button(delta)
	_redraw_acc += delta
	if _redraw_acc >= 0.065:
		_redraw_acc = 0.0
		queue_redraw()

func _update_cover(delta: float) -> void:
	for sq in _squares:
		sq["age"] += delta
	var dead: Array = []
	for i in _squares.size():
		if float(_squares[i]["age"]) >= float(_squares[i]["life"]):
			dead.append(i)
	for i in range(dead.size() - 1, -1, -1):
		_squares.remove_at(int(dead[i]))
	_spawn_acc += delta
	var interval := 0.18 + _rng.randf() * 0.12
	if _spawn_acc >= interval:
		_spawn_acc = 0.0
		_squares.append(_new_cover_square(_rng.randf() < 0.65))

func _update_button(delta: float) -> void:
	_mutate_acc += delta
	if _mutate_acc < 0.28:
		return
	_mutate_acc = 0.0
	if _squares.is_empty():
		return
	var i := _rng.randi_range(0, _squares.size() - 1)
	var sq: Dictionary = _squares[i]
	sq["x"] = clampf(float(sq["x"]) + _rng.randf_range(-0.09, 0.09), -0.1, 1.0)
	sq["y"] = clampf(float(sq["y"]) + _rng.randf_range(-0.08, 0.08), -0.1, 1.0)
	sq["s"] = clampf(float(sq["s"]) + _rng.randf_range(-0.04, 0.035), 0.07, 0.62)

func _seed_cover() -> void:
	# 颗粒数量不再设上限：要铺满就按 density 直接长（整体再乘 2.4 倍密度）
	var n := int(67.0 * density)
	for i in n:
		var sq := _new_cover_square()
		sq["age"] = _rng.randf_range(0.0, float(sq["life"]) * 0.72)
		sq["s"] = _rng.randf_range(0.18, 0.50)
		_squares.append(sq)
	for i in int(110.0 * density):
		var small := _new_cover_square(true)
		small["age"] = _rng.randf_range(0.0, float(small["life"]) * 0.62)
		_squares.append(small)

func _new_cover_square(p_small := false) -> Dictionary:
	var size := _rng.randf_range(0.12, 0.50)
	if p_small:
		size = _rng.randf_range(0.045, 0.18)
	# 大块更靠中心，小块可以偏出去，形成中心团块与细节
	var spread := 0.16 if size > 0.34 else 0.24
	return {
		"x": clampf(0.5 + _rng.randfn(0.0, spread), -0.10, 1.10),
		"y": clampf(0.5 + _rng.randfn(0.0, spread * 0.88), -0.10, 1.10),
		"s": size,
		"age": 0.0,
		"life": _rng.randf_range(4.2, 8.5),
		"shrink": _rng.randf_range(0.45, 0.72),
		"seed": _rng.randi(),
	}

func _update_row(delta: float) -> void:
	_mutate_acc += delta
	if _mutate_acc < 0.12:
		return
	_mutate_acc = 0.0
	if _squares.is_empty():
		return
	for k in 2:
		var i := _rng.randi_range(0, _squares.size() - 1)
		var sq: Dictionary = _squares[i]
		sq["x"] = clampf(float(sq["x"]) + _rng.randf_range(-0.055, 0.055), -0.12, 1.12)
		sq["y"] = clampf(float(sq["y"]) + _rng.randf_range(-0.035, 0.035), -0.12, 1.12)
		sq["s"] = clampf(float(sq["s"]) + _rng.randf_range(-0.028, 0.026), 0.08, 0.38)

func _seed_row() -> void:
	var n := maxi(int(72.0 * density), 43)
	for i in n:
		var s := _rng.randf_range(0.10, 0.34)
		_squares.append({
			"x": _rng.randf_range(-0.08, 1.08),
			"y": _rng.randf_range(-0.12, 1.12),
			"s": s,
			"age": 0.0,
			"life": 9999.0,
			"shrink": 0.0,
			"seed": _rng.randi(),
		})

func _seed_button() -> void:
	var n := maxi(int(34.0 * density), 19)
	for i in n:
		var s := _rng.randf_range(0.16, 0.56)
		_squares.append({
			"x": _rng.randf_range(-0.04, 0.96),
			"y": _rng.randf_range(-0.04, 0.96),
			"s": s,
			"age": 0.0,
			"life": 9999.0,
			"shrink": 0.0,
			"seed": _rng.randi(),
		})

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		return
	var unit := minf(w, h)
	if mode == Mode.COVER or mode == Mode.ROW:
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.0, 0.0, 0.0), true)
		# 极淡的红色底噪，让黑块不是完全平
		draw_rect(Rect2(0.0, 0.0, w, h), Color(RED, 0.018), true)
	for sq in _squares:
		var age := float(sq["age"])
		var life := float(sq["life"])
		var ratio := clampf(age / maxf(life, 0.001), 0.0, 1.0)
		var s := float(sq["s"]) * unit * (1.0 - float(sq["shrink"]) * ratio)
		if s < 1.0:
			continue
		var cx := float(sq["x"]) * w
		var cy := float(sq["y"]) * h
		var rect := Rect2(cx - s * 0.5, cy - s * 0.5, s, s)
		# 先黑填充，再压 1px 红边；后加入的方块自然盖住前面的边
		draw_rect(rect, Color(0.0, 0.0, 0.0), true)
		var alpha := 0.96
		if mode == Mode.COVER:
			alpha = 0.96 * (1.0 - 0.55 * ratio * ratio)
		draw_rect(rect, Color(RED, alpha), false, 1.0)

