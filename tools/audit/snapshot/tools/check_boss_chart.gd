extends SceneTree

## 无渲染自检：只用 ChartLoader 读隐藏关谱面，确认字段能正常解析

func _init() -> void:
	var song := {
		"id": "boss_riyue",
		"dir": "res://songs/_boss_riyue",
		"bpm": 120.0,
		"difficulties": {"in": {"chart": "chart_in.json", "level": 15}},
	}
	var raw := ChartLoader.load_chart_raw(song, "in")
	print("raw ok=", raw.get("ok"), " err=", raw.get("error"), " notes=", (raw.get("notes", []) as Array).size())
	var notes := ChartLoader.load_chart(song, "in")
	var forb := 0
	var catch_n := 0
	var chords := {}
	for n in notes:
		if n.get("forbidden", false):
			forb += 1
		if str(n.get("type", "")) == "catch":
			catch_n += 1
		var k := int(round(float(n.get("t", 0.0)) * 1000.0))
		chords[k] = int(chords.get(k, 0)) + (0 if str(n.get("type", "")) == "catch" else 1)
	var mx := 0
	for v in chords.values():
		mx = max(mx, int(v))
	var hp := ChartLoader.load_hp(song, "in")
	var eff := ChartLoader.load_effects(song, "in")
	print("play notes=", notes.size(), " forbidden=", forb, " catch=", catch_n, " max_chord=", mx)
	print("hp=", hp)
	print("effects=", eff.size())
	for e in eff:
		print("  fx ", e.get("t"), " ", e.get("type"), " ", e.get("text", ""))
	quit()
