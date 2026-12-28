extends SceneTree

## 立绘预览截图：真实 StoryPlayer + 真实背景 + 真实台词，四张槽位与说话人压暗都跑一遍。
## 窗口模式运行（不能加 --headless）。

const CASES := [
	{
		"file": "shot_chara_1_kyakuden.png",
		"title": "第一章 · 使者",
		"id": "inari_01_arrival",
		"loc": "稻荷神社 · 客殿",
		"bg": "res://assets/story/bg_kyakuden_night.png",
		"sprites": [
			"<立绘><铃><账本><中>",
		],
		"key": "账本在这里",
		"lines": [
			"<旁白><><她把账本推到桌子中间，笔搁在砚边上。><变淡><>",
			"<稻荷崎铃><第三十七代宫司><账本在这里。每一笔我都记着，包括你不知道的那些。><默认><>",
			"<旁白><><她没有抬头。手指在纸页上按住其中一个数字。><变淡><>",
		],
	},
	{
		"file": "shot_chara_2_sando.png",
		"title": "第一章 · 使者",
		"id": "inari_01_arrival",
		"loc": "稻荷山 · 参道",
		"bg": "res://assets/story/bg_sando_morning.png",
		"sprites": [
			"<立绘><霜凌><提灯><左>",
			"<立绘><铃><主><右>",
		],
		"key": "跟着我",
		"lines": [
			"<旁白><><霜凌提着灯走在前面，灯里的火苗一动不动。><变淡><>",
			"<稻荷霜凌><宫司辅佐><跟着我。别踩阶边，苔藓滑。><默认><>",
			"<稻荷崎铃><第三十七代宫司><他不会摔。他比你稳。><默认><>",
		],
	},
	{
		"file": "shot_chara_3_courtyard.png",
		"title": "第一章 · 使者",
		"id": "inari_01_arrival",
		"loc": "稻荷神社 · 中庭",
		"bg": "res://assets/story/scene_courtyard_midnight.png",
		"sprites": [
			"<立绘><白穗><回望><中>",
		],
		"key": "你来了",
		"lines": [
			"<旁白><><中庭没有人。屋脊上坐着一个影子。><变淡><>",
			"<白穗><主祭神><你来了。比我想的慢一点。><默认><>",
			"<旁白><><她回过头。银白的长发从瓦上滑下来，落到脚踝。><变淡><>",
		],
	},
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for c in CASES:
		await _shot_case(c)
	print("CHARA_PREVIEW_DONE=", CASES.size())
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
	for s in c["sprites"]:
		text += str(s) + "\n"
	for line in c["lines"]:
		text += line + "\n"

	var ok_load: bool = player.load_text(text, "preview")
	if not ok_load:
		print("[FAIL] 剧本有错：", player.get_errors())
	player.start()
	for i in 12:
		await process_frame

	var guard := 0
	var found := false
	while guard < 80:
		guard += 1
		player._lock_t = 0.0
		if player.state == 1:
			player.try_advance()
			await process_frame
			continue
		if player.state == 2:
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

	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/" + str(c["file"]))
	var mods := []
	for k in player._sprites.keys():
		var n: TextureRect = player._sprites[k]
		mods.append("%s(r=%.2f,a=%.2f,pos=%s,size=%s)" % [str(k), n.modulate.r, n.modulate.a, str(n.position), str(n.size)])
	print("[SHOT] ", c["file"], " 立绘数=", player._sprites.size(), " 台词=", str(player._current_entry.get("text", "")).substr(0, 12))
	print("        ", "  ".join(mods))
	player.queue_free()
	for i in 4:
		await process_frame
