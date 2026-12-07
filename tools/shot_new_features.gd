extends Node

func _ready() -> void:
	await get_tree().process_frame
	var game = get_node("/root/Game")
	var song: Dictionary = game.find_song("bomu_yuanzheng")
	var old_speed := float(game.settings.get("speed", 1.0))
	game.settings["speed"] = 3.0
	game.last_play = {"song": song, "diff": "ez", "fake_boss": false}
	var play: Control = load("res://scenes/play.tscn").instantiate()
	add_child(play)
	for i in 4:
		await get_tree().process_frame
	play.call("_begin_play")
	var intro = play.get("intro_layer")
	if intro != null:
		intro.visible = false
	play.call("_start_audio")
	await get_tree().create_timer(1.6).timeout
	var held: Array = play.get("held")
	held[0] = true
	held[1] = true
	var stage = play.get("stage")
	stage.queue_redraw()
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://tools/shot_multi_red.png")
	print("MULTI speed=", play.get("speed"), " travel=", play.get("travel"), " size=", img.get_size())
	play.queue_free()
	await get_tree().create_timer(0.3).timeout

	var acc: Control = load("res://scenes/account.tscn").instantiate()
	add_child(acc)
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	var img2 := get_viewport().get_texture().get_image()
	img2.save_png("res://tools/shot_account_bio.png")
	print("ACCOUNT size=", img2.get_size())
	acc.queue_free()
	await get_tree().create_timer(0.3).timeout

	var old_ach: Dictionary = game.ach.duplicate(true)
	var old_pending: Array = game.pending_ach.duplicate()
	game.settings["speed"] = old_speed
	Ach.unlock("kskbl")
	game.pending_ach.erase("kskbl")
	var achs: Control = load("res://scenes/achievements.tscn").instantiate()
	add_child(achs)
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	var img3 := get_viewport().get_texture().get_image()
	img3.save_png("res://tools/shot_ach_rainbow.png")
	print("ACH size=", img3.get_size())
	game.ach = old_ach
	game.pending_ach = old_pending
	game.save_game()
	game.settings["speed"] = old_speed
	get_tree().quit()
