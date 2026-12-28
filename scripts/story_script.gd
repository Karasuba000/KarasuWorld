class_name StoryScript
extends RefCounted

## 剧情脚本解析器（txt -> 条目序列）
## 格式说明见 docs/剧情脚本格式.md
##
## 头部参数（可自由增减，位于第一条正文之前）：
##   键: 值        或      键 = 值        （键前可加 @；# 开头为注释）
## 正文：
##   <人物名称><人物头衔><人物的台词><该台词的颜色><单独字符的颜色>
##   <跳过间隙><秒数>
##   <停顿><秒数>
##   <其他指令><附属参数>

const COMMAND_ALIASES := {
	"跳过间隙": "skip_gap", "skip_gap": "skip_gap", "skipgap": "skip_gap", "skip": "skip_gap",
	"停顿": "pause", "pause": "pause", "wait": "pause",
	"结束": "end", "end": "end",
	"背景": "bg", "bg": "bg",
	"选项": "choice", "选择": "choice", "choice": "choice",
	"标签": "label", "label": "label",
	"跳转": "jump", "jump": "jump",
	"地点": "location", "场景": "location", "location": "location",
	"立绘": "sprite", "sprite": "sprite",
	"音乐": "bgm", "背景音乐": "bgm", "bgm": "bgm", "music": "bgm",
	"音效": "se", "se": "se", "sfx": "se", "sound": "se",
}

## 常用颜色别名（与 UIKit 调色一致；也支持 #RRGGBB / #RRGGBBAA / 英文颜色名）
const COLOR_ALIASES := {
	"白": "#E9EDF2", "白色": "#E9EDF2",
	"黑": "#000000", "黑色": "#000000",
	"红": "#E5484D", "红色": "#E5484D",
	"蓝": "#4C8FDB", "蓝色": "#4C8FDB",
	"金": "#D9A441", "金色": "#D9A441",
	"灰": "#8590A0", "灰色": "#8590A0",
	"绿": "#6FAE9F", "绿色": "#6FAE9F",
	"紫": "#A78BFA", "紫色": "#A78BFA",
	"橙": "#E08A3C", "橙色": "#E08A3C",
}

## 状态色关键词：默认 / 变淡 / 变亮（台词颜色与单字颜色都能用）
const COLOR_TOKENS := {
	"默认": "default", "default": "default",
	"变淡": "dim", "淡": "dim", "淡化": "dim", "变暗": "dim", "暗淡": "dim", "dim": "dim", "fade": "dim", "faded": "dim",
	"变亮": "bright", "亮": "bright", "高亮": "bright", "bright": "bright", "highlight": "bright",
}
const DEFAULT_TEXT := Color("#E9EDF2")
const DIM_TEXT := Color("#8590A0")
const BRIGHT_TEXT := Color("#FFFFFF")

var source_path := ""
var meta: Dictionary = {}
var entries: Array = []
var errors: Array = []
var warnings: Array = []


static func load_file(path: String) -> StoryScript:
	var doc := StoryScript.new()
	doc.source_path = path
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		doc.errors.append("无法打开剧情文件：" + path)
		return doc
	var text := f.get_as_text()
	f.close()
	return doc._parse(text)


static func parse_text(text: String, path: String = "") -> StoryScript:
	var doc := StoryScript.new()
	doc.source_path = path
	return doc._parse(text)


static func canonical_command(name: String) -> String:
	var key := name.strip_edges()
	if COMMAND_ALIASES.has(key):
		return str(COMMAND_ALIASES[key])
	var lower := key.to_lower()
	if COMMAND_ALIASES.has(lower):
		return str(COMMAND_ALIASES[lower])
	return ""


## 返回颜色关键词的语义（default / dim / bright），不是关键词返回空串
static func color_token(spec: String) -> String:
	var s := spec.strip_edges()
	if COLOR_TOKENS.has(s):
		return str(COLOR_TOKENS[s])
	if COLOR_TOKENS.has(s.to_lower()):
		return str(COLOR_TOKENS[s.to_lower()])
	return ""


## 解析一个颜色值；非法或空返回 null
static func parse_color(spec: String) -> Variant:
	var s := spec.strip_edges()
	if s == "":
		return null
	var tok := color_token(s)
	if tok == "default":
		return DEFAULT_TEXT
	if tok == "dim":
		return DIM_TEXT
	if tok == "bright":
		return BRIGHT_TEXT
	if COLOR_ALIASES.has(s):
		s = str(COLOR_ALIASES[s])
	if Color.html_is_valid(s):
		return Color.html(s)
	var fallback := Color(-1.0, -1.0, -1.0, -1.0)
	var c := Color.from_string(s, fallback)
	if c != fallback:
		return c
	return null


func get_meta_value(keys: Array, default_value: String = "") -> String:
	for k in keys:
		if meta.has(k):
			return str(meta[k])
	return default_value


func has_errors() -> bool:
	return not errors.is_empty()


func line_count() -> int:
	var n := 0
	for e in entries:
		if str(e.get("type", "")) == "line":
			n += 1
	return n


