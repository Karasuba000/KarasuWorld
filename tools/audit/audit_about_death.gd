extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	game.refresh_songs()
	for s in game.songs_of_pack(game.PACK_SINGLES):
		if str(s.get("id", "")) != "about_death":
			continue
		var notes := ChartLoader.load_chart(s, "ez")
		var rest_types := {}
		var rest_count := 0
		var first := 0
		var second := 0
		var max_gap := 0.0
		var gap_from := 0.0
		var gap_to := 0.0
		var prev := -1.0
		for n in notes:
			var t := float(n.get("t", 0.0))
			var e := float(n.get("end", t))
			if prev >= 0.0 and t - prev > max_gap:
				max_gap = t - prev
				gap_from = prev
				gap_to = t
			prev = maxf(prev, e)
			if e > 66.7826 and t < 83.478:
				rest_count += 1
				var typ := str(n.get("type", "tap"))
				rest_types[typ] = int(rest_types.get(typ, 0)) + 1
			if t < 66.7826:
				first += 1
			elif t >= 83.478:
				second += 1
		print("AUDIT_ABOUT_DEATH total=", notes.size(), " first=", first, " rest=", rest_count,
			" second=", second, " rest_types=", rest_types,
			" max_gap=", snappedf(max_gap, 0.001), " gap=", [gap_from, gap_to])
		break
	quit(0)
