extends SceneTree

## 临时实验：验证 AudioEffectCapture 能否从 WAV 拿到真实 PCM 帧

var log_path := "res://tools/probe3.log"
var frames := PackedVector2Array()
var acc: Array = []
var started := 0.0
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

func _run() -> void:
	_log("mix_rate=" + str(AudioServer.get_mix_rate()) + " driver=" + AudioServer.get_driver_name())
	var idx := AudioServer.get_bus_index("wave_decode")
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(idx, "wave_decode")
	var cap := AudioEffectCapture.new()
	cap.set_buffer_length(2.0)
	AudioServer.add_bus_effect(idx, cap)
	_log("bus idx=" + str(idx) + " frames_avail=" + str(cap.get_frames_available()))

	var bytes := FileAccess.get_file_as_bytes("res://songs/_source/test_beat/audio.wav")
	var st := AudioStreamWAV.load_from_buffer(bytes)
	var player := AudioStreamPlayer.new()
	player.stream = st
	player.bus = "wave_decode"
	player.set_volume_linear(1.0)
	root.add_child(player)
	player.play()
	started = Time.get_ticks_msec()

	# 轮询最多 8 秒（墙钟），看采集到多少帧
	while polls < 160:
		await process_frame
		polls += 1
		if cap.can_get_buffer(cap.get_frames_available()):
			var buf := cap.get_buffer(cap.get_frames_available())
			frames.append_array(buf)
		if polls % 20 == 0:
			_log("poll=" + str(polls) + " frames=" + str(frames.size()) + " playing=" + str(player.playing))
		if polls >= 100:
			break
	_log("FINAL frames=" + str(frames.size()) + " elapsed_ms=" + str(Time.get_ticks_msec() - started))
	if frames.size() > 0:
		var head := ""
		for i in range(mini(5, frames.size())):
			head += " [" + String.num(frames[i].x, 3) + "," + String.num(frames[i].y, 3) + "]"
		_log("head=" + head)
	if frames.size() > 0:
		var peak := 0.0
		var sq := 0.0
		for f in frames:
			peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
			sq += f.x * f.x + f.y * f.y
		var rms := sqrt(sq / (frames.size() * 2.0))
		_log("peak=" + String.num(peak, 4) + " rms=" + String.num(rms, 4))
	_log("done")
	quit()
