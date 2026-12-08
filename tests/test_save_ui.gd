extends SceneTree

## 设置页存档管理 UI 的文本与入口检查（不打开系统文件对话框）。

func _initialize() -> void:
	await process_frame
	await process_frame
	var loc = root.get_node_or_null("Loc")
	if loc == null:
		push_error("Loc missing")
		quit(1)
		return
	loc.language = "zh"
	var zh: Control = load("res://scenes/settings.tscn").instantiate()
	root.add_child(zh)
	for i in 3:
		await process_frame
	var zh_texts := _texts(zh)
	var ok := true
	for expected in ["存档 / SAVE DATA", "导出存档", "导入存档"]:
		if not (expected in zh_texts):
			push_error("zh missing: " + expected)
			ok = false
	zh.call("_confirm_import_save")
	await process_frame
	var modal_texts := _texts(zh)
	if not ("导入存档？" in modal_texts):
		push_error("zh import confirm missing")
		ok = false
	zh.call("_clear_modal")
	zh.queue_free()
	await process_frame

	loc.language = "en"
	var en: Control = load("res://scenes/settings.tscn").instantiate()
	root.add_child(en)
	for i in 3:
		await process_frame
	var en_texts := _texts(en)
	for expected in ["SAVE DATA", "Export Save", "Import Save"]:
		if not (expected in en_texts):
			push_error("en missing: " + expected)
			ok = false
	en.call("_confirm_import_save")
	await process_frame
	if not ("Import save?" in _texts(en)):
		push_error("en import confirm missing")
		ok = false
	en.queue_free()
	loc.language = "zh"

	if ok:
		print("SAVE_UI_TEST=PASS")
		quit(0)
	else:
		print("SAVE_UI_TEST=FAIL")
		quit(1)

func _texts(n: Node) -> Array:
	var out: Array = []
	for c in n.find_children("*", "Label", true, false):
		out.append((c as Label).text)
	for c in n.find_children("*", "Button", true, false):
		out.append((c as Button).text)
	return out
