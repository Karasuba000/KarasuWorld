extends SceneTree

## 打击音重做：全部程序合成，不引用任何第三方采样，许可上最干净。
## 目标（旧版的问题）：
##   1. 旧文件只有一层正弦 + 一点噪声，敲下去像“塑料片上敲一下”，没有击打的实体感；
##   2. perfect / good / miss 只靠音量区分，听感上没有“准 / 偏 / 空”的音色差别；
##   3. 结尾没有淡出，短文件在低采样率设备上容易出现尾端爆音。
## 新版每个音由四层叠加：瞬态（1~4ms 全带噪声）、主体（低频正弦，给“落点”的实体）、
## 泛音（决定材质：木质是短促中频，金属是不谐和高频长尾，电子是滑音）、尾音（短噪声，给空间感）。
##
## 用法：Godot --headless --path <工程> --script res://tools/gen_hit_sfx.gd

const SR := 44100
const PEAK := {"perfect": 0.58, "good": 0.42, "miss": 0.30}

var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = 0x48495453  # "HITS"
	var made := 0
	for style in ["wood", "metal", "electronic"]:
		for kind in ["perfect", "good", "miss"]:
			var buf := _render(style, kind)
			var path := "res://assets/sfx/%s/hit_%s.wav" % [style, kind]
			_write_wav(path, buf)
			print("WROTE %s  ms=%.1f peak=%.2f rms=%.3f" % [path, 1000.0 * buf.size() / SR, _peak(buf), _rms(buf)])
			made += 1
	# 根目录保留一份木质版，作为 _setup_sfx 找不到风格目录时的兜底
	for kind in ["perfect", "good", "miss"]:
		var buf2 := _render("wood", kind)
		var path2 := "res://assets/sfx/hit_%s.wav" % kind
		_write_wav(path2, buf2)
		print("WROTE %s  ms=%.1f peak=%.2f" % [path2, 1000.0 * buf2.size() / SR, _peak(buf2)])
		made += 1
	print("GEN_HIT_SFX_OK=", made)
	quit()


func _render(style: String, kind: String) -> PackedFloat32Array:
	match style:
		"wood":
			return _render_wood(kind)
		"metal":
			return _render_metal(kind)
		_:
			return _render_electronic(kind)


## 木质：低频“咚”+ 短促中频“嗒”，像敲在木枕上
func _render_wood(kind: String) -> PackedFloat32Array:
	var dur := 0.09
	var body_f := 200.0
	var body_tau := 0.050
	var harm_f := 430.0
	var harm_amp := 0.62
	var harm_tau := 0.028
	var knock_f := 2600.0
	var knock_amp := 0.38
	var click_amp := 0.50
	if kind == "good":
		dur = 0.075
		body_f = 172.0
		body_tau = 0.044
		harm_f = 350.0
		harm_amp = 0.50
		knock_f = 2050.0
		knock_amp = 0.24
		click_amp = 0.34
	elif kind == "miss":
		dur = 0.120
		body_f = 96.0
		body_tau = 0.062
		harm_f = 212.0
		harm_amp = 0.34
		harm_tau = 0.040
		knock_f = 700.0
		knock_amp = 0.20
		click_amp = 0.0
	return _synth(dur, body_f, body_tau, harm_f, harm_amp, harm_tau, knock_f, knock_amp, click_amp, kind)


## 金属：不谐和泛音叠出“叮”，尾音比木质长一倍
func _render_metal(kind: String) -> PackedFloat32Array:
	var dur := 0.22
	var partials := [[610.0, 0.50, 0.200], [1130.0, 0.34, 0.150], [1830.0, 0.22, 0.095], [2680.0, 0.12, 0.060], [3900.0, 0.06, 0.035]]
	var body_f := 150.0
	var body_tau := 0.040
	var knock_f := 4200.0
	var knock_amp := 0.34
	var click_amp := 0.45
	if kind == "good":
		dur = 0.16
		partials = [[520.0, 0.46, 0.140], [960.0, 0.28, 0.100], [1500.0, 0.14, 0.060]]
		body_tau = 0.032
		knock_amp = 0.22
		click_amp = 0.30
	elif kind == "miss":
		dur = 0.115
		partials = [[190.0, 0.40, 0.070], [420.0, 0.18, 0.045]]
		body_f = 88.0
		body_tau = 0.055
		knock_f = 900.0
		knock_amp = 0.18
		click_amp = 0.0
	var n := int(dur * SR)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(SR)
		var v := 0.0
		# 主体（落点）
		v += 0.55 * _sine(body_f, t) * exp(-t / body_tau)
		# 不谐和泛音（材质）
		for p in partials:
			v += float(p[1]) * _sine(float(p[0]), t) * exp(-t / float(p[2]))
		# 瞬态
		if knock_amp > 0.0 and t < 0.010:
			v += knock_amp * _noise_band(knock_f, t, 0.0035)
		if click_amp > 0.0 and t < 0.004:
			v += click_amp * rng.randf_range(-1.0, 1.0) * (1.0 - t / 0.004)
		buf[i] = v
	return _finish(buf, kind)