func _parse(text: String) -> StoryScript:
	if text.begins_with("\ufeff"):
		text = text.substr(1)
	text = text.replace("\r\n", "\n").replace("\r", "\n")
	var raw_lines := text.split("\n")
	var in_header := true
	for i in raw_lines.size():
		var lineno := i + 1
		var raw := str(raw_lines[i])
		var trimmed := raw.strip_edges()
		if trimmed == "":
			continue
		if trimmed.begins_with("#") or trimmed.begins_with("//"):
			continue
		if in_header:
			if trimmed == "---" or trimmed == "===":
				in_header = false
				continue
			if trimmed.begins_with("<"):
				in_header = false
			else:
				var parsed_header := _parse_header_line(raw)
				if bool(parsed_header.get("ok", false)):
					meta[str(parsed_header["key"])] = str(parsed_header["value"])
					continue
				# 不是头部参数也不是注释：交给正文解析并报错
				in_header = false
		var line := _strip_comment(raw).strip_edges()
		if line == "":
			continue
		_parse_body_line(line, lineno)
	return self


func _parse_header_line(raw: String) -> Dictionary:
	var s := raw.strip_edges()
	if s.begins_with("@"):
		s = s.substr(1).strip_edges()
	# 支持中文全角冒号 / 等号
	var colon := s.find(":")
	var full_colon := s.find("：")
	if colon < 0 or (full_colon >= 0 and full_colon < colon):
		colon = full_colon
	var eq := s.find("=")
	var full_eq := s.find("＝")
	if eq < 0 or (full_eq >= 0 and full_eq < eq):
		eq = full_eq
	var sep := -1
	if colon >= 0 and eq >= 0:
		sep = mini(colon, eq)
	elif colon >= 0:
		sep = colon
	elif eq >= 0:
		sep = eq
	if sep <= 0:
		return {"ok": false}
	var key := s.substr(0, sep).strip_edges()
	var value := s.substr(sep + 1).strip_edges()
	if key == "" or key.contains("<") or key.contains(">"):
		return {"ok": false}
	if value.length() >= 2:
		var q := value.substr(0, 1)
		if (q == "\"" or q == "'") and value.substr(value.length() - 1, 1) == q:
			value = value.substr(1, value.length() - 2)
	meta[key] = value
	return {"ok": true, "key": key, "value": value}


## 去掉标签外的行尾注释；标签内的 # 原样保留
func _strip_comment(line: String) -> String:
	var out := ""
	var inside := false
	var esc := false
	for i in line.length():
		var ch := line[i]
		if esc:
			out += ch
			esc = false
			continue
		if ch == "\\":
			out += ch
			esc = true
			continue
		if ch == "<":
			inside = true
		elif ch == ">":
			inside = false
		if ch == "#" and not inside:
			break
		out += ch
	return out


func _parse_body_line(line: String, lineno: int) -> void:
	var tags_result := _parse_tags(line)
	if not bool(tags_result.get("ok", false)):
		errors.append("第 %d 行：%s" % [lineno, str(tags_result.get("error", "格式错误"))])
		return
	var fields: Array = tags_result["fields"]
	if fields.is_empty():
		return
	var first := str(fields[0]).strip_edges()
	var canonical := canonical_command(first)
	if canonical != "":
		# <选项><显示文本><目标标签>：连续多条选项会在播放器里拼成一组选择按钮
		if canonical == "choice":
			if fields.size() != 3:
				errors.append("第 %d 行：选项格式应为 <选项><显示文本><目标标签>" % lineno)
				return
			entries.append({
				"type": "choice",
				"name": first,
				"canonical": "choice",
				"text": str(fields[1]).strip_edges(),
				"target": str(fields[2]).strip_edges(),
				"args": [],
				"line": lineno,
			})
			return
		var args: Array = []
		for j in range(1, fields.size()):
			args.append(str(fields[j]).strip_edges())
		entries.append({
			"type": "command",
			"name": first,
			"canonical": canonical,
			"args": args,
			"line": lineno,
		})
		return
	if fields.size() == 5:
		_parse_speech(fields, lineno)
		return
	if fields.size() <= 2:
		if first == "":
			errors.append("第 %d 行：指令名称为空" % lineno)
			return
		var args2: Array = []
		for j in range(1, fields.size()):
			args2.append(str(fields[j]).strip_edges())
		entries.append({
			"type": "command",
			"name": first,
			"canonical": first,
			"args": args2,
			"line": lineno,
		})
		return
	errors.append("第 %d 行：字段数为 %d；台词格式应为 <人物名称><人物头衔><台词><台词颜色><单独字符颜色>" % [lineno, fields.size()])


