extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	await process_frame
	var orig: Dictionary = game.boot_flags().duplicate()
	# 1) 跳过光敏文章只进入演示，不能结束开机演示
	game.set_boot_flag("seen", 0)
	game.set_boot_flag("demo", 0)
	Engine.set_meta("wuyu_intro_played_session", false)
	var sc: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(sc)
	for i in 5:
		await process_frame
	var a_active0 := bool(sc.get("intro_active"))
	var kev := InputEventKey.new(); kev.pressed = true; sc.call("_unhandled_input", kev)
	await process_frame
	var after_skip_demo := bool(sc.get("boot_demo_active"))
	var after_skip_active := bool(sc.get("intro_active"))
	# 演示中再次点击/按键无效
	var ev := InputEventMouseButton.new()
	ev.pressed = true
	sc.call("_on_intro_gui_input", ev)
	sc.call("_unhandled_input", ev)
	await process_frame
	var still_demo := bool(sc.get("boot_demo_active"))
	var still_active := bool(sc.get("intro_active"))
	print("SKIP_GUARD ", a_active0, " ", after_skip_demo, " ", after_skip_active, " ", still_demo, " ", still_active)
	sc.queue_free()
	await process_frame
	# 2) 首启不显示标题页
	Engine.set_meta("wuyu_intro_played_session", false)
	var tt: Control = load("res://scenes/title.tscn").instantiate()
	root.add_child(tt)
	var title_hidden := not tt.visible
	print("TITLE_DIRECT_HIDDEN=", title_hidden)
	for i in 4:
		await process_frame
	for k in orig.keys():
		game.set_boot_flag(str(k), int(orig[k]))
	print("SKIP_TITLE_OK=", a_active0 and after_skip_demo and after_skip_active and still_demo and still_active and title_hidden)
	quit()
