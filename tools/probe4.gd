extends SceneTree

var log_path := "res://tools/probe4.log"
var frames := PackedVector2Array()
var polls := 0

func _init() -> void:
	call_deferred("_run")

func _log(s: String) -> void:
	print(s)
	var f := FileAccess.open(log_path, FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open(log_path, FileAccess.WRITE)
	if f != null:
		f.seek_end(); f.store_line(s); f.close()

func _load(bytes: PackedByteArray, ext: String) -> AudioStream:
	match ext:
		"mp3": return AudioStreamMP3.load_from_buffer(bytes)
		"ogg": return AudioStreamOggVorbis.load_from_buffer(bytes)
		"wav": return AudioStreamWAV.load_from_buffer(bytes)
	return null

func _run() -> void:
	var files := {
		"mp3": "res://songs/_boss_riyue/audio.mp3",
		"ogg": "res://songs/_boss_riyue/audio2.ogg",
		"wav": "res://songs/_source/test_beat/audio.wav",
	}
	for k in files:
		var bytes := FileAccess.get_file_as_bytes(files[k])
		var st := _load(bytes, k)
		_log(k + " bytes=" + str(bytes.size()) + " stream=" + str(st != null) +
			" len=" + (st.get_length() if st != null else -1.0))

	var idx := AudioServer.get_bus_index("wave_decode")
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(idx, "wave_decode")
	var cap := AudioEffectCapture.new()
	cap.set_buffer_length(2.0)
	AudioServer.add_bus_effect(idx, cap)
	var wb := FileAccess.get_file_as_bytes(files["wav"])
	var ws := AudioStreamWAV.load_from_buffer(wb)
	var player := AudioStreamPlayer.new()
	player.stream = ws
	player.bus = "wave_decode"
	root.add_child(player)
	AudioServer.set_playback_speed_scale(4.0)
	player.play()
	var t0 := Time.get_ticks_msec()
	while polls < 60:
		await process_frame
		polls += 1
		if cap.can_get_buffer(cap.get_frames_available()):
			frames.append_array(cap.get_buffer(cap.get_frames_available()))
	var ms := Time.get_ticks_msec() - t0
	AudioServer.set_playback_speed_scale(1.0)
	_log("speed=4 frames=" + str(frames.size()) + " ms=" + str(ms) +
		" fps=" + String.num(frames.size() / maxf(ms / 1000.0, 0.001), 1))
	_log("done")
	quit()
