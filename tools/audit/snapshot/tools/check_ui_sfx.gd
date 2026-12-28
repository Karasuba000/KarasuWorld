extends SceneTree

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var game = root.get_node("Game")
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	for i in 6:
		await process_frame
	var b := Button.new()
	b.text = "test"
	scene.add_child(b)
	await process_frame
	var conns = b.pressed.get_connections()
	var wired := false
	for c in conns:
		if str(c.callable.get_method()) == "_on_any_button_pressed":
			wired = true
	b.pressed.emit()
	await process_frame
	var n := 0
	for p in game.get("_ui_sfx_players"):
		if p.playing:
			n += 1
	print("UI wired=", wired, " playing=", n, " conns=", conns.size(),
		" len=", game.get("_ui_sfx_stream").get_length())
	game.play_list_switch()
	await process_frame
	var m := 0
	for p in game.get("_list_sfx_players"):
		if p.playing:
			m += 1
	print("LIST playing=", m, " len=", game.get("_list_sfx_stream").get_length())
	quit()
