extends SceneTree

## 验证新存档主链路（剧情已与教程解绑后的版本）：
## 清空存档 → 开机演示 → 新手教程 → 回到章节页（不再自动弹序章）→ 剧情入口里读第 1 章 → 存档记已读。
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

	# 3) 教程结算 → 返回章节选择：必须回 boot，且不再把人推进 story_prologue
	await create_timer(0.45, true, false, true).timeout
	if to_tutorial:
		current_scene.call("_finish")
		for i in 3:
			await process_frame
		current_scene.call("_go_back")
	for i in 8:
		await process_frame
	var back_boot := current_scene != null and current_scene.scene_file_path == "res://scenes/boot.tscn"
	var no_auto_story := current_scene == null or current_scene.scene_file_path != "res://scenes/story_prologue.tscn"
	var story_untouched := int(game.story.get("inari_01_arrival_v2", 0)) != 1
	print("BACK_BOOT=", back_boot, " NO_AUTO_STORY=", no_auto_story, " STORY_UNTOUCHED=", story_untouched)

	# 4) 剧情入口：列表铺全、第 1 章可读、读完写进存档、第 2 章随即开放
	change_scene_to_file("res://scenes/story_hub.tscn")
	for i in 6:
		await process_frame
	var hub := current_scene
	var hub_ok := hub != null and hub.scene_file_path == "res://scenes/story_hub.tscn"
	var rows := -1
	if hub_ok and hub.get("list_box") != null:
		rows = hub.get("list_box").get_child_count()
	var locked_before := bool(hub.call("is_unlocked", 1)) if hub_ok else true
	if hub_ok:
		hub.call("_open_chapter", 0)
	for i in 6:
		await process_frame
	var player_opened := hub_ok and hub.get("player") != null
	if hub_ok and hub.get("player") != null:
		hub.get("player").call("_finish")
	for i in 8:
		await process_frame
	var story_marked := int(game.story.get("inari_01_arrival_v2", 0)) == 1
	var player_closed := hub_ok and hub.get("player") == null
	var unlocked_next := bool(hub.call("is_unlocked", 1)) if hub_ok else false
	var still_hub := current_scene != null and current_scene.scene_file_path == "res://scenes/story_hub.tscn"
	print("HUB_OK=", hub_ok, " ROWS=", rows, " LOCKED_CH2_BEFORE=", (not locked_before),
		" PLAYER_OPENED=", player_opened, " STORY_MARKED=", story_marked,
		" PLAYER_CLOSED=", player_closed, " UNLOCKED_CH2=", unlocked_next, " STILL_HUB=", still_hub)

	# 5) 还原测试前的存档与内存状态
	_restore_bytes(save_path, save_bytes, had_save)
	_restore_bytes(bak_path, bak_bytes, had_bak)
	game.load_save()
	game.load_account()
	Engine.set_meta("wuyu_intro_played_session", false)
	Engine.set_meta("wuyu_sync_notice_shown_session", false)

	var ok: bool = clear_deleted and clear_state and boot_seen and to_tutorial and guide_started \
		and back_boot and no_auto_story and story_untouched \
		and hub_ok and rows == 7 and not locked_before and player_opened and story_marked \
		and player_closed and unlocked_next and still_hub
	print("NEW_SAVE_FLOW_OK=", ok)
	quit()
