extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var game: Node = root.get_node("Game")
	await process_frame
	var orig: Dictionary = game.boot_flags().duplicate()
	var orig_fresh: bool = game.fresh_start
	game.set_boot_flag("seen", 0); game.set_boot_flag("demo", 0); game.set_boot_flag("guide", 0)
	game.fresh_start = true
	Engine.set_meta("wuyu_intro_played_session", false)
	var sc: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(sc)
	for i in 5:
		await process_frame
	var hidden_during := not bool(sc.get("tri_layer").visible) and not bool(sc.get("top_bar").visible) and not bool(sc.get("bottom_bar").visible)
	Engine.time_scale = 30.0
	var loops := 0
	while loops < 4000 and is_instance_valid(sc) and bool(sc.get("intro_active")) and loops < 4000:
		await process_frame
		loops += 1
		if not is_instance_valid(sc):
			break
	Engine.time_scale = 1.0
	for i in 4:
		await process_frame
	var cur := current_scene
	var scene_name := cur.scene_file_path if cur != null else "null"
	print("FRESH_MAP_HIDDEN=", hidden_during, " ROUTED_TO=", scene_name)
	for k in orig.keys():
		game.set_boot_flag(str(k), int(orig[k]))
	game.fresh_start = orig_fresh
	quit()
