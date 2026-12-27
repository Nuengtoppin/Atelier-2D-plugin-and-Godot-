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
# Import-time curves become ordinary node-editable Shapes on registration.
@export_storage var compound_owner:=""
@export_storage var compound_curves:Array[Curve2D]=[]
@export_storage var compound_closed:PackedByteArray
@export_storage var even_odd:=false
