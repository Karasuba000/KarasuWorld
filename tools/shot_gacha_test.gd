extends SceneTree

## 运行：
## Godot_v4.7.2-stable_win64_console.exe --path E:\乌羽世界\乌羽世界-godot --script res://tools/shot_gacha_test.gd


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	get_root().get_window().size = Vector2i(1280, 720)
	var scene: Control = load("res://scenes/gacha_test.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var shots := [
		[0.55, "gold", "shot_gacha_01_data.png"],
		[1.50, "gold", "shot_gacha_01b_card.png"],
		[3.30, "gold", "shot_gacha_02_claw.png"],
		[3.55, "gold", "shot_gacha_02b_claw_full.png"],
		[3.95, "gold", "shot_gacha_03_ink.png"],
		[5.80, "purple", "shot_gacha_04_purple.png"],
		[6.35, "gold", "shot_gacha_05_gold.png"],
		[5.60, "blue", "shot_gacha_06_blue.png"],
	]
	for shot in shots:
		scene.debug_seek(float(shot[0]), String(shot[1]))
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var err := img.save_png("res://tools/" + String(shot[2]))
		print("saved ", shot[2], " err=", err)
	quit()
