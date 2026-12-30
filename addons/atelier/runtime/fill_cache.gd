@tool
extends RefCounted
## One exact polygon per contour in an editor drawing. No material or source
## Resource survives here. Animated runtime fills normally change every frame.

const POINT_LIMIT = 8192
const SLOT_LIMIT = 128

class Entry:
	var points: PackedVector2Array
	var indices: PackedInt32Array
	var crossing_checked := false
	var crossed := false
	var mesh: Dictionary
	var even_odd := false
	var view: Transform2D
	var tint: Color
	var ring: Dictionary

	func _init(polygon: PackedVector2Array):
		points = polygon.duplicate()
		indices = Geometry2D.triangulate_polygon(points)

var _entries: Dictionary[int, Entry] = {}
var _point_count := 0

func lookup(slot: int, polygon: PackedVector2Array) -> Entry:
	var entry: Entry = _entries.get(slot)
	if entry:
		if entry.points == polygon:
			return entry
		_point_count -= entry.points.size()
		_entries.erase(slot)
	if polygon.size() < 3 or _point_count + polygon.size() > POINT_LIMIT or _entries.size() >= SLOT_LIMIT:
		return null
	entry = Entry.new(polygon)
	_entries[slot] = entry
	_point_count += polygon.size()
	return entry
