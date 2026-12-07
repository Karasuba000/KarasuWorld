extends SceneTree

## 真实入口自检：打开虚无碎片包 → 找到 IN 那条乱码方块 → 用鼠标事件点五次

func _init() -> void:
	call_deferred("_run")

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png("res://tools/" + name)
	print("SHOT ", name)

func _find_mask(node: Node, out: Array) -> void:
	if node is Control and node.mouse_filter == Control.MOUSE_FILTER_STOP and node.get_signal_connection_list("gui_input").size() > 0:
		out.append(node)
	for c in node.get_children():
		_find_mask(c, out)

func _click(c: Control) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(10, 10)
	c.gui_input.emit(ev)

func _run() -> void:
	var ps: Control = load("res://scenes/collectibles.tscn").instantiate()
	root.add_child(ps)
	await process_frame
	await process_frame
	var game := root.get_node("Game")
	game.collect["void_in"] = {"at": 0, "paid": 1}
	ps._open_package("void")
	await create_timer(0.4).timeout
	var masks: Array = []
	_find_mask(ps, masks)
	print("IN mask found=", masks.size())
	await _shot("shot_void_in_entry.png")
	if masks.is_empty():
		quit()
		return
	for i in 4:
		_click(masks[0])
	await process_frame
	print("AFTER4 taps=", ps._white_taps)
	_click(masks[0])
	await process_frame
	await process_frame
	await process_frame
	print("AFTER5 scene=", current_scene, " is_boss=", current_scene != null and current_scene.name == "BossBaishui")
	quit()
