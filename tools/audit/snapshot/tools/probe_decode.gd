extends SceneTree

var log_path := "res://tools/probe.log"

func _init() -> void:
	call_deferred("_run")

func _log(s: String) -> void:
	print(s)
	var f := FileAccess.open(log_path, FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open(log_path, FileAccess.WRITE)
	if f != null:
		f.seek_end()
		f.store_line(s)
		f.close()

func _run() -> void:
	_log("stage start")
	var wav := "res://songs/_source/test_beat/audio.wav"
	_log("stage exists wav=" + str(FileAccess.file_exists(wav)))
	var bytes := FileAccess.get_file_as_bytes(wav)
	_log("stage wav bytes=" + str(bytes.size()))

	_log("stage try AudioStreamWAV direct")
	var sw := AudioStreamWAV.load_from_buffer(bytes)
	_log("stage wav stream=" + str(sw != null))
	if sw != null:
		_log("stage wav len=" + str(sw.get_length()) + " can_sample=" + str(sw.can_be_sampled()) + " mono=" + str(sw.is_monophonic()))
		var g = sw.call("generate_sample", 0.0)
		_log("stage wav gen type=" + str(typeof(g)) + " size=" + (g.size() if g is PackedVector2Array else "-"))

	var mp3 := "res://songs/_boss_riyue/audio.mp3"
	_log("stage exists mp3=" + str(FileAccess.file_exists(mp3)))
	var mb := FileAccess.get_file_as_bytes(mp3)
	_log("stage mp3 bytes=" + str(mb.size()))
	_log("stage try AudioStreamMP3")
	var sm := AudioStreamMP3.load_from_buffer(mb)
	_log("stage mp3 stream=" + str(sm != null))
	if sm != null:
		_log("stage mp3 len=" + str(sm.get_length()) + " can_sample=" + str(sm.can_be_sampled()) + " mono=" + str(sm.is_monophonic()))

	var ogg := "res://songs/_boss_riyue/audio2.ogg"
	_log("stage exists ogg=" + str(FileAccess.file_exists(ogg)))
	var ob := FileAccess.get_file_as_bytes(ogg)
	_log("stage ogg bytes=" + str(ob.size()))
	_log("stage try AudioStreamOggVorbis")
	var so := AudioStreamOggVorbis.load_from_buffer(ob)
	_log("stage ogg stream=" + str(so != null))
	if so != null:
		_log("stage ogg len=" + str(so.get_length()) + " can_sample=" + str(so.can_be_sampled()) + " mono=" + str(so.is_monophonic()))
	_log("stage done")
	quit()
