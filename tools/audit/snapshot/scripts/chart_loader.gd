class_name ChartLoader
extends RefCounted

## 谱面加载：目录曲目（song.json + chart_*.json）与 karazip 包统一入口
## 音符格式 {"t": 秒（相对音频起点）, "lane": 0..3, "type": "tap"}
## 判定时刻 = t + 全局偏移 offset（偏移只影响游玩，不改谱面）

## 曲目里某难度的谱面在包内/目录内的相对路径
static func chart_entry(song: Dictionary, diff: String) -> String:
	var diffs: Dictionary = song.get("difficulties", {})
	if not diffs.has(diff):
		return ""
	var d = diffs[diff]
	if not (d is Dictionary):
		return ""
	return str(d.get("chart", ""))

static func difficulty_list(song: Dictionary) -> Array:
	var out: Array = []
	var diffs: Dictionary = song.get("difficulties", {})
	for diff in ["ez", "hd", "in", "ex"]:
		if diffs.has(diff):
			out.append(diff)
	for diff in diffs.keys():
		if not out.has(diff):
			out.append(diff)
	return out

## 读谱面原始 JSON（编辑器用）：{ok, notes: Array[Dictionary], bpm, offset, error}
static func load_chart_raw(song: Dictionary, diff: String) -> Dictionary:
	var entry := chart_entry(song, diff)
	var text := ""
	if entry == "":
		return {"ok": false, "notes": [], "bpm": float(song.get("bpm", 120.0)), "offset": 0.0, "error": "难度不存在"}
	if str(song.get("source", "")) == "karazip":
		text = Karazip.read_text(str(song.get("karazip", "")), entry)
	else:
		var path := str(song.get("dir", "")).path_join(entry)
		if not FileAccess.file_exists(path):
			return {"ok": false, "notes": [], "bpm": float(song.get("bpm", 120.0)), "offset": 0.0, "error": "谱面缺失: " + path}
		text = FileAccess.get_file_as_string(path)
	if text.strip_edges() == "":
		return {"ok": false, "notes": [], "bpm": float(song.get("bpm", 120.0)), "offset": 0.0, "error": "谱面为空"}
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {"ok": false, "notes": [], "bpm": float(song.get("bpm", 120.0)), "offset": 0.0, "error": "谱面 JSON 非法"}
	var chart: Dictionary = parsed
	return {
		"ok": true,
		"notes": normalize_notes(chart.get("notes", [])),
		"layers": ChartDoc.normalize_layers(chart.get("layers", [])),
		"effects": normalize_effects(chart.get("effects", [])),
		"motion": normalize_motion(chart.get("motion", {})),
		"hp": chart.get("hp", {}),
		"hp_events": normalize_hp_events(chart.get("hp_events", [])),
		"bpm": float(chart.get("bpm", song.get("bpm", 120.0))),
		"bpm_changes": normalize_bpm_changes(chart.get("bpm_changes", [])),
		"offset": float(chart.get("offset", 0.0)),
		"error": "",
	}

## 0.9.2：变 BPM。谱面里可写 {"t": 秒, "bpm": 数值}，按时间升序生效。
static func normalize_bpm_changes(raw_changes) -> Array:
	var out: Array = []
	if not (raw_changes is Array):
		return out
	for raw in raw_changes:
		if not (raw is Dictionary) or not raw.has("t") or not raw.has("bpm"):
			continue
		var b := clampf(float(raw["bpm"]), 20.0, 400.0)
		if b <= 0.0:
			continue
		out.append({
			"t": snappedf(maxf(float(raw["t"]), 0.0), 0.001),
			"bpm": snappedf(b, 0.001),
		})
	out.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	return out

static func load_bpm_changes(song: Dictionary, diff: String) -> Array:
	var raw := load_chart_raw(song, diff)
	if not bool(raw["ok"]):
		return []
	return raw.get("bpm_changes", [])

