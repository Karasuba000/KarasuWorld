extends SceneTree

## MIT-4 验收：主界面"活气"层 + 选中行扫描线。
## 把时间推到扫描线走到行中间的位置再截，避免截到起点看不出东西。

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.current_pack = game.current_pack if game.current_pack != "" else "ch1"
	var sc: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(sc)
	for i in 6:
		await process_frame
	await process_frame
	var list = sc.song_list
	if list != null:
		list._anim_t = 1.4
	var amb: Control = null
	for c in sc.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("ambient_fx.gd"):
			amb = c
	if amb != null:
		amb._t = 6.2
		amb.queue_redraw()
	if list != null:
		list.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_menu_fx.png")
	print("SHOT_MENU_FX ", img.get_size(), " amb=", amb != null, " anim_t=", list._anim_t if list != null else -1.0)
	quit()
