extends SceneTree

## HMS 自检：绝对时间求值、父子层级、自由参考系、旧谱面兼容、循环保护。
## 运行: godot --headless --path <工程> -s res://tests/test_hms.gd

var errors := 0


func _initialize() -> void:
	print("[HMS] begin")
	_run()
	print("[HMS] errors=%d" % errors)
	quit(1 if errors > 0 else 0)


func _check(name: String, ok: bool) -> void:
	if ok:
		print("[PASS] " + name)
	else:
		errors += 1
		print("[FAIL] " + name)


func _approx(a: Vector2, b: Vector2, eps := 0.01) -> bool:
	return a.distance_to(b) <= eps


func _run() -> void:
	# 1. 旧谱面：没有 motion 也必须有 stage/chart/lane
	var legacy := MotionChartAdapter.build({"notes": []})
	_check("旧谱面自动补 stage", legacy.has_space("stage"))
	_check("旧谱面自动补 chart", legacy.has_space("chart"))
	_check("旧谱面自动补 lane_3", legacy.has_space("lane_3"))
	var legacy_note := {"lane": 2, "t": 1.0}
	_check("旧音符回退 lane_2", legacy.note_space_id(legacy_note) == "lane_2")
	_check("旧音符默认单位变换", legacy.evaluate_note_transform(legacy_note, 1.0).is_equal_approx(Transform2D.IDENTITY))

	# 2. 层级：chart 位移 + lane 位移
	var chart := {
		"motion": {
			"spaces": [
				{"id": "chart", "parent": "stage", "type": "chart", "transform": {"position": [10, 0]}},
				{"id": "lane_0", "parent": "chart", "type": "lane", "transform": {"position": [20, 5]}},
			]
		}
	}
	var ev := MotionChartAdapter.build(chart)
	_check("父子位置相加", _approx(ev.evaluate_point("lane_0", 0.0, Vector2.ZERO), Vector2(30, 5)))

	# 3. 自由参考系 + 关键帧，绝对时间回放
	var free_chart := {
		"motion": {
			"spaces": [
				{"id": "free_1", "parent": "chart", "type": "free", "transform": {"position": [100, 0]}}
			],
			"tracks": [
				{"id": "free_1_move", "target": "free_1", "interpolation": 0, "keyframes": [
					{"t": 0.0, "transform": {"position": [100, 0]}},
					{"t": 2.0, "transform": {"position": [300, 0]}},
				]},
				{"id": "note_fly", "target": "", "interpolation": 0, "keyframes": [
					{"t": 0.0, "transform": {"position": [0, 0]}},
					{"t": 2.0, "transform": {"position": [50, 0]}},
				]}
			]
		}
	}
	var fev := MotionChartAdapter.build(free_chart)
	_check("自由层 t=0", _approx(fev.evaluate_point("free_1", 0.0, Vector2.ZERO), Vector2(100, 0)))
	_check("自由层 t=1 插值", _approx(fev.evaluate_point("free_1", 1.0, Vector2.ZERO), Vector2(200, 0)))
	_check("自由层 t=2 终点", _approx(fev.evaluate_point("free_1", 2.0, Vector2.ZERO), Vector2(300, 0)))
	_check("自由层 t=8 保持终点", _approx(fev.evaluate_point("free_1", 8.0, Vector2.ZERO), Vector2(300, 0)))
	var free_note := {"lane": 0, "t": 1.0, "motion": {"space": "free_1"}}
	_check("音符可脱离原轨道", fev.note_space_id(free_note) == "free_1")
	_check("脱离轨道后视觉求值", _approx(fev.evaluate_note_transform(free_note, 1.0).origin, Vector2(200, 0)))
	_check("判定 lane 仍保留", int(free_note["lane"]) == 0)
	var local_note := {"lane": 0, "t": 1.0, "motion": {"space": "free_1", "track": "note_fly"}}
	_check("音符局部轨道叠加", _approx(fev.evaluate_note_transform(local_note, 1.0).origin, Vector2(225, 0)))

	# 4. 旋转 + 缩放：Transform2D 保留完整矩阵
	var tr := MotionTransform.new()
	tr.rotation = PI * 0.5
	tr.scale = Vector2(2.0, 3.0)
	tr.position = Vector2(5, 7)
	var mat := tr.to_transform()
	_check("旋转 90° 后 x 轴朝下", _approx(mat.x, Vector2(0, 2)))
	_check("旋转 90° 后 y 轴朝左", _approx(mat.y, Vector2(-3, 0)))

	# 5. 循环引用不能死递归
	var cycle := MotionChartAdapter.build({
		"motion": {
			"spaces": [
				{"id": "a", "parent": "b", "type": "free"},
				{"id": "b", "parent": "a", "type": "free"},
			]
		}
	})
	var cyc := cycle.evaluate_world_transform("a", 0.0)
	_check("循环引用被拦截", cyc.is_equal_approx(Transform2D.IDENTITY))

	print("[HMS] done")
