extends SceneTree

## 换页动画验收：
## 1) 收集品页从「卷宗架」切到某个卷宗，切完那一刻新页是不是在淡入（alpha < 1）
## 2) 设置页切分页同理
## 3) 顺手截一张淡入进行中的帧，证明不是硬切

func _init() -> void:
	call_deferred("_run")

func _alpha_of(c: Control) -> float:
	if c == null or not is_instance_valid(c):
		return -1.0
	return c.modulate.a

func _run() -> void:
	# ---- 收集品 ----
	var col: Control = load("res://scenes/collectibles.tscn").instantiate()
	root.add_child(col)
	for i in 4:
		await process_frame
	var pkgs: Array = load("res://scripts/collect.gd").packages()
	var pid := str((pkgs[0] as Dictionary).get("id", "")) if pkgs.size() > 0 else ""
	col._open_package(pid)
	var a1 := _alpha_of(col.pkg_view)
	var s1: float = col.pkg_view.scale.x
	for i in 4:
		await process_frame
	var a2 := _alpha_of(col.pkg_view)
	print("PAGE_FX collectibles pkg_id=", pid, " alpha_now=", a1, " scale_now=", s1, " alpha_4f=", a2)

	# ---- 设置 ----
	var st: Control = load("res://scenes/settings.tscn").instantiate()
	root.add_child(st)
	for i in 4:
		await process_frame
	st._set_cat("perf")
	var pg: Control = st.cat_pages.get("perf")
	print("PAGE_FX settings perf alpha_now=", _alpha_of(pg), " scale_now=", pg.scale.x if pg != null else -1.0)
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_page_fx.png")
	print("SHOT_PAGE_FX ", img.get_size())
	quit()
