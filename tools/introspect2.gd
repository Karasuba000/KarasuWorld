extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	for cn in ["AudioStream", "AudioStreamWAV", "AudioStreamMP3", "AudioStreamOggVorbis"]:
		for m in ClassDB.class_get_method_list(cn):
			if str(m.name) in ["generate_sample", "can_be_sampled", "is_meta_stream", "instantiate_playback"]:
				print(cn, " :: ", str(m.name), " args=", str(m.args), " ret=", str(m.return))
	quit()
