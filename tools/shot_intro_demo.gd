extends SceneTree

## 截取新存档开机演示的几个关键帧（直接跳到时间点）
## 运行: Godot --path <工程> -s res://tools/shot_intro_demo.gd

func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	var scene: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(scene)
	for i in 5:
		await process_frame
	scene.call("_play_intro")
	var tw = scene.get("intro_tween")
	if tw != null and tw.is_valid():
		tw.kill()
	scene.call("_begin_boot_demo")
	await process_frame
	var shots: Array = [
		["shot_intro_demo_run1.png", 3.20],
		["shot_intro_demo_deny.png", 7.45],
		["shot_intro_demo_black.png", 9.20],
		["shot_intro_demo_plugins.png", 12.55],
		["shot_intro_demo_jump.png", 13.55],
		["shot_intro_demo_flood_green.png", 19.30],
		["shot_intro_demo_flood_red.png", 22.00],
		["shot_intro_demo_final.png", 25.40],
	]
	for item in shots:
		var fname: String = str(item[0])
		var target: float = float(item[1])
		scene.set("phase_t", target)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png("res://tools/" + fname)
		print("SHOT ", fname, " ", img.get_size(), " t=", scene.get("phase_t"))
	# 启动完成后的图形化桌面壳
	scene.set("boot_demo_active", false)
	scene.set("boot_desktop_active", true)
	scene.set("phase_t", 1.95)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var dimg := root.get_texture().get_image()
	dimg.save_png("res://tools/shot_intro_demo_desktop.png")
	print("SHOT shot_intro_demo_desktop.png ", dimg.get_size())
	quit()