## HMS 运动数据：{spaces: Array, tracks: Array}
## 不在加载时生成默认 stage/chart/lane，交给 MotionChartAdapter 统一补齐，
## 这样旧谱面没有 motion 字段也能正常工作。
static func normalize_motion(raw) -> Dictionary:
	var out := {"spaces": [], "tracks": []}
	if not (raw is Dictionary):
		return out
	var spaces = raw.get("spaces", [])
	if spaces is Array:
		for item in spaces:
			if not (item is Dictionary) or str(item.get("id", "")).strip_edges() == "":
				continue
			out["spaces"].append(item.duplicate(true))
			if out["spaces"].size() >= 256:
				break
	var tracks = raw.get("tracks", [])
	if tracks is Array:
		for item in tracks:
			if not (item is Dictionary):
				continue
			var target := str(item.get("target", item.get("target_id", ""))).strip_edges()
			var tid := str(item.get("id", "")).strip_edges()
			# 没有 target 的轨道是「音符局部轨道」，由 note.motion.track 引用。
			if target == "" and tid == "":
				continue
			out["tracks"].append(item.duplicate(true))
			if out["tracks"].size() >= 512:
				break
	return out

static func normalize_note_motion(raw) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var out := {}
	var space := str(raw.get("space", raw.get("motion_space_id", ""))).strip_edges()
	var track := str(raw.get("track", raw.get("motion_track_id", ""))).strip_edges()
	if space != "":
		out["space"] = space
	if track != "":
		out["track"] = track
	return out

static func load_motion(song: Dictionary, diff: String) -> Dictionary:
	var raw := load_chart_raw(song, diff)
	if not bool(raw["ok"]):
		return {"spaces": [], "tracks": []}
	return raw.get("motion", {"spaces": [], "tracks": []})

## 游玩用：带运行时状态（hit/grade）的音符数组
static func load_chart(song: Dictionary, diff: String) -> Array:
	var raw := load_chart_raw(song, diff)
	if not bool(raw["ok"]):
		push_warning("谱面加载失败: %s (%s)" % [diff, str(raw["error"])])
		return []
	var notes: Array = []
	for n in raw["notes"]:
		var note := {
			"t": float(n["t"]),
			"lane": int(n["lane"]),
			"type": str(n.get("type", "tap")),
			"forbidden": bool(n.get("forbidden", false)),
			"motion": (n.get("motion", {}) as Dictionary).duplicate(true),
			"hit": false,
			"grade": "",
			"delta_ms": 0.0,
			"tag": "",
		}
		if n.has("end"):
			note["end"] = float(n["end"])
		notes.append(note)
	notes.sort_custom(func(a, b): return a["t"] < b["t"])
	return notes

## 谱面特效事件：
## {"t": 秒, "type": "shake|flash|zoom|blackout|rotate|glitch|flip|notify|text|vignette",
##  "strength": 0.05..1, "duration": 0.08..3, "text": 可选文字}
const EFFECT_TYPES := [
	"shake", "flash", "zoom", "blackout", "rotate", "glitch", "flip",
	"invert", "camera", "bass_drop", "dialogue", "text", "notify", "vignette", "window", "edge",
	"chromatic", "grayscale", "fisheye", "no_signal",
]

static func normalize_effects(raw_effects) -> Array:
	var out: Array = []
	if not (raw_effects is Array):
		return out
	for raw in raw_effects:
		if not (raw is Dictionary) or not raw.has("t"):
			continue
		var typ := str(raw.get("type", "shake"))
		if typ not in EFFECT_TYPES:
			continue
		var e := {
			"t": snappedf(maxf(float(raw["t"]), 0.0), 0.001),
			"type": typ,
			"strength": clampf(float(raw.get("strength", 0.5)), 0.05, 1.0),
			"duration": clampf(float(raw.get("duration", 0.4)), 0.08, 12.0),
		}
		if raw.has("text"):
			e["text"] = str(raw["text"]).substr(0, 40)
		var layer_id := str(raw.get("layer", "")).strip_edges()
		if layer_id != "":
			e["layer"] = layer_id.substr(0, 32)
		out.append(e)
	out.sort_custom(func(a, b): return a["t"] < b["t"])
	return out

## 读取谱面特效（游玩端用）
static func load_effects(song: Dictionary, diff: String) -> Array:
	var raw := load_chart_raw(song, diff)
	return raw.get("effects", []) if bool(raw.get("ok", false)) else []

