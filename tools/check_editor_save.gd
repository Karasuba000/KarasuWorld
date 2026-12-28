extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _find_btn(node: Node, text_has: String) -> Button:
	if node is Button and (node as Button).text.contains(text_has):
		return node as Button
	for c in node.get_children():
		var r := _find_btn(c, text_has)
		if r != null:
			return r
	return null

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.editor_target = ""
	game.editor_entry = ""
	var songs: Array = game.songs_of_pack("chapter1")
	var scene: Control = load("res://scenes/editor.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.35).timeout
	scene.call("load_song", songs[0])
	await create_timer(0.25).timeout
	var orig_source := str(scene.get("source_path"))
	var sid := str((scene.get("song") as Dictionary).get("id", ""))
	# 写一份试玩草稿，再新开编辑器触发草稿恢复
	if not bool(scene.call("_write_draft", "playtest")):
		print("SAVE_CHECK_FAIL draft_write")
		quit(1)
		return
	scene.queue_free()
	await process_frame
	var scene2: Control = load("res://scenes/editor.tscn").instantiate()
	root.add_child(scene2)
	await create_timer(0.45).timeout
	var restored_source := str(scene2.get("source_path"))
	var restored_save := str(scene2.get("save_path"))
	var wl: Control = scene2.get("wiz_layer")
	if wl != null:
		wl.visible = false
	print("RESTORED source=", restored_source, " save=", restored_save, " orig=", orig_source)
	var restore_ok := restored_source == orig_source and restored_source != "user://_editor_draft.karazip" and restored_save != "user://_editor_draft.karazip"
	# 模拟点击保存 → 另存到自定义曲目
	scene2.call("_on_save_pressed")
	await process_frame
	var dialog_ok := wl != null and wl.visible
	var b_as := _find_btn(scene2.get("wiz_body"), "另存到自定义曲目")
	if b_as == null:
		print("SAVE_CHECK_FAIL no_btn dialog=", dialog_ok)
		quit(1)
		return
	b_as.pressed.emit()
	await create_timer(0.25).timeout
	var target: String = str(game.call("writable_songs_dir")).path_join(sid + ".karazip")
	var exists := FileAccess.file_exists(target)
	var val: Dictionary = Karazip.validate(target) if exists else {"ok": false, "errors": ["missing"]}
	var saved_source := str(scene2.get("source_path"))
	print("DIALOG=", dialog_ok, " exists=", exists, " validate=", val.get("ok", false), " source_after=", saved_source, " target=", target)
	var ok_all: bool = restore_ok and dialog_ok and exists and bool(val.get("ok", false)) and saved_source == target
	print("EDITOR_SAVE_CHECK=", "OK" if ok_all else "FAIL")
	# 清理测试写入的自定义曲包
	if exists:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	quit(0 if ok_all else 1)