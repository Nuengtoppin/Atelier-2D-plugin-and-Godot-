@tool
extends Resource

# An absent version is the classic scalar/node-width representation (v0).
# Reading never writes or upgrades the original file.
const INK_VERSION=1

@export_storage var svg_id: String
# The human name may change without rekeying seams, profiles or animation.
@export_storage var contour_name: String = ""
@export_storage var ink_visible: bool = true
@export_storage var line_style: Dictionary = {}
@export_storage var point_ids:=PackedStringArray()

func new_point_id()->String:
	var token=Resource.generate_scene_unique_id()
	while token=="" or point_ids.has(token):token=Resource.generate_scene_unique_id()
	return token

func ensure_ids():
	if not curve:return
	while point_ids.size()<curve.point_count:point_ids.append(new_point_id())
@export_storage var png: PackedByteArray
@export_storage var layers: PackedStringArray
@export_storage var curve: Curve2D
@export_storage var closed: bool
@export_storage var fill: Color
@export_storage var stroke: Color
@export_storage var width: float
@export_storage var matrix := Transform2D.IDENTITY

# Per-segment deformation smoothing keyed by material anchor ID.
@export_storage var curve_smoothing:Dictionary={}

@export_storage var width_profile:Dictionary={}

const SvgPaint=preload("svg_paint.gd")
@export_storage var fill_gradient:SvgPaint
@export_storage var stroke_gradient:SvgPaint
# Transient material-arc cache. Non-exported and never referenced by another
# Shape/actor. Four raw control values per segment are stored exactly; a local
# vertex/handle edit can invalidate only the adjacent segments. The prefix is
# reconstructed in the original order to preserve exact accumulated lengths.
# Do not store a Curve2D or a material resource in this cache.
var _ink_arc_controls:=PackedVector2Array()
var _ink_arc_segments:=PackedFloat64Array()
var _ink_arc_prefix:=PackedFloat64Array()

# Exact, bounded, transient display subdivision cache. The renderer uses
# the whole screen basis, not just its metric, to preserve decisions around
# the floating-point flatness threshold. Translation is irrelevant to
# RenderCurve.segment. Points are before Param.displace; no pose, color,
# masks or other actor state are retained.
const _RenderCurve=preload("render_curve.gd")
const _RENDER_CACHE_BUDGET=32768
# Store one previous screen basis alongside the active one. They share the
# same point budget. Returning from a wheel step can reuse unaffected segments.
class SubdivisionView:
	var x: Vector2
	var y: Vector2
	var controls: Array
	var points: int

var _render_controls := []
var _render_basis_x := Vector2.ZERO
var _render_basis_y := Vector2.ZERO
var _render_current_points := 0
var _render_previous: SubdivisionView
var _render_cache_points: int:
	get: return _render_current_points + (_render_previous.points if _render_previous else 0)

func _switch_view(basis: Transform2D, count: int):
	var previous := _render_previous
	_render_previous = null
	if _render_controls.size() == count:
		_render_previous = SubdivisionView.new()
		_render_previous.x = _render_basis_x
		_render_previous.y = _render_basis_y
		_render_previous.controls = _render_controls
		_render_previous.points = _render_current_points

	_render_basis_x = basis.x
	_render_basis_y = basis.y
	if previous and previous.controls.size() == count and previous.x == basis.x and previous.y == basis.y:
		_render_controls = previous.controls
		_render_current_points = previous.points
	else:
		_render_controls = []
		_render_controls.resize(count)
		_render_current_points = 0

func _render_marks(points:PackedVector2Array)->PackedFloat64Array:
	var lengths:=PackedFloat64Array([0.0])
	for i in range(1,points.size()):lengths.append(lengths[-1]+points[i-1].distance_to(points[i]))
	var denom=maxf(float(lengths[-1]),0.000001)
	for i in lengths.size():lengths[i]=float(lengths[i])/denom
	return lengths

func render_segment(index:int,count:int,a:Vector2,b:Vector2,c:Vector2,d:Vector2,xf:Transform2D,need_marks:bool)->Dictionary:
	# Oversized inputs always retain the original subdivision tolerance.
	if count > 1024:
		_render_controls = []
		_render_current_points = 0
		_render_previous = null
		var uncached := _RenderCurve.segment(a, b, c, d, xf)
		return {"points": uncached, "marks": _render_marks(uncached) if need_marks else PackedFloat64Array()}
	if _render_controls.size() != count or _render_basis_x != xf.x or _render_basis_y != xf.y:
		_switch_view(xf, count)
	var entry = _render_controls[index]
	if entry != null and entry.a == a and entry.b == b and entry.c == c and entry.d == d:
		if need_marks and entry.marks.is_empty():
			entry.marks = _render_marks(entry.points)
		return {"points": entry.points.duplicate(), "marks": entry.marks.duplicate() if need_marks else PackedFloat64Array()}
	if entry != null:
		_render_current_points -= entry.points.size()
		_render_controls[index] = null
	var points := _RenderCurve.segment(a, b, c, d, xf)
	var marks := _render_marks(points) if need_marks else PackedFloat64Array()
	if points.size() <= 256 and _render_current_points + points.size() <= _RENDER_CACHE_BUDGET:
		if _render_cache_points + points.size() > _RENDER_CACHE_BUDGET:
			_render_previous = null
		_render_controls[index] = {
			"a": a, "b": b, "c": c, "d": d,
			"points": points.duplicate(), "marks": marks.duplicate()
		}
		_render_current_points += points.size()
	return {"points": points, "marks": marks}

# Import-time curves become ordinary node-editable Shapes on registration.
@export_storage var compound_owner:=""
@export_storage var compound_curves:Array[Curve2D]=[]
@export_storage var compound_closed:PackedByteArray
@export_storage var even_odd:=false
