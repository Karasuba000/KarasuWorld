extends SceneTree

## 立绘自检（无需开窗口）：
## 1. CHARA_POSES 里登记的每个动作，对应图片真实存在
## 2. <立绘><角色><动作><位置> 能被解析成 sprite 指令，参数原样保留
## 3. <立绘><清空> / <立绘><角色><退场> 都能过解析
## 4. 真实章节文本里没有写错角色名或动作名

const STORY_FILES := [
	"res://story/inari_01_arrival.txt",
	"res://story/main_02_plugin.txt",
	"res://story/main_03_disconnect.txt",
	"res://story/main_04_hakoniwa.txt",
	"res://story/main_05_log.txt",
	"res://story/main_06_collapse.txt",
	"res://story/main_07_negotiation.txt",
]


func _initialize() -> void:
	var ok := true
	var pose_total := 0

	for key in StoryPlayer.CHARA_POSES.keys():
		var poses: Dictionary = StoryPlayer.CHARA_POSES[key]
		for pose in poses.keys():
			var path := "%schara_%s.png" % [StoryPlayer.CHARA_DIR, str(poses[pose])]
			pose_total += 1
			if not ResourceLoader.exists(path):
				print("[FAIL] 缺图 ", path)
				ok = false
	print("CHARA_POSE_TOTAL=", pose_total)

	var doc := StoryScript.parse_text(
		"标题: t\n<立绘><铃><账本><左>\n<立绘><清空>\n<立绘><霜凌><提灯>\n<立绘><鸦羽><退场>\n",
		"check"
	)
	if doc.has_errors():
		for e in doc.errors:
			print("[FAIL] 解析错误 ", e)
		ok = false
	if doc.entries.size() != 4:
		print("[FAIL] 条目数 = ", doc.entries.size(), "（应为 4）")
		ok = false
	else:
		var e0: Dictionary = doc.entries[0]
		if str(e0.get("canonical", "")) != "sprite":
			print("[FAIL] 第 1 条未被识别为 sprite：", str(e0.get("canonical", "")))
			ok = false
		var a0: Array = e0.get("args", [])
		if a0 != ["铃", "账本", "左"]:
			print("[FAIL] 参数不符：", str(a0))
			ok = false
		var a3: Array = doc.entries[3].get("args", [])
		if a3 != ["鸦羽", "退场"]:
			print("[FAIL] 退场参数不符：", str(a3))
			ok = false

	# 真实章节：只检查已经写进正文的立绘指令是否合法
	var used := 0
	for f in STORY_FILES:
		if not FileAccess.file_exists(f):
			continue
		var d := StoryScript.load_file(f)
		for e in d.entries:
			if not (e is Dictionary):
				continue
			if str(e.get("canonical", "")) != "sprite":
				continue
			used += 1
			var args: Array = e.get("args", [])
			if args.is_empty():
				print("[FAIL] ", f, " 有空的立绘指令")
				ok = false
				continue
			var who := str(args[0])
			if who == "清空":
				continue
			var key := str(StoryPlayer.CHARA_ALIASES.get(who, ""))
			if key == "":
				print("[FAIL] ", f, " 第 ", e.get("line", 0), " 行角色名不认识：", who)
				ok = false
				continue
			if args.size() < 2:
				continue
			var pose := str(args[1])
			if pose == "退场":
				continue
			var poses: Dictionary = StoryPlayer.CHARA_POSES.get(key, {})
			if not poses.has(pose):
				print("[FAIL] ", f, " 第 ", e.get("line", 0), " 行动作名不认识：", who, "/", pose)
				ok = false
	print("CHARA_COMMANDS_IN_STORY=", used)
	print("STORY_CHARA_CHECK_OK=", ok)
	quit()
