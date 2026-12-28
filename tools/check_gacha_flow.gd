extends Node

var _save_path := ""
var _backup_path := ""

func _ready() -> void:
	_save_path = ProjectSettings.globalize_path(Game.SAVE_PATH)
	_backup_path = _save_path + ".gacha_flow_backup"
	if FileAccess.file_exists(_save_path):
		DirAccess.copy_absolute(_save_path, _backup_path)

	Game.refresh_songs()
	var singles := Game.songs_of_pack(Game.PACK_SINGLES)
	var custom := Game.songs_of_pack(Game.PACK_CUSTOM)
	var pool := Game.gacha_pool_songs()
	print("SINGLES_COUNT=", singles.size())
	print("CUSTOM_COUNT=", custom.size())
	print("POOL_COUNT=", pool.size())

	var bad_source := 0
	for s in singles:
		var source := str(s.get("source", ""))
		var path := str(s.get("dir", s.get("karazip", "")))
		if source == "karazip" and path.begins_with("user://"):
			bad_source += 1
		if source == "dir" and path.begins_with("user://"):
			bad_source += 1
	print("SINGLES_USER_SOURCE=", bad_source)

	# 用内存状态跑抽取，结束后把真实存档还原
	Game.kcoin = 100000
	Game.owned_singles = {}
	Game.gacha_pity = 0
	Game.fragments = 0
	Game.collect = {}

	var ten := Game.gacha_pull(10)
	print("TEN_OK=", ten.get("ok", false), " COST=", ten.get("cost", 0), " RESULTS=", (ten.get("results", []) as Array).size())
	for r in ten.get("results", []):
		print("TEN_RARITY=", r.get("rarity", ""), " SLOT=", r.get("slot", ""), " DISPLAY=", r.get("display", ""))

	var lobby = load("res://scenes/gacha.tscn").instantiate()
	var sorted_ten: Array = lobby._sort_ten_results(ten.get("results", []))
	print("TEN_SORTED_FIRST=", sorted_ten[0].get("rarity", "") if not sorted_ten.is_empty() else "")
	lobby.free()

	# 50 抽硬保底：把计数推到 49，下一抽必须金
	print("PITY_MAX=", Game.gacha_pity_max())
	Game.gacha_pity = Game.gacha_pity_max() - 1
	var forced := Game.gacha_pull(1)
	var forced_results: Array = forced.get("results", [])
	var forced_rarity := str(forced_results[0].get("rarity", "")) if not forced_results.is_empty() else ""
	print("PITY_FORCED_RARITY=", forced_rarity, " PITY_AFTER=", Game.gacha_pity)

	var all_display := true
	for r in ten.get("results", []):
		if str(r.get("display", "")) == "":
			all_display = false
	print("DISPLAY_OK=", all_display)

	# 语义检查：紫永远是收集品槽，金永远是单曲槽；满了才转残页
	Game.collect = {}
	for e in Collect.entries():
		var cid := str(e.get("id", ""))
		if cid != "" and not Collect.is_void_entry(cid):
			Game.collect[cid] = {"at": 0, "paid": 1}
	Game.fragments = 0
	var purple_dup := Game._resolve_gacha_result("purple", pool)
	print("PURPLE_DUP_SLOT=", purple_dup.get("slot", ""), " DISPLAY=", purple_dup.get("display", ""))
	Game.owned_singles = {}
	for s in pool:
		Game.owned_singles[str(s.get("id", ""))] = {"at": 0}
	Game.fragments = 0
	var gold_dup := Game._resolve_gacha_result("gold", pool)
	print("GOLD_DUP_SLOT=", gold_dup.get("slot", ""), " DISPLAY=", gold_dup.get("display", ""))

	# 红色档位：真实解析到 about_death，金池不再混入红曲
	var red_pool := Game.gacha_red_pool_songs()
	var red_ids: Array = []
	for s in red_pool:
		red_ids.append(str(s.get("id", "")))
	print("RED_POOL_COUNT=", red_pool.size(), " IDS=", ",".join(red_ids))
	Game.owned_singles = {}
	Game.fragments = 0
	var red_res := Game._resolve_gacha_result("red", pool)
	print("RED_RESOLVE_RARITY=", red_res.get("rarity", ""), " SONG=", red_res.get("song_id", ""), " DISPLAY=", red_res.get("display", ""), " OWNED_AFTER=", Game.is_single_owned("about_death"))

	Game.collect = {}
	Game.fragments = 150
	var exchanged := Game.gacha_exchange_fragment()
	print("EXCHANGE_OK=", exchanged.get("ok", false), " DISPLAY=", exchanged.get("display", ""), " FRAGMENTS_AFTER=", Game.fragments)

	print("OWNED_COUNT=", Game.single_owned_count())
	print("FRAGMENTS=", Game.fragments)
	print("KCOIN_LEFT=", Game.kcoin)
	print("GACHA_FLOW_DONE")

	_restore_save()
	get_tree().quit()

func _exit_tree() -> void:
	_restore_save()

func _restore_save() -> void:
	if _backup_path != "" and FileAccess.file_exists(_backup_path):
		DirAccess.copy_absolute(_backup_path, _save_path)
		DirAccess.remove_absolute(_backup_path)
