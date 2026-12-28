extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var game: Node = root.get_node("Game")
	await process_frame
	var orig: Dictionary = game.boot_flags().duplicate()
	game.set_boot_flag("seen", 0); game.set_boot_flag("demo", 0)
	Engine.set_meta("wuyu_intro_played_session", false)
	change_scene_to_file("res://scenes/title.tscn")
	for i in 8:
		await process_frame
	var cur := current_scene
	var boot_ok := cur != null and cur.has_method("_skip_intro_to_demo")
	var active := cur != null and bool(cur.get("intro_active"))
	var ov: bool = cur != null and cur.get("overlay") != null and bool(cur.get("overlay").visible)
	print("AUTO_BOOT=", boot_ok, " ACTIVE=", active, " OVERLAY=", ov, " SCENE=", cur.name if cur != null else "null")
	for k in orig.keys():
		game.set_boot_flag(str(k), int(orig[k]))
	quit()
