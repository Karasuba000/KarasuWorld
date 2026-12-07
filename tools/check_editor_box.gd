extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node_or_null("Game")
	var songs: Array = game.songs_of_pack("chapter1")
	if songs.is_empty():
		print("NO_SONGS")
		quit(1)
		return
	var scene: Control = load("res://scenes/editor.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout
	scene.call("load_song", songs[0])
	await create_timer(0.2).timeout
	var d: String = scene.get("diff")
	var arr: Array = (scene.get("notes_by_diff") as Dictionary).get(d, [])
	if arr.size() < 2:
		print("NOT_ENOUGH")
		quit(1)
		return
	var sel := {}
	for i in 2:
		sel[scene.call("_note_key", arr[i])] = true
	scene.set("sel_keys", sel)
	var before := arr.size()
	scene.call("_copy_selected")
	scene.call("_delete_selected")
	var after_del := ((scene.get("notes_by_diff") as Dictionary).get(d, []) as Array).size()
	scene.set("cursor_time", 500.0)
	scene.call("_paste_clipboard")
	var after_paste := ((scene.get("notes_by_diff") as Dictionary).get(d, []) as Array).size()
	print("BOX before=", before, " del=", after_del, " paste=", after_paste,
		" clip=", (scene.get("clip_notes") as Array).size())
	quit(0 if (after_del == before - 2 and after_paste == before) else 1)

