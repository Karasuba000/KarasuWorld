extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node_or_null("Game")
	game.refresh_songs()
	var song := {}
	for s in game.songs_of_pack(game.PACK_SINGLES):
		if str(s.get("id", "")) == "about_death":
			song = s
			break
	if song.is_empty():
		print("ABOUT_DEATH_MISSING")
		quit(1)
		return
	print("FOUND id=", song.get("id"), " title=", song.get("title"), " bpm=", song.get("bpm"), " dur=", song.get("duration"))
	var diffs := ChartLoader.difficulty_list(song)
	print("DIFFS=", diffs, " LEVELS=", song.get("difficulties"))
	var notes: Array = ChartLoader.load_chart(song, "ez")
	var fx: Array = ChartLoader.load_effects(song, "ez")
	var audio: AudioStream = ChartLoader.load_audio(song)
	print("AUDIO_LEN=", snappedf(audio.get_length(), 0.001) if audio != null else -1.0)
	print("NOTES=", notes.size(), " FX=", fx.size())
	var rest_notes := 0
	var rest_t0 := 66.7826
	var rest_t1 := 83.478
	var last_before := 0.0
	var first_after := 999.0
	for n in notes:
		var t := float(n.get("t", 0.0))
		var e := float(n.get("end", t))
		if e > rest_t0 and t < rest_t1:
			rest_notes += 1
		if t < rest_t0:
			last_before = maxf(last_before, t)
		if t >= rest_t1:
			first_after = minf(first_after, t)
	print("REST_NOTES=", rest_notes, " LAST_BEFORE=", snappedf(last_before, 0.001), " FIRST_AFTER=", snappedf(first_after, 0.001))
	var counts := {}
	var has_long_gray := false
	var has_long_noise := false
	for e in fx:
		var typ := str(e.get("type", ""))
		counts[typ] = int(counts.get(typ, 0)) + 1
		var dur := float(e.get("duration", 0.0))
		if typ == "grayscale" and dur >= 8.0:
			has_long_gray = true
		if typ == "no_signal" and dur >= 6.0 and str(e.get("text", "")) != "":
			has_long_noise = true
	print("FX_TYPES=", counts, " LONG_GRAY=", has_long_gray, " LONG_NO_SIGNAL=", has_long_noise)
	var ok := true
	for need in ["chromatic", "grayscale", "no_signal"]:
		if int(counts.get(need, 0)) <= 0:
			ok = false
			print("MISSING_FX=", need)
	if rest_notes != 0 or notes.size() != 199 or fx.size() != 37:
		ok = false
		print("COUNT_MISMATCH")
	if not has_long_gray or not has_long_noise:
		ok = false
		print("SUSTAIN_FX_MISSING")
	if audio == null or absf(audio.get_length() - 133.607619) > 0.1:
		ok = false
		print("AUDIO_BAD")

	# 真正实例化一次游玩场景，确认新特效参数能写进 material
	game.last_play = {"song": song, "diff": "ez", "practice": true, "from_editor": false}
	var play = load("res://scenes/play.tscn").instantiate()
	root.add_child(play)
	await process_frame
	await process_frame
	if play.has_method("_trigger_fx"):
		for typ in ["chromatic", "grayscale", "fisheye"]:
			play._trigger_fx({"type": typ, "strength": 0.6, "duration": 0.5})
		play._trigger_fx({"type": "no_signal", "strength": 0.55, "duration": 2.0, "text": "NO SIGNAL"})
		play._trigger_fx({"type": "invert", "strength": 0.6, "duration": 0.5})
		if play.has_method("_update_screen_fx"):
			play._update_screen_fx(0.016)
		await process_frame
		await process_frame
		var m = play.invert_rect.material if play.invert_rect != null else null
		if m != null:
			print("MAT_CLASS=", m.get_class(), " VISIBLE=", play.invert_rect.visible, " NOISE_LEFT=", play.noise_left)
			print("SHADER_PARAMS amount=", m.get_shader_parameter("amount"), " chroma=", m.get_shader_parameter("chroma_amount"), " gray=", m.get_shader_parameter("gray_amount"), " fish=", m.get_shader_parameter("fish_amount"), " noise=", m.get_shader_parameter("noise_amount"))
			if m.get_shader_parameter("chroma_amount") == null or m.get_shader_parameter("noise_amount") == null:
				ok = false
				print("SHADER_PARAM_NOT_BOUND")
			if float(play.noise_left) <= 1.0:
				ok = false
				print("NO_SIGNAL_NOT_SUSTAINED")
		else:
			ok = false
			print("INVERT_RECT_OR_MATERIAL_NULL")
	else:
		ok = false
		print("NO_TRIGGER_FX")
	play.queue_free()
	await process_frame
	print("ABOUT_DEATH_CHECK=", "OK" if ok else "FAIL")
	quit(0 if ok else 1)