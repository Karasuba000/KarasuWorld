extends SceneTree

## 片尾各阶段的直出截图：开场 / 制作名单 / 感谢名单 / “你” / 通关卡

var inst: Control

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	game.credits_auto = false
	var scn: PackedScene = load("res://scenes/credits.tscn")
	inst = scn.instantiate()
	root.add_child(inst)
	await create_timer(0.9).timeout
	print("CONTENT_H=", int(inst.content_h), " TARGET=", int(inst.target))

	await _snap(0.0, "shot_credits_title.png")
	await _snap(0.34, "shot_credits_roles.png")
	await _snap(0.62, "shot_credits_thanks.png")
	await _snap(1.0, "shot_credits_you.png")
	inst.queue_free()
	await create_timer(0.2).timeout

	# 通关卡：手动触发，避免把真实存档的 credits.seen 改掉
	game.credits_auto = false
	var inst2: Control = scn.instantiate()
	root.add_child(inst2)
	await create_timer(0.3).timeout
	inst2._play_clear_card()
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_credits_clear.png")
	print("SHOT_CLEAR ", img.get_size())
	quit()

func _snap(fraction: float, name: String) -> void:
	inst.t = 99.0
	inst.start_delay = 0.0
	inst.progress_px = inst.target * fraction
	inst.roll.position.y = 720.0 - 190.0 - inst.progress_px
	inst.progress.size.x = 1280.0 * fraction
	inst.hold_t = 0.0
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/" + name)
	print("SHOT ", name, " ", img.get_size(), " f=", fraction)
