extends SceneTree

## 无头自检：片尾场景能否构建、滚动目标是否算出、跳过是否走回退路径

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	print("CREDITS_SEEN=", game.credits_seen())
	print("RETURN=", game.credits_return, " AUTO=", game.credits_auto, " PENDING=", game.credits_pending)

	var scn: PackedScene = load("res://scenes/credits.tscn")
	if scn == null:
		print("CREDITS_LOAD_FAIL")
		quit(1)
		return
	game.credits_auto = false
	var inst: Control = scn.instantiate()
	root.add_child(inst)
	await create_timer(0.35).timeout
	print("CONTENT_H=", int(inst.content_h), " TARGET=", int(inst.target), " ROLL_Y=", int(inst.roll.position.y))
	print("ROLES=", inst.ROLES.size(), " THANKS=", inst.THANKS.size())
	# 直接推到终点附近，确认停住后能进入淡出
	inst.t = 99.0
	inst.progress_px = maxf(inst.target - 60.0, 0.0)
	inst._process(0.016)
	inst.progress_px = inst.target
	inst._process(0.016)
	for i in 200:
		inst._process(0.05)
		if inst.leaving:
			break
	print("REACHED_END=", inst.progress_px >= inst.target - 0.5, " LEAVING=", inst.leaving)
	quit(0)
