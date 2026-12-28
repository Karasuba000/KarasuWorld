extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _find(n: Node, cls: String, out: Array) -> void:
	for c in n.get_children():
		if c.is_class(cls):
			out.append(c)
		_find(c, cls, out)

func _run() -> void:
	var scene: Control = load("res://scenes/settings.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout
	scene.call("_show_qr")
	await create_timer(0.2).timeout
	var trs: Array = []
	_find(scene, "TextureRect", trs)
	for t in trs:
		print("TEX rect=", t.get_global_rect(), " min=", t.custom_minimum_size)
	var btns: Array = []
	_find(scene, "Button", btns)
	for b in btns:
		print("BTN ", b.text, " rect=", b.get_global_rect())
	var modal = scene.get("_modal")
	print("MODAL rect=", modal.get_global_rect() if modal != null else "null")
	quit()
