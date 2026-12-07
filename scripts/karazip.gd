class_name Karazip
extends RefCounted

## .karazip —— 独立谱面包格式（zip 容器）
##
## 目录结构（v1）：
##   manifest.json        必需，曲目元数据 + 判定参数 + 难度表 + 文件清单
##   charts/<难度>.json   必需，每个难度一份
##   audio/<文件>         必需，wav / ogg / mp3
##   cover.png            可选，曲绘
##
## manifest.json：
## {
##   "format": "karazip", "version": 1, "created_by": "wuyu-world 0.2",
##   "song": {
##     "id": "song_id", "title": "曲名", "artist": "作者",
##     "bpm": 120, "duration": 107.0, "approach": 1.2,
##     "audio": "audio/song.wav",
##     "judge": {"perfect_ms": 45, "good_ms": 100},
##     "difficulties": {"ez": {"chart": "charts/ez.json", "level": 3}},
##     "cover": "cover.png"
##   }
## }
##
## charts/x.json：
## { "format": "karazip-chart", "version": 1, "bpm": 120, "offset": 0.0,
##   "notes": [{"t": 1.0, "lane": 0, "type": "tap"}] }

const FORMAT := "karazip"
const CHART_FORMAT := "karazip-chart"
const VERSION := 1
const EXT := "karazip"
const MANIFEST := "manifest.json"
const CREATED_BY := "wuyu-world 0.2"
const LANE_COUNT := 4

# ---------------- 读取 ----------------

static func is_karazip(path: String) -> bool:
	return path.get_extension().to_lower() == EXT

## 打开并读全部文件（小谱面包够用）；返回 {ok, error, files: Dictionary[String, PackedByteArray]}
static func read_all(path: String) -> Dictionary:
	var out := {"ok": false, "error": "", "files": {}}
	var rd := ZIPReader.new()
	var err := rd.open(path)
	if err != OK:
		out["error"] = "无法打开压缩包（错误码 %d）。" % err
		return out
	var files := {}
	for name in rd.get_files():
		if name.ends_with("/"):
			continue
		files[name] = rd.read_file(name)
	rd.close()
	out["ok"] = true
	out["files"] = files
	return out

## 只读 manifest + 文件列表（不读音频，打开曲库时用，省内存）
static func read_manifest(path: String) -> Dictionary:
	var out := {"ok": false, "error": "", "manifest": {}, "files": []}
	var rd := ZIPReader.new()
	var err := rd.open(path)
	if err != OK:
		out["error"] = "无法打开压缩包（错误码 %d）。" % err
		return out
	var files: Array = []
	for name in rd.get_files():
		if name.ends_with("/"):
			continue
		files.append(name)
	var body := ""
	if rd.file_exists(MANIFEST):
		body = rd.read_file(MANIFEST).get_string_from_utf8()
	rd.close()
	if body == "":
		out["error"] = "缺少 manifest.json。"
		return out
	var parsed = JSON.parse_string(body)
	if parsed is not Dictionary:
		out["error"] = "manifest.json 不是合法的 JSON。"
		return out
	var man: Dictionary = parsed
	if str(man.get("format", "")) != FORMAT:
		out["error"] = "不是有效的 karazip 曲包（format=%s）。" % str(man.get("format", "空"))
		return out
	if int(man.get("version", 0)) > VERSION:
		out["error"] = "曲包版本 %d 高于本程序支持的版本 %d。" % [int(man.get("version", 0)), VERSION]
		return out
	out["ok"] = true
	out["manifest"] = man
	out["files"] = files
	return out

## manifest.song → 曲库条目（带 source/karazip 路径）
static func to_song_dict(path: String) -> Dictionary:
	var read := read_manifest(path)
	if not bool(read["ok"]):
		push_warning("karazip 读取失败: " + path + " · " + str(read["error"]))
		return {}
	var man: Dictionary = read["manifest"]
	if not (man.get("song", null) is Dictionary):
		push_warning("karazip manifest 缺少 song: " + path)
		return {}
	var song: Dictionary = (man["song"] as Dictionary).duplicate(true)
	song["source"] = "karazip"
	song["karazip"] = path
	song["dir"] = path
	if not song.has("id"):
		song["id"] = path.get_file().get_basename()
	return song

## 读包内某个文件的文本
static func read_text(path: String, entry: String) -> String:
	var read := read_all(path)
	if not bool(read["ok"]):
		return ""
	var files: Dictionary = read["files"]
	if not files.has(entry):
		return ""
	return (files[entry] as PackedByteArray).get_string_from_utf8()

