extends SceneTree

## 0.9.2 隐藏彩蛋自检：六魔王统计 / 终极曲目 / 变 BPM / 双机制开关。

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ok := true
	var game = root.get_node("Game")
	if game.star_bosses().size() != 6:
		print("FAIL star boss count")
		ok = false
	else:
		print("PASS star boss count 6")

	# AP 也必须算通关；旧逻辑只认 A/S/SS，会把 AP 存档漏掉。
	if game.grade_rank("AP") != 6 or not game.grade_is_clear("AP"):
		print("FAIL AP grade not treated as clear")
		ok = false
	else:
		print("PASS AP grade counts as clear")

	var old_scores: Dictionary = game.scores.duplicate(true)
	game.scores = {}
	for b in game.star_bosses():
		game.scores[str(b["id"]) + "_in"] = {"grade": "S", "score": 1000000}
	if game.star_cleared_count() != 6 or not game.star_unlocked():
		print("FAIL star unlock state ", game.star_cleared_count())
		ok = false
	else:
		print("PASS six bosses unlock triangle")

	var expect_letters := ["H", "E", "S", "T", "A", "R"]
	for i in game.star_bosses().size():
		var got: String = game.star_boss_letter(str(game.star_bosses()[i]["id"]))
		if got != expect_letters[i]:
			print("FAIL morse letter ", i, " got ", got)
			ok = false
	if ok:
		print("PASS six boss morse letters H E S T A R")
	var sig = load("res://scripts/morse_sigil.gd").new()
	var morse_table := {
		"T": [2], "H": [1, 1, 1, 1], "E": [1],
		"S": [1, 1, 1], "A": [1, 2], "R": [1, 2, 1],
	}
	for letter in morse_table:
		var got_morse: Array = sig.call("_morse", letter)
		if got_morse != morse_table[letter]:
			print("FAIL morse table ", letter, " got ", got_morse)
			ok = false
	if ok:
		print("PASS morse table T H E S T A R")
	sig.configure("H", 120.0, 0.0)
	sig.tick(0.1)
	if not bool(sig.current_on()):
		print("FAIL morse H first dot")
		ok = false
	else:
		print("PASS morse H first dot at 120 bpm")
	var h_units: Array = []
	for item in sig.get("_seq"):
		h_units.append(int(item["units"]))
	if h_units != [1, 1, 1, 1, 1, 1, 1, 3]:
		print("FAIL morse H timing units ", h_units)
		ok = false
	else:
		print("PASS morse H timing dot/gap/letter-gap")
	sig.free()

	var hidden = game.load_dir_song("res://songs/_boss_star")
	if hidden.is_empty():
		print("FAIL hidden song missing")
		ok = false
	else:
		var notes = ChartLoader.load_chart(hidden, "in")
		var changes = ChartLoader.load_bpm_changes(hidden, "in")
		print("PASS hidden notes=", notes.size(), " bpm_changes=", changes.size())
		if notes.size() < 100 or changes.size() != 5:
			print("FAIL hidden chart/bpm content")
			ok = false
		var stream = ChartLoader.load_audio_file(ChartLoader.audio_path(hidden))
		if stream == null:
			print("FAIL hidden audio load")
			ok = false
		else:
			print("PASS hidden audio len=", "%.2f" % stream.get_length())
		var p: Control = load("res://scenes/play.tscn").instantiate()
		game.last_play = {"song": hidden, "diff": "in"}
		root.add_child(p)
		for i in 4:
			await process_frame
		p.set_process(false)
		p.set("state", "playing")
		p.set("now", 20.0)
		p.call("_update_bpm")
		if absf(float(p.get("cur_bpm")) - 112.0) > 0.01:
			print("FAIL bpm at 20 expected 112 got ", p.get("cur_bpm"))
			ok = false
		else:
			print("PASS bpm changes at 20 -> 112")
		if int(p.get("veil_lane")) != 2 or not bool(p.get("jam_mode")):
			print("FAIL hidden mechanics not both enabled")
			ok = false
		else:
			print("PASS hidden veil lane 2 + jam mode")
		p.queue_free()
		await process_frame
		await process_frame

	# 预览页：六首魔王在各自的曲目预览里都有 180 秒信号，蜂鸣器走独立 Morse 总线。
	var old_pack: String = game.current_pack
	game.current_pack = game.PACK_CHAPTER2
	var menu: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	for i in 4:
		await process_frame
	menu.set_process(false)
	for id in ["black_wings", "snow_lament", "greenhouse", "embrace_shadow", "paradise_vanity", "the_blooming"]:
		var ps: Dictionary = game.find_song(id)
		menu.call("_start_preview", ps)
		await process_frame
		var msig = menu.get("morse_sigil")
		if msig == null or not msig.visible or absf(float(msig.get("delay")) - 180.0) > 0.01:
			print("FAIL preview morse ", id)
			ok = false
		elif str(msig.get("_beep").bus) != "Morse":
			print("FAIL preview buzzer bus ", id)
			ok = false
	if ok:
		print("PASS preview morse six bosses + separate Morse bus")
	menu.queue_free()
	game.current_pack = old_pack
	await process_frame
	await process_frame

	var boot: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(boot)
	var hit := false
	for ch in "thestar":
		hit = bool(boot.call("_feed_secret_char", ch))
	if not hit:
		print("FAIL chapter typed thestar")
		ok = false
	else:
		print("PASS chapter typed thestar recognized")
	boot.queue_free()
	await process_frame

	game.scores = old_scores
	print("RESULT ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
