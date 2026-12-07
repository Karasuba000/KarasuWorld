extends SceneTree

## 冒烟测试：章节地图 → 设置 → 返回，应该回到原来那块地图，而不是居中第一章

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	await create_timer(0.5).timeout
	var b: Node = current_scene
	b.cam = Vector2(1.2, -0.9)
	b.edge = b.base_edge * 1.25
	b._clamp_cam()
	var want_cam: Vector2 = b.cam
	var want_zoom: float = b.edge / b.base_edge
	print("LEAVE cam=%s zoom=%.3f" % [want_cam, want_zoom])

	b._open_sub("res://scenes/settings.tscn")
	await create_timer(0.6).timeout
	print("AT %s back=%s" % [current_scene.name, game.back_scene])

	game.goto_scene(game.go_back_scene())
	await create_timer(0.8).timeout
	var b2: Node = current_scene
	var got_zoom: float = b2.edge / b2.base_edge
	var ok: bool = b2.cam.distance_to(want_cam) < 0.01 and absf(got_zoom - want_zoom) < 0.01
	print("BACK %s cam=%s zoom=%.3f -> %s" % [b2.name, b2.cam, got_zoom, "OK" if ok else "FAIL"])
	quit()