## 电子：一记短滑音，perfect 往上滑、miss 往下掉
func _render_electronic(kind: String) -> PackedFloat32Array:
	var dur := 0.07
	var f0 := 1046.0
	var f1 := 1568.0
	var tau := 0.042
	var click_amp := 0.42
	var harm_amp := 0.30
	if kind == "good":
		dur = 0.062
		f0 = 784.0
		f1 = 988.0
		tau = 0.036
		click_amp = 0.28
		harm_amp = 0.20
	elif kind == "miss":
		dur = 0.100
		f0 = 233.0
		f1 = 150.0
		tau = 0.058
		click_amp = 0.0
		harm_amp = 0.16
	var n := int(dur * SR)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var phase2 := 0.0
	for i in n:
		var t := float(i) / float(SR)
		var k := clampf(t / dur, 0.0, 1.0)
		var f := lerpf(f0, f1, k * k * (3.0 - 2.0 * k))
		phase += TAU * f / float(SR)
		phase2 += TAU * f * 2.0 / float(SR)
		var v := 0.66 * sin(phase) * exp(-t / tau)
		v += harm_amp * sin(phase2) * exp(-t / (tau * 0.6))
		if click_amp > 0.0 and t < 0.003:
			v += click_amp * rng.randf_range(-1.0, 1.0) * (1.0 - t / 0.003)
		buf[i] = v
	return _finish(buf, kind)


## 木质与金属共用的主体合成
func _synth(dur: float, body_f: float, body_tau: float, harm_f: float, harm_amp: float,
		harm_tau: float, knock_f: float, knock_amp: float, click_amp: float, kind: String) -> PackedFloat32Array:
	var n := int(dur * SR)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(SR)
		var v := 0.72 * _sine(body_f, t) * exp(-t / body_tau)
		v += harm_amp * _sine(harm_f, t) * exp(-t / harm_tau)
		if knock_amp > 0.0 and t < 0.014:
			v += knock_amp * _noise_band(knock_f, t, 0.004)
		if click_amp > 0.0 and t < 0.004:
			v += click_amp * rng.randf_range(-1.0, 1.0) * (1.0 - t / 0.004)
		buf[i] = v
	return _finish(buf, kind)


func _sine(f: float, t: float) -> float:
	return sin(TAU * f * t)


## 近似带通噪声：白噪声乘一个该频段的正弦，听起来像“敲击瞬间的空气声”
func _noise_band(f: float, t: float, tau: float) -> float:
	return rng.randf_range(-1.0, 1.0) * sin(TAU * f * t) * exp(-t / tau)


## 先淡入淡出、再归一化，保证三档的峰值严格按 perfect > good > miss 排开
func _finish(buf: PackedFloat32Array, kind: String) -> PackedFloat32Array:
	var n := buf.size()
	var fade_in := int(0.0006 * SR)
	var fade_out := int(0.006 * SR)
	for i in n:
		var v := buf[i]
		if i < fade_in:
			v *= float(i) / float(maxi(1, fade_in))
		var tail := n - 1 - i
		if tail < fade_out:
			v *= float(tail) / float(maxi(1, fade_out))
		buf[i] = v
	var peak := _peak(buf)
	var target := float(PEAK.get(kind, 0.45))
	var g := 1.0
	if peak > 0.0001:
		g = target / peak
	for i in n:
		buf[i] = clampf(buf[i] * g, -1.0, 1.0)
	return buf


func _peak(buf: PackedFloat32Array) -> float:
	var m := 0.0
	for v in buf:
		var a := absf(v)
		if a > m:
			m = a
	return m


func _rms(buf: PackedFloat32Array) -> float:
	if buf.is_empty():
		return 0.0
	var s := 0.0
	for v in buf:
		s += v * v
	return sqrt(s / float(buf.size()))


func _write_wav(path: String, buf: PackedFloat32Array) -> void:
	var pcm := PackedByteArray()
	pcm.resize(buf.size() * 2)
	for i in buf.size():
		var s := int(clampf(buf[i], -1.0, 1.0) * 32767.0)
		pcm.encode_s16(i * 2, s)
	var data_size := pcm.size()
	var hdr := PackedByteArray()
	hdr.resize(44)
	hdr.encode_u32(0, 0x46464952)          # "RIFF"
	hdr.encode_u32(4, 36 + data_size)
	hdr.encode_u32(8, 0x45564157)          # "WAVE"
	hdr.encode_u32(12, 0x20746D66)         # "fmt "
	hdr.encode_u32(16, 16)
	hdr.encode_u16(20, 1)                  # PCM
	hdr.encode_u16(22, 1)                  # mono
	hdr.encode_u32(24, SR)
	hdr.encode_u32(28, SR * 2)
	hdr.encode_u16(32, 2)
	hdr.encode_u16(34, 16)
	hdr.encode_u32(36, 0x61746164)          # "data"
	hdr.encode_u32(40, data_size)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("WRITE_FAIL ", path)
		return
	f.store_buffer(hdr)
	f.store_buffer(pcm)
	f.close()
