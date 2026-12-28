class_name PixelPlayer
extends RefCounted
## 主角 KW-001 像素小人：16×24 网格，逐像素点色（不用任何生图工具）
## 显示时 ×2 = 32×48，脚底对齐格子下沿
##
## 头身比 1:2（二头身）
##   0–3   耳（三角，逐行收窄）   4–11 头/脸（阶梯收边）
##   12–13 围脖                  14–19 躯干（含臂）+腰带
##   20–23 腿与脚
## 三向素材（down/up/left），right 用 flip_h 镜像

const W := 16
const H := 24
const FRAMES := 4

const FUR := Color8(232, 150, 60)
const FUR_D := Color8(196, 114, 32)
const CREAM := Color8(243, 232, 213)
const CREAM_D := Color8(208, 190, 165)
const JACKET := Color8(40, 42, 49)
const JACKET_L := Color8(66, 70, 80)
const DARK := Color8(18, 19, 24)
const AMBER := Color8(255, 214, 86)
const BLUE := Color8(72, 138, 226)
const GOLD := Color8(203, 164, 42)

const DIRS := ["down", "up", "left"]


static func sheet(dir_name: String) -> Image:
	var img := Image.create(W * FRAMES, H, false, Image.FORMAT_RGBA8)
	for step in FRAMES:
		img.blit_rect(build(dir_name, step), Rect2i(0, 0, W, H), Vector2i(step * W, 0))
	return img


static func texture(dir_name: String) -> ImageTexture:
	return ImageTexture.create_from_image(sheet(dir_name))


static func build(dir_name: String, step: int) -> Image:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	match dir_name:
		"up":
			_draw_back(img, step)
		"left":
			_draw_side(img, step)
		_:
			_draw_front(img, step)
	return img


# ---------------------------------------------------------------- 工具