## 清洗外部谱面：只保留合法音符、按时间排序、丢弃重复的 (t, lane)
static func normalize_notes(raw_notes) -> Array:
	var out: Array = []
	if not (raw_notes is Array):
		return out
	var seen := {}
	for raw in raw_notes:
		if not (raw is Dictionary) or not raw.has("t") or not raw.has("lane"):
			continue
		var t := maxf(float(raw["t"]), 0.0)
		var lane := clampi(int(raw["lane"]), 0, Karazip.LANE_COUNT - 1)
		var key := "%d_%.3f" % [lane, t]
		if seen.has(key):
			continue
		seen[key] = true
		var n := {"t": snappedf(t, 0.001), "lane": lane}
		if bool(raw.get("forbidden", false)):
			n["forbidden"] = true
		var typ := str(raw.get("type", "tap"))
		n["type"] = typ if typ in ["tap", "hold", "catch"] else "tap"
		var motion := normalize_note_motion(raw.get("motion", {}))
		if not motion.is_empty():
			n["motion"] = motion
		if raw.has("hp"):
			n["hp"] = snappedf(float(raw["hp"]), 0.01)
		if raw.has("hp_miss"):
			n["hp_miss"] = snappedf(float(raw["hp_miss"]), 0.01)
		# 分层 / 单键扩展参数：缺省不写，旧谱面结果不变
		var layer_id := str(raw.get("layer", "")).strip_edges()
		if layer_id != "" and layer_id != ChartDoc.MAIN_LAYER_ID:
			n["layer"] = layer_id
		var pos = raw.get("pos", null)
		if pos is Dictionary:
			var px := float(pos.get("x", 0.0))
			var py := float(pos.get("y", 0.0))
			if absf(px) > 0.0001 or absf(py) > 0.0001:
				n["pos"] = {"x": snappedf(px, 0.001), "y": snappedf(py, 0.001)}
		for fkey in ["rot", "scale", "alpha", "speed"]:
			if raw.has(fkey):
				var fv := float(raw[fkey])
				var fdef := 1.0 if fkey != "rot" else 0.0
				if fkey == "speed":
					fv = clampf(fv, ChartDoc.MIN_SPEED, ChartDoc.MAX_SPEED)
				if absf(fv - fdef) > 0.0001:
					n[fkey] = snappedf(fv, 0.001)
		var mv = raw.get("move", null)
		if mv is Dictionary:
			var from_l := clampi(int(mv.get("from_lane", lane)), 0, Karazip.LANE_COUNT - 1)
			var to_l := clampi(int(mv.get("to_lane", lane)), 0, Karazip.LANE_COUNT - 1)
			if from_l != to_l:
				n["move"] = {
					"from_lane": from_l,
					"to_lane": to_l,
					"t0": snappedf(float(mv.get("t0", t)), 0.001),
					"t1": snappedf(float(mv.get("t1", t)), 0.001),
					"easing": str(mv.get("easing", "linear")),
				}
		var anim = raw.get("anim", null)
		if anim is Dictionary and not (anim as Dictionary).is_empty():
			n["anim"] = (anim as Dictionary).duplicate(true)
		if n["type"] == "hold":
			var end_t := float(raw.get("end", t + 0.5))
			n["end"] = snappedf(maxf(end_t, t + 0.12), 0.001)
		out.append(n)
	out.sort_custom(func(a, b):
		if is_equal_approx(a["t"], b["t"]):
			return a["lane"] < b["lane"]
		return a["t"] < b["t"])
	return out

## 血日关：血量全部走谱面数据，不再写死在脚本里。
## hp: {start, max, hit, miss, forbidden_press, forbidden_pass, drain}
## hp_events: [{"t": 秒, "type": "add|set|drain|max", "value": 数值}]
const HP_DEFAULTS := {
	"start": 100.0,
	"max": 100.0,
	"hit": 0.9,             # 普通键命中回复
	"miss": -2.4,           # 普通键漏掉
	"forbidden_press": -12.0,  # 误按「不能按」
	"forbidden_pass": -4.0,    # 放过「不能按」
	"drain": 0.10,          # 每秒自然流失
}
## 边缘红光：误按时的强度与淡出时长（也可用 effects 里的 "edge" 事件单独触发）
const EDGE_DEFAULTS := {
	"edge_strength": 0.38,
	"edge_duration": 2.4,
}
const HP_EVENT_TYPES := ["add", "set", "drain", "max"]

static func normalize_hp_events(raw_events) -> Array:
	var out: Array = []
	if not (raw_events is Array):
		return out
	for raw in raw_events:
		if not (raw is Dictionary) or not raw.has("t"):
			continue
		var typ := str(raw.get("type", "add"))
		if typ not in HP_EVENT_TYPES:
			continue
		out.append({
			"t": snappedf(maxf(float(raw["t"]), 0.0), 0.001),
			"type": typ,
			"value": snappedf(float(raw.get("value", 0.0)), 0.01),
		})
	out.sort_custom(func(a, b): return a["t"] < b["t"])
	return out

