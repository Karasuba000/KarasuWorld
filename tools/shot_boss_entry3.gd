extends SceneTree

## 白穗入口自检：点「虚无碎片 · IN」的红色方块 5 次 → 进正常 play 场景（血日关）

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	var col: Control = load("res://scenes/collectibles.tscn").instantiate()
	root.add_child(col)
	await process_frame
	await process_frame
	print("COLLECTIBLE taps_target=", col.WHITE_TAPS, " has_void_in=", game.best_score("heishan", "in") != {})
	for i in 4:
		col._on_white_tap()
		await process_frame
	print("AFTER4 taps=", col._white_taps, " scene=", get_scene_name())
	col._on_white_tap()
	await create_timer(1.2).timeout
	await process_frame
	var cur := root.get_child(root.get_child_count() - 1)
	print("AFTER5 scene=", get_scene_name(), " node=", cur.name)
	var ps := _find_play(root)
	if ps != null:
		print("PLAY boss_hp=", ps.boss_hp, " notes=", ps.notes.size(), " forbidden=", ps.forbidden_total,
			" hp=%.1f" % ps.hp, " song=", ps.song.get("title"))
	else:
		print("PLAY NOT FOUND")
	quit()

func _find_play(n: Node) -> Node:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with("play.gd"):
		return n
	for c in n.get_children():
		var r := _find_play(c)
		if r != null:
			return r
	return null

func get_scene_name() -> String:
	if current_scene == null:
		return "<none>"
	return current_scene.name
