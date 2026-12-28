extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _find_buttons(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Button:
			out.append(c)
		_find_buttons(c, out)

func _run() -> void:
	var scene: Control = load("res://scenes/settings.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout
	scene.call("_open_mystery")
	await create_timer(0.1).timeout
	scene.call("_show_sponsor_confirm")
	await create_timer(0.2).timeout
	var btns: Array = []
	_find_buttons(scene, btns)
	for b in btns:
		if str(b.text) in ["是", "否", "关闭", "支持爱发电"]:
			print("BTN ", b.text, " rect=", b.get_global_rect(), " vis=", b.is_visible_in_tree(),
				" disabled=", b.disabled, " filter=", b.mouse_filter)
			if str(b.text) == "是":
				b.emit_signal("pressed")
	await create_timer(0.2).timeout
	var texts: Array = []
	_find_buttons(scene, texts)
	for b in texts:
		if str(b.text) == "支持爱发电":
			print("AFTER_YES sponsor_exists rect=", b.get_global_rect())
	print("MODAL=", scene.get("_modal"))
	quit()
