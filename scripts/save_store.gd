class_name SaveStore
extends RefCounted

## 存档版式与 .karasave 导出格式的纯逻辑层。
## 这里不碰 Game 的运行时字段，只负责：版本、迁移、原子写入、校验、打包/解包。
## 这样迁移和校验可以单独跑 headless 测试，不用加载整个游戏。

const SAVE_VERSION := 2
const EXPORT_FORMAT := "karasuworld-save"
const EXPORT_VERSION := 1
const EXPORT_EXTENSION := ".karasave"
const MAX_AVATAR_BYTES := 4 * 1024 * 1024

## 读取 JSON；文件不存在、打不开、解析失败都返回 null。
static func read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data

## 原子写 JSON：先写 .tmp，校验读回内容，再替换目标。
## backup_existing=true 时，只有旧文件能被解析成 Dictionary 才轮换成 .bak，
## 避免把已经损坏的存档覆盖到唯一的好备份上。
static func write_json_atomic(path: String, data: Dictionary, backup_existing := false) -> bool:
	var text := JSON.stringify(data, "\t")
	if backup_existing and FileAccess.file_exists(path):
		var old = read_json(path)
		if old is Dictionary:
			# 注意：DirAccess.copy_absolute 在目标已存在时可能不覆盖，备份必须走原子替换。
			copy_file(path, path + ".bak")
	return write_text_atomic(path, text)

static func write_text_atomic(path: String, text: String) -> bool:
	var abs := ProjectSettings.globalize_path(path)
	var dir := abs.get_base_dir()
	var mk := DirAccess.make_dir_recursive_absolute(dir)
	if mk != OK and not DirAccess.dir_exists_absolute(dir):
		push_warning("无法创建目录: " + dir)
		return false

	var tmp := abs + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("无法写入临时文件: " + tmp)
		return false
	f.store_string(text)
	f.flush()
	f.close()

	# 读回校验，避免磁盘满 / 编码问题导致写出半截文件。
	var rf := FileAccess.open(tmp, FileAccess.READ)
	if rf == null:
		DirAccess.remove_absolute(tmp)
		return false
	var back := rf.get_as_text()
	rf.close()
	if back != text:
		DirAccess.remove_absolute(tmp)
		push_warning("临时文件校验失败: " + tmp)
		return false

	var err := DirAccess.rename_absolute(tmp, abs)
	if err != OK:
		# Windows 上 rename 覆盖已存在文件可能失败；备份已经由调用方保留。
		if FileAccess.file_exists(abs):
			DirAccess.remove_absolute(abs)
		err = DirAccess.rename_absolute(tmp, abs)
	if err != OK:
		push_warning("无法替换存档文件: %s (%s)" % [abs, error_string(err)])
		return false
	return true

static func copy_file(from_path: String, to_path: String) -> bool:
	if not FileAccess.file_exists(from_path):
		return false
	var text := FileAccess.get_file_as_string(from_path)
	return write_text_atomic(to_path, text)

## 从 v1（无版本号的 0.9.0 及更早存档）逐级迁移到当前版式。
## 以后新增字段时，在这里加 v2→v3，不要直接改 load_save 的字段读取。
static func migrate(data: Dictionary, from_version: int) -> Dictionary:
	var out := data.duplicate(true)
	var v := maxi(1, from_version)
	while v < SAVE_VERSION:
		match v:
			1:
				out = _migrate_v1_to_v2(out)
			_:
				break
		v += 1
	out["save_version"] = SAVE_VERSION
	return out

static func _migrate_v1_to_v2(data: Dictionary) -> Dictionary:
	# v1 只是没有 save_version；字段布局与 v2 兼容，补版本号即可。
	return data

