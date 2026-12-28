extends Node

## 编辑器 BPM 重排按钮截图（非 headless）
## 用法：Godot --path <工程> res://tools/shot_editor_bpm.tscn

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = get_node("/root/Game")
	game.editor_target = "res://songs/_boss_riyue"
	game.editor_entry = ""
	var ed: Control = load("res://scenes/editor.tscn").instantiate()
	add_child(ed)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.8).timeout
	ed.info_box.visible = true
	ed.bpm_spin.value = 128.0
	await get_tree().process_frame
	var p: Node = ed.bpm_spin
	while p != null and not (p is ScrollContainer):
		p = p.get_parent()
	if p is ScrollContainer:
		(p as ScrollContainer).scroll_vertical = 0
	await get_tree().process_frame
	if p is ScrollContainer:
		(p as ScrollContainer).scroll_vertical = 170
	await get_tree().create_timer(0.4).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://tools/shot_editor_bpm.png")
	print("SHOT ", img.get_size(), " btn=", ed.bpm_retime_btn.text)
	get_tree().quit()
