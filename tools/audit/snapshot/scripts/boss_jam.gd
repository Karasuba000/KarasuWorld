extends ColorRect
class_name BossJam

## 第 3 章终局 Boss 的 CRT 信号干扰层。
## 直接读取屏幕纹理做色差、扫描线、行撕裂、滚动亮带和噪点；
## 强度由 play.gd 控制，0 时完全不可见，1 时达到强制终止阈值。

var intensity := 0.0
var pulse := 0.0
var _mat: ShaderMaterial

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(1, 1, 1, 1)
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float intensity = 0.0;
uniform float pulse = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float t = TIME;
	float lift = clamp(intensity, 0.0, 1.0);

	// 行块撕裂：越强，横向偏移越明显。
	float row = floor(uv.y * mix(180.0, 42.0, lift));
	float row_rnd = hash(vec2(row, floor(t * 9.0)));
	float tear = step(0.88, row_rnd) * lift;
	uv.x += (hash(vec2(row, floor(t * 6.0))) - 0.5) * (0.012 + 0.075 * lift);
	uv.x += (hash(vec2(row, 17.0)) - 0.5) * tear * 0.18;

	// RGB 色差。
	float ca = 0.0012 + 0.010 * lift + pulse * 0.008;
	vec3 c;
	c.r = texture(screen_tex, uv + vec2(ca, 0.0)).r;
	c.g = texture(screen_tex, uv).g;
	c.b = texture(screen_tex, uv - vec2(ca, 0.0)).b;

	// 老式 CRT 扫描线 + 轻微暗角。
	float scan = 0.5 + 0.5 * sin(uv.y * 860.0 + t * 16.0);
	c *= 1.0 - lift * 0.30 * scan;
	vec2 d = uv - vec2(0.5);
	c *= 1.0 - lift * 0.48 * dot(d, d);

	// 滚动亮带：像信号同步失败时刷过屏幕的一条亮线。
	float band = fract(uv.y - t * 0.19);
	float band_glow = smoothstep(0.0, 0.035, band) * smoothstep(0.085, 0.035, band);
	c += vec3(0.05, 0.10, 0.12) * band_glow * lift;

	// 颗粒噪点。
	float n = hash(uv * vec2(900.0, 620.0) + t * 1.7);
	c += (n - 0.5) * 0.10 * lift;

	// 整块黑场撕裂。
	c = mix(c, vec3(0.0), tear * 0.55);
	// 清除时给一帧偏青的闪白，让玩家明确知道按中了。
	c += pulse * vec3(0.20, 0.55, 0.62) * (0.25 + 0.75 * (1.0 - uv.y));

	COLOR = vec4(c, 1.0);
}
"""
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	material = _mat
	visible = false
	set_process(true)
	_apply()

func _process(delta: float) -> void:
	if pulse > 0.0:
		pulse = maxf(pulse - delta * 4.0, 0.0)
		_apply()
	if intensity <= 0.001 and pulse <= 0.001:
		visible = false

func set_intensity(v: float) -> void:
	intensity = clampf(v, 0.0, 1.0)
	visible = intensity > 0.001 or pulse > 0.001
	_apply()

func set_pulse(v: float) -> void:
	pulse = clampf(v, 0.0, 1.0)
	visible = intensity > 0.001 or pulse > 0.001
	_apply()

func _apply() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("intensity", intensity)
	_mat.set_shader_parameter("pulse", pulse)
