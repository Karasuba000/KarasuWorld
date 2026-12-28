extends SceneTree

## 入口自检：收集品页面连点五次红方块 → 是否进白穗关

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var ps: Control = load("res://scenes/collectibles.tscn").instantiate()
	root.add_child(ps)
	await process_frame
	await process_frame
	print("SHELF taps=", ps._white_taps, " need=", ps.WHITE_TAPS)
	for i in 4:
		ps._on_white_tap()
	await process_frame
	print("AFTER4 taps=", ps._white_taps, " scene=", current_scene)
	ps._on_white_tap()
	await process_frame
	await process_frame
	await process_frame
	var sc := current_scene
	print("AFTER5 scene=", sc, " is_boss=", sc != null and sc.name == "BossBaishui")
	quit()
