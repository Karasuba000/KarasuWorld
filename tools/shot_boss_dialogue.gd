extends SceneTree

## 白穗血日关自检：对话事件 + 红色主题背景
## 用法：Godot --path <工程> --script res://tools/shot_boss_dialogue.gd（非 headless）

var ps: Control

func _init() -> void:
	call_deferred("_run")

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png("res://tools/" + name)
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())

func _warp(target: float, step_ms := 200.0) -> void:
	var guard := 0
	while ps.now < target and guard < 1600:
		ps.hp = ps.hp_max
		ps.start_ms -= step_ms
		await process_frame
		await process_frame
		guard += 1
	await process_frame

func _run() -> void:
	var game: Node = root.get_node("Game")
	var song: Dictionary = game.load_dir_song("res://songs/_boss_riyue")
	game.last_play = {"song": song, "diff": "in"}
	ps = load("res://scenes/play.tscn").instantiate()
	root.add_child(ps)
	await process_frame
	await process_frame
	await create_timer(2.6).timeout
	print("BOSS_RED=", ps.boss_red, " track_red=%.1f" % ps.track_red,
		" accent=", ps.bg_terrain.accent if ps.bg_terrain != null else "null",
		" fx=", ps.effects.size())

	await _warp(8.0)
	print("A dl now=%.2f" % ps.now)
	await _shot("shot_boss_dialogue_a.png")

	await _warp(84.6)
	print("NOISE dl now=%.2f" % ps.now)
	await _shot("shot_boss_dialogue_noise.png")

	await _warp(89.5)
	print("B now=%.2f" % ps.now)
	await _shot("shot_boss_dialogue_b.png")
	quit()
