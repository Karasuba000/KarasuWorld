extends SceneTree

## 校验《序章 · 星渡之客》文本、分支标签、场景切换与选项播放链路。

func _initialize() -> void:
	call_deferred("_run")

func _pick_index(run: int, n: int) -> int:
	if n <= 0:
		return 0
	return run % n

func _run() -> void:
	var path := "res://story/inari_01_arrival.txt"
	var doc := StoryScript.load_file(path)
	var parse_ok: bool = not doc.has_errors() and doc.entries.size() > 0
	print("PROLOGUE_PARSE=", parse_ok, " ERRORS=", doc.errors.size(), " WARN=", doc.warnings.size(), " LINES=", doc.line_count(), " ENTRIES=", doc.entries.size())
	if not parse_ok:
		for e in doc.errors:
			print("  ERR: ", e)
		quit()
		return

	var labels: Dictionary = {}
	var bgs: Dictionary = {}
	var locs: Dictionary = {}
	var choice_count := 0
	for i in doc.entries.size():
		var e: Dictionary = doc.entries[i]
		var c := str(e.get("canonical", ""))
		if c == "label" and not (e.get("args", []) as Array).is_empty():
			labels[str(e["args"][0])] = i
		elif c == "bg" and not (e.get("args", []) as Array).is_empty():
			bgs[str(e["args"][0])] = true
		elif c == "location" and not (e.get("args", []) as Array).is_empty():
			locs[str(e["args"][0])] = true
		elif c == "choice":
			choice_count += 1

	var refs_ok := true
	var missing: Array = []
	for e in doc.entries:
		var c := str(e.get("canonical", ""))
		if c == "choice":
			var t := str(e.get("target", ""))
			if not labels.has(t):
				refs_ok = false
				missing.append(t)
		elif c == "jump":
			var a: Array = e.get("args", [])
			var t2 := str(a[0]) if not a.is_empty() else ""
			if not labels.has(t2):
				refs_ok = false
				missing.append(t2)
	print("LABELS=", labels.size(), " CHOICES=", choice_count, " REFS_OK=", refs_ok, " MISSING=", missing)
	print("BACKGROUNDS=", bgs.size(), " LOCATIONS=", locs.size())
	for k in bgs.keys():
		var exists: bool = ResourceLoader.exists(str(k))
		print("  BG ", k, " exists=", exists)
		refs_ok = refs_ok and exists

	var player := StoryPlayer.new()
	player.auto_start = false
	root.add_child(player)
	await process_frame
	player.set_process(false)

	var runs_ok := true
	for run in 3:
		var loaded := player.load_file(path)
		player.start()
		var loops := 0
		var choices_made := 0
		while loops < 6000 and player.state != StoryPlayer.State.FINISHED:
			loops += 1
			match player.state:
				StoryPlayer.State.TYPING:
					player._process(10.0)
				StoryPlayer.State.PAUSED:
					player._process(10.0)
				StoryPlayer.State.TRANSITION:
					player._process(10.0)
				StoryPlayer.State.WAITING:
					player._process(10.0)
					player.try_advance()
				StoryPlayer.State.CHOOSING:
					var opts: Array = player.current_choices
					if opts.is_empty():
						runs_ok = false
						break
					var pick: Dictionary = opts[_pick_index(run, opts.size())]
					choices_made += 1
					player._on_choice_pressed(str(pick.get("text", "")), str(pick.get("target", "")))
				_:
					pass
		var bg_ok: bool = player._bg_tex != null and player._bg_tex.visible and player._bg_tex.texture != null
		var run_ok: bool = loaded and player.state == StoryPlayer.State.FINISHED and choices_made >= 10 and bg_ok
		print("RUN", run, " OK=", run_ok, " choices=", choices_made, " loops=", loops, " bg=", bg_ok)
		runs_ok = runs_ok and run_ok

	var ok: bool = parse_ok and refs_ok and runs_ok
	print("PROLOGUE_OK=", ok)
	quit()