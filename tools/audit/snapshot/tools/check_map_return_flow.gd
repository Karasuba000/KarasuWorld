extends SceneTree

## 冒烟测试：章节地图 → 单曲集 → 选曲页「章节选择」→ 应回到离开前的位置

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	await create_timer(0.4).timeout
	var b: Node = current_scene
	if b.intro_active:
		b.intro_skipped = true
		b._end_intro()
		await create_timer(1.3).timeout

	b.cam = Vector2(-1.1, 0.7)
	b.edge = b.base_edge * 0.8
	b._clamp_cam()
	var want_cam: Vector2 = b.cam
	var want_zoom: float = b.edge / b.base_edge
	print("LEAVE cam=%s zoom=%.3f" % [want_cam, want_zoom])

	b._enter_chapter(b.singles_i)
	await create_timer(2.4).timeout
	print("AT %s pack=%s" % [current_scene.name, game.current_pack])
	if current_scene.name != "Menu":
		print("FAIL 没进到选曲页")
		quit()
		return

	current_scene._back_to_map()
	await create_timer(1.2).timeout
	var b2: Node = current_scene
	var got_zoom: float = b2.edge / b2.base_edge
	var ok: bool = b2.name == "Boot" and b2.cam.distance_to(want_cam) < 0.01 and absf(got_zoom - want_zoom) < 0.01
	print("BACK %s cam=%s zoom=%.3f -> %s" % [b2.name, b2.cam, got_zoom, "OK" if ok else "FAIL"])
	quit()
