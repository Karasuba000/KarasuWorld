extends SceneTree

## 剧情入口自检（headless）：
## godot --headless --path <项目根> --script res://tools/check_story_hub.gd
##
## 校验五件事：
## 1) 章节表里的每个文件真实存在；
## 2) 文本头部「编号」和章节表一致、解析零错误（标题/地点也从这里读，错一个整行就是空的）；
## 3) 列表页能真实实例化并铺出全部行；
## 4) 解锁顺序：全未读时只开第 1 章，标记第 1 章已读后第 2 章才开；
## 5) story.* 与 common.story 在中英两侧都齐全。

const STORY_KEYS := [
	"common.story",
	"story.title",
	"story.progress",
	"story.read",
	"story.unread",
	"story.locked",
	"story.action_read",
	"story.action_reread",
	"story.pack_kind",
	"story.pure_kind",
	"story.hint",
	"story.locked_hint",
	"story.missing_file",
	"story.no_player",
	"story.parse_failed",
	"story.parse_warn",
	"story.back_to_list",
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var ok := true

	var hub_script := load("res://scripts/story_hub.gd") as Script
	if hub_script == null:
		print("[ERR] 载入 story_hub.gd 失败")
		print("STORY_HUB_CHECK_OK=false")
		quit(1)
		return
	var chapters: Array = hub_script.get_script_constant_map().get("CHAPTERS", [])
	if chapters.is_empty():
		print("[ERR] 章节表为空")
		ok = false

	var seen := {}
	for i in chapters.size():
		var ch: Dictionary = chapters[i]
		var id := str(ch.get("id", ""))
		var path := str(ch.get("path", ""))
		if seen.has(id):
			ok = false
			print("[ERR] 编号重复：", id)
		seen[id] = true
		if not FileAccess.file_exists(path):
			ok = false
			print("[ERR] 文件不存在：", path)
			continue
		var doc := StoryScript.load_file(path)
		if doc == null:
			ok = false
			print("[ERR] 解析失败：", path)
			continue
		if not doc.errors.is_empty():
			ok = false
			print("[ERR] 解析错误 ", doc.errors.size(), " 条：", path)
			for e in doc.errors:
				print("        - ", str(e))
		var doc_id := str(doc.meta.get("编号", ""))
		if doc_id != id:
			ok = false
			print("[ERR] 编号不一致：表=", id, " 文本=", doc_id, " (", path, ")")
		var title := str(doc.meta.get("标题", ""))
		if title == "":
			ok = false
			print("[ERR] 缺头部「标题」：", path)
		print("[%s] %02d  %s  %s  %s" % [
			"OK" if ok else "??", i + 1, id, title, str(doc.meta.get("地点", ""))
		])

	var game: Node = root.get_node_or_null("Game")
	if game == null:
		print("[ERR] 找不到 Game autoload")
		print("STORY_HUB_CHECK_OK=false")
		quit(1)
		return

	var save_backup: Dictionary = (game.get("story") as Dictionary).duplicate(true)
	(game.get("story") as Dictionary).clear()

	var packed := load("res://scenes/story_hub.tscn") as PackedScene
	if packed == null:
		ok = false
		print("[ERR] 载入 story_hub.tscn 失败")
	else:
		var hub: Control = packed.instantiate()
		root.add_child(hub)
		await process_frame
		var list_box: Node = hub.get("list_box")
		var rows := list_box.get_child_count() if list_box != null else -1
		if rows != chapters.size():
			ok = false
			print("[ERR] 列表行数=", rows, " 应为 ", chapters.size())
		else:
			print("[OK] 列表行数=", rows)
		var open_first: bool = bool(hub.call("is_unlocked", 0))
		var open_second: bool = bool(hub.call("is_unlocked", 1))
		if not open_first or open_second:
			ok = false
			print("[ERR] 初始解锁不对：第1章=", open_first, " 第2章=", open_second)
		else:
			print("[OK] 初始只开放第 1 章")
		(game.get("story") as Dictionary)[str(chapters[0].get("key", chapters[0].get("id", "")))] = 1
		var open_second_after: bool = bool(hub.call("is_unlocked", 1))
		if not open_second_after:
			ok = false
			print("[ERR] 第 1 章标记已读后第 2 章仍未开放")
		else:
			print("[OK] 第 1 章已读后开放第 2 章")
		hub.queue_free()
		await process_frame

	game.set("story", save_backup)

	# i18n：中英两侧都必须有
	var f := FileAccess.open("res://assets/i18n/ui.json", FileAccess.READ)
	if f == null:
		ok = false
		print("[ERR] 打不开 ui.json")
	else:
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if not (parsed is Dictionary):
			ok = false
			print("[ERR] ui.json 解析失败")
		else:
			var zh: Dictionary = parsed.get("zh", {})
			var en: Dictionary = parsed.get("en", {})
			for k in STORY_KEYS:
				if not zh.has(k):
					ok = false
					print("[ERR] 中文表缺 key：", k)
				if not en.has(k):
					ok = false
					print("[ERR] 英文表缺 key：", k)
			print("[OK] i18n 检查项=", STORY_KEYS.size())

	print("STORY_HUB_CHECK_OK=", ok)
	quit(0 if ok else 1)
