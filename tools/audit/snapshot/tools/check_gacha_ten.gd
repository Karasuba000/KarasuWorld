extends Node

func _ready() -> void:
	var results := []
	for i in range(10):
		var rarity := "blue"
		if i == 2 or i == 8:
			rarity = "gold"
		elif i == 1 or i == 5:
			rarity = "purple"
		results.append({
			"rarity": rarity,
			"slot": "残页" if rarity == "blue" else ("单曲" if rarity == "gold" else "收集品"),
			"display": "测试结果 %02d" % (i + 1),
			"duplicate": false,
			"fragments": 5 if rarity == "blue" else 0,
		})
	Game.gacha_pending_results = results
	Game.gacha_pending_result = {}
	var scene: Control = load("res://scenes/gacha_test.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	print("TEN_MODE=", scene._ten_mode)
	print("TEN_COUNT=", scene._ten_results.size())
	print("FIRST_RARITY=", scene.rarity)
	print("FIRST_IS_HIGHEST=", scene.rarity == "gold")

	scene.debug_ten(0, 1.0)
	print("CURSOR1=", scene._ten_cursor, " RARITY=", scene.rarity)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(20, 20)
	scene._input(click)
	print("AFTER_CLICK=", scene._ten_cursor, " PHASE=", scene._ten_phase)

	scene.debug_ten(9, 1.0)
	scene._input(click)
	print("SUMMARY_PHASE=", scene._ten_phase, " SUMMARY_BUILT=", scene._summary_root != null)
	print("TEN_CHECK_DONE")
	Game.gacha_pending_results = []
	get_tree().quit()
