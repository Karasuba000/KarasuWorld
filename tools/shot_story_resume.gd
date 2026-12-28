extends SceneTree

## 断点续读截图：① 列表页的「继续阅读 / 从头」两个入口 ② 点继续后回到断点那一句
## 窗口模式运行（不能加 --headless）。跑完会把 Game.story 还原，不改玩家进度。

const STORY := "res://story/inari_01_arrival.txt"
const KEY := "inari_01_arrival_v2"

var backup: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var g: Node = root.get_node_or_null("Game")
	if g == null:
		print("[FAIL] 没有 Game")
		quit()
		return
	backup = (g.get("story") as Dictionary).duplicate(true)

	# ---- 1. 先读到第 40 句左右，做出一个真断点 ----
	var p1: Control = load("res://scripts/story_player.gd").new()
	p1.auto_start = false
	p1.resume_key = KEY
	root.add_child(p1)
	for i in 4:
		await process_frame
	if not p1.load_file(STORY):
		print("[FAIL] 加载失败")
		quit()
		return
	p1.start()
	var lines := 0
	var guard := 0
	while lines < 40 and guard < 6000:
		guard += 1
		if p1.state == 5:
			if not p1.current_choices.is_empty():
				var opt: Dictionary = p1.current_choices[0]
				p1._on_choice_pressed(str(opt.get("text", "")), str(opt.get("target", "")))
			await process_frame
			continue
		if p1.state == 1 or p1.state == 6:
			p1._lock_t = 0.0
			p1.try_advance()
			await process_frame
			continue
		lines += 1
		p1._lock_t = 0.0
		p1.try_advance()
		await process_frame
	p1._flush_progress()
	print("RESUME_SAVED_AT=", p1._cur_index + 1, " SPRITES=", p1._sprite_state.size())
	p1.queue_free()
	for i in 3:
		await process_frame

	# ---- 2. 列表页：应该出现「继续阅读 / 从头」 ----
	var hub: Control = load("res://scenes/story_hub.tscn").instantiate()
	root.add_child(hub)
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_resume_list.png")
	print("HUB_RESUME_LINE=", hub.call("resume_line", KEY) + 1)

	# ---- 3. 点继续：回到断点那一句，背景与立绘都得在 ----
	hub.call("_open_chapter", 0, false)
	for i in 12:
		await process_frame
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_resume_play.png")
	var p2: Variant = hub.get("player")
	if p2 != null:
		print("RESUMED_LINE=", int(p2.get("_cur_index")) + 1,
			" BG=", str(p2.get("_bg_spec")),
			" SPRITES=", (p2.get("_sprite_state") as Dictionary).size())

	# ---- 还原，别把测试断点留给玩家 ----
	g.set("story", backup)
	quit()
