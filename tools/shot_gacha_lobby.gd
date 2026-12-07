extends Node

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	Game.refresh_songs()
	Game.current_pack = Game.PACK_SINGLES
	Game.kcoin = maxi(Game.kcoin, 12000)
	Game.fragments = maxi(Game.fragments, 35)
	var scene: Control = load("res://scenes/gacha.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png("res://tools/shot_gacha_lobby.png")
	print("saved shot_gacha_lobby.png err=", err)
	get_tree().quit()
