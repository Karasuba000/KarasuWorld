extends Node

## 把 PixelPlayer 生成的帧铺成一张对照图存成 PNG，方便人眼检查像素有没有画歪。
## 用法：godot --headless --path <项目> res://tools/preview_sprite.tscn

const FW := 32      # 单帧尺寸（16x16 放大 2 倍）
const PAD := 6
const ZOOM := 4     # 最终再放大 4 倍方便看

func _ready() -> void:
	var sf := PixelPlayer.build_frames()
	var anims: Array = ["walk_down", "walk_up", "walk_left"]

	var cols := sf.get_frame_count("walk_down")
	var rows := anims.size()
	var w := PAD + cols * (FW + PAD)
	var h := PAD + rows * (FW + PAD)

	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.10, 0.09, 0.11))

	for r in rows:
		var anim: String = anims[r]
		for c in cols:
			var tex: Texture2D = sf.get_frame_texture(anim, c)
			if tex == null:
				continue
			var src := tex.get_image()
			if src == null:
				continue
			src.convert(Image.FORMAT_RGBA8)
			img.blit_rect(src, Rect2i(0, 0, FW, FW), Vector2i(PAD + c * (FW + PAD), PAD + r * (FW + PAD)))
			print("frame ", anim, " #", c, " -> ", Vector2i(PAD + c * (FW + PAD), PAD + r * (FW + PAD)))

	img.resize(w * ZOOM, h * ZOOM, Image.INTERPOLATE_NEAREST)
	var err := img.save_png("res://sprite_preview.png")
	print("[preview] saved=", err == OK, " size=", img.get_width(), "x", img.get_height())
	get_tree().quit()