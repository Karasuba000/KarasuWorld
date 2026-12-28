extends SceneTree

## 新手教程八步全流程自动通关自检：验证新增的双押、综合演练可正常判定并进入结算

var scene: Control
var visited := {}
var frames := 0
var key_lanes := [false, false, false, false]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	scene = load("res://scenes/tutorial.tscn").instantiate()
	root.add_child(scene)
	while frames < 400000 and (Time.get_ticks_msec() < 150000):
		frames += 1
		await process_frame
		var st := str(scene.get("state"))
		if st == "result":
			break
		visited[int(scene.get("phase"))] = true
		if st == "keys":
			for lane in 4:
				scene.set("key_down", [true, true, true, true])
				(scene.get("key_seen") as Array)[lane] = true
			scene.call("_check_keys_done")
			scene.set("key_down", [false, false, false, false])
			continue
		if st != "run":
			continue
		var clock := float(scene.get("clock"))
		var notes: Array = scene.get("notes")
		var downs := [false, false, false, false]
		for n in notes:
			if bool(n["done"]):
				continue
			var lane := int(n["lane"])
			var tp := str(n.get("type", "tap"))
			var t := float(n["t"])
			if tp == "hold":
				if not bool(n.get("holding", false)) and clock >= t - 0.012:
					downs[lane] = true
					scene.set("key_down", downs)
					scene.call("_press_lane", lane)
				elif bool(n.get("holding", false)):
					downs[lane] = true
			elif tp == "catch":
				if clock >= t - 0.018 and clock <= t + 0.14:
					downs[lane] = true
			else:
				if clock >= t - 0.012:
					scene.set("key_down", downs)
					scene.call("_press_lane", lane)
		scene.set("key_down", downs)
	var counts: Dictionary = scene.get("counts")
	var phases: Array = scene.get("PHASES")
	print("TUT_RESULT state=", scene.get("state"), " phases=", phases.size(), " visited=", visited.size(),
		" P=", counts["perfect"], " G=", counts["good"], " M=", counts["miss"], " frames=", frames)
	var ok := str(scene.get("state")) == "result" and int(phases.size()) == 8 and visited.size() == 8 \
		and int(counts["miss"]) == 0 and int(counts["perfect"]) + int(counts["good"]) > 80
	print("TUT_AUTOPLAY ", "PASS" if ok else "FAIL")
	quit()