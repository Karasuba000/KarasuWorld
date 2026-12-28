extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ok := true
	var player := StoryPlayer.new()
	player.auto_start = false
	root.add_child(player)
	await process_frame
	player.set_process(false)
	var txt := "文字速度: 20\n跳过间隙: 0.2\n<甲><><第一句话。><默认><>\n<停顿><1.0>\n<乙><><第二句话。><默认><>\n<结束>"
	player.load_text(txt, "mem://pause")
	player.start()

	# 逐字过程中暂停：位置冻结，禁止推进
	player._process(0.05)
	var pos_before: float = player.get("_typing_pos")
	player.set_paused(true)
	ok = ok and player.is_menu_paused() and player.player_locked()
	ok = ok and not player.try_advance()
	player._process(5.0)
	ok = ok and is_equal_approx(float(player.get("_typing_pos")), pos_before)

	# 恢复后正常打完第一句
	player.set_paused(false)
	ok = ok and not player.is_menu_paused()
	player._process(10.0)
	ok = ok and player.state == StoryPlayer.State.WAITING

	# 等待输入时暂停：不能推进
	player.set_paused(true)
	ok = ok and not player.try_advance()
	player.set_paused(false)
	ok = ok and player.try_advance()
	ok = ok and player.state == StoryPlayer.State.PAUSED

	# 脚本停顿过程中暂停：停顿计时也要冻结
	player._process(0.5)
	player.set_paused(true)
	player._process(10.0)
	ok = ok and player.state == StoryPlayer.State.PAUSED
	player.set_paused(false)
	player._process(1.1)
	ok = ok and player.state == StoryPlayer.State.TYPING
	player._process(10.0)
	ok = ok and player.state == StoryPlayer.State.WAITING

	# 暂停菜单“从头开始”
	player.set_paused(true)
	player.call("_restart_from_pause")
	ok = ok and not player.is_menu_paused()
	ok = ok and int(player.get("cursor")) == 1
	ok = ok and player.state == StoryPlayer.State.TYPING

	# 暂停菜单“返回章节”发信号
	var exited := [false]
	player.exit_requested.connect(func(): exited[0] = true)
	player.set_paused(true)
	player.call("_exit_from_pause")
	ok = ok and exited[0] and not player.is_menu_paused()

	# ESC 切换暂停
	player.start()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	player._unhandled_input(esc)
	ok = ok and player.is_menu_paused()
	player._unhandled_input(esc)
	ok = ok and not player.is_menu_paused()

	print("PAUSE_TEST=", ok)
	player.queue_free()
	quit(0)