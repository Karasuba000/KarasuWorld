extends SceneTree

## 诊断：隐藏关音频流是否真的挂上、播起来、总线有没有被静音

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	var song: Dictionary = game.load_dir_song("res://songs/_boss_riyue")
	print("SONG id=%s dir=%s audio=%s audio2=%s splice_a=%s" % [
		song.get("id", ""), song.get("dir", ""), song.get("audio", ""),
		song.get("audio2", ""), song.get("splice_a", 0)])
	var cl = load("res://scripts/chart_loader.gd")
	var st: AudioStream = cl.load_audio(song)
	print("LOAD_AUDIO %s len=%.2f" % [st, st.get_length() if st != null else -1.0])
	var bpath := str(song.get("dir", "")).path_join(str(song.get("audio2", "")))
	print("B_EXISTS %s" % FileAccess.file_exists(bpath))
	var bst: AudioStream = load(bpath) if FileAccess.file_exists(bpath) else null
	print("LOAD_B %s len=%.2f" % [bst, bst.get_length() if bst != null else -1.0])

	game.last_play = {"song": song, "diff": "in"}
	var ps: Node = load("res://scenes/play.tscn").instantiate()
	root.add_child(ps)
	await create_timer(5.0).timeout
	print("NOW %.2f audio_started=%s missing=%s" % [ps.now, ps.audio_started, ps.audio_missing])
	if ps.audio != null:
		print("A playing=%s paused=%s vol=%.1f bus=%s stream=%s" % [
			ps.audio.playing, ps.audio.stream_paused, ps.audio.volume_db, ps.audio.bus, ps.audio.stream])
	if ps.sp2 != null:
		print("B playing=%s vol=%.1f stream=%s" % [ps.sp2.playing, ps.sp2.volume_db, ps.sp2.stream])
	if ps.sp_noise != null:
		print("NOISE playing=%s vol=%.1f" % [ps.sp_noise.playing, ps.sp_noise.volume_db])
	for bn in ["Master", "Music"]:
		var bi := AudioServer.get_bus_index(bn)
		print("BUS %s idx=%d vol=%.1f mute=%s" % [bn, bi, AudioServer.get_bus_volume_db(bi) if bi >= 0 else 0.0, AudioServer.is_bus_mute(bi) if bi >= 0 else true])
	print("SETTINGS vol=%s mute=%s" % [game.settings.get("volume", -1), game.settings.get("mute", -1)])
	quit()
