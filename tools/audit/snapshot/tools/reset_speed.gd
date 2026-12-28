extends Node

func _ready() -> void:
	var game = get_node("/root/Game")
	game.settings["speed"] = 1.0
	game.save_game()
	print("SPEED_RESET=", game.settings.get("speed", 1.0))
	get_tree().quit()