static func _p(img: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	img.set_pixel(x, y, c)


static func _r(img: Image, x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			_p(img, x, y, c)


## 正面/背面共用腿：短裤 → 腿毛 → 脚掌（两腿相接，中间 1px 分割线）
static func _legs(img: Image, step: int) -> void:
	var lift_l := 1 if step == 1 else 0
	var lift_r := 1 if step == 3 else 0

	# 左腿
	_r(img, 3, 20, 7, 20, JACKET)
	_r(img, 3, 21 + lift_l, 7, 22, CREAM)
	_r(img, 7, 21, 7, 22, JACKET_L)
	_r(img, 2, 23, 7, 23, CREAM_D)
	_p(img, 2, 23, DARK)

	# 右腿
	_r(img, 8, 20, 12, 20, JACKET)
	_r(img, 8, 21 + lift_r, 12, 22, CREAM)
	_r(img, 8, 21, 8, 22, JACKET_L)
	_r(img, 8, 23, 13, 23, CREAM_D)
	_p(img, 13, 23, DARK)


## 正面/背面共用的大尾巴（右侧探出，水滴形收尖）
static func _tail(img: Image) -> void:
	_r(img, 13, 15, 15, 16, FUR)
	_r(img, 11, 17, 15, 21, FUR)
	_r(img, 11, 17, 11, 21, FUR_D)
	_r(img, 12, 22, 15, 22, FUR)
	_p(img, 14, 23, CREAM)
	_p(img, 15, 22, CREAM)
	_p(img, 12, 19, CREAM)
	_p(img, 14, 20, CREAM_D)


# ---------------------------------------------------------------- 正面

static func _draw_front(img: Image, step: int) -> void:
	_tail(img)
	_legs(img, step)

	var bo := -1 if step in [1, 3] else 0

	# 耳朵（三角形，逐行变宽）
	_p(img, 4, 0 + bo, DARK)
	_p(img, 3, 1 + bo, DARK)
	_r(img, 4, 1 + bo, 5, 2 + bo, FUR)
	_r(img, 3, 2 + bo, 6, 3 + bo, FUR)
	_p(img, 4, 2 + bo, CREAM_D)
	_p(img, 11, 0 + bo, DARK)
	_p(img, 12, 1 + bo, DARK)
	_r(img, 10, 1 + bo, 11, 2 + bo, FUR)
	_r(img, 9, 2 + bo, 12, 3 + bo, FUR)
	_p(img, 11, 2 + bo, CREAM_D)
	_p(img, 12, 4 + bo, GOLD)

	# 头（阶梯收边；y4 只画中间，让两只耳朵之间凹下去）
	_r(img, 5, 4 + bo, 10, 4 + bo, FUR)
	_r(img, 2, 5 + bo, 13, 10 + bo, FUR)
	_r(img, 4, 11 + bo, 11, 11 + bo, FUR)
	# 额前白纹
	_r(img, 7, 4 + bo, 8, 6 + bo, CREAM)
	# 颊白毛（比眼睛低一行，让眼周留出橙毛）
	_r(img, 2, 9 + bo, 3, 10 + bo, CREAM)
	_r(img, 12, 9 + bo, 13, 10 + bo, CREAM)
	# 吻部（收窄）
	_r(img, 6, 9 + bo, 9, 10 + bo, CREAM)
	_p(img, 7, 9 + bo, DARK)
	_p(img, 8, 9 + bo, DARK)
	# 下巴
	_r(img, 6, 11 + bo, 9, 11 + bo, CREAM)
	_p(img, 7, 11 + bo, CREAM_D)

	# 眉 + 异色瞳（2px 高，深色上缘托住瞳色）
	_r(img, 4, 7 + bo, 5, 7 + bo, DARK)
	_r(img, 4, 8 + bo, 5, 8 + bo, AMBER)
	_r(img, 10, 7 + bo, 11, 7 + bo, DARK)
	_r(img, 10, 8 + bo, 11, 8 + bo, BLUE)

	# 围脖（比头窄，露出脖子轮廓）
	_r(img, 4, 12 + bo, 11, 13 + bo, CREAM)
	_r(img, 4, 12 + bo, 11, 12 + bo, JACKET_L)
	_r(img, 5, 13 + bo, 10, 13 + bo, CREAM_D)

	# 躯干（亮边当轮廓，不再单独画袖臂，免得肩膀比头还宽）
	_r(img, 3, 14 + bo, 12, 19 + bo, JACKET_L)
	_r(img, 4, 15 + bo, 11, 18 + bo, JACKET)
	_r(img, 7, 14 + bo, 7, 18 + bo, CREAM)
	_p(img, 8, 16 + bo, GOLD)
	_p(img, 8, 18 + bo, GOLD)
	# 两只爪子露在腰侧
	_r(img, 3, 18 + bo, 3, 18 + bo, CREAM)
	_r(img, 12, 18 + bo, 12, 18 + bo, CREAM)
	# 腰带
	_r(img, 4, 19 + bo, 11, 19 + bo, JACKET)


# ---------------------------------------------------------------- 背面

static func _draw_back(img: Image, step: int) -> void:
	_legs(img, step)
	var bo := -1 if step in [1, 3] else 0

	# 耳（背面只见深色尖与外沿）
	_p(img, 4, 0 + bo, DARK)
	_r(img, 3, 1 + bo, 6, 3 + bo, FUR_D)
	_p(img, 11, 0 + bo, DARK)
	_r(img, 9, 1 + bo, 12, 3 + bo, FUR_D)

	# 后脑
	_r(img, 4, 4 + bo, 11, 4 + bo, FUR)
	_r(img, 2, 5 + bo, 13, 10 + bo, FUR)
	_r(img, 4, 11 + bo, 11, 11 + bo, FUR_D)
	_r(img, 6, 9 + bo, 9, 11 + bo, CREAM)

	# 兜帽（背面大白布 + 三角 Logo）
	_r(img, 4, 12 + bo, 11, 14 + bo, CREAM)
	_r(img, 5, 14 + bo, 10, 14 + bo, CREAM_D)
	_p(img, 7, 12 + bo, GOLD)
	_p(img, 7, 13 + bo, GOLD)
	_p(img, 8, 13 + bo, GOLD)

	# 外套
	_r(img, 3, 15 + bo, 12, 19 + bo, JACKET_L)
	_r(img, 4, 16 + bo, 11, 18 + bo, JACKET)
	_r(img, 1, 14 + bo, 2, 18 + bo, JACKET_L)
	_r(img, 13, 14 + bo, 14, 18 + bo, JACKET_L)
	_r(img, 1, 19 + bo, 2, 19 + bo, CREAM)
	_r(img, 13, 19 + bo, 14, 19 + bo, CREAM)
	_r(img, 4, 19 + bo, 11, 19 + bo, JACKET)

	# 背面尾巴：从臀部垂下，画在最后（它离镜头最近）
	_r(img, 6, 17, 9, 21, FUR)
	_p(img, 7, 16, FUR)
	_r(img, 6, 17, 6, 20, FUR_D)
	_r(img, 9, 17, 9, 20, FUR_D)
	_r(img, 6, 22, 9, 22, CREAM)
	_p(img, 7, 23, CREAM_D)
	_p(img, 8, 19, CREAM_D)


# ---------------------------------------------------------------- 侧面（朝左）

static func _draw_side(img: Image, step: int) -> void:
	# 尾巴从臀部连出去，末端收尖
	_r(img, 11, 15, 15, 20, FUR)
	_p(img, 15, 14, FUR)
	_r(img, 15, 15, 15, 19, FUR_D)
	_r(img, 13, 21, 15, 21, CREAM)
	_p(img, 14, 22, CREAM)
	_p(img, 12, 17, CREAM)

	var front_lift := 1 if step == 1 else 0
	var back_lift := 1 if step == 3 else 0

	# 前腿
	_r(img, 4, 20, 6, 20, JACKET)
	_r(img, 4, 21 + front_lift, 6, 22, CREAM)
	_r(img, 3, 23, 6, 23, CREAM_D)
	_p(img, 3, 23, DARK)
	# 后腿
	_r(img, 8, 20, 10, 20, JACKET)
	_r(img, 8, 21 + back_lift, 10, 22, CREAM)
	_r(img, 8, 23, 11, 23, CREAM_D)

	var bo := -1 if step in [1, 3] else 0

	# 头（侧面：吻部向左探到边缘）
	_r(img, 4, 4 + bo, 10, 4 + bo, FUR)
	_r(img, 2, 5 + bo, 11, 10 + bo, FUR)
	_r(img, 3, 11 + bo, 10, 11 + bo, FUR)
	# 远侧耳
	_p(img, 9, 0 + bo, DARK)
	_r(img, 8, 1 + bo, 10, 3 + bo, FUR_D)
	# 近侧耳
	_p(img, 6, 0 + bo, DARK)
	_r(img, 5, 1 + bo, 7, 1 + bo, FUR)
	_r(img, 5, 2 + bo, 8, 3 + bo, FUR)
	_p(img, 6, 2 + bo, CREAM_D)
	# 吻部（探出到 x0）
	_r(img, 0, 9 + bo, 2, 10 + bo, CREAM)
	_p(img, 0, 9 + bo, CREAM_D)
	_p(img, 0, 10 + bo, DARK)
	# 眼
	_r(img, 3, 7 + bo, 4, 7 + bo, DARK)
	_r(img, 3, 8 + bo, 4, 8 + bo, AMBER)
	# 颊白
	_r(img, 2, 9 + bo, 3, 10 + bo, CREAM)

	# 围脖
	_r(img, 4, 12 + bo, 11, 13 + bo, CREAM)
	_r(img, 4, 12 + bo, 11, 12 + bo, JACKET_L)
	_r(img, 5, 13 + bo, 10, 13 + bo, CREAM_D)
	# 躯干
	_r(img, 3, 14 + bo, 12, 19 + bo, JACKET_L)
	_r(img, 4, 15 + bo, 11, 18 + bo, JACKET)
	_r(img, 5, 14 + bo, 6, 18 + bo, CREAM)
	_p(img, 5, 16 + bo, GOLD)
	# 前爪
	_r(img, 2, 18 + bo, 3, 19 + bo, JACKET_L)
	_r(img, 2, 19 + bo, 3, 19 + bo, CREAM)
	# 腰带
	_r(img, 4, 19 + bo, 11, 19 + bo, JACKET)