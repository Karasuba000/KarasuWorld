extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Engine.set_meta("wuyu_intro_played_session", false)
	var scene: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(scene)
	await create_timer(2.4).timeout
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(640, 360)
	Input.parse_input_event(ev)
	await create_timer(1.2).timeout
	print("SKIP active=", scene.get("intro_active"), " skipped=", scene.get("intro_skipped"))
	quit()