## 读包内音频 → AudioStream（wav 手工解码，ogg/mp3 用引擎解码器）
static func load_audio(path: String, entry: String) -> AudioStream:
	var read := read_all(path)
	if not bool(read["ok"]):
		return null
	var files: Dictionary = read["files"]
	if not files.has(entry):
		return null
	return audio_from_bytes(files[entry], entry)

static func audio_from_bytes(bytes: PackedByteArray, entry: String) -> AudioStream:
	match entry.get_extension().to_lower():
		"wav":
			return wav_from_bytes(bytes)
		"ogg":
			return AudioStreamOggVorbis.load_from_buffer(bytes)
		"mp3":
			return AudioStreamMP3.load_from_buffer(bytes)
	return null

## 手工解析 RIFF/WAVE → AudioStreamWAV（16bit/8bit 直读，24/32bit 转 16bit）
static func wav_from_bytes(bytes: PackedByteArray) -> AudioStreamWAV:
	if bytes.size() < 44:
		return null
	if bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	if bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
		return null
	var pos := 12
	var fmt_ok := false
	var channels := 1
	var rate := 44100
	var bits := 16
	var audio_format := 1
	var data_bytes := PackedByteArray()
	while pos + 8 <= bytes.size():
		var cid := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var csize := int(bytes.decode_u32(pos + 4))
		var body := pos + 8
		if body + csize > bytes.size():
			break
		if cid == "fmt ":
			if csize >= 16:
				audio_format = int(bytes.decode_u16(body))
				channels = int(bytes.decode_u16(body + 2))
				rate = int(bytes.decode_u32(body + 4))
				bits = int(bytes.decode_u16(body + 14))
				fmt_ok = true
		elif cid == "data":
			data_bytes = bytes.slice(body, body + csize)
		pos = body + csize + (csize % 2)
	if not fmt_ok or data_bytes.is_empty():
		return null
	var st := AudioStreamWAV.new()
	st.mix_rate = maxi(rate, 8000)
	st.stereo = channels >= 2
	if audio_format == 3 and bits == 32:
		# float32 → 16bit
		data_bytes = _float32_to_pcm16(data_bytes)
		bits = 16
	elif bits == 24:
		data_bytes = _pcm24_to_pcm16(data_bytes)
		bits = 16
	elif bits == 32:
		data_bytes = _pcm32_to_pcm16(data_bytes)
		bits = 16
	st.format = AudioStreamWAV.FORMAT_8_BITS if bits == 8 else AudioStreamWAV.FORMAT_16_BITS
	st.data = data_bytes
	return st

static func _pcm24_to_pcm16(src: PackedByteArray) -> PackedByteArray:
	var frames := int(src.size() / 3)
	var out := PackedByteArray()
	out.resize(frames * 2)
	for i in frames:
		var b0 := src[i * 3]
		var b1 := src[i * 3 + 1]
		var b2 := src[i * 3 + 2]
		var v := b0 | (b1 << 8) | (b2 << 16)
		if v & 0x800000:
			v -= 0x1000000
		var s := clampi(int(v / 256), -32768, 32767)
		out.encode_s16(i * 2, s)
	return out

static func _pcm32_to_pcm16(src: PackedByteArray) -> PackedByteArray:
	var frames := int(src.size() / 4)
	var out := PackedByteArray()
	out.resize(frames * 2)
	for i in frames:
		var v := int(src.decode_s32(i * 4))
		out.encode_s16(i * 2, clampi(int(v / 65536), -32768, 32767))
	return out

static func _float32_to_pcm16(src: PackedByteArray) -> PackedByteArray:
	var frames := int(src.size() / 4)
	var out := PackedByteArray()
	out.resize(frames * 2)
	for i in frames:
		var v := src.decode_float(i * 4)
		out.encode_s16(i * 2, clampi(int(v * 32767.0), -32768, 32767))
	return out

# ---------------- 校验 ----------------

