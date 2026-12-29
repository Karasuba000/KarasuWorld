extends Control

## MIT-4：静态页面上的"活气"。
## 只做两件事：让底层网格里的一小部分线极慢地漂、再让一条横向轨道上有个亮点慢慢巡逻。
## 全是 line，没有粒子、没有模糊，所以不吃 GPU，也不会把 UI 文字压花。

@export var grid_step := 96.0
@export var drift_speed := 5.5          ## 像素/秒，慢到要盯两秒才看得出在动
@export var hair_alpha := 0.05
@export var rail_ratio := 0.74          ## 横向轨道在屏幕高度的位置
@export var accent: Color = Color(0.298, 0.561, 0.859)

var _t := 0.0
var _motion := 1.0                      ## 跟随设置里的动效强度（0 = 完全静止）

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)

func _process(delta: float) -> void:
	if _motion <= 0.001:
		return
	_t += delta
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0 or _motion <= 0.001:
		return
	# 漂移竖线：只画隔一条，避免和 grid_bg 叠成一片更密的网
	var shift := fmod(_t * drift_speed * _motion, grid_step)
	var n := int(w / grid_step) + 2
	for i in n:
		if i % 2 != 0:
			continue
		var x := float(i) * grid_step + shift
		if x > w:
			continue
		# 中间亮、两头淡：屏幕边缘不要出现硬边
		var k := 1.0 - absf(x - w * 0.5) / (w * 0.5)
		draw_line(Vector2(x, 0.0), Vector2(x, h), Color(1, 1, 1, hair_alpha * clampf(k, 0.0, 1.0) * _motion), 1.0)
	# 横向轨道 + 巡逻亮点：和游戏里的判定线是同一套语言
	var ry := h * rail_ratio
	draw_line(Vector2(0.0, ry), Vector2(w, ry), Color(accent, 0.05 * _motion), 1.0)
	var span := 210.0
	var p := fmod(_t * 0.055 * _motion, 1.0)
	var cx := -span + (w + span * 2.0) * p
	for i in 3:
		var a := 0.34 / float(i + 1)
		var wd := span * (1.0 - float(i) * 0.3)
		draw_line(Vector2(cx - wd, ry), Vector2(cx, ry), Color(accent, a * _motion), 1.0 if i > 0 else 1.6)
