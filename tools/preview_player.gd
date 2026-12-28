extends SceneTree
## 把三向 × 4 帧的主角像素图拼成一张对照图（10 倍放大），用来肉眼验收
## 运行：godot --headless --path <项目> --script res://tools/preview_player.gd

const P := preload("res://scripts/pixel_player.gd")
const SCALE := 10
const PAD := 8
const OUT := "res://player_sprite_preview.png"

func _initialize() -> void:
	var dirs: Array = P.DIRS
	var cell_w: int = P.W * SCALE
	var cell_h: int = P.H * SCALE
	var total_w: int = PAD + (cell_w + PAD) * P.FRAMES
	var total_h: int = PAD + (cell_h + PAD) * dirs.size()

	var canvas := Image.create(total_w, total_h, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.13, 0.14, 0.16, 1.0))

	for row in dirs.size():
		for step in P.FRAMES:
			var frame: Image = P.build(dirs[row], step)
			var ox: int = PAD + step * (cell_w + PAD)
			var oy: int = PAD + row * (cell_h + PAD)
			# 每格底色交替，方便看透明区是不是干净的
			var bg := Color(0.30, 0.35, 0.38, 1.0) if (row + step) % 2 == 0 else Color(0.24, 0.28, 0.31, 1.0)
			canvas.fill_rect(Rect2i(ox - 2, oy - 2, cell_w + 4, cell_h + 4), bg)
			var big: Image = frame.duplicate()
			big.resize(cell_w, cell_h, Image.INTERPOLATE_NEAREST)
			canvas.blend_rect(big, Rect2i(0, 0, cell_w, cell_h), Vector2i(ox, oy))
		print("ROW ", dirs[row], " ok")

	var path := ProjectSettings.globalize_path(OUT)
	print("SAVED=", path, " size=", total_w, "x", total_h, " err=", canvas.save_png(path))
	quit(0)