## 校验包完整性与谱面数据；返回 {ok, errors: Array[String], warnings: Array[String], stats: Dictionary}
static func validate(path: String) -> Dictionary:
	var res := {"ok": true, "errors": [], "warnings": [], "stats": {}}
	var errors: Array = res["errors"]
	var warnings: Array = res["warnings"]
	if not FileAccess.file_exists(path):
		errors.append("文件不存在：" + path)
		res["ok"] = false
		return res
	var rd := ZIPReader.new()
	if rd.open(path) != OK:
		errors.append("无法打开压缩包。")
		res["ok"] = false
		return res
	var listed: Array = []
	for n in rd.get_files():
		if not n.ends_with("/"):
			listed.append(n)
	rd.close()

	var man_res := read_manifest(path)
	if not bool(man_res["ok"]):
		errors.append(str(man_res["error"]))
		res["ok"] = false
		return res
	var man: Dictionary = man_res["manifest"]
	var song = man.get("song", null)
	if not (song is Dictionary):
		errors.append("manifest 缺少 song 对象。")
		res["ok"] = false
		return res
	var s: Dictionary = song

	# 必需字段
	for key in ["id", "title", "audio"]:
		if str(s.get(key, "")).strip_edges() == "":
			errors.append("song.%s 缺失。" % key)
	if not s.has("difficulties") or not (s["difficulties"] is Dictionary) or (s["difficulties"] as Dictionary).is_empty():
		errors.append("song.difficulties 缺失或为空。")
	if float(s.get("bpm", 0.0)) <= 0.0:
		warnings.append("bpm 非正数，编辑器网格将不可用")
	if float(s.get("duration", 0.0)) <= 0.0:
		warnings.append("duration 非正数")

	# 文件存在性
	var audio_entry := str(s.get("audio", ""))
	if audio_entry != "" and not listed.has(audio_entry):
		errors.append("音频缺失：" + audio_entry)
	if audio_entry != "" and audio_entry.get_extension().to_lower() not in ["wav", "ogg", "mp3"]:
		errors.append("音频格式不受支持：" + audio_entry)
	var cover := str(s.get("cover", ""))
	if cover != "" and not listed.has(cover):
		warnings.append("cover 声明的文件不存在：" + cover)

	# 谱面
	var total_notes := 0
	var diffs: Dictionary = s.get("difficulties", {})
	for diff in diffs.keys():
		var d = diffs[diff]
		if not (d is Dictionary):
			errors.append("difficulties.%s 不是对象" % diff)
			continue
		var chart_entry := str(d.get("chart", ""))
		if chart_entry == "":
			errors.append("difficulties.%s.chart 缺失" % diff)
			continue
		if not listed.has(chart_entry):
			errors.append("谱面缺失：" + chart_entry)
			continue
		var chart_res := _validate_chart(read_text(path, chart_entry), diff)
		total_notes += int(chart_res["notes"])
		for e in chart_res["errors"]:
			errors.append(e)
		for w in chart_res["warnings"]:
			warnings.append(w)
	res["stats"] = {
		"files": listed.size(),
		"diffs": diffs.size(),
		"notes": total_notes,
		"size": _file_size(path),
	}
	res["ok"] = errors.is_empty()
	return res

static func _validate_chart(text: String, diff: String) -> Dictionary:
	var out := {"notes": 0, "errors": [], "warnings": []}
	if text.strip_edges() == "":
		out["errors"].append("谱面为空：" + diff)
		return out
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		out["errors"].append("谱面 JSON 非法：" + diff)
		return out
	var chart: Dictionary = parsed
	if chart.has("format") and str(chart.get("format")) != CHART_FORMAT:
		out["errors"].append("谱面 format 非法：" + diff)
	var raw_notes = chart.get("notes", [])
	if not (raw_notes is Array):
		out["errors"].append("谱面 notes 不是数组：" + diff)
		return out
	var notes: Array = raw_notes
	out["notes"] = notes.size()
	var last_t := -1.0
	var problems := 0
	for i in notes.size():
		var n = notes[i]
		if not (n is Dictionary):
			problems += 1
			continue
		if not n.has("t") or not n.has("lane"):
			problems += 1
			continue
		var t := float(n["t"])
		var lane := int(n["lane"])
		if t < 0.0:
			problems += 1
		if lane < 0 or lane >= LANE_COUNT:
			problems += 1
		if t + 0.0001 < last_t:
			out["warnings"].append("谱面未按时间排序: " + diff)
		last_t = maxf(last_t, t)
	if problems > 0:
		out["errors"].append("谱面 %s 有 %d 个非法音符" % [diff, problems])
	out["notes"] = notes.size() - problems
	return out

# ---------------- 写入 ----------------

