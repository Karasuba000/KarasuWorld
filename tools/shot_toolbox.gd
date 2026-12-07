extends SceneTree

## 娱乐工具箱自检：直出 1280x720 截图，并打印关键状态

var shot_dir := "res://tools/"

func _init() -> void:
	call_deferred("_run")

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(shot_dir + name)
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())

func _run() -> void:
	var ps: Control = load("res://scenes/toolbox.tscn").instantiate()
	root.add_child(ps)
	await process_frame
	await process_frame
	print("READY page=", ps.page, " tabs=", ps.tabs.size(), " pads=", ps.pads.size())
	await _shot("shot_toolbox_metro_idle.png")

	ps.metro_btn.emit_signal("pressed")
	await create_timer(1.6).timeout
	print("METRO bpm=", ps.bpm, " beat=", ps.beat_idx, " running=", ps.metro_running, " btn=", ps.metro_btn.text)
	await _shot("shot_toolbox_metro_run.png")

	ps._set_bar(6)
	ps.tabs[1].emit_signal("pressed")
	await create_timer(0.3).timeout
	print("PAGE=", ps.page)
	for i in 14:
		var pad: Button = ps.pads[i % 4]
		pad.emit_signal("button_down")
		await create_timer(0.07).timeout
		pad.emit_signal("button_up")
		await create_timer(0.05).timeout
	print("TAP count=", ps.tap_count, " bars=", ps.bars.size())
	await _shot("shot_toolbox_tap.png")

	ps.pads[0].emit_signal("button_down")
	ps.pads[1].emit_signal("button_down")
	await create_timer(0.35).timeout
	await _shot("shot_toolbox_tap_hold.png")
	ps.pads[0].emit_signal("button_up")
	ps.pads[1].emit_signal("button_up")
	await create_timer(0.2).timeout

	ps._reset_tap()
	print("RESET count=", ps.tap_count, " bars=", ps.bars.size())

	# 样式面板：8 轨 / 条宽 40 / 速度 480 / 换色
	ps._set_lane_count(8)
	ps._select_lane(2)
	ps.lane_colors[2] = Color("#FFD24A")
	ps.lane_alpha[2] = 0.6
	ps._style_chips()
	ps.bar_w = 40.0
	ps.tap_speed = 480.0
	ps.grid_gap = 28.0
	print("STYLE lanes=", ps.lane_count, " pads=", ps.pads.size(), " chips=", ps.chips.size())
	for i in 10:
		var pad2: Button = ps.pads[i % 8]
		pad2.emit_signal("button_down")
		await create_timer(0.06).timeout
		pad2.emit_signal("button_up")
		await create_timer(0.04).timeout
	await _shot("shot_toolbox_tap_style.png")
	quit()
