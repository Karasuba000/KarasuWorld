extends SceneTree

## 竖屏编辑器回归：
## 1) 特效挂在 fx 层，选中 [特] 特效层后直接在谱面四轨里拖动：空白拖新特效 / 拖条身 / 拖两端
## 2) 右侧竖条是滚动条：拖滑块移动谱面位置；滚轮方向反转（滚轮下 = 内容往上走）
## 3) 音符层轻点放音符；上下滑动只翻页、不放音符
## 用法：Godot --path <工程> --script res://tools/check_editor_fx.gd --rendering-method gl_compatibility

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	print("EDITOR_FX_FAIL ", msg)
	quit(1)

func _mb(pos: Vector2, button: int, pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.button_index = button
	ev.pressed = pressed
	return ev

func _mm(pos: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	return ev

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.editor_target = ""
	game.editor_entry = ""
	var songs: Array = game.songs_of_pack("chapter1")
	if songs.is_empty():
		_fail("no songs")
		return
	var scene: Control = load("res://scenes/editor.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.35).timeout
	var ok: bool = scene.call("load_song", songs[0])
	await create_timer(0.25).timeout
	if not ok:
		_fail("load_song")
		return
	var d: String = scene.get("diff")
	var fx_dict: Dictionary = scene.get("effects_by_diff")
	var fx: Array = fx_dict[d]
	fx.clear()
	scene.set("cursor_time", 8.0)
	scene.set("duration", 90.0)
	scene.set("v_pps", 170.0)
	scene.call("_queue_draw")
	await process_frame

	# 1) 新建 + 自动归入 fx 层
	scene.call("_add_effect", 3.0, 0.8)
	await process_frame
	if fx.size() != 1:
		_fail("add effect size=%d" % fx.size())
		return
	var lid := str(fx[0].get("layer", ""))
	var layers: Array = (scene.get("layers_by_diff") as Dictionary).get(d, [])
	var lay: Dictionary = ChartDoc.layer_by_id(layers, lid)
	if lid == "" or lay.is_empty() or str(lay.get("type", "")) != "fx":
		_fail("effect not bound to fx layer lid=%s" % lid)
		return
	# 选中特效层，后面所有拖动都在谱面里进行
	scene.call("_pick_layer", lid)
	await process_frame

	var r: Rect2 = scene.call("_v_rect")
	var cx := r.position.x + r.size.x * 0.5
	var y9: float = float(scene.call("_v_y_at", 9.0))
	var y10: float = float(scene.call("_v_y_at", 10.0))
	var y11: float = float(scene.call("_v_y_at", 11.0))
	var sr: Rect2 = scene.call("_v_scroll_rect")
	print("LAYOUT chart=", r, " scrollbar=", sr)
	if sr.position.x <= r.end.x:
		_fail("scrollbar overlaps chart")
		return

	# 2) 在谱面空白处按住拖出 2 秒新特效（9s → 11s）
	scene.call("_v_input", _mb(Vector2(cx, y9), MOUSE_BUTTON_LEFT, true))
	scene.call("_v_input", _mm(Vector2(cx, y11)))
	scene.call("_v_input", _mb(Vector2(cx, y11), MOUSE_BUTTON_LEFT, false))
	await process_frame
	if fx.size() != 2:
		_fail("drag-new size=%d" % fx.size())
		return
	var sel: int = int(scene.get("fx_sel"))
	if sel < 0 or sel >= fx.size():
		_fail("drag-new not selected")
		return
	var e1: Dictionary = fx[sel]
	if absf(float(e1["t"]) - 9.0) > 0.05 or absf(float(e1.get("duration", 0.0)) - 2.0) > 0.05:
		_fail("drag-new t/dur=%s/%s" % [str(e1["t"]), str(e1.get("duration", 0.0))])
		return
	if str(e1.get("layer", "")) != lid:
		_fail("drag-new layer=%s" % str(e1.get("layer", "")))
		return

	# 3) 拖条身向下 2 秒：9s → 7s，时长不变
	scene.call("_v_input", _mb(Vector2(cx, y10), MOUSE_BUTTON_LEFT, true))
	scene.call("_v_input", _mm(Vector2(cx, y10 + 2.0 * 170.0)))
	scene.call("_v_input", _mb(Vector2(cx, y10 + 2.0 * 170.0), MOUSE_BUTTON_LEFT, false))
	await process_frame
	sel = int(scene.get("fx_sel"))
	if sel < 0 or sel >= fx.size():
		_fail("move lost selection")
		return
	e1 = fx[sel]
	if absf(float(e1["t"]) - 7.0) > 0.12 or absf(float(e1.get("duration", 0.0)) - 2.0) > 0.06:
		_fail("move t/dur=%s/%s" % [str(e1["t"]), str(e1.get("duration", 0.0))])
		return

	# 4) 拖上端（时长终点 9s）到 10s：时长 2 → 3
	var y_end: float = float(scene.call("_v_y_at", 9.0))
	var y_end2: float = float(scene.call("_v_y_at", 10.0))
	scene.call("_v_input", _mb(Vector2(cx, y_end), MOUSE_BUTTON_LEFT, true))
	scene.call("_v_input", _mm(Vector2(cx, y_end2)))
	scene.call("_v_input", _mb(Vector2(cx, y_end2), MOUSE_BUTTON_LEFT, false))
	await process_frame
	e1 = fx[int(scene.get("fx_sel"))]
	if absf(float(e1["t"]) - 7.0) > 0.12 or absf(float(e1.get("duration", 0.0)) - 3.0) > 0.08:
		_fail("resize-end t/dur=%s/%s" % [str(e1["t"]), str(e1.get("duration", 0.0))])
		return

	# 5) 拖下端（起点 7s）到 6s：起点 7 → 6，时长 3 → 4
	var y_start: float = float(scene.call("_v_y_at", 7.0))
	var y_start2: float = float(scene.call("_v_y_at", 6.0))
	scene.call("_v_input", _mb(Vector2(cx, y_start), MOUSE_BUTTON_LEFT, true))
	scene.call("_v_input", _mm(Vector2(cx, y_start2)))
	scene.call("_v_input", _mb(Vector2(cx, y_start2), MOUSE_BUTTON_LEFT, false))
	await process_frame
	e1 = fx[int(scene.get("fx_sel"))]
	if absf(float(e1["t"]) - 6.0) > 0.12 or absf(float(e1.get("duration", 0.0)) - 4.0) > 0.08:
		_fail("resize-start t/dur=%s/%s" % [str(e1["t"]), str(e1.get("duration", 0.0))])
		return

	# 6) 右侧滚动条：拖滑块往上 = 移动谱面位置（往后看）
	scene.set("cursor_time", 8.0)
	scene.call("_queue_draw")
	await process_frame
	var thumb: Rect2 = scene.call("_v_scroll_thumb")
	if thumb.position.x < sr.position.x or thumb.end.x > sr.end.x:
		_fail("thumb outside scrollbar")
		return
	var tc := thumb.position + thumb.size * 0.5
	scene.call("_v_input", _mb(tc, MOUSE_BUTTON_LEFT, true))
	scene.call("_v_input", _mm(tc - Vector2(0, 120)))
	scene.call("_v_input", _mb(tc - Vector2(0, 120), MOUSE_BUTTON_LEFT, false))
	await process_frame
	var after_scroll: float = float(scene.get("cursor_time"))
	if after_scroll <= 8.5:
		_fail("scrollbar drag did not move chart cursor=%.3f" % after_scroll)
		return
	if bool(scene.get("v_scroll_drag")):
		_fail("scrollbar drag not released")
		return

	# 7) 滚轮方向反转：滚轮往下 = 时间往回（内容往上走）
	scene.set("cursor_time", 20.0)
	scene.call("_v_input", _mb(Vector2(cx, y10), MOUSE_BUTTON_WHEEL_DOWN, true))
	await process_frame
	var after_wheel: float = float(scene.get("cursor_time"))
	if after_wheel >= 20.0:
		_fail("wheel down did not reverse cursor=%.3f" % after_wheel)
		return

	# 8) 保存字段归一化保留 layer
	var norm: Array = ChartLoader.normalize_effects([{"t": 1.2, "type": "no_signal", "duration": 2.5, "layer": "fx_1"}])
	if norm.is_empty() or str(norm[0].get("layer", "")) != "fx_1":
		_fail("normalize_effects dropped layer")
		return

	# 截图：视野里放几条不同类型特效，选中中间一条，右侧显示滚动条
	var sample := [
		{"t": 6.2, "type": "no_signal", "strength": 0.9, "duration": 1.2, "layer": lid},
		{"t": 7.0, "type": "grayscale", "strength": 0.8, "duration": 1.0, "layer": lid},
		{"t": 8.7, "type": "flash", "strength": 0.9, "duration": 0.4, "layer": lid},
		{"t": 9.1, "type": "chromatic", "strength": 0.7, "duration": 0.8, "layer": lid},
	]
	fx_dict[d] = sample
	scene.set("effects_by_diff", fx_dict)
	scene.set("fx_sel", 1)
	scene.set("cursor_time", 8.0)
	scene.call("_pick_layer", lid)
	scene.call("_sync_fx_controls", sample[1])
	scene.call("_update_status")
	if scene.get("fx_box") != null:
		scene.get("fx_box").visible = true
		scene.get("fx_btn").text = "特效设置 ▾"
	scene.call("_queue_draw")
	await create_timer(0.45).timeout
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_editor_fx.png")

	# 9) 音符层：轻点放音符；上下滑动只翻页不放音符
	var notes_dict: Dictionary = scene.get("notes_by_diff")
	var notes: Array = notes_dict[d]
	notes.clear()
	scene.call("_pick_layer", "main")
	scene.set("cursor_time", 8.0)
	scene.call("_queue_draw")
	await process_frame
	var ytap: float = float(scene.call("_v_y_at", 8.0))
	scene.call("_v_input", _mb(Vector2(cx, ytap), MOUSE_BUTTON_LEFT, true))
	scene.call("_v_input", _mb(Vector2(cx, ytap), MOUSE_BUTTON_LEFT, false))
	await process_frame
	if notes.size() != 1:
		_fail("tap place note count=%d" % notes.size())
		return
	var cursor_before_swipe: float = float(scene.get("cursor_time"))
	scene.call("_v_input", _mb(Vector2(cx, ytap), MOUSE_BUTTON_LEFT, true))
	scene.call("_v_input", _mm(Vector2(cx, ytap - 60.0)))
	scene.call("_v_input", _mb(Vector2(cx, ytap - 60.0), MOUSE_BUTTON_LEFT, false))
	await process_frame
	if notes.size() != 1:
		_fail("swipe placed note count=%d" % notes.size())
		return
	if float(scene.get("cursor_time")) >= cursor_before_swipe:
		_fail("swipe up did not move chart")
		return

	print("EDITOR_FX_OK layer=", lid, " fx=", sample.size(), " shot=", img.get_size(),
		" scroll_after=", snappedf(after_scroll, 0.01), " wheel_after=", snappedf(after_wheel, 0.01))
	quit(0)