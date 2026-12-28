class_name MotionEvaluator
extends RefCounted

## HMS 求值器：唯一负责把「参考系 + 歌曲绝对时间」算成 Transform2D。
## 不使用 _process 累加状态，所以暂停、拖动进度、重开、直接跳尾都能重算。

var spaces: Dictionary = {}
## 音符级独立运动轨道：不挂在参考系上，只在音符局部叠加。
var tracks: Dictionary = {}
var _cache: Dictionary = {}
var _resolving: Dictionary = {}
var warnings: Array[String] = []


func add_space(space: MotionSpace) -> void:
	if space == null or space.id.strip_edges() == "":
		return
	spaces[space.id] = space
	invalidate()


func add_track(track: MotionTrack) -> void:
	if track == null or track.id.strip_edges() == "":
		return
	tracks[track.id] = track
	invalidate()


func remove_space(id: String) -> void:
	spaces.erase(id)
	invalidate()


func has_space(id: String) -> bool:
	return spaces.has(id)


func invalidate() -> void:
	_cache.clear()


func ensure_default_spaces() -> void:
	if not spaces.has("stage"):
		var stage := MotionSpace.new()
		stage.id = "stage"
		stage.space_type = MotionSpace.SpaceType.STAGE
		add_space(stage)
	if not spaces.has("chart"):
		var chart := MotionSpace.new()
		chart.id = "chart"
		chart.parent_id = "stage"
		chart.space_type = MotionSpace.SpaceType.CHART
		add_space(chart)
	for lane in 4:
		var id := "lane_%d" % lane
		if spaces.has(id):
			continue
		var space := MotionSpace.new()
		space.id = id
		space.parent_id = "chart"
		space.space_type = MotionSpace.SpaceType.LANE
		add_space(space)


func evaluate_local_transform(space_id: String, song_time: float) -> Transform2D:
	var space: MotionSpace = spaces.get(space_id)
	if space == null or not space.enabled:
		return Transform2D.IDENTITY
	var base := space.base_transform if space.base_transform != null else MotionTransform.new()
	var current := base
	for track in space.active_tracks():
		current = track.sample(maxf(song_time, 0.0), current)
	return current.to_transform()


func evaluate_world_transform(space_id: String, song_time: float) -> Transform2D:
	var key := "%s@%.4f" % [space_id, maxf(song_time, 0.0)]
	if _cache.has(key):
		return _cache[key]
	if _resolving.has(space_id):
		_warn_once("HMS 循环引用: " + space_id)
		return Transform2D.IDENTITY
	var space: MotionSpace = spaces.get(space_id)
	if space == null:
		_warn_once("HMS 参考系不存在: " + space_id)
		return Transform2D.IDENTITY
	_resolving[space_id] = true
	var local := evaluate_local_transform(space_id, song_time)
	var world := local
	if not space.parent_id.strip_edges().is_empty() and space.parent_id != space_id:
		world = evaluate_world_transform(space.parent_id, song_time) * local
	_resolving.erase(space_id)
	_cache[key] = world
	return world


func evaluate_point(space_id: String, song_time: float, point: Vector2) -> Vector2:
	return evaluate_world_transform(space_id, song_time) * point


func evaluate_note_transform(note: Dictionary, song_time: float, fallback_lane := 0) -> Transform2D:
	var space_id := note_space_id(note, fallback_lane)
	var world := evaluate_world_transform(space_id, song_time)
	var motion = note.get("motion", {})
	if motion is Dictionary:
		var track_id := str(motion.get("track", "")).strip_edges()
		if track_id != "" and tracks.has(track_id):
			var track: MotionTrack = tracks[track_id]
			var local := track.sample(maxf(song_time, 0.0), MotionTransform.new())
			world = world * local.to_transform()
	return world


func note_space_id(note: Dictionary, fallback_lane := 0) -> String:
	var motion = note.get("motion", {})
	if motion is Dictionary:
		var sid := str(motion.get("space", "")).strip_edges()
		if sid != "" and spaces.has(sid):
			return sid
	return "lane_%d" % clampi(int(note.get("lane", fallback_lane)), 0, 3)


func _warn_once(text: String) -> void:
	if warnings.has(text):
		return
	warnings.append(text)
	push_warning(text)
