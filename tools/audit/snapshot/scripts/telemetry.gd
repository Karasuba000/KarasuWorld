extends Node

## 玩家数据上报接口（预埋）。
##
## 现在的状态：**完全不上报**。ENABLED=false、ENDPOINT 为空时，_submit() 直接返回，
## 不建 HTTPRequest、不写文件、不发任何请求；只把 payload 交给 build_* 生成并丢弃。
##
## 以后要接网站时，只改这两行：
##   const ENABLED := true
##   const ENDPOINT := "https://你的域名/api/wuyu/result"
## 其余调用点（play.gd / game.gd）都不用动。
##
## 数据口径：只带匿名玩家 ID、曲目、成绩和时间；名字默认不上报，
## 要带名字把 INCLUDE_NAME 改成 true。

const SCHEMA := 1
const ENABLED := false          ## 预埋开关：现在是关的
const ENDPOINT := ""            ## 预留上报地址，留空即不发
const INCLUDE_NAME := false     ## 是否把玩家名字一起上报
const INCLUDE_TIMELINE := false ## 是否把逐音符判定时间轴一起上报（体积大）
const TIMEOUT := 6.0

var pending: Array = []         ## 关闭状态下攒在内存里的 payload，方便接上以后先补发
var last_payload: Dictionary = {}
var sent_count := 0
var failed_count := 0

func is_live() -> bool:
	return ENABLED and ENDPOINT != ""

## 这一把的结果 payload，不发送
func build_result_payload(song: Dictionary, diff: String, rec: Dictionary, timeline: Array = []) -> Dictionary:
	var player := {"id": Game.account_id()}
	if INCLUDE_NAME:
		player["name"] = Game.account_name()
	var counts: Dictionary = rec.get("counts", {})
	var judge: Dictionary = rec.get("judge", {})
	var payload := {
		"schema": SCHEMA,
		"kind": "result",
		"game": {
			"name": str(ProjectSettings.get_setting("application/config/name", "乌羽世界")),
			"version": str(ProjectSettings.get_setting("application/config/version", "")),
		},
		"sent_at": int(Time.get_unix_time_from_system()),
		"sent_at_iso": Time.get_datetime_string_from_system(true),
		"platform": OS.get_name(),
		"player": player,
		"song": {
			"id": str(song.get("id", "")),
			"title": str(song.get("title", "")),
			"diff": diff,
			"bpm": float(song.get("bpm", 0.0)),
		},
		"result": {
			"score": int(rec.get("score", 0)),
			"acc": float(rec.get("acc", 0.0)),
			"grade": str(rec.get("grade", "")),
			"combo": int(rec.get("combo", 0)),
			"counts": {
				"perfect": int(counts.get("perfect", 0)),
				"good": int(counts.get("good", 0)),
				"miss": int(counts.get("miss", 0)),
			},
			"total": int(rec.get("total", 0)),
			"early": int(rec.get("early", 0)),
			"late": int(rec.get("late", 0)),
			"avg_delta_ms": float(rec.get("avg_delta", 0.0)),
			"fc": bool(rec.get("fc", false)),
			"ap": bool(rec.get("ap", false)),
			"is_pb": bool(rec.get("is_pb", false)),
			"judge": {
				"perfect_ms": int(judge.get("perfect_ms", 0)),
				"good_ms": int(judge.get("good_ms", 0)),
			},
		},
	}
	if INCLUDE_TIMELINE and not timeline.is_empty():
		var marks: Array = []
		for e in timeline:
			marks.append([snappedf(float(e.get("t", 0.0)), 0.01), int(e.get("lane", 0)), str(e.get("grade", ""))])
		payload["timeline"] = marks
	return payload

## 上报一把结算：现在只生成 payload，不发送
func report_result(song: Dictionary, diff: String, rec: Dictionary, timeline: Array = []) -> Dictionary:
	var payload := build_result_payload(song, diff, rec, timeline)
	_submit(payload)
	return payload

## 通用事件（设置变更、账号改动等以后可能想看的东西）
func report_event(kind: String, data: Dictionary = {}) -> Dictionary:
	var payload := {
		"schema": SCHEMA,
		"kind": kind,
		"game": {
			"name": str(ProjectSettings.get_setting("application/config/name", "乌羽世界")),
			"version": str(ProjectSettings.get_setting("application/config/version", "")),
		},
		"sent_at": int(Time.get_unix_time_from_system()),
		"sent_at_iso": Time.get_datetime_string_from_system(true),
		"platform": OS.get_name(),
		"player": {"id": Game.account_id()},
		"data": data.duplicate(true),
	}
	_submit(payload)
	return payload

## 真发的时候才会走到 HTTPRequest；现在一律走不到
func _submit(payload: Dictionary) -> void:
	last_payload = payload
	pending.append(payload)
	while pending.size() > 32:
		pending.pop_front()
	if not is_live():
		return
	if not is_inside_tree():
		push_warning("玩家数据上报：节点还不在场景树里，丢弃本次")
		return
	var req := HTTPRequest.new()
	req.timeout = TIMEOUT
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300:
			sent_count += 1
		else:
			failed_count += 1
			push_warning("玩家数据上报失败 result=%d code=%d body=%s" % [result, code, body.get_string_from_utf8()])
		req.queue_free()
	)
	add_child(req)
	var err := req.request(ENDPOINT, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		failed_count += 1
		req.queue_free()
