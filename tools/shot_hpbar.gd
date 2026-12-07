extends SceneTree

## 冒烟测试：拍乱码方块转场 + 血条三个血量档位
## 用法：Godot --path <工程> --script res://tools/shot_hpbar.gd（非 headless）

var shot := "res://tools/"
var ps: Control

func _init() -> void:
	call_deferred("_run")

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(shot + name)
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())

func _run() -> void:
	var game: Node = root.get_node("Game")
	var song: Dictionary = game.load_dir_song("res://songs/_boss_riyue")
	if song.is_empty():
		quit()
		return
	game.last_play = {"song": song, "diff": "in"}
	ps = load("res://scenes/play.tscn").instantiate()
	root.add_child(ps)
	await process_frame
	await _shot("shot_entry_blocks.png")
	await create_timer(3.0).timeout
	if ps.audio != null:
		ps.audio.stop()
	ps.hp = ps.hp_max
	await _shot("shot_hpbar_100.png")
	ps.hp = 62.0
	await _shot("shot_hpbar_62.png")
	ps.hp = 14.0
	await _shot("shot_hpbar_14.png")
	quit()
