extends SceneTree

## MIT-3 回归：真实跑一次 Game.goto_scene，确认过场不会把导航卡死。
## 期望：先合拢 → 换场景 → 张开，最后 current_scene 就是目标场景，且 _nav_busy 归 false。

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	var menu: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	for i in 4:
		await process_frame
	game.goto_scene("res://scenes/settings.tscn")
	var seen_close := false
	for i in 60:
		await process_frame
		if game._nav_fx != null and game._nav_fx.visible and game._nav_fx._cover > 0.9:
			seen_close = true
	var cur := current_scene.scene_file_path if current_scene != null else "<null>"
	print("NAV_TEST close_seen=", seen_close, " current=", cur, " busy=", game._nav_busy,
		" fx_visible=", game._nav_fx.visible if game._nav_fx != null else "na")
	quit()
