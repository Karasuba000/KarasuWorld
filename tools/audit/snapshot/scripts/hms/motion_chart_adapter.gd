class_name MotionChartAdapter
extends RefCounted

## 兼容旧谱面：没有 motion 字段时，自动补出 stage → chart → lane_0..3。
## 新谱面只在 motion.spaces / motion.tracks 里写覆盖项，不需要迁移旧文件。

const DESIGN_SIZE := Vector2(1920.0, 1080.0)


static func build(chart: Dictionary) -> MotionEvaluator:
	var evaluator := MotionEvaluator.new()
	var raw_spaces: Array = []
	var raw_tracks: Array = []
	for space in default_spaces():
		evaluator.add_space(space)

	var payload = chart.get("motion", {})
	if payload is Dictionary:
		raw_spaces = payload.get("spaces", [])
		raw_tracks = payload.get("tracks", [])
	# 兼容未来可能把两个数组提到谱面顶层的写法。
	if raw_spaces.is_empty() and chart.get("motion_spaces", []) is Array:
		raw_spaces = chart.get("motion_spaces", [])
	if raw_tracks.is_empty() and chart.get("motion_tracks", []) is Array:
		raw_tracks = chart.get("motion_tracks", [])

	for raw in raw_spaces:
		if not (raw is Dictionary):
			continue
		var space := MotionSpace.from_dict(raw)
		if space.id.strip_edges() == "":
			continue
		if space.parent_id.strip_edges() == "" and space.space_type != MotionSpace.SpaceType.STAGE:
			space.parent_id = "chart" if space.space_type != MotionSpace.SpaceType.CHART else "stage"
		evaluator.add_space(space)

	for raw in raw_tracks:
		if not (raw is Dictionary):
			continue
		var track := MotionTrack.from_dict(raw)
		var target := track.target_id.strip_edges()
		if track.id.strip_edges() != "":
			evaluator.add_track(track)
		if target == "":
			# 没有 target 的轨道按「音符局部轨道」处理，由 note.motion.track 引用。
			continue
		var space: MotionSpace = evaluator.spaces.get(target)
		if space == null:
			push_warning("HMS 轨道指向不存在的参考系: " + target)
			continue
		space.motion_tracks.append(track)

	evaluator.ensure_default_spaces()
	evaluator.invalidate()
	return evaluator


static func default_spaces() -> Array[MotionSpace]:
	var out: Array[MotionSpace] = []
	var stage := MotionSpace.new()
	stage.id = "stage"
	stage.space_type = MotionSpace.SpaceType.STAGE
	out.append(stage)

	var chart := MotionSpace.new()
	chart.id = "chart"
	chart.parent_id = "stage"
	chart.space_type = MotionSpace.SpaceType.CHART
	out.append(chart)

	for lane in 4:
		var lane_space := MotionSpace.new()
		lane_space.id = "lane_%d" % lane
		lane_space.parent_id = "chart"
		lane_space.space_type = MotionSpace.SpaceType.LANE
		out.append(lane_space)
	return out


static func note_space_id(note: Dictionary, fallback_lane := 0) -> String:
	var motion = note.get("motion", {})
	if motion is Dictionary:
		var sid := str(motion.get("space", "")).strip_edges()
		if sid != "":
			return sid
	return "lane_%d" % clampi(int(note.get("lane", fallback_lane)), 0, 3)


static func note_transform(note: Dictionary, song_time: float, evaluator: MotionEvaluator) -> Transform2D:
	if evaluator == null:
		return Transform2D.IDENTITY
	return evaluator.evaluate_note_transform(note, song_time)


static func to_design_point(transform: Transform2D, base_point: Vector2) -> Vector2:
	return transform * base_point


## 把设计画布（1920×1080）中的位移映射到实际视口。
static func map_design_delta(delta: Vector2, viewport_size: Vector2) -> Vector2:
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return delta
	return Vector2(
		delta.x * viewport_size.x / DESIGN_SIZE.x,
		delta.y * viewport_size.y / DESIGN_SIZE.y
	)


static func map_design_transform(transform: Transform2D, viewport_size: Vector2) -> Transform2D:
	var scale_factor := Vector2(viewport_size.x / DESIGN_SIZE.x, viewport_size.y / DESIGN_SIZE.y)
	var mapped := transform
	mapped.origin *= scale_factor
	return mapped


static func motion_payload(chart: Dictionary) -> Dictionary:
	var payload = chart.get("motion", {})
	if payload is Dictionary:
		return payload
	return {}
