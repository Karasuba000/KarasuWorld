extends Control

## 0.9.2 解谜信号：不显示任何文字，只按当前 BPM 闪烁一个摩尔斯码。
## 主界面给 T，六首魔王依次给 H E S T A R，合起来是 THE STAR。

const GOLD := Color("#E8B34A")
const DOT := 1.0
const DASH := 3.0
const GAP := 1.0
const LETTER_GAP := 3.0

var letter := "T"
var bpm := 120.0
var delay := 300.0
var _paused := false
var _elapsed := 0.0
var _seq: Array = []
var _seq_i := 0
var _seq_t := 0.0
var _started := false
var _alpha := 0.0

func configure(code: String, beats_per_minute: float, show_after: float) -> void:
	letter = code.to_upper()
	bpm = maxf(beats_per_minute, 20.0)
	delay = maxf(show_after, 0.0)
	_seq = _build_sequence(letter)
	_seq_i = 0
	_seq_t = 0.0
	_elapsed = 0.0
	_started = false
	_alpha = 0.0
	set_process(false)
	queue_redraw()

func tick(delta: float) -> void:
	if _paused or _seq.is_empty():
		return
	_elapsed += delta
	if not _started:
		if _elapsed < delay:
			return
		_started = true
		_alpha = 0.0
		_seq_i = 0
		_seq_t = 0.0
	_alpha = minf(_alpha + delta * 2.2, 1.0)
	var unit := 60.0 / bpm
	_seq_t += delta
	var guard := 0
	while _seq_t >= float(_seq[_seq_i]["units"]) * unit and guard < 16:
		_seq_t -= float(_seq[_seq_i]["units"]) * unit
		_seq_i = (_seq_i + 1) % _seq.size()
		guard += 1
	queue_redraw()

func set_paused(value: bool) -> void:
	_paused = value

func current_on() -> bool:
	return _started and not _seq.is_empty() and bool(_seq[_seq_i]["on"])

func _build_sequence(code: String) -> Array:
	var symbols := _morse(code)
	if symbols.is_empty():
		return []
	var out: Array = []
	for i in symbols.size():
		out.append({"on": int(symbols[i]) != 0, "units": DOT if int(symbols[i]) == 1 else DASH})
		if i < symbols.size() - 1:
			out.append({"on": false, "units": GAP})
	out.append({"on": false, "units": LETTER_GAP})
	return out

func _morse(code: String) -> Array:
	# 只使用解谜需要的七个字母，其他字符返回空，避免误闪。
	match code.substr(0, 1):
		"T": return [2]
		"H": return [1, 1, 1, 1]
		"E": return [1]
		"S": return [1, 1, 1]
		"A": return [1, 2]
		"R": return [1, 2, 1]
		_: return []

func _draw() -> void:
	if not _started or _seq.is_empty():
		return
	var center := size * 0.5
	var item: Dictionary = _seq[_seq_i]
	var col := Color(GOLD, _alpha * 0.92)
	if bool(item["on"]):
		if int(item["units"]) == int(DASH):
			draw_rect(Rect2(center + Vector2(-22, -2.5), Vector2(44, 5)), col)
		else:
			draw_circle(center, 4.0, col)
	# 极淡的载波底座，只帮助定位信号，不携带字母信息。
	draw_line(Vector2(center.x - 34, center.y + 10), Vector2(center.x + 34, center.y + 10),
		Color(GOLD, 0.08 * _alpha), 1.0)
