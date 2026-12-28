extends SceneTree

## 临时验证：设置页点 English 后，是否真的写设置并重载页面。

func _initialize() -> void:
	call_deferred("_run")

func _find_button(n: Node, text: String) -> Button:
	if n is Button and str(n.text) == text:
		return n
	for c in n.get_children():
		var b := _find_button(c, text)
		if b != null:
			return b
	return null

func _run() -> void:
	var game = root.get_node("Game")
	var loc = root.get_node("Loc")
	game.settings["language"] = "zh"
	loc.language = "zh"
	game._nav_ms = 0
	var s = load("res://scenes/settings.tscn").instantiate()
	root.add_child(s)
	for i in 3:
		await process_frame
	var b := _find_button(s, "English")
	print("BTN_EN=", b != null)
	if b != null:
		b.pressed.emit()
	for i in 5:
		await process_frame
	print("LANG=", loc.language)
	print("SETTING=", str(game.settings.get("language", "")))
	print("SCENE=", current_scene.scene_file_path if current_scene != null else "null")
	var has_zh := false
	var has_en := false
	if current_scene != null:
		has_zh = _find_button(current_scene, "中文") != null
		has_en = _find_button(current_scene, "English") != null
	print("RELOADED_BUTTONS=", has_zh, "/", has_en)
	loc.set_language("zh")
	quit()
