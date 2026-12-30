extends SceneTree

## 抽卡演出的验收器（不是"截两张图看看"）
## 1) 整段 claw→darken 时间轴逐帧采样，拼成一张联络表（看动势是否连续）
## 2) 与真实曲绘位渲染（tools/cover_lang_01.png = BossCorruption COVER 620x520 实跑）并排 A/B
## 3) 像素统计：黑占比 / 彩色描边像素占比 / 16 格密度分布（看是否中心密、是否铺得开）
## 4) 竖屏 720×1280 复采 3 帧，抓移动端布局问题
## 运行（不要加 --headless）：
##   Godot_v4.7.2-stable_win64_console.exe --path E:\乌羽世界\乌羽世界-godot --script res://tools/verify_gacha.gd


const TIMES := [
	2.90, 3.00, 3.08, 3.16, 3.26, 3.36, 3.48,
	3.60, 3.72, 3.84, 4.00, 4.18, 4.36, 4.62,
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://tools/verify")
	get_root().get_window().size = Vector2i(1280, 720)
	var scene: Control = load("res://scenes/gacha_test.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var frames: Array = []
	for i in range(TIMES.size()):
		scene.debug_seek(float(TIMES[i]), "gold")
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png("res://tools/verify/seq_%02d.png" % i)
		var st := _stats(img)
		print("t=%.2f black=%.3f edge=%.4f luma=%.3f grid=%s" % [
			float(TIMES[i]), float(st["black"]), float(st["edge"]), float(st["luma"]),
			_grid(st)])
		frames.append(img)

	_make_sheet(frames)
	_make_ab(frames[TIMES.size() / 2 - 1])
	await _portrait()
	quit()


## 联络表：3 列 × N 行
func _make_sheet(frames: Array) -> void:
	var cols := 3
	var cw := 400
	var ch := 225
	var rows := int(ceil(float(frames.size()) / float(cols)))
	var sheet := Image.create(cols * cw, rows * ch, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.10, 0.10, 0.10))
	for i in range(frames.size()):
		var f: Image = (frames[i] as Image).duplicate()
		f.resize(cw, ch, Image.INTERPOLATE_BILINEAR)
		f.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(f, Rect2i(0, 0, cw, ch), Vector2i((i % cols) * cw, (i / cols) * ch))
	sheet.save_png("res://tools/verify/sheet.png")
	print("sheet rows=", rows)


## 与曲绘并排：左曲绘，右演出帧
func _make_ab(frame: Image) -> void:
	var canvas := Image.create(1280, 720, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.06, 0.06, 0.06))
	var cover := Image.load_from_file(ProjectSettings.globalize_path("res://tools/cover_lang_01.png"))
	if cover != null:
		cover.convert(Image.FORMAT_RGBA8)
		cover.resize(640, 495, Image.INTERPOLATE_BILINEAR)
		canvas.blit_rect(cover, Rect2i(0, 0, 640, 495), Vector2i(0, 112))
		var cs := _stats(cover)
		print("BOSS_COVER black=%.3f edge=%.4f luma=%.3f grid=%s" % [
			float(cs["black"]), float(cs["edge"]), float(cs["luma"]), _grid(cs)])
	var f2 := frame.duplicate()
	f2.resize(640, 720, Image.INTERPOLATE_BILINEAR)
	f2.convert(Image.FORMAT_RGBA8)
	canvas.blit_rect(f2, Rect2i(0, 0, 640, 720), Vector2i(640, 0))
	canvas.save_png("res://tools/verify/ab.png")


func _portrait() -> void:
	get_root().get_window().size = Vector2i(720, 1280)
	var scene: Control = load("res://scenes/gacha_test.tscn").instantiate()
	root.add_child(scene)
	for i in range(3):
		await process_frame
	var pts := [3.30, 3.90, 6.30]
	for i in range(pts.size()):
		scene.debug_seek(float(pts[i]), "gold")
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png("res://tools/verify/phone_%02d.png" % i)
		var st := _stats(img)
		print("phone t=%.2f black=%.3f edge=%.4f" % [float(pts[i]), float(st["black"]), float(st["edge"])])
	scene.queue_free()


## 每隔 2px 采样，返回黑占比、彩色像素占比、平均亮度
func _stats(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var black := 0
	var edge := 0
	var lsum := 0.0
	var cnt := 0
	var gw := 4
	var gh := 4
	var cell_edge := PackedInt32Array()
	var cell_px := PackedInt32Array()
	cell_edge.resize(gw * gh)
	cell_px.resize(gw * gh)
	var step := 2
	var y := 0
	while y < h:
		var x := 0
		var row := y * w * 4
		while x < w:
			var o := row + x * 4
			var r := float(data[o]) / 255.0
			var g := float(data[o + 1]) / 255.0
			var b := float(data[o + 2]) / 255.0
			var luma := 0.299 * r + 0.587 * g + 0.114 * b
			var chroma := maxf(maxf(r, g), b) - minf(minf(r, g), b)
			if luma < 0.080:
				black += 1
			if chroma > 0.10 and luma > 0.12:
				edge += 1
				var ci := int(float(x) / float(w) * float(gw)) + int(float(y) / float(h) * float(gh)) * gw
				cell_edge[clampi(ci, 0, gw * gh - 1)] += 1
			var ci2 := int(float(x) / float(w) * float(gw)) + int(float(y) / float(h) * float(gh)) * gw
			cell_px[clampi(ci2, 0, gw * gh - 1)] += 1
			lsum += luma
			cnt += 1
			x += step
		y += step
	return {
		"black": float(black) / float(cnt),
		"edge": float(edge) / float(cnt),
		"luma": lsum / float(cnt),
		"cell_edge": cell_edge,
		"cell_px": cell_px,
		"gw": gw,
		"gh": gh,
	}


## 4×4 密度，两行一格显示百分比
func _grid(st: Dictionary) -> String:
	var gw: int = int(st["gw"])
	var gh: int = int(st["gh"])
	var ce: PackedInt32Array = st["cell_edge"]
	var cp: PackedInt32Array = st["cell_px"]
	var out := ""
	for yy in range(gh):
		for xx in range(gw):
			var i := xx + yy * gw
			var v := 0.0 if cp[i] == 0 else float(ce[i]) / float(cp[i]) * 100.0
			out += "%4.1f " % v
		out += "| "
	return out
