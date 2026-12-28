extends SceneTree

var log_path := "res://tools/probe2.log"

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
	_log("start AudioSample exists=" + str(ClassDB.class_exists("AudioSample")))
	if ClassDB.class_exists("AudioSample"):
		for m in ClassDB.class_get_method_list("AudioSample"):
			_log("  method " + str(m.name))
		for p in ClassDB.class_get_property_list("AudioSample"):
			_log("  prop " + str(p.name) + " type=" + str(p.type))

	var wav := "res://songs/_source/test_beat/audio.wav"
	var bytes := FileAccess.get_file_as_bytes(wav)
	var sw := AudioStreamWAV.load_from_buffer(bytes)
	_log("wav stream ok=" + str(sw != null))
	var sample = sw.generate_sample()
	_log("wav sample type=" + str(typeof(sample)) + " class=" + (sample.get_class() if sample is Object else "-"))
	if sample is Object:
		for p in ClassDB.class_get_property_list(sample.get_class()):
			var v = sample.get(str(p.name))
			_log("    prop " + str(p.name) + " = " + str(v).substr(0, 160))
	_log("done")
	quit()
