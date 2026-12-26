@tool
extends Resource

@export_storage var svg_id: String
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
