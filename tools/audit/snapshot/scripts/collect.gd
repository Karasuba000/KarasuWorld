class_name Collect
extends RefCounted

## 收集品卷宗系统（官方内置内容；收录状态与 Kcoin 只属于当前存档）
## 目录：assets/collect/collectibles.json（由 tools/build_collectibles.py 生成）
## 卷宗：龙陨（三卷，正文）/ 稻荷神社·登记册 / 白纸·第七区 / 拾遗 / 大陆志
## 规则：普通打歌结算 —— 评级 A 及以上掷 37.5%，命中后掉「当前追读卷宗」的下一条；
##       没掉则给 分数×0.01 四舍五入 的 Kc，不足 1 记 0；
##       收集品自带的 1000 Kc 只在图鉴里首次阅读时到账。
## 教程：通关直接收录《龙陨》第一章全部条目。

const DATA_PATH := "res://assets/collect/collectibles.json"
const DROP_RATE := 0.375
const KC_PER_ITEM := 1000
const TUTORIAL_CHAPTER := 1
const DEFAULT_TRACK := "longyun"
const VOID_PACKAGE := "void"
## 魔王曲四难度 → 虚无碎片条目。只有 A 及以上通关才收入对应难度那一片。
const BOSS_DROPS := {
	"ez": "void_ez",
	"hd": "void_hd",
	"in": "void_in",
	"ex": "void_ex",
}

static var _packages: Array = []
static var _entries: Array = []
static var _by_id: Dictionary = {}
static var _pkg_by_id: Dictionary = {}
static var _loaded := false

static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_warning("收集品目录缺失: " + DATA_PATH)
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	for p in (parsed as Dictionary).get("packages", []):
		var pkg: Dictionary = p
		var pid := str(pkg.get("id", ""))
		_packages.append(pkg)
		_pkg_by_id[pid] = pkg
		for v in (pkg.get("volumes", []) as Array):
			var vol: Dictionary = v
			for e in (vol.get("entries", []) as Array):
				var en: Dictionary = e
				en["package"] = pid
				en["package_name"] = str(pkg.get("name", ""))
				en["volume"] = str(vol.get("id", ""))
				en["volume_label"] = str(vol.get("label", ""))
				en["volume_name"] = str(vol.get("name", ""))
				_entries.append(en)
				_by_id[str(en.get("id", ""))] = en

static func packages() -> Array:
	_ensure()
	return _packages

static func package(id: String) -> Dictionary:
	_ensure()
	return _pkg_by_id.get(id, {}) if id != "" else {}

## 虚无碎片是独立槽位，不参与“追读”和普通掉落
static func is_void_package(pid: String) -> bool:
	return str(package(pid).get("special", "")) == "void"

static func is_void_entry(id: String) -> bool:
	var e := entry(id)
	return not e.is_empty() and is_void_package(str(e.get("package", "")))

static func void_label() -> String:
	return str(package(VOID_PACKAGE).get("slot_label", "虚无碎片"))

static func entries() -> Array:
	_ensure()
	return _entries

static func entry(id: String) -> Dictionary:
	_ensure()
	return _by_id.get(id, {})

static func package_entries(pid: String) -> Array:
	_ensure()
	var out: Array = []
	for e in _entries:
		if str(e.get("package", "")) == pid:
			out.append(e)
	return out

static func package_owned(pid: String) -> int:
	var n := 0
	for e in package_entries(pid):
		if Game.collect.has(str(e["id"])):
			n += 1
	return n

static func package_total(pid: String) -> int:
	return package_entries(pid).size()

static func volumes(pid: String) -> Array:
	_ensure()
	var p := package(pid)
	return (p.get("volumes", []) as Array) if not p.is_empty() else []

static func volume_entries(pid: String, vid: String) -> Array:
	_ensure()
	var out: Array = []
	for e in _entries:
		if str(e.get("package", "")) == pid and str(e.get("volume", "")) == vid:
			out.append(e)
	return out

static func volume_owned(pid: String, vid: String) -> int:
	var n := 0
	for e in volume_entries(pid, vid):
		if Game.collect.has(str(e["id"])):
			n += 1
	return n

static func volume_done(pid: String, vid: String) -> bool:
	var es := volume_entries(pid, vid)
	if es.is_empty():
		return false
	for e in es:
		if not Game.collect.has(str(e["id"])):
			return false
	return true

static func total() -> int:
	_ensure()
	return _entries.size()

static func owned(id: String) -> bool:
	return Game.collect.has(id)

static func owned_count() -> int:
	return Game.collect.size()

## 开封条件：start 直接可读；volume_done 要求某卷宗某卷全部收录
static func package_unlocked(pid: String) -> bool:
	var p := package(pid)
	if p.is_empty():
		return false
	var cond: Dictionary = p.get("unlock", {})
	var t := str(cond.get("type", "start"))
	if t == "start":
		return true
	if t == "volume_done":
		return volume_done(str(cond.get("package", "")), str(cond.get("volume", "")))
	return true

