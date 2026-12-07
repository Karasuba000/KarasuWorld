class_name Ach
extends RefCounted

## 稀有度：红 3 > 黄 2 > 紫 1 > 蓝 0
const R_BLUE := 0
const R_PURPLE := 1
const R_YELLOW := 2
const R_RED := 3
const R_RAINBOW := 4   ## 炫彩：账号简介彩蛋，仅用于特殊成就

const LIST := {
"first_beat": {"name": "接入", "tag": "FIRST CONTACT", "r": 0, "hidden": false},
"first_clear": {"name": "羽化", "tag": "FIRST CLEAR", "r": 0, "hidden": false},
"fc": {"name": "第一次真正对准", "tag": "FULL COMBO", "r": 1, "hidden": false},
"chapter_collector": {"name": "残响收集者", "tag": "CHAPTER I", "r": 1, "hidden": false},
"one_song_all": {"name": "单曲全档", "tag": "ONE SONG, ALL KEYS", "r": 1, "hidden": false},
"all_clear": {"name": "乌羽全集", "tag": "ALL CLEAR", "r": 3, "hidden": false},
"ap": {"name": "零误差", "tag": "ALL PERFECT", "r": 2, "hidden": false},
"nomiss": {"name": "无声之羽", "tag": "ZERO MISS", "r": 1, "hidden": false},
"good0": {"name": "每一片都接住", "tag": "NO GOOD, NO MISS", "r": 2, "hidden": false},
"hold": {"name": "不断的手", "tag": "HOLD THE LINE", "r": 1, "hidden": false},
"ap_twice": {"name": "不靠运气", "tag": "TWICE IN A ROW", "r": 2, "hidden": false},
"pb_three": {"name": "三次之后", "tag": "NEW RECORD x3", "r": 0, "hidden": false},
"one_song_ap": {"name": "全档 AP", "tag": "FOUR KEYS AP", "r": 2, "hidden": false},
"ms8": {"name": "毫秒之下", "tag": "UNDER 8 MS", "r": 3, "hidden": false},
"hard_clear": {"name": "逆羽", "tag": "HARD CLEAR", "r": 0, "hidden": false},
"ex_clear": {"name": "断羽", "tag": "EXPERT CLEAR", "r": 1, "hidden": false},
"ex_fc": {"name": "在断口上站立", "tag": "EXPERT FC", "r": 2, "hidden": false},
"ex_ap": {"name": "不可再现", "tag": "EXPERT AP", "r": 3, "hidden": false},
"two_hands": {"name": "两副手", "tag": "BOTH HANDS", "r": 2, "hidden": false},
"boot_watch": {"name": "让它跑完", "tag": "LET IT BOOT", "r": 1, "hidden": false},
"calib": {"name": "校准", "tag": "CALIBRATED", "r": 0, "hidden": false},
"midnight": {"name": "凌晨的判定线", "tag": "03:00 AM", "r": 1, "hidden": false},
"three_day": {"name": "三日不辍", "tag": "THREE DAYS", "r": 2, "hidden": false},
"muted_ap": {"name": "静音之外", "tag": "SILENT AP", "r": 2, "hidden": false},
"clean": {"name": "不借外力", "tag": "NO ASSIST", "r": 3, "hidden": false},
"idle": {"name": "多余的一个人", "tag": "STILL HERE", "r": 0, "hidden": true},
"boot_key": {"name": "它没有重启", "tag": "DON'T TOUCH", "r": 2, "hidden": true},
"echo": {"name": "回声", "tag": "ECHO", "r": 0, "hidden": true},
"empty_chart": {"name": "空谱面", "tag": "EMPTY CHART", "r": 1, "hidden": true},
"daylight": {"name": "白昼的乌羽", "tag": "DAYLIGHT", "r": 1, "hidden": true},
"last_train": {"name": "末班", "tag": "LAST TRAIN", "r": 2, "hidden": true},
"all_ap": {"name": "乌羽之冠", "tag": "ALL AP", "r": 3, "hidden": false},
"cycle": {"name": "回环", "tag": "TEN RUNS", "r": 0, "hidden": false},
"day10": {"name": "不眠", "tag": "TEN A DAY", "r": 1, "hidden": false},
"speed_run": {"name": "加速", "tag": "OVERCLOCK", "r": 0, "hidden": false},
"trap_in": {"name": "你掉进陷阱了", "tag": "IN · F RANK", "r": 1, "hidden": false},
"bullet_time": {"name": "子弹时间", "tag": "0.5x · NEW BEST", "r": 2, "hidden": false},
"kskbl": {"name": "kskbl", "tag": "PROFILE · KSKBL", "r": R_RAINBOW, "hidden": true},
}

