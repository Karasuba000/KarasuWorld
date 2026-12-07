extends SceneTree

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var game = root.get_node("Game")
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	for i in 6:
		await process_frame
	var list = scene.get("song_list")
	var before := int(scene.get("sel"))
	list.go(1, false)
	await process_frame
	await process_frame
	var played := 0
	for p in game.get("_list_sfx_players"):
		if p.playing:
			played += 1
	print("SWITCH before=", before, " after=", scene.get("sel"), " list_playing=", played,
		" rows=", list.rows.size())
	quit()
