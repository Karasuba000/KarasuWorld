extends SceneTree
## BOOTH 图的三个坑，都在这里一次性处理掉：
## 1) 256px 图 = 32px 像素画的 8 倍放大，直接当 32px 图块只会切到 1/8 局部
##    → 整幅降采样成 32×32 得到砂利/石畳图块
## 2) 降采样会把砂利浅色小石压成纯白飞点 → 压一下高光
## 3) 物件图没有透明通道（四周是砂利底色 #D8D2C4），一旦和角色重叠就整块挡住角色
##    → 从四条边做连通泛洪抠底，只抠"和边界连着的"底色，墙面/台基不受影响

const BOOTH := "res://assets/booth_shrine_free/"
const OUT_DIR := "res://assets/booth_shrine_free/gen/"
const BASE_COLOR := Color8(216, 210, 196)
const BASE_TOLERANCE := 24.0

const TILE_JOBS := {
	"01_gravel_approach.png": "gravel_32.png",
	"02_stone_pavement.png": "paving_32.png",
}
const PROP_JOBS := [
	"09_torii_gate.png",
	"10_honden_hall.png",
	"12_temizuya.png",
	"17_saisen_box.png",
	"25_stone_lantern.png",
]

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for src_name in TILE_JOBS:
		var img: Image = _load(BOOTH + src_name)
		if img == null:
			quit(1)
			return
		img.resize(32, 32, Image.INTERPOLATE_NEAREST)
		for y in 32:
			for x in 32:
				var c := img.get_pixel(x, y)
				var lum := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
				if lum > 0.80:
					img.set_pixel(x, y, Color(c.r * 0.84, c.g * 0.84, c.b * 0.84, c.a))
		print("TILE ", OUT_DIR + TILE_JOBS[src_name], " err=", img.save_png(ProjectSettings.globalize_path(OUT_DIR + TILE_JOBS[src_name])))

	for src_name in PROP_JOBS:
		var img2: Image = _load(BOOTH + src_name)
		if img2 == null:
			quit(1)
			return
		var removed := _knock_out_background(img2)
		removed += _remove_enclosed_base(img2)
		print("PROP ", OUT_DIR + src_name, " removed=", removed, " err=", img2.save_png(ProjectSettings.globalize_path(OUT_DIR + src_name)))
	print("DONE")
	quit(0)

func _load(path: String) -> Image:
	var img := Image.new()
	var err := img.load(ProjectSettings.globalize_path(path))
	if err != OK:
		printerr("LOAD_FAIL ", path, " ", err)
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img

## 从四边泛洪，把与边界连通的底色像素置为全透明
func _knock_out_background(img: Image) -> int:
	var w := img.get_width()
	var h := img.get_height()
	var visited := PackedByteArray()
	visited.resize(w * h)
	var queue := PackedInt32Array()
	for x in w:
		queue.append(x)
		queue.append((h - 1) * w + x)
	for y in h:
		queue.append(y * w)
		queue.append(y * w + w - 1)

	var removed := 0
	var head := 0
	while head < queue.size():
		var idx := queue[head]
		head += 1
		if idx < 0 or idx >= w * h:
			continue
		if visited[idx] == 1:
			continue
		visited[idx] = 1
		var x := idx % w
		var y := idx / w
		var c := img.get_pixel(x, y)
		var d := Vector3(c.r - BASE_COLOR.r, c.g - BASE_COLOR.g, c.b - BASE_COLOR.b).length() * 255.0
		if d > BASE_TOLERANCE:
			continue
		img.set_pixel(x, y, Color(0, 0, 0, 0))
		removed += 1
		queue.append(idx - 1)
		queue.append(idx + 1)
		queue.append(idx - w)
		queue.append(idx + w)
	return removed


## 鸟居这种"中间有空隙但被底座围住"的图，泛洪进不去；再补一遍全局纯底色清理。
## 只用很紧的容差（12），不会误伤本殿奶白墙(246,238,216，距离约 46)和石灯(168,170,166)
func _remove_enclosed_base(img: Image) -> int:
	var w := img.get_width()
	var h := img.get_height()
	var removed := 0
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			if c.a == 0.0:
				continue
			var d := Vector3(c.r - BASE_COLOR.r, c.g - BASE_COLOR.g, c.b - BASE_COLOR.b).length() * 255.0
			if d <= 12.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				removed += 1
	return removed