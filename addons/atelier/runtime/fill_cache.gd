@tool
extends RefCounted
## One exact set of rings per contour in an editor drawing. No material or source
## Resource survives here. Animated runtime fills normally change every frame.

const POINT_LIMIT = 8192
const SLOT_LIMIT = 128

class Entry:
	var points: PackedVector2Array
	var subpaths: Array = []
	var point_count: int
	var indices: PackedInt32Array
	var crossing_checked := false
	var crossed := false
	var mesh: Dictionary
	var even_odd := false
	var view: Transform2D
	var tint: Color
	var ring: Dictionary

	func _init(polygon: PackedVector2Array, more: Array, count: int):
		points = polygon.duplicate()
		point_count = count
		for path in more:
			subpaths.append(path.duplicate())
		if subpaths.is_empty():
			indices = Geometry2D.triangulate_polygon(points)

var _entries: Dictionary[int, Entry] = {}
var _point_count := 0

func lookup(slot: int, polygon: PackedVector2Array, more: Array = []) -> Entry:
	var entry: Entry = _entries.get(slot)
	if entry:
		if entry.points == polygon and entry.subpaths == more:
			return entry
		_point_count -= entry.point_count
		_entries.erase(slot)
	var count := polygon.size()
	for path in more:
		count += path.size()
	if polygon.size() < 3 or _point_count + count > POINT_LIMIT or _entries.size() >= SLOT_LIMIT:
		return null
	entry = Entry.new(polygon, more, count)
	_entries[slot] = entry
	_point_count += count
	return entry
