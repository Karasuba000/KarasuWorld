extends Node

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	Game.refresh_songs()
	Game.current_pack = Game.PACK_SINGLES
	Game.owned_singles["haian_yumang"] = {"at": 0}
	Game.menu_pick[Game.PACK_SINGLES] = "haian_yumang"
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png("res://tools/shot_singles_owned.png")
	print("saved shot_singles_owned.png err=", err)
	get_tree().quit()
