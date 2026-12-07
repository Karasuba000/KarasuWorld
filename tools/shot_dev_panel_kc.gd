extends Node

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	var scene: Control = load("res://scenes/boot.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	scene._open_dev_panel()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png("res://tools/shot_dev_panel_kc.png")
	print("saved shot_dev_panel_kc.png err=", err)
	get_tree().quit()
