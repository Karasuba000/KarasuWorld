extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node_or_null("Game")
	for s in game.songs:
		print(s.get("id"), " | ", s.get("title"), " | boss=", s.get("boss", false), " | dur=", s.get("duration"), " | src=", s.get("source"))
	quit()
