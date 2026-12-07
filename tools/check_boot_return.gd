extends SceneTree

## 冒烟测试：从选曲页「返回」章节地图时，是否回到离开前的位置而不是重新居中第一章

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.boot_restore = false

	var b1: Node = load("res://scenes/boot.tscn").instantiate()
	root.add_child(b1)
	await process_frame
	await process_frame

	var want_cam := Vector2(6.0, -4.0)
	b1.cam = want_cam
	b1.edge = b1.base_edge * 1.35
	b1._clamp_cam()
	want_cam = b1.cam
	var want_zoom: float = b1.edge / b1.base_edge

	b1._enter_chapter(b1.singles_i)
	print("SAVE cam=%s zoom=%.3f pack=%s restore=%s"
		% [game.boot_cam, game.boot_zoom, game.current_pack, game.boot_restore])

	b1.queue_free()
	await process_frame

	game.boot_restore = true
	var b2: Node = load("res://scenes/boot.tscn").instantiate()
	root.add_child(b2)
	await process_frame
	await process_frame

	var got_zoom: float = b2.edge / b2.base_edge
	var ok: bool = b2.cam.distance_to(want_cam) < 0.01 and absf(got_zoom - want_zoom) < 0.01
	print("RESTORE cam=%s zoom=%.3f (want %s / %.3f) -> %s"
		% [b2.cam, got_zoom, want_cam, want_zoom, "OK" if ok else "FAIL"])

	# 再模拟「标题页全新进入」：清掉 restore，应回到居中第一章
	b2.queue_free()
	await process_frame
	game.boot_restore = false
	var b3: Node = load("res://scenes/boot.tscn").instantiate()
	root.add_child(b3)
	await process_frame
	await process_frame
	print("FRESH cam=%s zoom=%.3f -> %s"
		% [b3.cam, b3.edge / b3.base_edge, "OK" if b3.cam.length() < 0.01 else "FAIL"])
	quit()
