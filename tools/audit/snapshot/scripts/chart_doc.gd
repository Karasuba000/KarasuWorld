class_name ChartDoc
extends RefCounted

## 分层谱面文档模型：一份谱面 = 若干图层复合而成。
## 图层类型：
##   notes 主谱层：承载 tap / hold / catch 音符，决定判定内容
##   speed 变速层：自带 speed 倍率（滚动速度），判定时刻仍按绝对秒
##   fx    特效层：特效与运动轨道（HMS）挂在这一层
##   meta  其他层：预留（台词 / 音效等）
## 老谱面没有 layers 字段时自动补一个主谱层，不改旧数据。

const TYPE_NOTES := "notes"
const TYPE_SPEED := "speed"
const TYPE_FX := "fx"
const TYPE_META := "meta"

const LAYER_TYPES := ["notes", "speed", "fx", "meta"]
const TYPE_LABEL := {
	"notes": "主谱层",
	"speed": "变速层",
	"fx": "特效层",
	"meta": "其他层",
}
const TYPE_COLOR := {
	"notes": "#4C8FDB",
	"speed": "#6FAE9F",
	"fx": "#D9A441",
	"meta": "#8590A0",
}
const MAIN_LAYER_ID := "main"
const MIN_SPEED := 0.1
const MAX_SPEED := 8.0

## 补全缺省字段、保证第一个是主谱层；不修改入参。
static func normalize_layers(raw) -> Array:
	var out: Array = []
	var seen := {}
	if raw is Array:
		for item in raw:
			if not (item is Dictionary):
				continue
			var id := str(item.get("id", "")).strip_edges()
			if id == "" or seen.has(id):
				continue
			seen[id] = true
			var typ := str(item.get("type", TYPE_NOTES))
			if typ not in LAYER_TYPES:
				typ = TYPE_NOTES
			var lay := {
				"id": id,
				"name": str(item.get("name", TYPE_LABEL[typ])),
				"type": typ,
				"visible": bool(item.get("visible", true)),
				"locked": bool(item.get("locked", false)),
				"alpha": clampf(float(item.get("alpha", 1.0)), 0.0, 1.0),
				"speed": clampf(float(item.get("speed", 1.0)), MIN_SPEED, MAX_SPEED),
				"color": str(item.get("color", TYPE_COLOR[typ])),
			}
			out.append(lay)
	if out.is_empty():
		out.append(_new_dict(MAIN_LAYER_ID, TYPE_NOTES))
	if not _has_type(out, TYPE_NOTES):
		# 没有主谱层时在最前面补一层，避免全谱无处落音符
		out.push_front({"id": MAIN_LAYER_ID, "name": TYPE_LABEL[TYPE_NOTES], "type": TYPE_NOTES,
			"visible": true, "locked": false, "alpha": 1.0, "speed": 1.0, "color": TYPE_COLOR[TYPE_NOTES]})
	return out

static func default_layers() -> Array:
	return [_new_dict(MAIN_LAYER_ID, TYPE_NOTES)]

static func layer_by_id(layers: Array, id: String) -> Dictionary:
	for l in layers:
		if str(l.get("id", "")) == id:
			return l
	return {}

static func main_layer(layers: Array) -> Dictionary:
	for l in layers:
		if str(l.get("type", "")) == TYPE_NOTES:
			return l
	return layers[0] if not layers.is_empty() else {}

## 当前能接收音符的层：未锁定的主谱层或变速层；都不行则回退主谱层。
static func active_note_layer(layers: Array, want_id := "") -> Dictionary:
	var want := layer_by_id(layers, want_id)
	if not want.is_empty() and not bool(want.get("locked", false)) and str(want.get("type", "")) in [TYPE_NOTES, TYPE_SPEED]:
		return want
	for l in layers:
		if str(l.get("type", "")) == TYPE_NOTES and not bool(l.get("locked", false)):
			return l
	return main_layer(layers)

## 给当前层里音符的默认归属 id
static func note_layer_id(n: Dictionary) -> String:
	var lid := str(n.get("layer", "")).strip_edges()
	return lid if lid != "" else MAIN_LAYER_ID

static func layer_speed(layers: Array, id: String) -> float:
	var l := layer_by_id(layers, id)
	if l.is_empty():
		return 1.0
	return clampf(float(l.get("speed", 1.0)), MIN_SPEED, MAX_SPEED)

static func make_layer(layers: Array, typ: String) -> Dictionary:
	if typ not in LAYER_TYPES:
		typ = TYPE_NOTES
	var base := typ
	var n := 1
	var used := {}
	for l in layers:
		used[str(l.get("id", ""))] = true
	var id := "%s_%d" % [base, n]
	while used.has(id):
		n += 1
		id = "%s_%d" % [base, n]
	var label: String = str(TYPE_LABEL.get(typ, "层"))
	if typ == TYPE_NOTES and base == TYPE_NOTES:
		label = str(TYPE_LABEL.get(typ, "主谱层")) + " " + str(n + 1)
	elif typ == TYPE_SPEED:
		label = str(TYPE_LABEL.get(typ, "变速层")) + " " + str(n)
	elif typ == TYPE_FX:
		label = str(TYPE_LABEL.get(typ, "特效层")) + " " + str(n)
	return _new_dict(id, typ, label)

## 删除层：主谱层是最后底线不可删。
static func can_remove_layer(layers: Array, id: String) -> bool:
	var l := layer_by_id(layers, id)
	if l.is_empty():
		return false
	if str(l.get("type", "")) == TYPE_NOTES:
		var cnt := 0
		for x in layers:
			if str(x.get("type", "")) == TYPE_NOTES:
				cnt += 1
		return cnt > 1
	return true

static func remove_layer(layers: Array, id: String) -> Array:
	var out: Array = []
	for l in layers:
		if str(l.get("id", "")) == id:
			continue
		out.append(l)
	return out

static func _has_type(layers: Array, typ: String) -> bool:
	for l in layers:
		if str(l.get("type", "")) == typ:
			return true
	return false

static func _new_dict(id: String, typ: String, label := "") -> Dictionary:
	return {
		"id": id,
		"name": label if label != "" else TYPE_LABEL.get(typ, "层"),
		"type": typ,
		"visible": true,
		"locked": false,
		"alpha": 1.0,
		"speed": 1.0,
		"color": TYPE_COLOR.get(typ, "#4C8FDB"),
	}