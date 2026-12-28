extends SceneTree

## 设置页「神秘小按钮」入口自检：赞助二维码弹窗已在 0.10.0A-0001 整段移除，
## 这里确认菜单里只剩「反馈」「关闭」两个按钮，且不再出现任何赞助入口、二维码或弹窗残留。

const SPONSOR_WORDS := ["爱发电", "赞助", "Afdian", "Support on Afdian", "支持"]

func _initialize() -> void:
	call_deferred("_run")

func _find_buttons(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Button:
			out.append(c)
		_find_buttons(c, out)

func _find_texture_rects(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is TextureRect:
			out.append(c)
		_find_texture_rects(c, out)

func _run() -> void:
	var scene: Control = load("res://scenes/settings.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout

	var has_sponsor_method: bool = scene.has_method("_show_sponsor_confirm") or scene.has_method("_show_qr")
	scene.call("_open_mystery")
	await create_timer(0.2).timeout

	var btns: Array = []
	_find_buttons(scene, btns)
	var labels: Array = []
	for b in btns:
		labels.append(str(b.text))

	var modal: Node = scene.get("_modal")
	var modal_btns: Array = []
	var trs: Array = []
	if modal != null:
		_find_buttons(modal, modal_btns)
		_find_texture_rects(modal, trs)

	var sponsor_hits: Array = []
	for s in SPONSOR_WORDS:
		for t in labels:
			if str(t).find(s) >= 0:
				sponsor_hits.append(str(t))
	for b in modal_btns:
		for s in SPONSOR_WORDS:
			if str((b as Button).text).find(s) >= 0:
				sponsor_hits.append(str((b as Button).text))

	var qr_left := 0
	for t in trs:
		if (t as TextureRect).custom_minimum_size.x >= 200.0:
			qr_left += 1

	print("MODAL_OPEN=", modal != null)
	print("MODAL_BUTTONS=", modal_btns.size(), " TEXTS=", _join(modal_btns))
	print("SPONSOR_METHOD_GONE=", not has_sponsor_method)
	print("SPONSOR_BUTTON_HITS=", sponsor_hits.size(), " ", _join(sponsor_hits))
	print("QR_TEXTURE_LEFT=", qr_left)

	var ok: bool = modal != null and not has_sponsor_method and sponsor_hits.is_empty() and qr_left == 0 and modal_btns.size() == 2
	print("MYSTERY_MENU_CHECK_OK=", ok)
	quit(0 if ok else 1)

func _join(items: Array) -> String:
	var parts: Array = []
	for i in items:
		if i is Button:
			parts.append(str((i as Button).text))
		else:
			parts.append(str(i))
	return "|".join(parts)
