extends SceneTree

## 打击特效贴图验收：不依赖音频与谱面，直接把 HitFx 画到一块深色舞台上。
## 三个时间切片并排：just hit（perfect）/ 中段（good + 环扩散）/ miss 焦痕。
## 运行: Godot --path <工程> -s res://tools/shot_fx_textures.gd

const W := 1280
const H := 720

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var canvas := Control.new()
	canvas.size = Vector2(W, H)
	root.add_child(canvas)

	var fx_a := HitFx.new()
	var fx_b := HitFx.new()
	var fx_c := HitFx.new()
	fx_a.spawn_hit(0, "perfect", "", 0.0)
	fx_b.spawn_hit(1, "good", "late", 0.05)
	fx_c.spawn_miss(2, 0.02)

	var t := 3.0  # 距 spawn 的秒数（spawn 时刻为 0），三个切片各取不同年龄
	var age_a := 0.03
	var age_b := 0.11
	var now_ref := 0.0

	canvas.draw.connect(func() -> void:
		canvas.draw_rect(Rect2(0, 0, W, H), Color(0.035, 0.04, 0.06))
		# 三条轨道，模拟真实舞台底色
		for i in 4:
			var x := i * (W / 4.0)
			var shade := 0.075 if i % 2 == 0 else 0.055
			canvas.draw_rect(Rect2(x, 0, W / 4.0, H), Color(shade, shade + 0.01, shade + 0.035))
			canvas.draw_line(Vector2(x, 0), Vector2(x, H), Color(0.16, 0.17, 0.22, 0.5), 1.0)
		canvas.draw_line(Vector2(0, H * 0.68), Vector2(W, H * 0.68), Color(0.75, 0.78, 0.9, 0.55), 2.0)
		# 三块切片：左 perfect 刚命中、中 good 中段、右 miss 扩散
		_blit_region(canvas, Rect2(0, 0, W / 3.0, H))
		fx_a.draw_on(canvas, now_ref + age_a, H * 0.68, W / 4.0, H)
		canvas.draw_string(ThemeDB.fallback_font, Vector2(24, 40), "PERFECT 3%", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.8))
		fx_b.draw_on(canvas, now_ref + age_b, H * 0.68, W / 4.0, H)
		canvas.draw_string(ThemeDB.fallback_font, Vector2(24, 70), "GOOD 11%", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.8))
		fx_c.draw_on(canvas, now_ref + 0.09, H * 0.68, W / 4.0, H)
		canvas.draw_string(ThemeDB.fallback_font, Vector2(24, 100), "MISS 9%", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.8))
		print("TEX star=", fx_a._tex_star != null, " glow=", fx_a._tex_glow != null,
			" ring=", fx_a._tex_ring != null, " rays=", fx_a._tex_rays != null,
			" scorch=", fx_a._tex_scorch != null)
	)
	canvas.queue_redraw()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_fx_textures.png")
	print("SHOT_FX ", img.get_size())
	quit()

func _blit_region(_canvas: Control, _r: Rect2) -> void:
	pass
