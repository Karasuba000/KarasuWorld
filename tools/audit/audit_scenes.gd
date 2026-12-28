extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.settings["muted"] = true
	game.refresh_songs()
	var paths: Array = []
	var dir := DirAccess.open("res://scenes")
	if dir != null:
		for name in dir.get_files():
			if name.ends_with(".tscn") and not name.contains("demo"):
				paths.append("res://scenes/" + name)
	paths.sort()
	for path in paths:
		var packed: PackedScene = load(path)
		if packed == null:
			print("SCENE_LOAD_FAIL ", path)
			continue
		var inst = packed.instantiate()
		root.add_child(inst)
		await process_frame
		await process_frame
		print("SCENE_OK ", path, " script=", inst.get_script())
		inst.queue_free()
		await process_frame
	print("AUDIT_SCENES_DONE count=", paths.size())
	quit(0)
