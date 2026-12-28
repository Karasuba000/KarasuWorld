extends SceneTree

## 剧情工具条截图：真实第一章，跑到铃在社务所的那句，分别截
## ① 常规态（工具条 + 立绘 + 对话框）② 自动开启态 ③ 对话记录面板 ④ 隐藏界面态。
## 窗口模式运行（不能加 --headless）。

const STORY := "res://story/inari_01_arrival.txt"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var player: Control = load("res://scripts/story_player.gd").new()
	player.auto_start = false
	root.add_child(player)
	for i in 4:
		await process_frame

	if not player.load_file(STORY):
		print("[FAIL] 剧本加载失败 ", player.get_errors())
		quit()
		return
	player.start()

	# 跑到“稻荷崎铃 + 社务所”那句
	var guard := 0
	var found := false
	while guard < 4000:
		guard += 1
		var st: int = player.state
		if st == 6 or st == 1:
			player._lock_t = 0.0
			player.try_advance()
			await process_frame
			continue
		if st == 5:
			if not player.current_choices.is_empty():
				var opt: Dictionary = player.current_choices[0]
				player._on_choice_pressed(str(opt.get("text", "")), str(opt.get("target", "")))
			await process_frame
			continue
		if st == 2:
			var name := str(player._current_entry.get("name", ""))
			var bg := str(player._bg_spec)
			if name == "稻荷崎铃" and bg.find("scene_office_day") >= 0:
				found = true
				break
			player._lock_t = 0.0
			player.try_advance()
			await process_frame
			continue
		if st == 4:
			break
		await process_frame

	print("[FOUND] ", found, " 背景=", player._bg_spec, " 说话人=", str(player._current_entry.get("name", "")))
	player._lock_t = 0.0
	player._complete_typing(false)
	for i in 10:
		await process_frame
	await create_timer(0.35).timeout

	await _snap("shot_tools_1_bar.png")

	player._toggle_auto()
	for i in 4:
		await process_frame
	await _snap("shot_tools_2_auto.png")
	player._toggle_auto()
	for i in 4:
		await process_frame

	player._open_log()
	for i in 6:
		await process_frame
	await create_timer(0.2).timeout
	await _snap("shot_tools_3_log.png")
	print("[LOG] 行数=", player._log_box.get_child_count(), " 历史=", player._history.size())
	player._close_log()
	for i in 4:
		await process_frame

	player._toggle_ui_hidden()
	for i in 6:
		await process_frame
	await _snap("shot_tools_4_hidden.png")

	player._toggle_ui_hidden()
	for i in 4:
		await process_frame
	player.queue_free()
	print("STORY_TOOLS_SHOT_DONE=true")
	quit()


func _snap(file: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/" + file)
	print("[SHOT] ", file)
