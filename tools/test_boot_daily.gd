extends SceneTree

## 验证：已有存档（seen=1, demo=0）日常进入章节地图时不播开机动画。
## 运行: Godot --headless --path <工程> -s res://tools/test_boot_daily.gd

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var sc: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(sc)
	for i in 8:
		await process_frame
	print("INTRO_ACTIVE=", sc.get("intro_active"), " OVERLAY_VISIBLE=", sc.get("overlay") != null and sc.get("overlay").visible)
	print("DAILY_OK=", not bool(sc.get("intro_active")))
	quit()