static func color_of(r: int) -> Color:
    match int(r):
        4: return Color("#FF6FD8")
        3: return Color("#FF3B4D")
        2: return Color("#FFD24A")
        1: return Color("#A87BFF")
    return Color("#5AA8FF")

static func rainbow_at(t: float) -> Color:
    return Color.from_hsv(fmod(t, 1.0), 0.72, 1.0)

static func rainbow_texture() -> GradientTexture2D:
    var g := Gradient.new()
    g.offsets = PackedFloat32Array([0.0, 0.16, 0.32, 0.48, 0.64, 0.8, 1.0])
    g.colors = PackedColorArray([
        Color("#FF4D5E"), Color("#FF9F43"), Color("#FFE45E"), Color("#5CE68A"),
        Color("#4DD8FF"), Color("#6E8CFF"), Color("#D86BFF"),
    ])
    var tex := GradientTexture2D.new()
    tex.gradient = g
    tex.fill_from = Vector2(0, 0.5)
    tex.fill_to = Vector2(1, 0.5)
    tex.width = 128
    tex.height = 8
    return tex

static func rarity_cn(r: int) -> String:
    match int(r):
        4: return "炫彩"
        3: return "红"
        2: return "黄"
        1: return "紫"
    return "蓝"

static func prog(key: String) -> int:
    return int(Game.ach_prog.get(key, 0))

static func unlock(id: String) -> bool:
    if not LIST.has(id):
        return false
    if Game.ach.has(id):
        return false
    Game.ach[id] = {"at": int(Time.get_unix_time_from_system()), "seen": 0}
    Game.pending_ach.append(id)
    Game.save_game()
    return true

static func check_bio(text: String) -> bool:
    if text.to_lower().contains("kskbl"):
        return unlock("kskbl")
    return false

static func _today() -> String:
    return Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()))

static func _day(d: String) -> Dictionary:
    var k := "day_" + d
    if not Game.ach_prog.has(k):
        Game.ach_prog[k] = {"plays": 0, "ap_hd": 0, "ap_ex": 0}
    return Game.ach_prog[k]

static func _bump_day(d: String, key: String) -> void:
    var st: Dictionary = _day(d)
    st[key] = int(st.get(key, 0)) + 1
    Game.ach_prog["day_" + d] = st

static func _mark_day(d: String, key: String) -> void:
    var st: Dictionary = _day(d)
    st[key] = 1
    Game.ach_prog["day_" + d] = st

static func on_result(song: Dictionary, diff: String, rec: Dictionary) -> void:
    var dev := bool(rec.get("dev", false))
    var sid := str(song.get("id", ""))
    var total := int(rec.get("total", 0))
    var counts: Dictionary = rec.get("counts", {})
    var good := int(counts.get("good", 0))
    var miss := int(counts.get("miss", 0))
    var ap := bool(rec.get("ap", false))
    var fc := bool(rec.get("fc", false))
    var dl := str(diff).to_lower()
    if total > 0:
        unlock("first_beat")
        unlock("first_clear")
        unlock("cycle")
        var pk := "plays_%s" % sid
        Game.ach_prog[pk] = prog(pk) + 1
        if int(Game.ach_prog[pk]) >= 10:
            unlock("cycle")
    if fc:
        unlock("fc")
    if ap:
        unlock("ap")
        if float(rec.get("avg_abs_delta", 999.0)) <= 8.0 and total >= 60:
            unlock("ms8")
    if miss == 0 and total > 0:
        unlock("nomiss")
    if good == 0 and miss == 0 and total > 0:
        unlock("good0")
    if miss >= 5 and total > 0:
        unlock("echo")
    var ht := int(rec.get("holds_total", 0))
    if ht > 0 and int(rec.get("holds_ok", 0)) == ht:
        unlock("hold")
    if dl == "hd":
        unlock("hard_clear")
    if dl == "ex":
        unlock("ex_clear")
        if fc:
            unlock("ex_fc")
        if ap:
            unlock("ex_ap")
            if not dev:
                unlock("clean")
    # 任意曲目 IN 难度拿到 F：一次性的“陷阱”成就，unlock 自带去重
    if dl == "in" and str(rec.get("grade", "")).to_upper() == "F" and not dev:
        unlock("trap_in")
    if total <= 0:
        unlock("empty_chart")
    if bool(rec.get("is_pb", false)):
        var pbk := "pb_%s_%s" % [sid, dl]
        Game.ach_prog[pbk] = prog(pbk) + 1
        if int(Game.ach_prog[pbk]) >= 3:
            unlock("pb_three")
    if ap:
        var apk := "ap_%s_%s" % [sid, dl]
        Game.ach_prog[apk] = prog(apk) + 1
        if int(Game.ach_prog[apk]) >= 2:
            unlock("ap_twice")
    var d := _today()
    _bump_day(d, "plays")
    if ap:
        _bump_day(d, "ap")
        if dl == "hd":
            _mark_day(d, "ap_hd")
        if dl == "ex":
            _mark_day(d, "ap_ex")
        var st: Dictionary = _day(d)
        if int(st.get("ap_hd", 0)) == 1 and int(st.get("ap_ex", 0)) == 1:
            unlock("two_hands")
    if int(_day(d).get("plays", 0)) >= 10:
        unlock("day10")
    var dt := Time.get_datetime_dict_from_system()
    var hh := int(dt.get("hour", 12))
    var mm := int(dt.get("minute", 0))
    if hh >= 0 and hh < 4:
        unlock("midnight")
    if hh >= 8 and hh < 18 and ap:
        unlock("daylight")
    if hh == 23 and mm >= 59:
        unlock("last_train")
    if not bool(Game.settings.get("hit_sound", true)) and ap:
        unlock("muted_ap")
    if float(Game.settings.get("speed", 1.0)) >= 1.8 and total > 0:
        unlock("speed_run")
    # 0.5x 下落完成一曲并刷新该难度最高分：金色成就「子弹时间」
    if total > 0 and bool(rec.get("is_pb", false)) and float(rec.get("speed", Game.settings.get("speed", 1.0))) <= 0.5001:
        unlock("bullet_time")
    _check_coverage(song, sid, total)
    if not Game.days.has(d):
        Game.days.append(d)
        if Game.days.size() > 90:
            Game.days = Game.days.slice(Game.days.size() - 90)
    _check_days()
    Game.save_game()

