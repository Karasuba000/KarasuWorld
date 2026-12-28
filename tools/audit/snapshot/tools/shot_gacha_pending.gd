extends Node

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	Game.gacha_pending_result = {
		"rarity": "gold",
		"slot": "单曲",
		"title": "海岸余芒 ~A fresh start~",
		"display": "获得单曲《海岸余芒 ~A fresh start~》",
		"duplicate": false,
	}
	var scene: Control = load("res://scenes/gacha_test.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	scene.debug_seek(6.35, "gold")
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png("res://tools/shot_gacha_pending_gold.png")
	print("saved shot_gacha_pending_gold.png err=", err)
	Game.gacha_pending_result = {}
	get_tree().quit()
