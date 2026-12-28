extends SceneTree

## 主线剧情脚本校验器（headless）
## 运行：godot --headless --path <项目根> -s res://tools/validate_main_story.gd
## 校验：解析错误 / 警告 / 标签重复 / 跳转与选项目标不存在 / <结束> 存在 / 台词统计

const FILES := [
	"res://story/inari_01_arrival.txt",
	"res://story/main_02_plugin.txt",
	"res://story/main_03_disconnect.txt",
	"res://story/main_04_hakoniwa.txt",
	"res://story/main_05_log.txt",
	"res://story/main_06_collapse.txt",
	"res://story/main_07_negotiation.txt",
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var all_ok := true
	for path in FILES:
		if not FileAccess.file_exists(path):
			print("[SKIP] ", path, " (未创建)")
			continue
		var r: Dictionary = _check_one(path)
		if not bool(r.get("ok", false)):
			all_ok = false
	print("VALIDATE_MAIN_STORY_OK=", all_ok)
	quit(0 if all_ok else 1)


func _check_one(path: String) -> Dictionary:
	var doc := StoryScript.load_file(path)
	var ok := true
	print("────────────────────────────────────────")
	print("[FILE] ", path)
	print("  编号=", str(doc.meta.get("编号", "")), "  标题=", str(doc.meta.get("标题", "")))
	if doc.errors.size() > 0:
		ok = false
		print("  [ERROR] 解析错误 ", doc.errors.size(), " 条：")
		for e in doc.errors:
			print("    - ", str(e))
	else:
		print("  解析错误：0")
	if doc.warnings.size() > 0:
		print("  [WARN] 警告 ", doc.warnings.size(), " 条：")
		for w in doc.warnings:
			print("    - ", str(w))

	var labels := {}
	var dup_labels: Array = []
	for e in doc.entries:
		if str(e.get("type", "")) == "command" and str(e.get("canonical", "")) == "label":
			var args: Array = e.get("args", [])
			var nm := str(args[0]) if args.size() > 0 else ""
			if nm == "":
				ok = false
				print("  [ERROR] 第 ", int(e.get("line", 0)), " 行：标签名为空")
			elif labels.has(nm):
				dup_labels.append(nm)
				ok = false
				print("  [ERROR] 第 ", int(e.get("line", 0)), " 行：标签重复 ", nm)
			else:
				labels[nm] = int(e.get("line", 0))

	var jumps := 0
	var choices := 0
	var lines := 0
	var chars := 0
	var has_end := false
	for e in doc.entries:
		var t := str(e.get("type", ""))
		var c := str(e.get("canonical", ""))
		if t == "choice":
			choices += 1
			var tg := str(e.get("target", ""))
			if not labels.has(tg):
				ok = false
				print("  [ERROR] 第 ", int(e.get("line", 0)), " 行：选项目标不存在 ", tg)
		elif t == "command" and c == "jump":
			jumps += 1
			var args2: Array = e.get("args", [])
			var tg2 := str(args2[0]) if args2.size() > 0 else ""
			if not labels.has(tg2):
				ok = false
				print("  [ERROR] 第 ", int(e.get("line", 0)), " 行：跳转目标不存在 ", tg2)
		elif t == "command" and c == "end":
			has_end = true
		elif t == "line":
			lines += 1
			chars += str(e.get("text", "")).length()

	if not has_end:
		ok = false
		print("  [ERROR] 缺少 <结束>")
	if labels.size() > 0:
		# 统计没有被任何跳转/标签流用到的孤立标签（只做提示）
		var used := {}
		for e in doc.entries:
			if str(e.get("canonical", "")) == "jump" and e.get("type", "") == "command":
				var a: Array = e.get("args", [])
				if a.size() > 0:
					used[str(a[0])] = true
			elif e.get("type", "") == "choice":
				used[str(e.get("target", ""))] = true
		var orphans: Array = []
		for k in labels.keys():
			if not used.has(k):
				orphans.append(k)
		if orphans.size() > 0:
			print("  [INFO] 无引用标签：", orphans)

	print("  台词行=", lines, "  字数=", chars, "  选项=", choices, "  跳转=", jumps, "  标签=", labels.size(), "  结束=", has_end)
	print("  结果=", "OK" if ok else "FAIL")
	return {"ok": ok}