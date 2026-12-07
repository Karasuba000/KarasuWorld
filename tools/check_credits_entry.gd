extends SceneTree

## 端到端：设置页点「观看制作人员名单」→ 片尾；片尾跳过后回到设置

func _initialize() -> void:
	call_deferred("_run")

func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text.find(text) >= 0:
		return node
	for c in node.get_children():
		var b := _find_button(c, text)
		if b != null:
			return b
	return null

func _run() -> void:
	var scene: Control = load("res://scenes/settings.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await create_timer(0.6).timeout
	var btn := _find_button(scene, "制作人员名单")
	print("BTN_FOUND=", btn != null)
	if btn == null:
		quit(1)
		return
	btn.pressed.emit()
	await create_timer(0.6).timeout
	print("AFTER_CLICK_SCENE=", str(current_scene.name), " RETURN=", root.get_node("Game").credits_return)
	var cred := current_scene
	await create_timer(0.9).timeout
	# 直接走跳过路径：应淡出并回到设置
	cred._skip()
	await create_timer(1.2).timeout
	print("AFTER_SKIP_SCENE=", str(current_scene.name))
	quit(0)
