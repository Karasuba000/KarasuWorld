extends SceneTree

## 剧情入口截图：列表页 + 打开第 1 章后的样子（窗口模式跑，不能加 --headless）
func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	var hub: Control = load("res://scenes/story_hub.tscn").instantiate()
	root.add_child(hub)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_story_hub_list.png")
	print("HUB_ROWS=", hub.get("list_box").get_child_count() if hub.get("list_box") != null else -1)

	hub.call("_open_chapter", 0)
	for i in 10:
		await process_frame
	await create_timer(1.8).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_story_hub_play.png")
	print("PLAYER=", hub.get("player") != null)
	quit()
