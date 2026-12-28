@tool
extends RefCounted
## Exact tessellated strokes and their material inputs for one Art.
## The renderer applies the live gradient and seam trim after lookup.

const Stroke = preload("variable_stroke.gd")
const Shape = preload("shape.gd")
const PREVIOUS_POINT_LIMIT = 16384

class Entry:
	var path: PackedVector2Array
	var marks: Variant
	var lengths: PackedFloat64Array
	var ids: PackedStringArray
	var width: float
	var color: Color
	var closed: bool
	var profile: Dictionary
	var style: Dictionary
	var result: Dictionary

	func _init(shape: Shape, points: PackedVector2Array, samples, arc: PackedFloat64Array, mesh: Dictionary):
		path = points.duplicate()
		marks = samples.duplicate()
		lengths = arc
		ids = shape.point_ids.duplicate()
		width = shape.width
		color = shape.stroke
		closed = shape.closed
		profile = shape.width_profile.duplicate(true)
		style = shape.line_style.duplicate(true)
		result = mesh

	func matches(shape: Shape, points: PackedVector2Array, samples, arc: PackedFloat64Array) -> bool:
		return path == points and marks == samples and lengths == arc and ids == shape.point_ids \
			and width == shape.width and color == shape.stroke and closed == shape.closed \
			and profile == shape.width_profile and style == shape.line_style

	func weight() -> int:
		return path.size() + result.ink.points.size()

var slots: Dictionary[int, Entry] = {}
var previous: Dictionary[int, Entry] = {}
var previous_points := 0

func clear():
	slots.clear()
	previous.clear()
	previous_points = 0

# Retain a second subdivision only for editor view changes. Budget it for
# the whole Art and skip the additional entry for equal-size motion samples.
func _remember(slot: int, entry: Entry):
	if previous.has(slot):
		previous_points -= previous[slot].weight()
		previous.erase(slot)
	if entry and previous_points + entry.weight() <= PREVIOUS_POINT_LIMIT:
		previous[slot] = entry
		previous_points += entry.weight()

func evaluate(shape: Shape, path: PackedVector2Array, marks, slot: int, remember_view: bool) -> Dictionary:
	var lengths := Stroke.Profile.lengths(shape)
	var old: Entry = slots.get(slot)
	if old and old.matches(shape, path, marks, lengths):
		return old.result
	if remember_view:
		var other: Entry = previous.get(slot)
		if other and other.matches(shape, path, marks, lengths):
			slots[slot] = other
			_remember(slot, old)
			return other.result

	var result: Dictionary = Stroke.representation(shape, path, marks)
	if result.kind != "mesh":
		slots.erase(slot)
		_remember(slot, null)
		return result
	var ink: Dictionary = result.ink
	# Connectivity alone defines an unfolded boundary. Folds have their
	# own directed rings from the union operation.
	if not ink.has("outlines"):
		if old and not old.result.ink.get("folded", false) and ink.indices == old.result.ink.indices:
			ink.outlines = old.result.ink.outlines
		else:
			ink.outlines = Stroke.editor_ink(ink).outlines
	if remember_view and old and old.path.size() != path.size():
		_remember(slot, old)
	slots[slot] = Entry.new(shape, path, marks, lengths, result)
	return result
