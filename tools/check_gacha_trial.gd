extends Node

func _ready() -> void:
	Game.refresh_songs()
	var ch2 := Game.songs_of_pack(Game.PACK_CHAPTER2)
	var ch3 := Game.songs_of_pack(Game.PACK_CHAPTER3)
	var singles := Game.songs_of_pack(Game.PACK_SINGLES)
	var custom := Game.songs_of_pack(Game.PACK_CUSTOM)
	print("CH2_COUNT=", ch2.size())
	for s in ch2:
		print("CH2=", s.get("id", ""), " | ", s.get("title", ""))
	print("CH3_COUNT=", ch3.size())
	for s in ch3:
		print("CH3=", s.get("id", ""), " | ", s.get("title", ""))
	print("SINGLES_COUNT=", singles.size())
	for s in singles:
		print("SINGLE=", s.get("id", ""), " | ", s.get("title", ""), " | trial=", s.get("trial", false), " | order=", s.get("order", -1))
		var path := str(s.get("karazip", s.get("dir", "")))
		if path.begins_with("user://"):
			print("SINGLES_USER_SOURCE=", s.get("id", ""), " -> ", path)
	print("CUSTOM_COUNT=", custom.size())
	for s in custom:
		print("CUSTOM=", s.get("id", ""), " | ", s.get("title", ""), " | ", s.get("dir", s.get("karazip", "")))
	var chapter_ids := {}
	for s in ch2 + ch3:
		chapter_ids[str(s.get("id", ""))] = true
	for pack in [ch2, ch3]:
		for s in pack:
			var gate = s.get("gate", {})
			if gate is Dictionary:
				for id in gate.get("songs", []):
					if not chapter_ids.has(str(id)):
						print("MISSING_GATE_ID=", s.get("id", ""), " -> ", id)
	var pool_path := Game.content_root().path_join("gacha/trial_pool.json")
	var pool := {}
	if FileAccess.file_exists(pool_path):
		pool = JSON.parse_string(FileAccess.get_file_as_string(pool_path))
	if pool is Dictionary:
		var pool_ids: Array = pool.get("singles", [])
		var single_ids := {}
		for s in singles:
			single_ids[str(s.get("id", ""))] = true
		print("POOL_COUNT=", pool_ids.size())
		for id in pool_ids:
			if not single_ids.has(str(id)):
				print("POOL_MISSING_SINGLE=", id)
		for id in Game.gacha_pool_ids():
			if not single_ids.has(str(id)):
				print("POOL_NOT_OFFICIAL=", id)
	else:
		print("POOL_JSON_INVALID")
	print("CHECK_DONE")
	get_tree().quit()
