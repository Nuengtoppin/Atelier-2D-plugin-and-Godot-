@tool
extends RefCounted

## Draft for one width, opacity, corner or taper handle. The original shape
## stays in Art.document until LineStyle accepts the release.
const Art = preload("../runtime/art.gd")
const Shape = preload("../runtime/shape.gd")
const Profile = preload("../runtime/ink_profile.gd")
const Handles = preload("line_handles.gd")

var art: Art
var original: Shape
var edited: Shape
var part: String
var press: Vector2
var handle: Dictionary
var guide: Dictionary
var lengths: PackedFloat64Array
var initial: Dictionary
var pin: Dictionary
var side: String
var id: String
var changed := false
var fresh := false
var single_side := false
var width_axis: Vector2

func _init(owner: Art, source: Shape, draft: Shape, kind: String, at: Vector2, grip: Dictionary, geometry: Dictionary):
	art = owner
	original = source
	edited = draft
	part = kind
	press = at
	handle = grip
	guide = geometry

func start_pin(marker: Dictionary, inserted: bool, event: InputEventMouseButton, min_reach := 0.0):
	# A thin stroke still has a visible grip. Use that reach for 100% travel.
	width_axis = handle.axis
	if width_axis.length() < min_reach:
		width_axis = width_axis.normalized() * min_reach
	# Keep the gesture stable if a modifier is released before the mouse.
	single_side = event.alt_pressed
	if event.shift_pressed:
		part = "a"
	pin = marker
	initial = marker.duplicate()
	fresh = inserted
	changed = inserted
	if part == "center":
		lengths = Profile.lengths(edited)

func start_end(endpoint: String):
	side = endpoint
	initial = edited.line_style.get(side, {}).duplicate(true)
	lengths = Profile.lengths(edited)

func start_corner(anchor: String):
	id = anchor
	initial = edited.line_style.get("corners", {}).get(id, {}).duplicate(true)

func move(event: InputEventMouse, scale: float, collides: Callable) -> bool:
	var delta := event.position - press
	if delta.length() < 0.5 and part in ["taper_length", "tip_width"]:
		if not changed:
			return false
		edited.line_style[side] = initial.duplicate(true)
		changed = false
		return true
	match part:
		"corner_radius":
			_move_corner(delta)
		"taper_length", "tip_width":
			return _move_end(event.position, delta)
		_:
			return _move_pin(event, delta, scale, collides)
	return true

func _move_corner(delta: Vector2):
	var corner := initial.duplicate(true)
	var amount := delta.dot(handle.dir) / maxf(0.0001, handle.unit)
	var radius := clampf(float(initial.get("radius", 0.0)) + amount, 0.0, 100000.0)
	if radius > 0.0:
		corner.radius = radius
	else:
		corner.erase("radius")
	if not edited.line_style.has("corners"):
		edited.line_style.corners = {}
	if corner:
		edited.line_style.corners[id] = corner
	else:
		edited.line_style.corners.erase(id)
	changed = corner != initial

func _move_end(at: Vector2, delta: Vector2) -> bool:
	var end := initial.duplicate(true)
	if part == "taper_length":
		var hit := Handles.pick(guide, at)
		if hit.is_empty():
			return false
		var distance := Profile.arc(lengths, hit.t)
		end.length = clampf(distance if side == "start" else lengths[-1] - distance, 0.01, lengths[-1])
	else:
		var axis: Vector2 = handle.axis
		var default_tip := 0.0 if initial.get("cap", "butt") == "taper" else 1.0
		var amount := delta.dot(axis) / maxf(0.0001, axis.length_squared())
		end.tip = clampf(float(initial.get("tip", default_tip)) + amount, 0.0, 64.0)
	edited.line_style[side] = end
	changed = end != initial
	return true

func _move_pin(event: InputEventMouse, delta: Vector2, scale: float, collides: Callable) -> bool:
	if delta.length() < 0.5:
		if pin == initial:
			return false
		pin.assign(initial)
	elif part == "a":
		pin.alpha = clampf(initial.alpha - delta.y / (100 * scale), 0.0, 1.0)
	elif part == "center":
		var hit := Handles.pick(guide, event.position)
		if hit.is_empty() or collides.call(edited, hit.t):
			return false
		Profile.place(edited, pin, hit.t)
	else:
		var amount := delta.dot(width_axis) / maxf(0.0001, width_axis.length_squared())
		var left := part == "l" or (part == "size" and amount >= 0.0)
		# Apply the same delta to both sides, preserving a previous Alt edit.
		var change := amount if left else -amount
		pin.left = clampf(initial.left + change, 0.0, 64.0) if left or not single_side else initial.left
		pin.right = clampf(initial.right + change, 0.0, 64.0) if not left or not single_side else initial.right
	# A clamped move can leave the old value intact. Keep an actual insertion.
	changed = fresh or pin != initial
	return true
