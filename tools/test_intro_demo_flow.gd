extends SceneTree

## 验证：新存档（seen=0）会播完开机演示并自动收尾；结束后恢复原有启动标记。
## 运行: Godot --headless --path <工程> -s res://tools/test_intro_demo_flow.gd

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	await process_frame
	await process_frame
	var orig: Dictionary = game.boot_flags().duplicate()
	game.set_boot_flag("seen", 0)
	game.set_boot_flag("demo", 0)
	Engine.set_meta("wuyu_intro_played_session", false)
	var sc: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(sc)
	for i in 6:
		await process_frame
	var fresh_active := bool(sc.get("intro_active"))
	Engine.time_scale = 30.0
	var saw_demo := false
	var loops := 0
	while loops < 4000 and is_instance_valid(sc) and bool(sc.get("intro_active")):
		await process_frame
		loops += 1
		if is_instance_valid(sc) and bool(sc.get("boot_demo_active")):
			saw_demo = true
	Engine.time_scale = 1.0
	var still_active := is_instance_valid(sc) and bool(sc.get("intro_active"))
	print("FRESH_ACTIVE=", fresh_active, " SAW_DEMO=", saw_demo, " STILL_ACTIVE=", still_active, " LOOPS=", loops)
	for k in orig.keys():
		game.set_boot_flag(str(k), int(orig[k]))
	print("DEMO_FLOW_OK=", fresh_active and saw_demo and not still_active)
	quit()