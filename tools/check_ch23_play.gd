extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node_or_null("Game")
	var bad := 0
	for pack in ["chapter2", "chapter3"]:
		for s in game.songs_of_pack(pack):
			var st: AudioStream = ChartLoader.load_audio(s)
			var parts := []
			for d in ChartLoader.difficulty_list(s):
				var notes: Array = ChartLoader.load_chart(s, d)
				parts.append("%s:%d" % [d, notes.size()])
				if notes.is_empty():
					bad += 1
					print("  EMPTY ", s.get("id"), " ", d)
			var dur := -1.0
			if st != null:
				dur = st.get_length()
			else:
				bad += 1
			print("%-16s audio=%.2fs  %s" % [s.get("id"), dur, " ".join(parts)])
	quit(1 if bad > 0 else 0)
