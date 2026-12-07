extends Node

func _ready() -> void:
	var fake := Game.fake_boss_song({"id": "black_wings"}, "in")
	print("FAKE=", fake.get("id", ""), " NOTES_SRC=", fake.get("karazip", ""), " NEXT=", Game.find_song("black_wings").get("id", ""))
	Game.last_play = {"song": fake, "diff": "in", "fake_boss": true, "next_song": Game.find_song("black_wings"), "next_diff": "in"}
	var packed: PackedScene = load("res://scenes/play.tscn")
	var p: Node = packed.instantiate()
	add_child(p)
	print("ADDED=", p != null, " READY_STATE=", p.state, " READY_NOTES=", p.notes.size())
	await get_tree().create_timer(1.0).timeout
	print("T1_STATE=", p.state, " T1_NOTES=", p.notes.size(), " T1_RED=", p.track_red)
	await get_tree().create_timer(1.5).timeout
	print("STATE_BEFORE=", p.state, " RED=", p.track_red, " NOTES=", p.notes.size())
	p.counts["miss"] = 2
	await get_tree().create_timer(0.6).timeout
	print("STATE_AFTER=", p.state, " FAILED=", p.fake_failed, " BLACK=", p.find_children("*", "ColorRect", true, false).size())
	get_tree().quit()