## 游玩端读血量配置（歌曲级兜底：旧曲目只有 song.json 的 hp_drain）
static func load_hp(song: Dictionary, diff: String) -> Dictionary:
	var cfg: Dictionary = HP_DEFAULTS.duplicate()
	var raw := load_chart_raw(song, diff)
	var src: Dictionary = raw.get("hp", {}) if raw.get("hp", null) is Dictionary else {}
	for k in HP_DEFAULTS.keys():
		if src.has(k):
			cfg[k] = float(src[k])
	for k in EDGE_DEFAULTS.keys():
		cfg[k] = float(src.get(k, EDGE_DEFAULTS[k]))
	if not src.has("drain") and song.has("hp_drain"):
		cfg["drain"] = float(song["hp_drain"])
	return {
		"start": maxf(float(cfg["start"]), 0.0),
		"max": maxf(float(cfg["max"]), 1.0),
		"hit": float(cfg["hit"]),
		"miss": float(cfg["miss"]),
		"forbidden_press": float(cfg["forbidden_press"]),
		"forbidden_pass": float(cfg["forbidden_pass"]),
		"drain": float(cfg["drain"]),
		"edge_strength": clampf(float(cfg["edge_strength"]), 0.02, 1.0),
		"edge_duration": clampf(float(cfg["edge_duration"]), 0.1, 8.0),
		"events": raw.get("hp_events", []),
	}

## 谱面 JSON 文本（统一格式，编辑器保存用）
static func chart_to_text(notes: Array, bpm: float, offset := 0.0, effects: Array = [], hp: Dictionary = {}, hp_events: Array = [], bpm_changes: Array = [], motion: Dictionary = {}, layers: Array = []) -> String:
	var clean: Array = []
	for n in normalize_notes(notes):
		clean.append(n)
	var data := {
		"format": Karazip.CHART_FORMAT,
		"version": Karazip.VERSION,
		"bpm": snappedf(bpm, 0.001),
		"offset": snappedf(offset, 0.001),
		"notes": clean,
		"effects": normalize_effects(effects),
	}
	if not layers.is_empty():
		data["layers"] = ChartDoc.normalize_layers(layers)
	if not motion.is_empty():
		var m := normalize_motion(motion)
		if not (m["spaces"] as Array).is_empty() or not (m["tracks"] as Array).is_empty():
			data["motion"] = m
	if not hp.is_empty():
		var h := {}
		for k in HP_DEFAULTS.keys():
			h[k] = snappedf(float(hp.get(k, HP_DEFAULTS[k])), 0.01)
		for k in EDGE_DEFAULTS.keys():
			h[k] = snappedf(float(hp.get(k, EDGE_DEFAULTS[k])), 0.01)
		data["hp"] = h
	if not hp_events.is_empty():
		data["hp_events"] = normalize_hp_events(hp_events)
	if not bpm_changes.is_empty():
		data["bpm_changes"] = normalize_bpm_changes(bpm_changes)
	return JSON.stringify(data, "  ")

## 写回目录形态的谱面文件
static func save_chart_file(song_dir: String, rel_path: String, notes: Array, bpm: float, offset := 0.0) -> bool:
	var path := song_dir.path_join(rel_path)
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("谱面写入失败: " + path)
		return false
	f.store_string(chart_to_text(notes, bpm, offset))
	f.close()
	return true

## 音频路径（目录曲目）；karazip 用 load_audio，这里仅目录用
static func audio_path(song: Dictionary) -> String:
	return str(song.get("dir", "")).path_join(str(song.get("audio", "")))

## 加载音频文件：导出包里源文件会被导入系统替换成 .import 重映射，
## 所以先走 load()（会自动找 .mp3str/.oggvorbisstr），只有 load 失败才回退读源字节。
static func load_audio_file(path: String) -> AudioStream:
	if path == "":
		return null
	# 直接 load()：导出包里源文件被 .import 重映射，load 会去找 .mp3str/.oggvorbisstr
	var stream: AudioStream = load(path)
	if stream != null:
		return stream
	if not FileAccess.file_exists(path):
		return null
	return Karazip.audio_from_bytes(FileAccess.get_file_as_bytes(path), path)

## 加载音频（目录或包内）
static func load_audio(song: Dictionary) -> AudioStream:
	if str(song.get("source", "")) == "karazip":
		return Karazip.load_audio(str(song.get("karazip", "")), str(song.get("audio", "")))
	return load_audio_file(audio_path(song))
