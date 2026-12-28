extends Node

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	Game.refresh_songs()
	Game.current_pack = Game.PACK_SINGLES
	Game.kcoin = 12000
	Game.fragments = 35
	Game.gacha_pity = 12
	Game.gacha_last_results = [
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5"},
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5"},
		{"rarity": "purple", "slot": "收集品", "display": "获得收集品《龙陨 · 上》"},
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5"},
		{"rarity": "gold", "slot": "单曲", "display": "获得单曲《海岸余芒 ~A fresh start~》"},
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5"},
		{"rarity": "purple", "slot": "收集品", "display": "获得收集品《抑制为课 · 其二》（重复获得 · 残页 ×20）"},
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5"},
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5"},
		{"rarity": "blue", "slot": "残页", "display": "获得残页 ×5"},
	]
	var scene: Control = load("res://scenes/gacha.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png("res://tools/shot_gacha_results.png")
	print("saved shot_gacha_results.png err=", err)
	get_tree().quit()
