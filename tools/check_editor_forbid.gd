extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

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
	var d: String = scene.get("diff")
	var notes: Array = (scene.get("notes_by_diff") as Dictionary)[d]
	notes.clear()
	var wl = scene.get("wiz_layer")
	if wl != null:
		(wl as Control).visible = false
	scene.set("tool", "forbid")
	scene.set("cursor_time", 8.0)
	scene.call("_queue_draw")
	await process_frame
	scene.call("_place_note", 8.0, 1)
	await process_frame
	if notes.size() != 1 or not bool(notes[0].get("forbidden", false)):
		print("FORBID_FAIL notes=", notes)
		quit(1)
		return
	scene.call("_queue_draw")
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_editor_forbid.png")
	var r: Rect2 = scene.call("_v_rect")
	var lane_w: float = r.size.x / 4.0
	var cx := r.position.x + lane_w * 1.5
	var cy: float = float(scene.call("_v_y_at", 8.0))
	var canvas: Control = scene.get("canvas")
	var gp := canvas.global_position
	var px := img.get_pixel(int(gp.x + cx), int(gp.y + cy) - 3)
	var ok_color := px.r > 0.65 and px.g < 0.4 and px.b < 0.4
	print("FORBID_OK forbidden=", bool(notes[0].get("forbidden", false)), " pixel=", px, " color_ok=", ok_color, " pos=", Vector2(cx, cy))
	quit(0 if ok_color else 1)