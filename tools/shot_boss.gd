extends SceneTree

## 白穗关自检：截图 + 关键状态（先停音乐再拨 _t，避免被音频同步拉回）

var shot := "res://tools/"

func _init() -> void:
	call_deferred("_run")

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(shot + name)
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())

func _run() -> void:
	var ps: Control = load("res://scenes/boss_baishui.tscn").instantiate()
	root.add_child(ps)
	await process_frame
	await process_frame
	print("READY chart=", ps._chart.size(), " normal=", ps._total_normal, " len=%.2f" % ps._len, " audio=", ps._audio.stream)
	await create_timer(2.6).timeout
	print("T0 t=%.1f phase=%d notes=%d gauge=%.1f" % [ps._t, ps._phase, ps._notes.size(), ps._gauge])
	await _shot("shot_boss_intro.png")

	ps._audio.stop()
	# 白穗音符：拨到它落地前 1s，等生成后再按
	var spike_t := -1.0
	var spike_lane := 0
	for c in ps._chart:
		if int(c["kind"]) == 1 and float(c["t"]) > 6.0:
			spike_t = float(c["t"])
			spike_lane = int(c["lane"])
			break
	ps._t = spike_t - 1.0
	await create_timer(0.95).timeout
	print("SPIKE falling t=%.1f gauge=%.1f grains=%d notes=%d" % [ps._t, ps._gauge, ps._grains, ps._notes.size()])
	await _shot("shot_boss_spike_fall.png")
	ps._t = spike_t
	ps._press_lane(spike_lane)
	print("SPIKE hit gauge=%.1f grains=%d" % [ps._gauge, ps._grains])
	await _shot("shot_boss_spike_hit.png")

	# 三米阶段
	ps._t = ps._len * 0.62
	await create_timer(0.6).timeout
	print("PHASE2 t=%.1f phase=%d gauge=%s" % [ps._t, ps._phase, ps._gauge_lbl.text])
	await _shot("shot_boss_phase2.png")

	# 抬头阶段：按一下就该死
	ps._t = ps._len * 0.87
	await create_timer(0.3).timeout
	print("PHASE3 t=%.1f phase=%d hint=%s" % [ps._t, ps._phase, ps._hint.text])
	await _shot("shot_boss_phase3.png")
	var ev := InputEventKey.new()
	ev.keycode = KEY_D
	ev.pressed = true
	ps._unhandled_key_input(ev)
	print("LOOKUP dead=%s reason=%s" % [ps._dead, ps._dead_reason])

	# 穗满失败
	ps._dead = false
	ps._gauge = 99.4
	ps._t = ps._len * 0.5
	await create_timer(0.6).timeout
	print("FULL dead=%s reason=%s cover=%s" % [ps._dead, ps._dead_reason, ps._cover.visible])
	await _shot("shot_boss_fail.png")
	quit()