static func _check_coverage(song: Dictionary, sid: String, total: int) -> void:
    var diffs: Array = ChartLoader.difficulty_list(song)
    var all_clear := diffs.size() > 0
    var all_ap := diffs.size() >= 2
    for df in diffs:
        var r2: Dictionary = Game.scores.get(sid + "_" + str(df), {})
        if r2.is_empty():
            all_clear = false
            all_ap = false
        elif not bool(r2.get("ap", false)):
            all_ap = false
    if all_clear:
        unlock("one_song_all")
    if all_ap:
        unlock("one_song_ap")
    if total > 0:
        var ch: Array = Game.songs_of_pack(Game.PACK_CHAPTER)
        var ch_ok := ch.size() > 0
        for s in ch:
            if not _song_has_clear(s):
                ch_ok = false
        if ch_ok:
            unlock("chapter_collector")
        var all_ok := Game.songs.size() > 0
        var all_ap_ok := true
        for s in Game.songs:
            if not _song_has_clear(s):
                all_ok = false
            if not _song_all_ap(s):
                all_ap_ok = false
        if all_ok:
            unlock("all_clear")
        if all_ap_ok:
            unlock("all_ap")

static func _song_has_clear(song: Dictionary) -> bool:
    var sid := str(song.get("id", ""))
    for df in ChartLoader.difficulty_list(song):
        if not Game.scores.get(sid + "_" + str(df), {}).is_empty():
            return true
    return false

static func _song_all_ap(song: Dictionary) -> bool:
    var sid := str(song.get("id", ""))
    var diffs: Array = ChartLoader.difficulty_list(song)
    if diffs.is_empty():
        return false
    for df in diffs:
        var r2: Dictionary = Game.scores.get(sid + "_" + str(df), {})
        if r2.is_empty() or not bool(r2.get("ap", false)):
            return false
    return true

static func _check_days() -> void:
    var t := int(Time.get_unix_time_from_system())
    var ok := true
    for i in 3:
        var ds := Time.get_date_string_from_unix_time(t - i * 86400)
        if not Game.days.has(ds):
            ok = false
    if ok:
        unlock("three_day")

static func check_loose() -> void:
    if bool(Game.settings.get("calibrated", false)) and absf(float(Game.settings.get("offset", 0.0))) <= 10.0:
        unlock("calib")
    if float(Game.settings.get("speed", 1.0)) >= 1.8:
        unlock("speed_run")
    var dt := Time.get_datetime_dict_from_system()
    var hh := int(dt.get("hour", 12))
    if hh == 23 and int(dt.get("minute", 0)) >= 59:
        unlock("last_train")