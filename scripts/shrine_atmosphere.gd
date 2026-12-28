extends Node2D
## 稻荷神社夜景的小气氛层：萤火、落花/落叶、灯笼呼吸。
## 纯 _draw，不依赖粒子节点和 shader，老显卡也能稳定跑。
## 由 shrine_map_real.gd 创建并调用 setup()。

var world_size := Vector2(1600, 900)
var _glows: Array = []
var _fireflies: Array = []
var _petals: Array = []
var _t := 0.0
var _rng := RandomNumberGenerator.new()

const WARM := Color(1.0, 0.88, 0.46)


func setup(world: Vector2, glow_entries: Array) -> void:
	world_size = world
	_glows = glow_entries
	_rng.seed = 20261224
	_build_fireflies()
	_build_petals()
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _build_fireflies() -> void:
	var zones := [
		# cx, cy, rx, ry, count  —— 池塘、樱花、参道、前庭、社务所、塔
		[390.0, 712.0, 160.0, 86.0, 16],
		[300.0, 628.0, 130.0, 92.0, 10],
		[800.0, 720.0, 110.0, 160.0, 12],
		[900.0, 448.0, 190.0, 105.0, 10],
		[1250.0, 640.0, 115.0, 80.0, 6],
		[370.0, 400.0, 150.0, 105.0, 8],
	]
	for z in zones:
		for _i in int(z[4]):
			_fireflies.append({
				"x": float(z[0]) + _rng.randf_range(-float(z[2]), float(z[2])),
				"y": float(z[1]) + _rng.randf_range(-float(z[3]), float(z[3])),
				"phase": _rng.randf_range(0.0, TAU),
				"speed": _rng.randf_range(0.35, 0.9),
				"amp": _rng.randf_range(14.0, 42.0),
				"size": _rng.randf_range(1.2, 2.3),
				"pulse": _rng.randf_range(0.8, 2.0),
				"dim": _rng.randf_range(0.45, 1.0),
			})


func _build_petals() -> void:
	var zones := [
		# cx, cy, rx, spread, color, count
		[292.0, 650.0, 120.0, 80.0, Color(1.0, 0.72, 0.82), 15],
		[1388.0, 372.0, 95.0, 60.0, Color(0.96, 0.68, 0.80), 7],
		[1408.0, 568.0, 92.0, 58.0, Color(0.86, 0.42, 0.18), 9],
		[158.0, 358.0, 82.0, 52.0, Color(0.78, 0.34, 0.16), 6],
	]
	for z in zones:
		for _i in int(z[5]):
			_petals.append(_new_petal(z, true))


func _new_petal(zone: Array, initial: bool) -> Dictionary:
	var cy := float(zone[1])
	var spread := float(zone[3])
	return {
		"zone": zone,
		"x": float(zone[0]) + _rng.randf_range(-float(zone[2]), float(zone[2])),
		"y": cy - _rng.randf_range(76.0, 170.0) if initial else cy - _rng.randf_range(100.0, 170.0),
		"vy": _rng.randf_range(13.0, 28.0),
		"drift": _rng.randf_range(-12.0, 12.0),
		"phase": _rng.randf_range(0.0, TAU),
		"spin": _rng.randf_range(-2.4, 2.4),
		"size": _rng.randf_range(2.0, 4.2),
		"alpha": _rng.randf_range(0.5, 0.9),
		"color": zone[4],
	}


func _process(delta: float) -> void:
	_t += delta
	for g in _glows:
		var sprite: CanvasItem = g.get("sprite")
		if not is_instance_valid(sprite):
			continue
		var base: float = g.get("alpha", 0.3)
		var speed: float = g.get("speed", 1.6)
		var phase: float = g.get("phase", 0.0)
		var f := 0.87 + 0.10 * sin(_t * speed + phase) + 0.03 * sin(_t * speed * 2.7 + phase * 1.9)
		sprite.modulate.a = clampf(base * f, 0.0, 1.0)

	for i in _petals.size():
		var p: Dictionary = _petals[i]
		var zone: Array = p["zone"]
		var cy := float(zone[1])
		var ry := float(zone[3])
		p["y"] = float(p["y"]) + float(p["vy"]) * delta
		p["x"] = float(p["x"]) + (float(p["drift"]) + sin(_t * 1.3 + float(p["phase"])) * 9.0) * delta
		if float(p["y"]) > cy + ry:
			_petals[i] = _new_petal(zone, false)

	queue_redraw()


func _draw() -> void:
	for f in _fireflies:
		var pulse: float = 0.16 + 0.84 * pow(0.5 + 0.5 * sin(_t * (0.7 + float(f["speed"])) * float(f["pulse"]) + float(f["phase"]) * 2.3), 2.0)
		var pos := Vector2(
			float(f["x"]) + sin(_t * float(f["speed"]) + float(f["phase"])) * float(f["amp"]),
			float(f["y"]) + cos(_t * float(f["speed"]) * 0.83 + float(f["phase"]) * 1.7) * float(f["amp"]) * 0.55
		)
		var a: float = pulse * float(f["dim"])
		draw_circle(pos, float(f["size"]) * 3.4, Color(WARM.r, WARM.g, WARM.b, a * 0.10))
		draw_circle(pos, float(f["size"]), Color(1.0, 0.93, 0.58, a * 0.88))

	for p in _petals:
		var rot := float(p["phase"]) + _t * float(p["spin"])
		var s := float(p["size"])
		var pts := PackedVector2Array([
			Vector2(0.0, -s),
			Vector2(s * 0.62, -s * 0.1),
			Vector2(s * 0.15, s),
			Vector2(-s * 0.62, s * 0.15),
		])
		for k in pts.size():
			pts[k] = pts[k].rotated(rot) + Vector2(float(p["x"]), float(p["y"]))
		var c: Color = p["color"]
		draw_colored_polygon(pts, Color(c.r, c.g, c.b, float(p["alpha"])))
