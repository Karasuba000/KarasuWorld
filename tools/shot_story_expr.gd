extends SceneTree

## 表情差分与特写档位验收：跑真实第一章到插入了表情切换的那几句，截图看脸有没有变、
## 特写档位下表情读不读得出来。窗口模式运行（不能加 --headless）。

const CASES := [
	{
		"file": "shot_expr_suzu_smile.png",
		"story": "res://story/inari_01_arrival.txt",
		"speaker": "稻荷崎铃",
		"text_has": "太浓的东西",
		"pose_should_be": "suzu_smile",
	},
	{
		"file": "shot_expr_suzu_somber.png",
		"story": "res://story/inari_01_arrival.txt",
		"speaker": "稻荷崎铃",
		"text_has": "是您自己信",
		"pose_should_be": "suzu_somber",
	},
	{
		"file": "shot_expr_closeup.png",
		"story": "res://tools/tmp_expr_closeup.txt",
		"speaker": "稻荷崎铃",
		"text_has": "坐不安稳",
		"pose_should_be": "suzu_smile",
	},
	{
		"file": "shot_expr_closeup_somber.png",
		"story": "res://tools/tmp_expr_closeup_somber.txt",
		"speaker": "稻荷崎铃",
		"text_has": "坐不安稳",
		"pose_should_be": "suzu_somber",
	},
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for c in CASES:
		await _shot_case(c)
	print("EXPR_PREVIEW_DONE=", CASES.size())
	quit()


func _shot_case(c: Dictionary) -> void:
	var player: Control = load("res://scripts/story_player.gd").new()
	player.auto_start = false
	root.add_child(player)
	for i in 4:
		await process_frame

	if not player.load_file(str(c["story"])):
		print("[FAIL] 剧本加载失败 ", c["story"], " ", player.get_errors())
		player.queue_free()
		return
	player.start()

	var guard := 0
	var found := false
	while guard < 4000:
		guard += 1
		var st: int = player.state
		if st == 5:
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
			var nm := str(player._current_entry.get("name", ""))
			var tx := str(player._current_entry.get("text", ""))
			if nm == str(c["speaker"]) and tx.find(str(c["text_has"])) >= 0:
				found = true
				break
			player.try_advance()
			if player.state == 2:
				await process_frame
			continue
		if st == 4:
			break
		await process_frame

	for i in 14:
		await process_frame
	await create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/" + str(c["file"]))

	var shown := []
	for k in player._sprites.keys():
		var n: TextureRect = player._sprites[k]
		var path := ""
		if n.texture != null and n.texture.resource_path != "":
			path = n.texture.resource_path.get_file()
		shown.append("%s=%s vert=%s pos=%s size=%s" % [str(k), path, str(player._sprite_verts.get(k, "")), str(n.position.round()), str(n.size.round())])
	print("[SHOT] ", c["file"], " 命中=", found, " 期望姿势=", c["pose_should_be"])
	print("        ", " | ".join(shown))
	player.queue_free()
	for i in 4:
		await process_frame
