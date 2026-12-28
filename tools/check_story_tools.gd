extends SceneTree

## 剧情工具条自检：自动 / 跳过 / 记录 / 隐藏 / 静音 五项各跑一遍真实逻辑。
## 窗口或无窗口都能跑（不开截图）。

const TEXT := """编号: tools_check
标题: 工具条自检
背景: res://assets/story/bg_kyakuden_night.png

<立绘><铃><账本><中>
<稻荷崎铃><第三十七代宫司><第一句，用来测自动和跳过。><默认><>
<旁白><><第二句旁白，长度中等，用来给自动计时。><变淡><>
<旁白><><第三句旁白，测跳过会不会一路推到底。><变淡><>
<稻荷崎铃><第三十七代宫司><第四句，跳过应该停在这里之前的选项上。><默认><>
<选项><继续听><l_go>
<选项><先出去><l_out>
<标签><l_go>
<白穗><主祭神><选了继续听。><默认><>
<跳转><l_end>
<标签><l_out>
<白穗><主祭神><选了先出去。><默认><>
<标签><l_end>
<结束>
"""

var ok := true


func _initialize() -> void:
	call_deferred("_run")


func _fail(msg: String) -> void:
	ok = false
	print("[FAIL] ", msg)


func _run() -> void:
	var player: Control = load("res://scripts/story_player.gd").new()
	player.auto_start = false
	root.add_child(player)
	for i in 3:
		await process_frame

	# ---- 1. 搭 UI：工具条六个按钮都在 ----
	for btn in [player._btn_auto, player._btn_skip, player._btn_log, player._btn_hide, player._btn_sound, player._pause_btn]:
		if btn == null:
			_fail("工具条按钮缺失")
	if player._top_bar == null:
		_fail("工具条容器缺失")
	else:
		print("TOOLBAR_BUTTONS=", player._top_bar.get_child_count())

	# ---- 2. 加载与开局 ----
	if not player.load_text(TEXT, "tools_check"):
		_fail("剧本解析失败：%s" % [str(player.get_errors())])
	player.start()
	for i in 6:
		await process_frame
	if player._history.is_empty():
		_fail("开局后没有写入记录")

	# ---- 3. 自动：开启后应自己往下走 ----
	player._toggle_auto()
	if not player._auto:
		_fail("自动没有打开")
	if player._auto_wait() <= 0.0:
		_fail("自动等待时长算出 0")
	var before: int = player.cursor
	player._lock_t = 0.0
	var waited := 0.0
	while waited < 6.0 and player.cursor == before:
		await process_frame
		waited += 1.0 / 60.0
	if player.cursor == before:
		_fail("自动开启后 6 秒内没有推进")
	else:
		print("AUTO_ADVANCED_AFTER=%.2fs" % waited)
	player._toggle_auto()
	if player._auto:
		_fail("自动没有关掉")

	# ---- 4a. 跳过只跳读过的：全新文本直接跳，第一句没读过就停 ----
	player._toggle_skip()
	if not player._skipping:
		_fail("跳过没有打开")
	var unseen_wait := 0.0
	while unseen_wait < 3.0 and player._skipping:
		await process_frame
		unseen_wait += 1.0 / 60.0
	if player._skipping:
		_fail("撞到未读句还在一路跳（跳过应只看已读）")
	else:
		print("SKIP_STOPPED_AT_UNSEEN_AFTER=%.2fs" % unseen_wait)

	# ---- 4b. 把全文标成已读后，跳过应快速推到选项并收手 ----
	for e in player.entries:
		if str(e.get("type", "")) == "line":
			player._mark_seen(e)
	player._toggle_skip()
	var rows_before: int = player._history.size()
	waited = 0.0
	while waited < 6.0 and player.state != 5:  # CHOOSING
		await process_frame
		waited += 1.0 / 60.0
	if player.state != 5:
		_fail("已读文本下跳过 6 秒内没跑到选项")
	else:
		print("SKIP_STOPPED_AT_CHOICE_AFTER=%.2fs 新增记录=%d" % [waited, player._history.size() - rows_before])
	if player._skipping:
		_fail("跳过到选项处没有自动收手")

	# ---- 5. 记录：能开、有内容、能关 ----
	player._open_log()
	await process_frame
	if not player._log_panel.visible:
		_fail("记录面板没显示")
	if player._log_box.get_child_count() == 0:
		_fail("记录面板是空的")
	else:
		print("LOG_ROWS=", player._log_box.get_child_count())
	player._close_log()
	await process_frame
	if player._log_panel.visible:
		_fail("记录面板关不掉")

	# 选项要先选掉，后面才测得上隐藏
	if player.current_choices.size() > 0:
		var opt: Dictionary = player.current_choices[0]
		player._on_choice_pressed(str(opt.get("text", "")), str(opt.get("target", "")))
	for i in 3:
		await process_frame

	# ---- 6. 隐藏界面 ----
	player._toggle_ui_hidden()
	await process_frame
	if player._panel.visible:
		_fail("隐藏后对话框还在")
	if player._top_bar.visible:
		_fail("隐藏后工具条还在")
	if not player.player_locked():
		_fail("隐藏时没有锁住推进")
	player._toggle_ui_hidden()
	await process_frame
	if not player._panel.visible:
		_fail("恢复后对话框没回来")

	# ---- 7. 静音 ----
	var g: Node = root.get_node_or_null("Game")
	if g == null:
		print("SOUND_TEST=SKIPPED(没有 Game autoload)")
	else:
		var before_muted := bool(g.get("settings").get("muted", false))
		player._toggle_sound()
		var after_muted := bool(g.get("settings").get("muted", false))
		if before_muted == after_muted:
			_fail("静音开关没有改变 Game.settings.muted")
		else:
			print("MUTE_TOGGLED=%s→%s 按钮=%s" % [str(before_muted), str(after_muted), player._btn_sound.text])
		player._toggle_sound()

	# ---- 8. 断点续读：写到哪读到哪，舞台一起恢复 ----
	var gs: Node = root.get_node_or_null("Game")
	if gs == null:
		print("RESUME_TEST=SKIPPED(没有 Game autoload)")
	else:
		var backup: Dictionary = (gs.get("story") as Dictionary).duplicate(true)
		var p2: Control = load("res://scripts/story_player.gd").new()
		p2.auto_start = false
		p2.resume_key = "check_resume"
		root.add_child(p2)
		await process_frame
		p2.load_text(TEXT, "tools_check")
		p2.start()
		for i in 3:
			p2._lock_t = 0.0
			p2.try_advance()
			await process_frame
		p2._flush_progress()
		var saved_index: int = p2._cur_index
		var saved_bg: String = p2._bg_spec
		var saved_sprites: int = p2._sprite_state.size()
		p2.queue_free()
		await process_frame

		var p3: Control = load("res://scripts/story_player.gd").new()
		p3.auto_start = false
		p3.resume_key = "check_resume"
		root.add_child(p3)
		await process_frame
		p3.load_text(TEXT, "tools_check")
		p3.start()
		for i in 3:
			await process_frame
		if p3._cur_index != saved_index:
			_fail("断点没恢复到第 %d 句（实际 %d）" % [saved_index, p3._cur_index])
		else:
			print("RESUME_LINE=%d BG_RESTORED=%s SPRITES=%d/%d" % [
				p3._cur_index + 1, str(p3._bg_spec == saved_bg), p3._sprite_state.size(), saved_sprites])
		if p3._bg_spec != saved_bg:
			_fail("断点恢复后背景没摆回去")
		p3.start_scratch()
		if p3.has_resume():
			_fail("从头开始后断点还留着")
		var first_line := -1
		for i in p3.entries.size():
			if str((p3.entries[i] as Dictionary).get("type", "")) == "line":
				first_line = i
				break
		if p3._cur_index != first_line:
			_fail("从头开始没回到第一句（实际第 %d 条，首句在第 %d 条）" % [p3._cur_index + 1, first_line + 1])
		else:
			print("SCRATCH_OK=true")
		p3.queue_free()
		await process_frame
		# 测试写进了真存档，收尾时还原，别把玩家进度带走
		gs.set("story", backup)
		gs.call("save_game")

	# ---- 9. 本地化：新界面文案中英都有键 ----
	var keys := [
		"story.auto", "story.auto_on", "story.skip", "story.skip_on", "story.log",
		"story.log_title", "story.log_tip", "story.log_empty", "story.hide", "story.sound",
		"story.muted", "story.pause", "story.hint_next", "story.hint_auto", "story.hint_skip",
		"story.paused_title", "story.paused_note", "story.paused_continue", "story.paused_restart",
		"story.paused_esc", "story.action_continue", "story.resume_at", "story.restart_short",
		"story.back_to_chapter", "story.skip_unseen_stop", "settings.volume_bgm", "settings.volume_se",
	]
	var loc: Node = root.get_node_or_null("Loc")
	var table: Dictionary = loc.get("_table") if loc != null else {}
	var en_table: Dictionary = table.get("en", {})
	var missing_zh: Array = []
	var missing_en: Array = []
	for k in keys:
		if loc == null or str(loc.call("t", k)) == k:
			missing_zh.append(k)
		if not en_table.has(k):
			missing_en.append(k)
	if not missing_zh.is_empty():
		_fail("中文文案缺键：%s" % [str(missing_zh)])
	if not missing_en.is_empty():
		_fail("英文文案缺键：%s" % [str(missing_en)])
	if missing_zh.is_empty() and missing_en.is_empty():
		print("STORY_I18N_KEYS_OK=", keys.size())

	player.queue_free()
	for i in 2:
		await process_frame
	print("STORY_TOOLS_CHECK_OK=", ok)
	quit()