static func package_hint(pid: String) -> String:
	var p := package(pid)
	if p.is_empty() or package_unlocked(pid):
		return ""
	var cond: Dictionary = p.get("unlock", {})
	if str(cond.get("type", "")) == "volume_done":
		var src := package(str(cond.get("package", "")))
		var src_name := str(src.get("name", "《龙陨》"))
		var vid := str(cond.get("volume", ""))
		var vlabel := ""
		for v in (src.get("volumes", []) as Array):
			if str(v.get("id", "")) == vid:
				vlabel = str(v.get("label", ""))
		return "读完《%s》%s 后开封" % [src_name, vlabel]
	return "尚未开封"

## 当前追读：优先存档里的选择；若该包未开封或已读完，自动落到第一个还能掉的包
static func track() -> String:
	var want := str(Game.collect_track)
	if want != "" and not is_void_package(want) and package_unlocked(want) and _has_unowned(want):
		return want
	for p in _packages:
		var pid := str(p.get("id", ""))
		if is_void_package(pid):
			continue
		if package_unlocked(pid) and _has_unowned(pid):
			return pid
	return want

static func set_track(pid: String) -> bool:
	if is_void_package(pid) or not package_unlocked(pid) or package(pid).is_empty():
		return false
	Game.collect_track = pid
	Game.save_game()
	return true

static func _has_unowned(pid: String) -> bool:
	return package_owned(pid) < package_total(pid)

## 掉落下一条：当前追读包 → 第一个没读完的卷 → 卷内第一条未收录（保证卷内按顺序）
static func next_drop() -> Dictionary:
	var pid := track()
	if pid == "":
		return {}
	for v in volumes(pid):
		var vid := str(v.get("id", ""))
		var es := volume_entries(pid, vid)
		for e in es:
			if not Game.collect.has(str(e.get("id", ""))):
				return e
	return {}

## 收录（不立刻给 Kc，等玩家在图鉴里打开阅读才到账）
static func unlock(id: String) -> bool:
	if entry(id).is_empty() or Game.collect.has(id):
		return false
	Game.collect[id] = {"at": int(Time.get_unix_time_from_system()), "paid": 0}
	Game.save_game()
	return true

## 一键收齐：普通卷宗和虚无碎片全部记为已收录，阅读奖励仍留给图鉴里逐条打开
static func unlock_all() -> int:
	_ensure()
	var now := int(Time.get_unix_time_from_system())
	var n := 0
	for e in _entries:
		var id := str(e.get("id", ""))
		if id != "" and not Game.collect.has(id):
			Game.collect[id] = {"at": now, "paid": 0}
			n += 1
	if n > 0:
		Game.save_game()
	return n

## 阅读：第一次打开把这条自带的 1000 Kc 打进余额
static func read(id: String) -> int:
	if not Game.collect.has(id) or is_void_entry(id):
		return 0
	var rec: Dictionary = Game.collect[id]
	if int(rec.get("paid", 0)) != 0:
		return 0
	rec["paid"] = 1
	Game.collect[id] = rec
	Game.kcoin += KC_PER_ITEM
	Game.save_game()
	return KC_PER_ITEM

## 教程保底：收录《龙陨》第一章全部条目（不掷骰）
static func grant_chapter(no: int) -> int:
	_ensure()
	var n := 0
	for e in _entries:
		if str(e.get("package", "")) == DEFAULT_TRACK and int(e.get("chapter", 0)) == no:
			if unlock(str(e["id"])):
				n += 1
	return n

static func chapter_parts(no: int) -> Array:
	_ensure()
	var out: Array = []
	for e in _entries:
		if str(e.get("package", "")) == DEFAULT_TRACK and int(e.get("chapter", 0)) == no:
			out.append(e)
	return out

static func pending_count() -> int:
	var n := 0
	for id in Game.collect:
		if int((Game.collect[id] as Dictionary).get("paid", 0)) == 0:
			n += 1
	return n

static func score_kc(score: int) -> int:
	return int(round(float(score) * 0.01))

## 魔王结算：按难度定向给虚无碎片；A 及以上才算通关，已收入或未通关则只给分数 Kc
static func on_boss_result(diff: String, rec: Dictionary) -> Dictionary:
	var out := {"kcoin": 0, "drop": "", "package": ""}
	var key := diff.to_lower()
	var eid := str(BOSS_DROPS.get(key, ""))
	if eid != "" and not Game.collect.has(eid) and Game.grade_is_clear(str(rec.get("grade", "F"))):
		if unlock(eid):
			out["drop"] = eid
			out["package"] = VOID_PACKAGE
			return out
	var kc := score_kc(int(rec.get("score", 0)))
	if kc > 0:
		Game.kcoin += kc
		Game.save_game()
		out["kcoin"] = kc
	return out

## 结算发奖：返回 {"kcoin": int, "drop": String, "package": String}
## 掉收集品时不发分数 Kc（那条的 1000 Kc 等玩家阅读时再给）；没掉就给分数 Kc
static func on_result(rec: Dictionary) -> Dictionary:
	var out := {"kcoin": 0, "drop": "", "package": ""}
	var grade := str(rec.get("grade", "F"))
	var eligible := Game.grade_is_clear(grade)
	if eligible and randf() < DROP_RATE:
		var next := next_drop()
		if not next.is_empty():
			var pick := str(next.get("id", ""))
			if unlock(pick):
				out["drop"] = pick
				out["package"] = str(next.get("package", ""))
				return out
	var kc := score_kc(int(rec.get("score", 0)))
	if kc > 0:
		Game.kcoin += kc
		Game.save_game()
		out["kcoin"] = kc
	return out
