extends SceneTree

## 冒烟测试：从结算/游玩回选曲时，是否还停在刚才那首，而不是弹回第一首

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.current_pack = game.PACK_CHAPTER

	var m1: Node = load("res://scenes/menu.tscn").instantiate()
	root.add_child(m1)
	await process_frame
	await process_frame

	if m1.songs_in_pack.size() < 2:
		print("SKIP 曲包只有 %d 首" % m1.songs_in_pack.size())
		quit()
		return

	m1._on_pick(1, false)
	var want := str(m1.songs_in_pack[1].get("id", ""))
	print("PICK #1 -> %s (menu_pick=%s)" % [want, game.menu_pick.get(game.current_pack, "")])
	m1.queue_free()
	await process_frame

	var m2: Node = load("res://scenes/menu.tscn").instantiate()
	root.add_child(m2)
	await process_frame
	await process_frame
	var got := str(m2.songs_in_pack[m2.sel].get("id", "")) if m2.songs_in_pack.size() > m2.sel else ""
	print("RETURN sel=%d id=%s -> %s" % [m2.sel, got, "OK" if got == want else "FAIL"])
	quit()
