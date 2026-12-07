extends SceneTree

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var list = scene.get("song_list")
	var hint = scene.get("hint_line")
	print("MENU_STATE clip=", list.clip_contents, " hint_visible=", hint.visible, " rows=", list.rows.size())
	list.go(list.rows.size() - 1, false)
	await process_frame
	print("GO index=", list.index, " offset=", list.offset, " row_h=", list.row_h)
	var nodes: Array = list.row_nodes
	for i in nodes.size():
		var row = nodes[i]
		if not is_instance_valid(row):
			continue
		var top: float = row.global_position.y
		var bottom: float = top + row.size.y
		var overlay := row.get_child(row.get_child_count() - 1) as BossCorruption
		var redact := overlay != null and overlay.mode == BossCorruption.Mode.ROW
		print("ROW ", i + 1, " top=", snappedf(top, 0.1), " bottom=", snappedf(bottom, 0.1), " redact=", redact, " overlay_size=", (overlay.size if overlay else Vector2.ZERO))
	var head_bottom := 0.0
	var head = scene.get_node_or_null("VBoxContainer/Head")
	print("LIST rect=", list.get_global_rect())
	quit()