## 写包：files = {包内路径: PackedByteArray}，manifest 会被序列化写入
static func save(out_path: String, manifest: Dictionary, files: Dictionary) -> Dictionary:
	var dir := out_path.get_base_dir()
	if dir != "" and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var pk := ZIPPacker.new()
	var err := pk.open(out_path, ZIPPacker.APPEND_CREATE)
	if err != OK:
		return {"ok": false, "error": "无法创建曲包（错误码 %d）。" % err, "path": out_path}
	var manifest_copy := manifest.duplicate(true)
	manifest_copy["format"] = FORMAT
	manifest_copy["version"] = VERSION
	manifest_copy["created_by"] = str(manifest_copy.get("created_by", CREATED_BY))
	pk.start_file(MANIFEST)
	pk.write_file(JSON.stringify(manifest_copy, "  ").to_utf8_buffer())
	pk.close_file()
	for name in files.keys():
		var entry := str(name)
		if entry == MANIFEST or entry == "" or entry.ends_with("/"):
			continue
		pk.start_file(entry)
		var body = files[name]
		if body is String:
			pk.write_file(str(body).to_utf8_buffer())
		else:
			pk.write_file(body as PackedByteArray)
		pk.close_file()
	pk.close()
	return {"ok": true, "error": "", "path": out_path}

## 把一个目录形态的曲目（song.json + chart + audio）打成 karazip
static func pack_song_dir(song_dir: String, out_path: String) -> Dictionary:
	var meta_path := song_dir.path_join("song.json")
	if not FileAccess.file_exists(meta_path):
		return {"ok": false, "error": "缺少 song.json：" + meta_path}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not (parsed is Dictionary):
		return {"ok": false, "error": "song.json 解析失败。"}
	var meta: Dictionary = parsed
	var files := {}
	var audio_rel := str(meta.get("audio", ""))
	if audio_rel == "" or not FileAccess.file_exists(song_dir.path_join(audio_rel)):
		return {"ok": false, "error": "音频缺失：" + audio_rel}
	files[audio_rel] = FileAccess.get_file_as_bytes(song_dir.path_join(audio_rel))
	var diffs: Dictionary = meta.get("difficulties", {})
	for diff in diffs.keys():
		var d = diffs[diff]
		if not (d is Dictionary):
			continue
		var chart_rel := str(d.get("chart", ""))
		if chart_rel == "" or not FileAccess.file_exists(song_dir.path_join(chart_rel)):
			return {"ok": false, "error": "谱面缺失：" + chart_rel}
		files[chart_rel] = FileAccess.get_file_as_bytes(song_dir.path_join(chart_rel))
	if meta.has("cover") and str(meta["cover"]) != "":
		var cover_rel := str(meta["cover"])
		if FileAccess.file_exists(song_dir.path_join(cover_rel)):
			files[cover_rel] = FileAccess.get_file_as_bytes(song_dir.path_join(cover_rel))
	var manifest := {"song": meta}
	return save(out_path, manifest, files)

## 从包导出成目录形态（调试/给上帝视角用）
static func extract(path: String, out_dir: String) -> Dictionary:
	var read := read_all(path)
	if not bool(read["ok"]):
		return {"ok": false, "error": str(read["error"]), "count": 0}
	var files: Dictionary = read["files"]
	if not DirAccess.dir_exists_absolute(out_dir):
		DirAccess.make_dir_recursive_absolute(out_dir)
	var man: Dictionary = read_manifest(path)["manifest"]
	var song: Dictionary = man.get("song", {})
	var count := 0
	for name in files.keys():
		var target := out_dir.path_join(str(name))
		var d := target.get_base_dir()
		if not DirAccess.dir_exists_absolute(d):
			DirAccess.make_dir_recursive_absolute(d)
		var f := FileAccess.open(target, FileAccess.WRITE)
		if f == null:
			continue
		f.store_buffer(files[name])
		f.close()
		count += 1
	if not song.is_empty():
		var f2 := FileAccess.open(out_dir.path_join("song.json"), FileAccess.WRITE)
		if f2 != null:
			f2.store_string(JSON.stringify(song, "\t"))
			f2.close()
	return {"ok": true, "error": "", "count": count}

# ---------------- 工具 ----------------

## 音频时长（秒）：wav 直接算，ogg/mp3 用引擎加载后取长度
static func audio_length(path: String, entry: String) -> float:
	var st := load_audio(path, entry)
	return st.get_length() if st != null else 0.0

static func _file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var n := f.get_length()
	f.close()
	return n
