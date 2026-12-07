extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Engine.set_meta("wuyu_intro_played_session", false)
	var scene: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(scene)
	await create_timer(1.4).timeout
	var beds: Dictionary = scene.get("boot_beds")
	var p: AudioStreamPlayer = beds.get("user_start")
	var stream: AudioStream = p.stream if p != null else null
	print("INTRO_AUDIO ok=", scene.get("boot_audio_ok"),
		" has=", (scene.get("boot_streams") as Dictionary).has("boot_user_start"),
		" playing=", (p.playing if p != null else false),
		" len=", (stream.get_length() if stream != null else -1.0),
		" vol=", (p.volume_db if p != null else 0.0))
	quit()
