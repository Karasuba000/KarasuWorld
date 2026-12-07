class_name HitFx
extends RefCounted

## 打击特效（克制版）：只做发光 + 细环 + 小飘字，无粒子、无屏震
## 所有时间基于歌曲时间（now），暂停/seek 时不会错乱

const GLOW_TIME := 0.20        ## 轨道光柱/判定线发光持续时间
const GLOW_ALPHA := 0.15       ## 发光峰值透明度（保持"看得见但不刺眼"）
const RING_TIME := 0.30
const RING_ALPHA := 0.55
const POPUP_TIME := 0.45
const POPUP_RISE := 26.0
const MISS_TIME := 0.38
const MISS_ALPHA := 0.16

var _glows: Array = []    ## {lane, t0, color}
var _rings: Array = []    ## {lane, t0, color}
var _popups: Array = []   ## {lane, t0, text, sub, color}
var _misses: Array = []   ## {lane, t0}

func clear() -> void:
	_glows.clear()
	_rings.clear()
	_popups.clear()
	_misses.clear()

## 命中：发光 + 环 + 飘字
func spawn_hit(lane: int, grade: String, tag: String, now: float) -> void:
	var color: Color = UIKit.GOLD if grade == "perfect" else UIKit.LANE_COLORS[lane]
	_glows.append({"lane": lane, "t0": now, "color": color})
	_rings.append({"lane": lane, "t0": now, "color": color})
	var text := "PERFECT" if grade == "perfect" else "GOOD"
	var sub := ""
	if tag == "early":
		sub = "EARLY"
	elif tag == "late":
		sub = "LATE"
	_popups.append({"lane": lane, "t0": now, "text": text, "sub": sub, "color": color})

## Miss：仅一条压暗的红光 + 飘字，不画环
func spawn_miss(lane: int, now: float) -> void:
	_misses.append({"lane": lane, "t0": now})
	_popups.append({"lane": lane, "t0": now, "text": "MISS", "sub": "", "color": UIKit.DANGER})

## 每帧绘制；line_y 为判定线纵坐标，lane_w 为单轨宽
func draw_on(canvas: CanvasItem, now: float, line_y: float, lane_w: float, stage_h: float) -> void:
	_prune(now)
	for g in _glows:
		var age: float = now - float(g["t0"])
		if age < 0.0 or age > GLOW_TIME:
			continue
		var x: float = int(g["lane"]) * lane_w
		var k: float = 1.0 - age / GLOW_TIME
		var col: Color = g["color"]
		# 判定线上的横向亮带
		col.a = GLOW_ALPHA * k
		canvas.draw_rect(Rect2(x, line_y - 2.0, lane_w, 4.0), col)
		# 轨道向上的光柱（多段渐隐，避免出现硬边色块）
		var h: float = minf(64.0, stage_h * 0.16)
		var steps := 6
		var band := h / float(steps)
		for i in steps:
			var a: float = GLOW_ALPHA * k * 0.55 * (1.0 - float(i) / float(steps))
			var y0 := line_y - band * float(i + 1)
			canvas.draw_rect(Rect2(x, y0, lane_w, band), Color(g["color"], a))
		# 判定线上的细亮线
		canvas.draw_line(Vector2(x, line_y), Vector2(x + lane_w, line_y), Color(g["color"], minf(0.9, 0.55 * k)), 2.0)

	for r in _rings:
		var age: float = now - float(r["t0"])
		if age < 0.0 or age > RING_TIME:
			continue
		var lane: int = int(r["lane"])
		var cx: float = lane * lane_w + lane_w / 2.0
		var k: float = 1.0 - age / RING_TIME
		var radius: float = 12.0 + (1.0 - k) * (lane_w * 0.32)
		var col: Color = r["color"]
		col.a = RING_ALPHA * k * k
		canvas.draw_arc(Vector2(cx, line_y), radius, 0.0, TAU, 32, col, 2.0)

	for m in _misses:
		var age: float = now - float(m["t0"])
		if age < 0.0 or age > MISS_TIME:
			continue
		var lane: int = int(m["lane"])
		var x: float = lane * lane_w
		var k: float = 1.0 - age / MISS_TIME
		canvas.draw_rect(Rect2(x, line_y - 10.0, lane_w, 20.0), Color(UIKit.DANGER, MISS_ALPHA * k))

	for p in _popups:
		var age: float = now - float(p["t0"])
		if age < 0.0 or age > POPUP_TIME:
			continue
		var lane: int = int(p["lane"])
		var cx: float = lane * lane_w + lane_w / 2.0
		var k: float = 1.0 - age / POPUP_TIME
		var alpha: float = k if age < POPUP_TIME * 0.65 else k * 1.6
		var y: float = line_y - 34.0 - age * POPUP_RISE
		var col: Color = p["color"]
		col.a = clampf(alpha, 0.0, 1.0)
		var font := ThemeDB.fallback_font
		var size := 20 if str(p["text"]) == "PERFECT" else 17
		var text := str(p["text"])
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		canvas.draw_string(font, Vector2(cx - tw / 2.0, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
		var sub := str(p["sub"])
		if sub != "":
			var sub_col := col
			sub_col.a = col.a * 0.7
			var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			canvas.draw_string(font, Vector2(cx - sw / 2.0, y + 14.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, sub_col)

func _prune(now: float) -> void:
	_glows = _glows.filter(func(e): return now - float(e["t0"]) <= GLOW_TIME)
	_rings = _rings.filter(func(e): return now - float(e["t0"]) <= RING_TIME)
	_popups = _popups.filter(func(e): return now - float(e["t0"]) <= POPUP_TIME)
	_misses = _misses.filter(func(e): return now - float(e["t0"]) <= MISS_TIME)
