extends SceneTree

## 校准页逻辑自检：连续节拍下，热身拍不计、同一拍不重复计、10 次有效敲击取中位数。
## 运行: godot --headless --path <工程> -s res://tests/test_calibrate.gd

var errors := 0

func _initialize() -> void:
	print("[CALIB] begin")
	_run()

func _check(name: String, ok: bool) -> void:
	if ok:
		print("[PASS] " + name)
	else:
		errors += 1
		print("[FAIL] " + name)

func _run() -> void:
	var scene = load("res://scenes/calibrate.tscn").instantiate()
	root.add_child(scene)
	await process_frame

	scene.active = true
	scene.tick_start_ms = 100000
	scene._last_any_tap_ms = -100000.0
	scene._last_tick_index = -999
	scene.samples.clear()
	scene.tapped = 0

	# 热身 4 拍不计
	scene._register_tap(100010)
	_check("热身拍不计入", int(scene.tapped) == 0)
	_check("热身拍不写样本", (scene.samples as Array).is_empty())

	# 同一拍第二次敲击不重复计
	scene._register_tap(100000 + 4 * 600 + 10)
	_check("第一拍有效", int(scene.tapped) == 1)
	scene._register_tap(100000 + 4 * 600 + 90)
	_check("同一拍不重复计", int(scene.tapped) == 1)

	# 离拍太远不计（落在两拍之间，最近拍偏差 300ms）
	scene._last_any_tap_ms = -100000.0
	scene._register_tap(100000 + 4 * 600 + 300)
	_check("离拍太远不计", int(scene.tapped) == 1)

	# 重新开始，连续 10 次 20ms 晚击
	scene.active = true
	scene.samples.clear()
	scene.tapped = 0
	scene._last_any_tap_ms = -100000.0
	scene._last_tick_index = -999
	for i in 10:
		scene._register_tap(100000 + int(round((4 + i) * 600.0)) + 20)

	_check("10 次有效敲击", (scene.samples as Array).size() == 10)
	_check("中位数为 +20ms", absf(float(scene.suggestion) - 20.0) < 0.001)
	_check("完成后停用输入", not bool(scene.active))

	scene.queue_free()
	print("[CALIB] %s count=%d" % ["PASS" if errors == 0 else "FAILED", errors])
	quit(0 if errors == 0 else 1)
