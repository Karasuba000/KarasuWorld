extends SceneTree

## 抽卡素材预处理：
## 生成模型给的是"白底黑墨"和"黑底发光"两种，引擎里要的是 alpha。
##  - 墨类（龙爪、墨溅）：白底 → alpha = 1 - 亮度，RGB 统一压成墨色
##  - 发光类（法阵）：黑底直接留着，运行时用加法混合（ADD）叠，黑色自然透明
## 顺带统一缩到 1024、存成 assets/gacha 下的正式资源。

const RAW_DIR := "E:/乌羽世界/build/_gacha_raw"
const OUT_DIR := "E:/乌羽世界/乌羽世界-godot/assets/gacha"
const SIDE := 1024

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_ink_to_alpha("claw2_raw.png", "claw_ink.png", 0.30, 0.492)
	_ink_to_alpha("marks_raw.png", "claw_marks.png", 0.40, 0.50)
	_ink_to_alpha("ink_raw.png", "ink_splash.png", 0.42, 0.50)
	_glow_to_alpha("circle_raw.png", "magic_circle.png")
	print("GACHA_ASSETS done")
	quit()

## 白底墨迹 → 透明底。
## 关键：只把"纸"（luma≈1）抠掉，其余像素保持原样——这样墨里的白色高光（爪尖反光）
## 会留在图里。之前用 alpha = 1-luma 的写法会把高光也抠成洞，放到暗底上就成了一团黑饼。
## fade_a / fade_b：从图像半径 fade_a 开始向外淡出，到 fade_b 完全透明。
## 生成图的墨会一直糊到画布边缘，不淡出的话放上去能看见一个旋转的黑方块边缘。
func _ink_to_alpha(src_name: String, out_name: String, fade_a := 0.34, fade_b := 0.495) -> void:
	var img := Image.load_from_file(RAW_DIR.path_join(src_name))
	if img == null:
		print("GACHA_ASSETS miss ", src_name)
		return
	img.resize(SIDE, SIDE, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGBA8)
	var data := img.get_data()
	var n := data.size() / 4
	var out := PackedByteArray()
	out.resize(data.size())

	# 先统计亮度直方图，取 97% 分位当作"纸"的亮度：生成图的纸不是纯白，
	# 还有颗粒和阴影，用固定阈值不是抠不干净就是把墨抠掉。
	var hist := PackedInt32Array()
	hist.resize(256)
	for i in n:
		var o := i * 4
		var luma := 0.2126 * float(data[o]) + 0.7152 * float(data[o + 1]) + 0.0722 * float(data[o + 2])
		hist[int(clampf(luma, 0.0, 255.0))] += 1
	var paper := 250.0
	var acc := 0
	for v in range(255, -1, -1):
		acc += hist[v]
		if float(acc) >= float(n) * 0.03:
			paper = float(v)
			break
	# 纸亮度往下 0.02 起算 0，低于 paper-0.30 算全实；中间自然过渡（就是墨的边缘）
	var hi: float = paper / 255.0 - 0.110
	var lo: float = maxf(0.10, hi - 0.120)

	for i in n:
		var o := i * 4
		var r := float(data[o]) / 255.0
		var g := float(data[o + 1]) / 255.0
		var b := float(data[o + 2]) / 255.0
		var luma := 0.2126 * r + 0.7152 * g + 0.0722 * b
		# 1.6 次方：生成图的背景有一层淡灰水彩，线性映射会把整片灰糊留下来
		var a := pow(clampf((hi - luma) / (hi - lo), 0.0, 1.0), 1.6)
		var px := i % SIDE
		var py := i / SIDE
		var dx := (float(px) + 0.5) / float(SIDE) - 0.5
		var dy := (float(py) + 0.5) / float(SIDE) - 0.5
		var rad := sqrt(dx * dx + dy * dy)
		a *= 1.0 - smoothstep(fade_a, fade_b, rad)
		out[o] = int(clampf(r, 0.0, 0.96) * 255.0)
		out[o + 1] = int(clampf(g, 0.0, 0.96) * 255.0)
		out[o + 2] = int(clampf(b, 0.0, 0.96) * 255.0)
		out[o + 3] = int(a * 255.0)
	var res := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, out)
	res.save_png(OUT_DIR.path_join(out_name))
	# 纸的后 1% 是背景色，打印出来方便核对
	print("GACHA_ASSETS ink ", out_name, " paper=", paper, " ", res.get_size())

## 黑底发光图 → 透明底：alpha 取亮度，RGB 归一化到"最亮的通道=1"，
## 这样运行时可以用 modulate 按稀有度染色（金/紫/红），而不是永远是一张青金色图。
func _glow_to_alpha(src_name: String, out_name: String, fade_a := 0.40, fade_b := 0.50) -> void:
	var img := Image.load_from_file(RAW_DIR.path_join(src_name))
	if img == null:
		print("GACHA_ASSETS miss ", src_name)
		return
	img.resize(SIDE, SIDE, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGBA8)
	var data := img.get_data()
	var out := PackedByteArray()
	out.resize(data.size())
	for i in data.size() / 4:
		var o := i * 4
		var r := float(data[o]) / 255.0
		var g := float(data[o + 1]) / 255.0
		var b := float(data[o + 2]) / 255.0
		var peak: float = maxf(r, maxf(g, b))
		var a: float = clampf(peak * 1.45, 0.0, 1.0)
		var px := i % SIDE
		var py := i / SIDE
		var dx := (float(px) + 0.5) / float(SIDE) - 0.5
		var dy := (float(py) + 0.5) / float(SIDE) - 0.5
		a *= 1.0 - smoothstep(fade_a, fade_b, sqrt(dx * dx + dy * dy))
		# 输出成纯白蒙版：颜色完全交给运行时按稀有度染色，避免原图的青金色被乘成脏绿
		out[o] = 255
		out[o + 1] = 255
		out[o + 2] = 255
		out[o + 3] = int(a * 255.0)
	var res := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, out)
	res.save_png(OUT_DIR.path_join(out_name))
	print("GACHA_ASSETS glow ", out_name, " ", res.get_size())
