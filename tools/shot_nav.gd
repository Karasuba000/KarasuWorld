extends SceneTree

## MIT-3 验收：全局过场的中段（合拢到 60%）长什么样。
## 直接把 nav_fx 的 _cover 固定在中段截一帧，比连拍动画稳。

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var menu: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	for i in 6:
		await process_frame
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	var fx: Control = preload("res://scripts/nav_fx.gd").new()
	layer.add_child(fx)
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx.visible = true
	fx._mode = 1
	fx._dur = 10.0
	fx._t = 6.0
	fx._cover = 0.62
	fx.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_nav.png")
	print("SHOT_NAV ", img.get_size(), " cover=", fx._cover)
	quit()
