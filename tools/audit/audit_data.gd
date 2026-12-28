extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.set_account_name("AuditAccount")
	var account_before: bool = FileAccess.file_exists(game.ACCOUNT_PATH)
	game.clear_save()
	var account_after: bool = FileAccess.file_exists(game.ACCOUNT_PATH)
	print("AUDIT_CLEAR_SAVE_DELETES_ACCOUNT=", account_before and not account_after,
		" before=", account_before, " after=", account_after)

	game.ach.clear()
	game.pending_ach.clear()
	game.ach_prog.clear()
	game.days.clear()
	var song := {"id": "audit_false_clear", "source": "dir", "dir": "user://none", "diffs": ["hd"], "charts": {"hd": "chart_hd.json"}}
	var rec := {"dev": false, "total": 10, "counts": {"perfect": 0, "good": 0, "miss": 10},
		"grade": "F", "ap": false, "fc": false, "holds_total": 0, "holds_ok": 0,
		"avg_abs_delta": 100.0, "is_pb": false, "speed": 1.0}
	var ach_lib = load("res://scripts/ach.gd")
	ach_lib.on_result(song, "hd", rec)
	print("AUDIT_F_RANK_UNLOCKS_CLEAR_ACH=", game.ach.has("first_clear"), " hard_clear=", game.ach.has("hard_clear"),
		" cycle=", game.ach.has("cycle"))

	var pack := "user://audit_traversal.karazip"
	var zp := ZIPPacker.new()
	zp.open(pack, ZIPPacker.APPEND_CREATE)
	zp.start_file("../escaped.txt")
	zp.write_file("audit".to_utf8_buffer())
	zp.close()
	var target := "user://audit_extract/target"
	var extract: Dictionary = Karazip.extract(pack, target)
	var escaped: bool = FileAccess.file_exists("user://audit_extract/escaped.txt")
	print("AUDIT_KARAZIP_PATH_TRAVERSAL=", escaped, " extract=", extract)
	print("AUDIT_DATA_DONE")
	quit(0)