func _parse_speech(fields: Array, lineno: int) -> void:
	var name := str(fields[0]).strip_edges()
	var title := str(fields[1]).strip_edges()
	var text := str(fields[2]).strip_edges()
	var color_spec := str(fields[3]).strip_edges()
	var char_spec := str(fields[4]).strip_edges()
	var entry := {
		"type": "line",
		"name": name,
		"title": title,
		"text": text,
		"line": lineno,
		"color_spec": color_spec,
		"char_color_spec": char_spec,
		"char_colors": [],
	}
	if color_spec != "":
		# 「默认」留给播放器解析，跟随头部参数里的默认颜色
		if color_token(color_spec) == "default":
			entry["color_token"] = "default"
		else:
			var col: Variant = parse_color(color_spec)
			if col == null:
				errors.append("第 %d 行：台词颜色无法识别「%s」" % [lineno, color_spec])
			else:
				entry["color"] = col
	if char_spec != "":
		var rules: Array = _parse_char_colors(char_spec, text, lineno)
		entry["char_colors"] = rules
	entries.append(entry)


func _parse_char_colors(spec: String, text: String, lineno: int) -> Array:
	var rules: Array = []
	var normalized := spec.replace("，", ",").replace("；", ",").replace(";", ",").replace("｜", ",").replace("|", ",").replace("、", ",")
	for raw_item in normalized.split(","):
		var item := str(raw_item).strip_edges()
		if item == "":
			continue
		var sep := maxi(item.rfind(":"), item.rfind("="))
		if sep <= 0 or sep >= item.length() - 1:
			errors.append("第 %d 行：字符颜色条目格式应为「索引:颜色」或「文本:颜色」，收到「%s」" % [lineno, item])
			continue
		var lhs := item.substr(0, sep).strip_edges()
		var rhs := item.substr(sep + 1).strip_edges()
		var tok := color_token(rhs)
		var col: Variant = parse_color(rhs)
		if col == null:
			errors.append("第 %d 行：字符颜色无法识别「%s」" % [lineno, rhs])
			continue
		var rule_tail := {"color": col, "spec": item}
		if tok != "":
			rule_tail["token"] = tok
		var quoted := false
		if lhs.length() >= 2:
			var q := lhs.substr(0, 1)
			if (q == "\"" or q == "'") and lhs.substr(lhs.length() - 1, 1) == q:
				lhs = lhs.substr(1, lhs.length() - 2)
				quoted = true
		if lhs == "":
			errors.append("第 %d 行：字符颜色索引为空" % lineno)
			continue
		if not quoted:
			if _is_uint(lhs):
				var idx := lhs.to_int()
				if idx < 1:
					errors.append("第 %d 行：字符位置从 1 开始计数，收到 %d" % [lineno, idx])
					continue
				if idx > text.length():
					warnings.append("第 %d 行：字符位置 %d 超出该句长度 %d，已忽略" % [lineno, idx, text.length()])
					continue
				rules.append(_with_color_key({"kind": "index", "index": idx - 1}, rule_tail))
				continue
			var dash := lhs.find("-")
			if dash > 0:
				var a := lhs.substr(0, dash).strip_edges()
				var b := lhs.substr(dash + 1).strip_edges()
				if _is_uint(a) and _is_uint(b):
					var ia := a.to_int()
					var ib := b.to_int()
					if ia < 1 or ib < 1 or ib < ia:
						errors.append("第 %d 行：字符区间无效「%s」" % [lineno, lhs])
						continue
					if ia > text.length():
						warnings.append("第 %d 行：字符区间 %s 超出该句长度 %d，已忽略" % [lineno, lhs, text.length()])
						continue
					ib = mini(ib, text.length())
					rules.append(_with_color_key({"kind": "range", "start": ia - 1, "end": ib - 1}, rule_tail))
					continue
		# 文本索引
		rules.append(_with_color_key({"kind": "text", "text": lhs}, rule_tail))
	return rules


func _with_color_key(base: Dictionary, tail: Dictionary) -> Dictionary:
	for k in tail.keys():
		base[k] = tail[k]
	return base


func _parse_tags(line: String) -> Dictionary:
	var fields: Array = []
	var n := line.length()
	var i := 0
	while i < n:
		var ch := line[i]
		if ch == " " or ch == "\t":
			i += 1
			continue
		if ch != "<":
			return {"ok": false, "error": "标签外出现多余字符「%s」" % line.substr(i, 12)}
		i += 1
		var buf := ""
		var closed := false
		while i < n:
			var c := line[i]
			if c == "\\" and i + 1 < n:
				var nx := line[i + 1]
				if nx == "n":
					buf += "\n"
				elif nx == "t":
					buf += "\t"
				elif nx == "<" or nx == ">" or nx == "\\" or nx == "#":
					buf += nx
				else:
					buf += "\\" + nx
				i += 2
				continue
			if c == ">":
				closed = true
				i += 1
				break
			buf += c
			i += 1
		if not closed:
			return {"ok": false, "error": "标签未闭合（缺少 >）"}
		fields.append(buf.strip_edges())
	return {"ok": true, "fields": fields}


func _is_uint(s: String) -> bool:
	if s == "":
		return false
	for i in s.length():
		var c := s[i]
		if c < "0" or c > "9":
			return false
	return true