## 生成 .karasave 信封。账号头像单独走 base64，避免把本机路径带到另一台设备。
static func build_export(save_data: Dictionary, account_data: Dictionary, avatar_bytes: PackedByteArray) -> Dictionary:
	var acc := account_data.duplicate(true)
	acc["avatar"] = ""
	var avatar_b64 := ""
	if avatar_bytes.size() > 0 and avatar_bytes.size() <= MAX_AVATAR_BYTES:
		avatar_b64 = Marshalls.raw_to_base64(avatar_bytes)
	# JSON 往返一次，把 int 统一成 float；否则写入前算的校验和与读回后算的对不上。
	var save_norm = JSON.parse_string(JSON.stringify(save_data))
	if not (save_norm is Dictionary):
		save_norm = save_data.duplicate(true)
	var acc_norm = JSON.parse_string(JSON.stringify(acc))
	if not (acc_norm is Dictionary):
		acc_norm = acc.duplicate(true)
	var env := {
		"format": EXPORT_FORMAT,
		"format_version": EXPORT_VERSION,
		"app_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"exported_at": int(Time.get_unix_time_from_system()),
		"save": save_norm,
		"account": acc_norm,
		"avatar_png_base64": avatar_b64,
	}
	env["checksum"] = save_checksum(save_norm, acc_norm)
	return env

## 校验 .karasave；校验通过才返回可落盘的 save/account/avatar。
static func validate_export(parsed: Variant) -> Dictionary:
	if not (parsed is Dictionary):
		return {"ok": false, "error": "不是有效的 .karasave 文件。"}
	var env: Dictionary = parsed
	if str(env.get("format", "")) != EXPORT_FORMAT:
		return {"ok": false, "error": "文件格式不是乌羽世界存档。"}
	var fv := int(env.get("format_version", 0))
	if fv <= 0 or fv > EXPORT_VERSION:
		return {"ok": false, "error": "存档容器版本不受支持（v%d）。" % fv}
	var save_raw = env.get("save", null)
	if not (save_raw is Dictionary):
		return {"ok": false, "error": "存档内容缺失。"}
	var account_raw = env.get("account", null)
	if not (account_raw is Dictionary):
		return {"ok": false, "error": "账号内容缺失。"}
	var acc: Dictionary = (account_raw as Dictionary).duplicate(true)
	acc["avatar"] = ""
	var checksum := str(env.get("checksum", "")).to_upper()
	if checksum == "" or checksum != save_checksum(save_raw, acc):
		return {"ok": false, "error": "校验和不匹配，文件可能已损坏或被改动。"}
	var save_data: Dictionary = (save_raw as Dictionary).duplicate(true)
	var sv := int(save_data.get("save_version", 1))
	if sv > SAVE_VERSION:
		return {"ok": false, "error": "存档来自更新的游戏版本（v%d），请先更新游戏。" % sv}
	if sv < SAVE_VERSION:
		save_data = migrate(save_data, sv)
	var avatar := PackedByteArray()
	var b64 := str(env.get("avatar_png_base64", ""))
	if b64 != "":
		avatar = Marshalls.base64_to_raw(b64)
		if avatar.size() > MAX_AVATAR_BYTES:
			return {"ok": false, "error": "头像数据过大。"}
	return {
		"ok": true,
		"error": "",
		"save": save_data,
		"account": acc,
		"avatar": avatar,
		"save_version": sv,
	}

static func save_checksum(save_data: Dictionary, account_data: Dictionary) -> String:
	return sha256(canonical_json({"save": save_data, "account": account_data}))

## 排序键后的 JSON，保证同一份数据在不同机器 / 不同写入顺序下校验和一致。
static func canonical_json(value: Variant) -> String:
	if value is Dictionary:
		var d: Dictionary = value
		var keys := d.keys()
		keys.sort_custom(func(a, b): return str(a) < str(b))
		var parts: Array[String] = []
		for k in keys:
			parts.append(JSON.stringify(str(k)) + ":" + canonical_json(d[k]))
		return "{" + ",".join(parts) + "}"
	if value is Array:
		var a: Array = value
		var parts: Array[String] = []
		for item in a:
			parts.append(canonical_json(item))
		return "[" + ",".join(parts) + "]"
	if value == null:
		return "null"
	return JSON.stringify(value)

static func sha256(text: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(text.to_utf8_buffer())
	return ctx.finish().hex_encode().to_upper()
