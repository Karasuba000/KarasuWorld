extends SceneTree

func _initialize() -> void:
	var path := "res://content/songs/_rude_scorpion.karazip"
	var man := Karazip.read_manifest(path)
	print("MANIFEST_OK=", bool(man.get("ok", false)), " FILES=", (man.get("files", []) as Array).size())
	var song := Karazip.to_song_dict(path)
	print("SONG_ID=", song.get("id", ""), " BPM=", song.get("bpm", 0), " DUR=", song.get("duration", 0), " FAKE=", song.get("fake_boss", false))
	for d in ["ez", "hd", "in", "ex"]:
		var notes := ChartLoader.load_chart(song, d)
		var max_t := 0.0
		for n in notes:
			max_t = maxf(max_t, float(n.get("t", 0.0)))
		print("DIFF_", d, " NOTES=", notes.size(), " MAX_T=", max_t)
	quit()
