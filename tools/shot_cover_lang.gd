extends SceneTree

## 把菜单左侧曲绘位那层 BossCorruption（COVER）单独渲染出来，按真实面板比例 620x520，
## 在 0.4s / 2.0s / 6.0s 三个时刻截图，看第一章魔王曲曲绘的真实语言。
## 运行: Godot --path <工程> -s res://tools/shot_cover_lang.gd   （不要加 --headless）

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#05070A")
	bg.size = Vector2(1280, 720)
	root.add_child(bg)

	var holder := Control.new()
	holder.size = Vector2(620, 520)
	holder.position = Vector2(330, 100)
	root.add_child(holder)

	var layer := BossCorruption.new()
	layer.mode = BossCorruption.Mode.COVER
	layer.seed_value = 20261202
	layer.density = 1.0
	layer.animated = true
	holder.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.configure(20261202, BossCorruption.Mode.COVER, 1.0)

	var marks := [0.4, 2.0, 6.0]
	var idx := 0
	var t := 0.0
	while idx < marks.size():
		await process_frame
		t += 1.0 / 60.0
		if t < float(marks[idx]):
			continue
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png("res://tools/cover_lang_%02d.png" % idx)
		print("COVER t=%.2f sqs=%d size=%s" % [float(marks[idx]), layer._squares.size(), holder.size])
		idx += 1
	quit()
