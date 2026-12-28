extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	var song: Dictionary = game.find_song("bomu_yuanzheng")
	var old_ach: Dictionary = game.ach.duplicate(true)
	var old_pending: Array = game.pending_ach.duplicate()
	var old_bio: String = game.account_bio()

	var b1: bool = Ach.check_bio("hello kskbl world")
	var b2: bool = Ach.check_bio("hello kskbl world")
	print("BIO first=", b1, " second=", b2, " ach=", game.ach.has("kskbl"), " pending=", game.pending_ach.count("kskbl"))

	var rec := {
		"score": 12345, "acc": 0.42, "combo": 10,
		"counts": {"perfect": 20, "good": 5, "miss": 30},
		"fc": false, "ap": false, "total": 55, "grade": "F",
		"avg_abs_delta": 90.0, "holds_total": 0, "holds_ok": 0,
		"is_pb": false, "dev": false,
	}
	Ach.on_result(song, "in", rec)
	Ach.on_result(song, "in", rec)
	print("TRAP ach=", game.ach.has("trap_in"), " pending=", game.pending_ach.count("trap_in"))
	Ach.on_result(song, "hd", rec)
	print("TRAP hd_pending=", game.pending_ach.count("trap_in"))

	var slow := rec.duplicate(true)
	slow["grade"] = "S"
	slow["is_pb"] = true
	slow["speed"] = 0.5
	Ach.on_result(song, "hd", slow)
	print("BULLET ach=", game.ach.has("bullet_time"), " pending=", game.pending_ach.count("bullet_time"))

	game.ach = old_ach
	game.pending_ach = old_pending
	game.account["bio"] = old_bio
	game.save_game()
	game.save_account()
	quit()
