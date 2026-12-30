@tool
extends RefCounted

# One optional track per silhouette owner. Only the input dictionary is saved.
# All samples, limits and source references below live on the instance field.
const Param = preload("parameter.gd")
var id := ""
var samples := {}
var base := PackedVector2Array()
var source
var position := 0.0
var error := ""
var preview := false
var limit := {}
var clamped := false
var _branches := {-1: [], 1: []}
var _limits := {}

func _init(record, topology: String, offsets: PackedVector2Array):
	base = offsets
	if not record is Dictionary or record.get("topology_signature") != topology:
		error = "topology"
		return
	id = str(record.get("source", ""))
	if not record.get("samples") is Dictionary or not record.samples:
		error = "samples"
		return
	for x in record.samples:
		var delta = record.samples[x]
		if not x is int or x == 0 or not delta is PackedVector2Array or delta.size() != base.size():
			error = "samples"
			return
		for d in delta:
			if not d.is_finite():
				error = "samples"
				return
		_branches[signi(x)].append(x)
	_branches[1].sort()
	_branches[-1].sort()
	_branches[-1].reverse()
	samples = record.samples

func resolve(table: Dictionary) -> bool:
	if error in ["topology", "samples"]:return false
	var next = table.get(id)
	if not next is Param.Shared:next = null
	var x: float = next.key_position() if next else 0.0
	var changed: bool = next != source or x != position or (not next and not error)
	source = next
	position = x
	error = "" if next else "source"
	return changed

# Start from the neutral mesh in *owner space*, already skinned and sculpted.
# Cache the first unsafe interval per signed branch until the bone pose changes.
# Never jump across an inversion merely because a later sample looks valid.
func _bounds(mesh):
	_limits.clear()
	for direction in _branches:
		var points: PackedVector2Array = mesh.posed.duplicate()
		var previous := 0
		for x in _branches[direction]:
			var step: PackedVector2Array = samples[x].duplicate()
			if previous:
				for j in step.size():step[j] -= samples[previous][j]
			var hit: Dictionary = mesh.motion_limit(points, step, mesh.triangles, 0.00001)
			if hit.face >= 0:
				# Leave room for float32 rounding when computing the final vertices.
				var bound := lerpf(previous, x, maxf(0.0, hit.amount - 0.00001))
				_limits[direction] = {"start":previous, "end":x, "face":hit.face, "bound":bound}
				break
			for j in points.size():points[j] = mesh.posed[j] + samples[x][j]
			previous = x

func apply(mesh, recompute: bool):
	if recompute and not samples.is_empty():_bounds(mesh)
	limit = _limits.get(int(signf(position)), {}) if not error else {}
	if limit and absf(position) < absf(limit.start):limit = {}
	clamped = not limit.is_empty() and absf(position) > absf(limit.bound)
	var x: float = limit.bound if clamped else position
	var effective := base.duplicate()
	if x != 0.0:
		var change := Param.sample(samples, x, base.size())
		for i in base.size():
			effective[i] += change[i]
			mesh.posed[i] += change[i]
	mesh.pose_offsets = effective
	mesh.pose_active = false
	for v in effective:
		if not v.is_zero_approx():
			mesh.pose_active = true
			break
