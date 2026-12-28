class_name MotionSpace
extends Resource

## HMS 参考系：一个可被求值的坐标空间。
## id 是唯一标识；parent_id 留空表示根（stage）。
## 五类只是语义，不要求对应 Godot 节点。

enum SpaceType { STAGE, CHART, LANE, NOTE, FREE, SCREEN }

@export var id := ""
@export var parent_id := ""
@export var space_type := SpaceType.LANE
@export var base_transform: MotionTransform
@export var motion_tracks: Array[MotionTrack] = []
@export var enabled := true


func _init() -> void:
	if base_transform == null:
		base_transform = MotionTransform.new()


func active_tracks() -> Array[MotionTrack]:
	var out: Array[MotionTrack] = []
	for t in motion_tracks:
		if t != null and t.enabled:
			out.append(t)
	return out


func to_dict(include_tracks := true) -> Dictionary:
	var d := {
		"id": id,
		"parent": parent_id,
		"type": type_name(space_type),
		"transform": (base_transform if base_transform != null else MotionTransform.new()).to_dict(),
	}
	if include_tracks:
		var tracks: Array = []
		for t in motion_tracks:
			if t != null:
				tracks.append(t.to_dict())
		if not tracks.is_empty():
			d["tracks"] = tracks
	return d


static func type_name(t: int) -> String:
	match t:
		SpaceType.STAGE:
			return "stage"
		SpaceType.CHART:
			return "chart"
		SpaceType.NOTE:
			return "note"
		SpaceType.FREE:
			return "free"
		SpaceType.SCREEN:
			return "screen"
		_:
			return "lane"


static func type_from_name(name: String) -> int:
	match name.to_lower():
		"stage":
			return SpaceType.STAGE
		"chart":
			return SpaceType.CHART
		"note":
			return SpaceType.NOTE
		"free":
			return SpaceType.FREE
		"screen":
			return SpaceType.SCREEN
		_:
			return SpaceType.LANE


static func from_dict(raw) -> MotionSpace:
	var out := MotionSpace.new()
	if not (raw is Dictionary):
		return out
	out.id = str(raw.get("id", ""))
	out.parent_id = str(raw.get("parent", raw.get("parent_id", "")))
	out.space_type = type_from_name(str(raw.get("type", raw.get("space_type", "lane"))))
	out.base_transform = MotionTransform.from_dict(raw.get("transform", raw.get("base_transform", {})))
	out.enabled = bool(raw.get("enabled", true))
	var raw_tracks = raw.get("tracks", raw.get("motion_tracks", []))
	if raw_tracks is Array:
		for item in raw_tracks:
			out.motion_tracks.append(MotionTrack.from_dict(item))
	return out
