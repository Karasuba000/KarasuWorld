extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ok := true
	# ---------- 解析器 ----------
	var raw := "\ufeff@id: test_01\r\n标题：解析测试\r\n跳过间隙 = 0.5\r\n默认颜色: #112233\r\n---\r\n# 注释\r\n<甲><观测者><你好，世界。><默认><\"世\":变亮, 2-3:变淡, 4:#E5484D> # 行尾注释\r\n<停顿><0.7>\r\n<跳过间隙>\r\n<立绘><甲 left>\r\n<背景><#0A0E14>\r\n<结束>\r\n"
	var doc := StoryScript.parse_text(raw, "mem://test")
	var p1: bool = not doc.has_errors() and doc.meta.get("id", "") == "test_01" and doc.meta.get("标题", "") == "解析测试"
	p1 = p1 and str(doc.meta.get("跳过间隙", "")) == "0.5" and str(doc.meta.get("默认颜色", "")) == "#112233"
	p1 = p1 and doc.entries.size() == 6
	var line0: Dictionary = doc.entries[0] if doc.entries.size() > 0 else {}
	p1 = p1 and str(line0.get("type", "")) == "line" and str(line0.get("name", "")) == "甲"
	p1 = p1 and str(line0.get("title", "")) == "观测者" and str(line0.get("text", "")) == "你好，世界。"
	p1 = p1 and not line0.has("color") and str(line0.get("color_token", "")) == "default"
	var rules: Array = line0.get("char_colors", [])
	p1 = p1 and rules.size() == 3
	if rules.size() == 3:
		p1 = p1 and str(rules[0].get("kind", "")) == "text" and str(rules[0].get("text", "")) == "世" and (rules[0]["color"] as Color) == Color("#FFFFFF")
		p1 = p1 and str(rules[1].get("kind", "")) == "range" and int(rules[1].get("start", -1)) == 1 and int(rules[1].get("end", -1)) == 2 and (rules[1]["color"] as Color) == Color("#8590A0")
		p1 = p1 and str(rules[2].get("kind", "")) == "index" and int(rules[2].get("index", -1)) == 3 and (rules[2]["color"] as Color) == Color("#E5484D")
	p1 = p1 and str(doc.entries[1].get("canonical", "")) == "pause" and str(doc.entries[1].get("args", [])[0]) == "0.7"
	p1 = p1 and str(doc.entries[2].get("canonical", "")) == "skip_gap" and doc.entries[2].get("args", []).is_empty()
	p1 = p1 and str(doc.entries[3].get("canonical", "")) == "立绘" and str(doc.entries[3].get("args", [])[0]) == "甲 left"
	p1 = p1 and str(doc.entries[4].get("canonical", "")) == "bg" and str(doc.entries[5].get("canonical", "")) == "end"
	print("PARSE_BASE=", p1)
	ok = ok and p1

	# 颜色关键词与别名
	var c_def: Variant = StoryScript.parse_color("默认")
	var c_dim: Variant = StoryScript.parse_color("变淡")
	var c_bri: Variant = StoryScript.parse_color("变亮")
	var p2: bool = c_def is Color and c_dim is Color and c_bri is Color
	p2 = p2 and (c_dim as Color) == StoryScript.DIM_TEXT and (c_bri as Color) == StoryScript.BRIGHT_TEXT
	p2 = p2 and StoryScript.parse_color("红") == Color("#E5484D") and StoryScript.parse_color("#123456") == Color("#123456")
	p2 = p2 and StoryScript.parse_color("不是颜色") == null
	print("COLOR_TOKENS=", p2)
	ok = ok and p2

	# 错误与警告
	var bad := "<甲><头衔><只有三字段>\n<乙><头衔><闭合失败><默认><\"x\":#fff\n<丙><头衔><坏颜色><不存在色><>\n<丁><头衔><越界><默认><99:红, 1-2:蓝>"
	var bd := StoryScript.parse_text(bad, "mem://bad")
	var p3: bool = bd.errors.size() == 3 and bd.warnings.size() == 1 and bd.entries.size() == 2
	print("ERRORS=", bd.errors.size(), " WARN=", bd.warnings.size(), " ENTRIES=", bd.entries.size(), " -> ", p3)
	ok = ok and p3

	# 示例文件
	var demo := StoryScript.load_file("res://story/demo_01.txt")
	var p4: bool = not demo.has_errors() and demo.line_count() == 3 and demo.meta.get("编号", "") == "demo_01"
	print("DEMO_FILE=", p4, " errors=", demo.errors)
	ok = ok and p4

	# ---------- 播放器 ----------
	var player := StoryPlayer.new()
	player.auto_start = false
	root.add_child(player)
	await process_frame
	player.set_process(false)
	var seen_cmds: Array = []
	var lines_seen: Array = []
	var finished_n := [0]
	player.command_fired.connect(func(n, a): seen_cmds.append([n, a]))
	player.line_shown.connect(func(e): lines_seen.append(str(e.get("text", ""))))
	player.story_finished.connect(func(): finished_n[0] += 1)
	var script_txt := "文字速度: 0\n跳过间隙: 0.5\n<甲><><第一句。><默认><>\n<停顿><0.4>\n<乙><头衔><第二句话。><变亮><第二:变淡>\n<跳过间隙><0.2>\n<立绘><乙 right>\n<丙><><第三句。><默认><>\n<结束>"
	var loaded: bool = player.load_text(script_txt, "mem://play")
	var ps: bool = loaded and player.is_waiting_input() == false
	player.start()
	ps = ps and player.state == StoryPlayer.State.WAITING and lines_seen.size() == 1
	# 冷却中禁止推进
	ps = ps and not player.try_advance() and lines_seen.size() == 1
	player._process(0.49)
	ps = ps and not player.try_advance()
	player._process(0.02)
	# 冷却结束，推进到停顿
	ps = ps and player.try_advance() and player.state == StoryPlayer.State.PAUSED
	ps = ps and not player.try_advance()
	player._process(0.39)
	ps = ps and player.state == StoryPlayer.State.PAUSED
	player._process(0.02)
	ps = ps and player.state == StoryPlayer.State.WAITING and lines_seen.size() == 2
	# 第二句颜色：整句变亮 + 文本「第二」变淡
	var bb := player._build_bbcode(player.entries[2])
	var tc: Color = player._text_label.get_theme_color("default_color")
	print("BB=", bb, " base=", tc)
	ps = ps and bb.contains("[color=#") and bb.contains("8590a0") and tc == StoryScript.BRIGHT_TEXT
	player._process(0.5)
	ps = ps and player.try_advance()
	# <跳过间隙><0.2> 生效：下一句锁 0.2
	ps = ps and player.state == StoryPlayer.State.WAITING and lines_seen.size() == 3
	ps = ps and not player.try_advance()
	player._process(0.25)
	ps = ps and player.try_advance() and finished_n[0] == 1 and player.is_finished()
	ps = ps and seen_cmds.size() == 1 and str(seen_cmds[0][0]) == "立绘" and str(seen_cmds[0][1][0]) == "乙 right"
	print("PLAYER_FLOW=", ps, " lines=", lines_seen.size(), " cmds=", seen_cmds)
	ok = ok and ps

	# 逐字 + 手动点掉后重新计冷却
	var p2player := StoryPlayer.new()
	p2player.auto_start = false
	root.add_child(p2player)
	await process_frame
	p2player.set_process(false)
	p2player.load_text("文字速度: 10\n跳过间隙: 0.5\n<甲><><一二三四五六七八九十><默认><>", "mem://typing")
	p2player.start()
	var pt: bool = p2player.state == StoryPlayer.State.TYPING
	pt = pt and not p2player.try_advance()
	p2player._process(0.52)
	pt = pt and p2player.state == StoryPlayer.State.TYPING
	pt = pt and p2player.try_advance() and p2player.state == StoryPlayer.State.WAITING
	pt = pt and not p2player.try_advance()  # 手点后重新进入 0.5 冷却
	p2player._process(0.51)
	pt = pt and p2player.try_advance() and p2player.is_finished()
	print("TYPING_GAP=", pt)
	ok = ok and pt

	player.queue_free()
	p2player.queue_free()
	await process_frame
	print("STORY_BASE_OK=", ok)
	quit()
