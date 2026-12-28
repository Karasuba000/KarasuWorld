extends SceneTree

## 截取隐藏终极关：第 2 章封锁 / 第 3 章 CRT 在串烧里的实际画面。

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	var hidden = game.load_dir_song("res://songs/_boss_star")
	game.last_play = {"song": hidden, "diff": "in", "hidden_ultimate": true}
	await _shot("veil", 10.0, "res://tools/shot_star_veil.png")
	await _shot("jam", 56.0, "res://tools/shot_star_jam.png")
	quit()

func _shot(mode: String, at_time: float, path: String) -> void:
	var scene: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(scene)
	for i in 8:
		await process_frame
	var intro = scene.get("intro_layer")
	if intro != null:
		intro.visible = false
	scene.set("autoplay", true)
	scene.set("audio_missing", true)
	scene.set("state", "playing")
	scene.set("now", at_time)
	scene.set_process(false)
	var stage = scene.get("stage")
	if mode == "veil":
		scene.set("veil_alpha", 1.0)
		var veil = scene.get("boss_veil")
		if veil != null:
			veil.set_cover(scene.get("veil_lane"), 1.0)
		scene.call("_set_gimmick_label", "轨道封锁 / AUTO")
	else:
		scene.set("jam_active", true)
		scene.set("jam_value", 0.46)
		scene.set("jam_purge_flash", 0.0)
		scene.call("_update_boss_jam", 0.0)
	if stage != null:
		stage.queue_redraw()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("SHOT_STAR ", mode, " ", img.get_size())
	scene.queue_free()
	await process_frame
	await process_frame
