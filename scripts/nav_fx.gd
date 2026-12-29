extends Control

## MIT-3：全局加载过渡。
## 两块暗面板从上下往中间合拢，接缝上一条判定线亮一下再收开——
## 和游戏里的判定线长成同一个东西，所以过场不会跳出视觉体系（不搞模糊、不搞粒子）。
## 由 Game.goto_scene 统一驱动，一处接入即覆盖全仓导航。

signal covered    ## 完全盖住（可以把场景换掉了）
signal revealed   ## 完全揭开

const PANEL_COL := Color(0.043, 0.055, 0.067)
const LINE_COL := Color(0.298, 0.561, 0.859)

var _cover := 0.0        ## 0 = 全透明，1 = 完全盖住
var _mode := 0           ## 0 静默 / 1 合拢 / 2 张开
var _dur := 0.13
var _t := 0.0
var _accent := LINE_COL


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)


func play_close(dur: float = 0.13) -> void:
	_dur = maxf(dur, 0.02)
	_t = 0.0
	_mode = 1
	_cover = 0.0
	visible = true
	set_process(true)


func play_open(dur: float = 0.15) -> void:
	_dur = maxf(dur, 0.02)
	_t = 0.0
	_mode = 2
	_cover = 1.0
	visible = true
	set_process(true)


func _process(delta: float) -> void:
	_t += delta
	var p := clampf(_t / _dur, 0.0, 1.0)
	var e := p * p * (3.0 - 2.0 * p)   # smoothstep：起收都不硬
	if _mode == 1:
		_cover = e
		queue_redraw()
		if p >= 1.0:
			set_process(false)
			covered.emit()
	else:
		_cover = 1.0 - e
		queue_redraw()
		if p >= 1.0:
			set_process(false)
			visible = false
			revealed.emit()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	var cy := h * 0.5
	var band := cy * _cover
	# 面板本体：纯色压场，不做渐变（渐变会在低端机上拉一条明显的横纹）
	if band > 0.5:
		draw_rect(Rect2(0.0, 0.0, w, band), PANEL_COL)
		draw_rect(Rect2(0.0, h - band, w, band), PANEL_COL)
		# 接缝两侧各压一条细边，让合拢的边看起来是"被推到一起"的
		draw_line(Vector2(0.0, band), Vector2(w, band), Color(1, 1, 1, 0.06 * _cover), 1.0)
		draw_line(Vector2(0.0, h - band), Vector2(w, h - band), Color(1, 1, 1, 0.06 * _cover), 1.0)
	# 接缝上的判定线：只在盖住的过程里亮，张开时先亮后灭
	if _cover > 0.02:
		draw_line(Vector2(0.0, cy), Vector2(w, cy), Color(_accent, 0.30 + 0.45 * _cover), 1.5)
	# 一组刻度顺着接缝滑过：像谱面在过门，成本是一条循环，几乎不耗
	var slide := (_t / _dur) if _mode != 0 else 0.0
	var px := w * (slide * 1.4 - 0.2)
	var step := w / 14.0
	for i in 15:
		var x := px + float(i) * step
		if x < -step or x > w + step:
			continue
		var k := 1.0 - absf(x - w * 0.5) / (w * 0.5)
		var a := clampf(k, 0.0, 1.0) * 0.22 * _cover
		if a <= 0.002:
			continue
		draw_line(Vector2(x, cy - 7.0), Vector2(x, cy - 2.0), Color(_accent, a), 1.0)
		draw_line(Vector2(x, cy + 2.0), Vector2(x, cy + 7.0), Color(_accent, a), 1.0)
