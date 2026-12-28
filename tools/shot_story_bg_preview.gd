extends SceneTree

## 剧情背景预览截图：只用真实 StoryPlayer + 真实文本片段，验证新接的背景图在对话框/选项板
## 遮挡下的可读性。窗口模式运行（不能加 --headless）。

const CASES := [
	{
		"file": "shot_bg_1_sanmon.png",
		"title": "第一章 · 使者",
		"id": "inari_01_arrival",
		"loc": "稻荷山 · 山门",
		"bg": "res://assets/story/bg_sanmon_dawn.png",
		"key": "山门就在二十步外",
		"lines": [
			"<旁白><><舱门打开。><变淡><>",
			"<旁白><><冷风灌进来，带着松针和潮土的味道。你踩着踏板下了地，爪垫陷进一层薄薄的晨露里。><变淡><>",
			"<旁白><><山门就在二十步外。一座旧木鸟居，漆掉了大半，苔顺着柱子爬到横梁上。><变淡><>",
			"<旁白><><没有红毯，没有仪仗，没有灯。><变淡><>",
		],
	},
	{
		"file": "shot_bg_2_sando.png",
		"title": "第一章 · 使者",
		"id": "inari_01_arrival",
		"loc": "稻荷山 · 参道",
		"bg": "res://assets/story/bg_sando_morning.png",
		"key": "石阶很长",
		"lines": [
			"<旁白><><石阶很长。两边的树很老，树冠把晨光切成碎片，落在阶面上。><变淡><>",
			"<旁白><><你注意到一件事：石阶缝里，一根杂草都没有。><变淡><>",
			"<旁白><><苔藓长在石阶的边角上，长得很齐，像有人拿尺子比着修过。><变淡><>",
		],
	},
	{
		"file": "shot_bg_3_kyakuden.png",
		"title": "第一章 · 使者",
		"id": "inari_01_arrival",
		"loc": "稻荷神社 · 客殿",
		"bg": "res://assets/story/bg_kyakuden_night.png",
		"key": "客殿只有一间屋子",
		"lines": [
			"<旁白><><客殿只有一间屋子，一张矮桌，一床薄被。><变淡><>",
			"<旁白><><窗外是回廊。回廊尽头挂着两盏旧灯笼，火苗一动不动。><变淡><>",
			"<旁白><><你坐下来，把左腕上的银环在矮桌上一按。><变淡><>",
		],
	},
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for c in CASES:
		await _shot_case(c)
	print("BG_PREVIEW_DONE=", CASES.size())
	quit()


func _shot_case(c: Dictionary) -> void:
	var player: Control = load("res://scripts/story_player.gd").new()
	player.auto_start = false
	root.add_child(player)
	for i in 4:
		await process_frame

	var text := "编号: preview\n标题: %s\n地点: %s\n背景: %s\n\n<背景><%s>\n<地点><%s>\n" % [
		c["title"], c["loc"], c["bg"], c["bg"], c["loc"]
	]
	for line in c["lines"]:
		text += line + "\n"

	player.load_text(text, "preview")
	player.start()
	# 只等帧，不推进：让头部/背景/地点这些指令自己跑完
	for i in 10:
		await process_frame

	# 逐句推进，直到目标台词整句显示出来
	var guard := 0
	var found := false
	while guard < 60:
		guard += 1
		player._lock_t = 0.0
		if player.state == 1:  # TYPING：收完打字机
			player.try_advance()
			await process_frame
			continue
		if player.state == 2:  # WAITING：这句已经完整
			var t := str(player._current_entry.get("text", ""))
			if t.find(c["key"]) >= 0:
				found = true
				break
			player.try_advance()
			await process_frame
			continue
		await process_frame
	if not found:
		push_warning("没找到目标台词：%s" % c["key"])

	await create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/" + c["file"])
	var shown := str(player._current_entry.get("text", ""))
	print("[SHOT] ", c["file"], " 背景=", player._bg_spec, " 台词=", shown.substr(0, 14))
	player.queue_free()
	for i in 4:
		await process_frame
