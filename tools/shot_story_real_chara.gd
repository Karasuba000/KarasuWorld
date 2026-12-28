extends SceneTree

## 真实章节立绘验证：直接加载 res://story 里的正式剧本，跑到指定角色在指定背景下说话那一句，
## 截图看立绘实际位置、压暗和遮挡。窗口模式运行（不能加 --headless）。

const CASES := [
	{
		"file": "shot_real_ch1_office.png",
		"story": "res://story/inari_01_arrival.txt",
		"speaker": "稻荷崎铃",
		"bg_has": "scene_office_day",
	},
	{
		"file": "shot_real_ch2_ushiro.png",
		"story": "res://story/main_02_plugin.txt",
		"speaker": "稻荷霜凌",
		"bg_has": "0D1512",
	},
	{
		"file": "shot_real_ch7_courtyard.png",
		"story": "res://story/main_07_negotiation.txt",
		"speaker": "白穗",
		"bg_has": "scene_courtyard_midnight",
	},
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for c in CASES:
		await _shot_case(c)
	print("REAL_CHARA_PREVIEW_DONE=", CASES.size())
	quit()


func _shot_case(c: Dictionary) -> void:
	var player: Control = load("res://scripts/story_player.gd").new()
	player.auto_start = false
	root.add_child(player)
	for i in 4:
		await process_frame

	var ok: bool = player.load_file(str(c["story"]))
	if not ok:
		print("[FAIL] 剧本加载失败 ", c["story"], " ", player.get_errors())
		player.queue_free()
		return
	player.start()

	var guard := 0
	var found := false
	while guard < 4000:
		guard += 1
		var st: int = player.state
		if st == 6:  # TRANSITION
			await process_frame
			continue
		if st == 5:  # CHOOSING
			if not player.current_choices.is_empty():
				var opt: Dictionary = player.current_choices[0]
				player._on_choice_pressed(str(opt.get("text", "")), str(opt.get("target", "")))
			await process_frame
			continue
		player._lock_t = 0.0
		if st == 1:
			player.try_advance()
			await process_frame
			continue
		if st == 2:
			var name := str(player._current_entry.get("name", ""))
			var bg := str(player._bg_spec)
			if name == str(c["speaker"]) and bg.find(str(c["bg_has"])) >= 0:
				found = true
				break
			player.try_advance()
			if player.state == 2:
				await process_frame
			continue
		if st == 4:
			break
		await process_frame

	if not found:
		push_warning("没在 %s 找到 %s 在 %s 的台词" % [c["story"], c["speaker"], c["bg_has"]])

	for i in 14:
		await process_frame
	await create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/" + str(c["file"]))
	var slots := []
	for k in player._sprites.keys():
		var n: TextureRect = player._sprites[k]
		slots.append("%s@%s(a=%.2f)" % [str(k), str(n.position.round()), n.modulate.a])
	print("[SHOT] ", c["file"], " 找到=", found, " 背景=", player._bg_spec, " 说话人=", str(player._current_entry.get("name", "")))
	print("        立绘: ", " ".join(slots))
	player.queue_free()
	for i in 4:
		await process_frame
