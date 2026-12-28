extends SceneTree

## 拍两张 HUD 连击状态图：4 连（隐藏）与 7 连（显示），用于检查居中与层级。

func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	var game = root.get_node("Game")
	game.last_play = {"song": game.find_song("everything"), "diff": "ez", "fake_boss": false}
	var scene: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(scene)
	for i in 4:
		await process_frame
	var intro = scene.get("intro_layer")
	if intro != null:
		intro.visible = false
	scene.set("autoplay", true)

	scene.set("combo", 4)
	scene.call("_refresh_hud")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_hud_hidden.png")
	print("SHOT_HUD_HIDDEN ", img.get_size())

	scene.set("combo", 7)
	scene.call("_refresh_hud")
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	img = root.get_texture().get_image()
	img.save_png("res://tools/shot_hud_combo.png")
	print("SHOT_HUD_COMBO ", img.get_size())
	quit()
