extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node_or_null("Game")
	for pack in ["chapter1", "chapter2", "chapter3"]:
		var arr: Array = game.songs_of_pack(pack)
		print("== ", pack, "  ", arr.size())
		for s in arr:
			var diffs := []
			for d in ["ez", "hd", "in", "ex"]:
				if (s.get("difficulties", {}) as Dictionary).has(d):
					diffs.append("%s%s" % [d, s["difficulties"][d].get("level", 0)])
			print("  %-22s %-46s boss=%s final=%s order=%s %s" % [
				s.get("id"), s.get("title"), s.get("boss", false), s.get("chapter_final", false),
				s.get("order", 0), " ".join(diffs)])
			if bool(s.get("boss", false)):
				print("      gate=", str(s.get("gate", {}).get("songs", [])))
	quit()
