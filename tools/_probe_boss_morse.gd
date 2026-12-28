extends SceneTree

## 临时探针：确认曲目预览页里六首魔王都有自己的信号与蜂鸣器。

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	var ids := ["black_wings", "snow_lament", "greenhouse", "embrace_shadow", "paradise_vanity", "the_blooming"]
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	for i in 4:
		await process_frame
	menu.set_process(false)
	for id in ids:
		var song: Dictionary = game.find_song(id)
		if song.is_empty():
			print("MISSING song ", id)
			continue
		menu.call("_start_preview", song)
		await process_frame
		var sig = menu.get("morse_sigil")
		if sig == null:
			print("MISSING SIG ", id)
		else:
			print("PREVIEW ", id, " letter=", sig.get("letter"), " delay=", sig.get("delay"), " visible=", sig.visible, " bus=", sig.get("_beep").bus)
			sig.call("tick", 180.1)
			print("BEEP ", id, " playing=", sig.get("_beep").playing)
		menu.call("_stop_preview")
		await process_frame
	menu.queue_free()
	await process_frame
	quit(0)
