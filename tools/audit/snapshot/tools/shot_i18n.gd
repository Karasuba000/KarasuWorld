extends SceneTree

## 拍英文界面截图：选曲页 + 制作名单（含新增曲师）。

func _initialize() -> void:
	call_deferred("_shot")

func _capture(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/%s.png" % name)
	print("SHOT ", name, " ", img.get_size())

func _shot() -> void:
	var game = root.get_node("Game")
	var loc = root.get_node("Loc")
	var old_lang := str(game.settings.get("language", "zh"))
	loc.language = "en"
	game.settings["language"] = "en"

	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	for i in 5:
		await process_frame
	menu.call("_on_pick", 0, false)
	for i in 5:
		await process_frame
	await _capture("shot_i18n_menu")
	menu.queue_free()
	await process_frame

	var cr = load("res://scenes/credits.tscn").instantiate()
	root.add_child(cr)
	for i in 30:
		await process_frame
	await create_timer(2.6).timeout
	await _capture("shot_i18n_credits")
	cr.queue_free()
	await process_frame

	loc.language = old_lang
	game.settings["language"] = old_lang
	quit()
