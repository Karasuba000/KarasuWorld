extends SceneTree

## 验证新存档主链路：
## 清空存档（真删文件）→ 开机演示结束 → 新手教程 → 主线序章 → 章节地图。
## 测试结束后会恢复运行前的存档文件与内存状态。

func _initialize() -> void:
	call_deferred("_run")

func _read_bytes(path: String) -> PackedByteArray:
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(path)

func _restore_bytes(path: String, bytes: PackedByteArray, existed: bool) -> void:
	if existed:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_buffer(bytes)
			f.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _run() -> void:
	var game: Node = root.get_node("Game")
	await process_frame

	var save_path := "user://save.json"
	var bak_path := "user://save.json.bak"
	var had_save := FileAccess.file_exists(save_path)
	var had_bak := FileAccess.file_exists(bak_path)
	var save_bytes := _read_bytes(save_path)
	var bak_bytes := _read_bytes(bak_path)

	# 1) 清空存档：文件必须被真正删除，且本次进程回到新存档状态
	game.clear_save()
	var clear_deleted: bool = not FileAccess.file_exists(save_path) and not FileAccess.file_exists(bak_path)
	var clear_state: bool = bool(game.fresh_start) and not bool(game.had_local_save) \
		and bool(game.needs_onboarding()) and bool(game.needs_story_prologue())
	print("CLEAR_DELETED=", clear_deleted, " CLEAR_STATE=", clear_state)

	# 2) 直接进 boot，加速跑完整段开机演示，应自动落到 tutorial.tscn
	Engine.time_scale = 30.0
	change_scene_to_file("res://scenes/boot.tscn")
	for i in 5:
		await process_frame
	var boot_seen := current_scene != null and current_scene.scene_file_path == "res://scenes/boot.tscn"
	var loops := 0
	while loops < 5000 and current_scene != null \
		and current_scene.scene_file_path == "res://scenes/boot.tscn" \
		and current_scene.has_method("_skip_intro_to_demo") and bool(current_scene.get("intro_active")):
		await process_frame
		loops += 1
	# 保持加速等淡出 tween 走完，再恢复时间倍率
	for i in 24:
		await process_frame
	Engine.time_scale = 1.0
	for i in 5:
		await process_frame
	var to_tutorial := current_scene != null and current_scene.scene_file_path == "res://scenes/tutorial.tscn"
	var guide_started := int(game.boot_flags().get("guide", 0)) == 1
	print("BOOT_SEEN=", boot_seen, " LOOPS=", loops, " TO_TUTORIAL=", to_tutorial, " GUIDE_STARTED=", guide_started)

	# 3) 教程结束/点“继续·进入序章” → story_prologue.tscn
	await create_timer(0.45, true, false, true).timeout
	if to_tutorial:
		# 先触发教程结算，验证新增的“继续 · 进入序章”按钮构建不报错
		current_scene.call("_finish")
		for i in 3:
			await process_frame
		current_scene.call("_go_story")
	for i in 5:
		await process_frame
	var to_story := current_scene != null and current_scene.scene_file_path == "res://scenes/story_prologue.tscn"
	print("TO_STORY=", to_story)

	# 4) 剧情播完 → 记录进度、回章节地图，且不会再重复弹教程/序章
	await create_timer(0.45, true, false, true).timeout
	if to_story:
		current_scene.call("_finish")
	for i in 8:
		await process_frame
	var story_done := int(game.story.get("inari_01_arrival", 0)) == 1
	var back_boot := current_scene != null and current_scene.scene_file_path == "res://scenes/boot.tscn"
	var no_repeat: bool = not bool(game.needs_onboarding()) and not bool(game.needs_story_prologue())
	print("STORY_DONE=", story_done, " BACK_BOOT=", back_boot, " NO_REPEAT=", no_repeat)

	# 5) 还原测试前的存档与内存状态
	_restore_bytes(save_path, save_bytes, had_save)
	_restore_bytes(bak_path, bak_bytes, had_bak)
	game.load_save()
	game.load_account()
	Engine.set_meta("wuyu_intro_played_session", false)
	Engine.set_meta("wuyu_sync_notice_shown_session", false)

	var ok: bool = clear_deleted and clear_state and boot_seen and to_tutorial and guide_started \
		and to_story and story_done and back_boot and no_repeat
	print("NEW_SAVE_FLOW_OK=", ok)
	quit()