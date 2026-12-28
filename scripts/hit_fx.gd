class_name HitFx
extends RefCounted

## 打击特效：轨道光带 + 双层扩散环 + 短促火花 + 判定飘字
## 全部用 CanvasItem 直接绘制，不依赖粒子节点/贴图；时间基于歌曲时间，暂停与 seek 不会错乱
## quality 由 play.gd 根据低配模式设置：0.6 时减少火花与环的分段，避免老设备掉帧

const GLOW_TIME := 0.19        ## 轨道光带持续时间
const GLOW_ALPHA := 0.26       ## 光带峰值透明度
const RING_TIME := 0.34
const RING_ALPHA := 0.88
const SPARK_TIME := 0.18
const SPARK_ALPHA := 0.92
const POPUP_TIME := 0.50
const POPUP_RISE := 30.0
const MISS_TIME := 0.42
const MISS_ALPHA := 0.24

## 贴图（Kenney Particle Pack，CC0）：矢量画不出柔边光晕，这里只接管"光"的部分，
## 光带、火花线、飘字仍然程序绘制。贴图缺失时自动退回纯矢量，不影响判定与帧率。
const TEX_STAR := "res://assets/fx/fx_star_perfect.png"
const TEX_GLOW := "res://assets/fx/fx_glow_good.png"
const TEX_RING := "res://assets/fx/fx_ring_shock.png"
const TEX_RAYS := "res://assets/fx/fx_rays_perfect.png"
const TEX_SCORCH := "res://assets/fx/fx_scorch_miss.png"

var _tex_star: Texture2D
var _tex_glow: Texture2D
var _tex_ring: Texture2D
var _tex_rays: Texture2D
var _tex_scorch: Texture2D
var _tex_ready := false

var quality := 1.0
var _glows: Array = []    ## {lane, t0, color}
var _rings: Array = []    ## {lane, t0, color}
var _sparks: Array = []   ## {lane, t0, color, seed}
var _popups: Array = []   ## {lane, t0, text, sub, color}
var _misses: Array = []   ## {lane, t0}

func clear() -> void:
	_glows.clear()
	_rings.clear()
	_sparks.clear()
	_popups.clear()
	_misses.clear()

## 命中：轨道光带 + 扩散环 + 火花 + 飘字
func spawn_hit(lane: int, grade: String, tag: String, now: float) -> void:
	var color: Color = UIKit.GOLD if grade == "perfect" else UIKit.LANE_COLORS[lane]
	_glows.append({"lane": lane, "t0": now, "color": color, "kind": grade})
	_rings.append({"lane": lane, "t0": now, "color": color})
	_sparks.append({"lane": lane, "t0": now, "color": color, "seed": int(now * 1000.0) + lane * 7919})
	var text := "PERFECT" if grade == "perfect" else "GOOD"
	var sub := ""
	if tag == "early":
		sub = "EARLY"
	elif tag == "late":
		sub = "LATE"
	_popups.append({"lane": lane, "t0": now, "text": text, "sub": sub, "color": color})

## Miss：整条轨道压暗红光 + 红色叉 + 飘字，明确区分"没打中"和"打中了但判定低"
func spawn_miss(lane: int, now: float) -> void:
	_misses.append({"lane": lane, "t0": now})
	_popups.append({"lane": lane, "t0": now, "text": "MISS", "sub": "", "color": UIKit.DANGER})

