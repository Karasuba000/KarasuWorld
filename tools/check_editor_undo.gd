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
	var ok: bool = scene.call("load_song", songs[0])
	await create_timer(0.2).timeout
	var d: String = scene.get("diff")
	var arr: Array = (scene.get("notes_by_diff") as Dictionary).get(d, [])
	var before := arr.size()
	var add_ok: bool = scene.call("add_note", 12.345, 1)
	var mid: int = ((scene.get("notes_by_diff") as Dictionary).get(d, []) as Array).size()
	scene.call("_undo")
	var after: int = ((scene.get("notes_by_diff") as Dictionary).get(d, []) as Array).size()
	scene.call("_redo")
	var again: int = ((scene.get("notes_by_diff") as Dictionary).get(d, []) as Array).size()
	print("EDITOR ok=", ok, " add=", add_ok, " diff=", d, " before=", before, " mid=", mid, " undo=", after, " redo=", again)
	quit(0 if (mid == before + 1 and after == before and again == mid) else 1)
