extends Node

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	var results := [
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5", "duplicate": false, "fragments": 5},
		{"rarity": "purple", "slot": "收集品", "display": "获得收集品《龙陨 · 上》", "duplicate": false, "fragments": 0},
		{"rarity": "gold", "slot": "单曲", "display": "获得单曲《海岸余芒 ~A fresh start~》", "duplicate": false, "fragments": 0},
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5", "duplicate": false, "fragments": 5},
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5", "duplicate": false, "fragments": 5},
		{"rarity": "purple", "slot": "收集品", "display": "获得收集品《迟到的送别 · 其一》（重复获得 · 残页 ×20）", "duplicate": true, "fragments": 20},
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5", "duplicate": false, "fragments": 5},
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5", "duplicate": false, "fragments": 5},
		{"rarity": "gold", "slot": "单曲", "display": "获得单曲《高山之巅，万籁俱寂》（重复获得 · 残页 ×100）", "duplicate": true, "fragments": 100},
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5", "duplicate": false, "fragments": 5},
	]
	Game.gacha_pending_results = results
	Game.gacha_pending_result = {}
	Game.gacha_return_scene = "res://scenes/gacha.tscn"
	var scene: Control = load("res://scenes/gacha_test.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	await _shot_ten(scene, 0, "res://tools/shot_gacha_ten_gold.png")
	await _shot_ten(scene, 0, "res://tools/shot_gacha_ten_gold_burst.png", 0.58)
	await _shot_ten(scene, 8, "res://tools/shot_gacha_ten_blue.png")
	await _shot_ten(scene, 9, "res://tools/shot_gacha_ten_last.png")
	await _shot_summary(scene, "res://tools/shot_gacha_ten_summary.png")
	Game.gacha_pending_results = []
	get_tree().quit()

func _shot_ten(scene: Control, index: int, path: String, progress := 1.0) -> void:
	scene.debug_ten(index, progress)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("saved ", path.get_file(), " err=", err)

func _shot_summary(scene: Control, path: String) -> void:
	scene.debug_summary()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("saved ", path.get_file(), " err=", err)