## 每帧绘制；line_y 为判定线纵坐标，lane_w 为单轨宽
func draw_on(canvas: CanvasItem, now: float, line_y: float, lane_w: float, stage_h: float) -> void:
	_prune(now)
	_ensure_tex()
	for g in _glows:
		var age: float = now - float(g["t0"])
		if age < 0.0 or age > GLOW_TIME:
			continue
		var lane: int = int(g["lane"])
		var x: float = lane * lane_w
		var cx: float = x + lane_w / 2.0
		var k: float = 1.0 - age / GLOW_TIME
		var col: Color = g["color"]
		# 轨道光带：用四角渐变代替一层层叠矩形，避免出现硬边色块
		var h: float = minf(64.0, stage_h * 0.16)
		canvas.draw_polygon(
			PackedVector2Array([
				Vector2(x, line_y), Vector2(x + lane_w, line_y),
				Vector2(x + lane_w, line_y - h), Vector2(x, line_y - h),
			]),
			PackedColorArray([
				Color(col, GLOW_ALPHA * k), Color(col, GLOW_ALPHA * k),
				Color(col, 0.0), Color(col, 0.0),
			]))
		# 判定线位置的亮带 + 两侧边缘，给一个明确的"落点"
		canvas.draw_rect(Rect2(x, line_y - 2.0, lane_w, 4.0), Color(col, 0.62 * k))
		canvas.draw_line(Vector2(x, line_y - 3.0), Vector2(x, line_y + 3.0), Color(col, 0.85 * k), 2.0)
		canvas.draw_line(Vector2(x + lane_w, line_y - 3.0), Vector2(x + lane_w, line_y + 3.0), Color(col, 0.85 * k), 2.0)
		# 命中核心：perfect 用柔光 + 四角星 + 长射线三层叠出爆点，good 只用一层柔光球
		# 尺寸全部按轨道宽算，不再写死像素：同一套效果在 1280 桌面和 720p 手机上都占同样比例的格子
		var age_n: float = age / GLOW_TIME
		var kind := str(g["kind"])
		# 低配模式收 18%：贴图是柔边的，缩小后仍然可读，但不会糊满整条轨道
		var lane_s: float = lane_w * (0.82 if quality < 0.7 else 1.0)
		if kind == "perfect":
			_draw_sprite(canvas, _tex_glow, Vector2(cx, line_y), (0.86 + 0.46 * age_n) * lane_s, 0.0, Color(UIKit.GOLD, 0.62 * pow(k, 1.2)))
			_draw_sprite(canvas, _tex_star, Vector2(cx, line_y), (0.62 + 0.60 * age_n) * lane_s, age * 2.1, Color(1.0, 1.0, 1.0, 0.98 * pow(k, 0.8)))
			_draw_sprite(canvas, _tex_rays, Vector2(cx, line_y), (0.92 + 0.80 * age_n) * lane_s, -age * 1.3, Color(col, 0.58 * pow(k, 1.4)))
		else:
			_draw_sprite(canvas, _tex_glow, Vector2(cx, line_y), (0.72 + 0.46 * age_n) * lane_s, 0.0, Color(col, 0.70 * pow(k, 1.1)))
		if _tex_glow == null and _tex_star == null:
			# 贴图全缺时的老样子：一个软圆 + 一个白点，保证低配/删素材也能看
			canvas.draw_circle(Vector2(cx, line_y), 7.0 + 4.0 * (1.0 - k), Color(col, 0.22 * k))
		# 无论有没有贴图，都留一个极小的白点：连打时眼睛抓的还是这个落点
		canvas.draw_circle(Vector2(cx, line_y), 2.2 + 1.2 * k, Color(1.0, 1.0, 1.0, 0.55 * k))

	for r in _rings:
		var age: float = now - float(r["t0"])
		if age < 0.0 or age > RING_TIME:
			continue
		var lane: int = int(r["lane"])
		var cx: float = lane * lane_w + lane_w / 2.0
		var k: float = 1.0 - age / RING_TIME
		var max_r: float = minf(lane_w * 0.62, 210.0)
		var radius: float = lane_w * 0.12 + (1.0 - k) * max_r
		var col: Color = r["color"]
		var a: float = RING_ALPHA * pow(k, 1.35)
		# 冲击环：先铺一层更大的柔光把环心填住（不然大尺寸下中间是个空洞），
		# 再叠环形贴图，最后用细矢量环勾出波前
		var ring_d: float = radius * 2.06
		_draw_sprite(canvas, _tex_glow, Vector2(cx, line_y), radius * 2.9, 0.0, Color(col, a * 0.30))
		_draw_sprite(canvas, _tex_ring, Vector2(cx, line_y), ring_d, 0.0, Color(col, a * 0.62))
		if _tex_ring == null:
			canvas.draw_arc(Vector2(cx, line_y), radius, 0.0, TAU, 48, Color(col, a), 2.5, true)
		else:
			canvas.draw_arc(Vector2(cx, line_y), radius * 0.94, 0.0, TAU, 48, Color(col, a * 0.72), 1.8, true)
		# 内圈：让"命中"有一瞬间的双层冲击，而不是只有一条细线
		canvas.draw_arc(Vector2(cx, line_y), radius * 0.58, 0.0, TAU, 32, Color(col, a * 0.45), 1.2, true)

	for s in _sparks:
		var age: float = now - float(s["t0"])
		if age < 0.0 or age > SPARK_TIME:
			continue
		var lane: int = int(s["lane"])
		var cx: float = lane * lane_w + lane_w / 2.0
		var k: float = 1.0 - age / SPARK_TIME
		var seed: int = int(s["seed"])
		var color: Color = s["color"]
		var n := 3 if quality < 0.7 else 5
		var base := float(seed % 97) / 97.0 * TAU
		var max_r: float = minf(lane_w * 0.42, 118.0)
		var ring_r: float = 6.0 + (1.0 - k) * max_r
		for i in n:
			# 火花只在扩散环外侧，避免在环内形成"齿轮"状放射线
			var ang: float = base + TAU * float(i) / float(n) + float((seed + i * 37) % 13 - 6) * 0.085
			var dir := Vector2(cos(ang), sin(ang))
			var inner: float = ring_r + 1.5
			var outer: float = inner + (5.0 + float((seed + i * 53) % 15)) * (0.45 + 0.55 * k)
			var start := Vector2(cx, line_y) + dir * inner
			var tail := Vector2(cx, line_y) + dir * outer
			canvas.draw_line(start, tail, Color(color, SPARK_ALPHA * k), 1.6, true)
			if i % 2 == 0:
				canvas.draw_circle(tail, 0.8 + 1.4 * k, Color(color, 0.55 * k))

	for m in _misses:
		var age: float = now - float(m["t0"])
		if age < 0.0 or age > MISS_TIME:
			continue
		var lane: int = int(m["lane"])
		var x: float = lane * lane_w
		var k: float = 1.0 - age / MISS_TIME
		var cx: float = lane * lane_w + lane_w / 2.0
		canvas.draw_rect(Rect2(x, line_y - 16.0, lane_w, 32.0), Color(UIKit.DANGER, MISS_ALPHA * k))
		# 落空留的是"灰烟"：红底压红看不见、红底压黑在暗背景上也看不见，灰白粉末状才读得出来
		var lane_f: float = lane_w * (0.82 if quality < 0.7 else 1.0)
		_draw_sprite(canvas, _tex_scorch, Vector2(cx, line_y), (0.90 + 0.62 * (1.0 - k)) * lane_f, 0.0, Color(0.62, 0.58, 0.60, 0.62 * pow(k, 0.9)))
		var span: float = minf(lane_w * 0.10, 20.0)
		canvas.draw_line(Vector2(cx - span, line_y - span), Vector2(cx + span, line_y + span), Color(UIKit.DANGER, 0.85 * k), 2.0, true)
		canvas.draw_line(Vector2(cx + span, line_y - span), Vector2(cx - span, line_y + span), Color(UIKit.DANGER, 0.85 * k), 2.0, true)

	for p in _popups:
		var age: float = now - float(p["t0"])
		if age < 0.0 or age > POPUP_TIME:
			continue
		var lane: int = int(p["lane"])
		var cx: float = lane * lane_w + lane_w / 2.0
		var k: float = 1.0 - age / POPUP_TIME
		var alpha: float = k if age < POPUP_TIME * 0.65 else k * 1.6
		var y: float = line_y - 36.0 - age * POPUP_RISE
		var col: Color = p["color"]
		col.a = clampf(alpha, 0.0, 1.0)
		var font := ThemeDB.fallback_font
		var size := 22 if str(p["text"]) == "PERFECT" else 18
		var text := str(p["text"])
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var tx := cx - tw / 2.0
		# 阴影：亮色字压在亮色轨道上也能读
		canvas.draw_string(font, Vector2(tx + 1.0, y + 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.0, 0.0, 0.0, col.a * 0.65))
		canvas.draw_string(font, Vector2(tx, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
		var sub := str(p["sub"])
		if sub != "":
			var sub_col := col
			sub_col.a = col.a * 0.72
			var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			canvas.draw_string(font, Vector2(cx - sw / 2.0, y + 14.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, sub_col)

func _prune(now: float) -> void:
	_glows = _glows.filter(func(e): return now - float(e["t0"]) <= GLOW_TIME)
	_rings = _rings.filter(func(e): return now - float(e["t0"]) <= RING_TIME)
	_sparks = _sparks.filter(func(e): return now - float(e["t0"]) <= SPARK_TIME)
	_popups = _popups.filter(func(e): return now - float(e["t0"]) <= POPUP_TIME)
	_misses = _misses.filter(func(e): return now - float(e["t0"]) <= MISS_TIME)

## 贴图只加载一次；文件被删掉或换成矢量风格时自动退化成 null，绘制分支会跳过
func _ensure_tex() -> void:
	if _tex_ready:
		return
	_tex_ready = true
	_tex_star = _load_tex(TEX_STAR)
	_tex_glow = _load_tex(TEX_GLOW)
	_tex_ring = _load_tex(TEX_RING)
	_tex_rays = _load_tex(TEX_RAYS)
	_tex_scorch = _load_tex(TEX_SCORCH)

func _load_tex(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

## 居中绘制一张贴图，可选旋转；rot 为 0 时走最快的一条路径（不设变换）
func _draw_sprite(canvas: CanvasItem, tex: Texture2D, center: Vector2, size: float, rot: float, col: Color) -> void:
	if tex == null or size <= 0.0 or col.a <= 0.004:
		return
	var half := Vector2(size, size) * 0.5
	if absf(rot) < 0.0001:
		canvas.draw_texture_rect(tex, Rect2(center - half, Vector2(size, size)), false, col)
		return
	canvas.draw_set_transform(center, rot, Vector2.ONE)
	canvas.draw_texture_rect(tex, Rect2(-half, Vector2(size, size)), false, col)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
