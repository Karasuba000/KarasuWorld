extends SceneTree

func _init() -> void:
	var game = load("res://scripts/game.gd").new()
	game.name = "Game"
	root.add_child(game)
	await process_frame
	var path := ProjectSettings.globalize_path("res://content/songs/black_wings.karazip")
	var v := Karazip.validate(path)
	print("VALIDATE ", v)
	var s: Dictionary = game.find_song("black_wings")
	print("SONG ", s.get("id", ""), " ", s.get("title", ""), " diffs=", s.get("difficulties", {}).keys())
	print("GATE ", game.boss_gate_open(s), " RED ", game.boss_ui_red(s))
	for d in ["ez", "hd", "in", "ex"]:
		var c: Dictionary = ChartLoader.load_chart_raw(s, d)
		print("CHART ", d, " ok=", c.get("ok"), " notes=", c.get("notes", []).size(), " err=", c.get("error", ""))
	for gid in ["everything", "foolish", "hanshuang", "heishan"]:
		game.scores[gid + "_ez"] = {"grade": "A"}
	print("AFTER_GATE gate=", game.boss_gate_open(s), " ez=", game.boss_diff_unlocked(s, "ez"),
		" hd=", game.boss_diff_unlocked(s, "hd"), " in=", game.boss_diff_unlocked(s, "in"),
		" ex=", game.boss_diff_unlocked(s, "ex"))
	game.scores["black_wings_hd"] = {"grade": "A"}
	print("AFTER_HD in=", game.boss_diff_unlocked(s, "in"), " ex=", game.boss_diff_unlocked(s, "ex"),
		" red=", game.boss_ui_red(s))
	game.scores["black_wings_in"] = {"grade": "A"}
	print("AFTER_IN ex=", game.boss_diff_unlocked(s, "ex"), " red=", game.boss_ui_red(s))
	quit()
