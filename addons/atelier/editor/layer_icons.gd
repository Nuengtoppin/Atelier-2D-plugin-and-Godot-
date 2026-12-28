@tool
extends RefCounted
const L10n=preload("localization.gd")

# White vector masks pick up the current Tree foreground or selection tint.
# One texture per type, never one texture per layer or per redraw.
const GLYPHS={
	"line":'<path d="M2 13C5 0 11 16 14 3"/><circle cx="2" cy="13" r="1"/><circle cx="14" cy="3" r="1"/>',
	"outline":'<path d="M8 1.5L14.5 8 8 14.5 1.5 8Z"/>',
	"fill":'<path fill="white" d="M8 1.5L14.5 8 8 14.5 1.5 8Z"/>',
	"both":'<path d="M8 1.2L14.8 8 8 14.8 1.2 8Z"/><path stroke="none" fill="white" d="M8 4.6L11.4 8 8 11.4 4.6 8Z"/>',
	"mixed":'<path d="M4 12H2V2H12V4"/><circle fill="white" cx="10" cy="10" r="4"/>',
	"bitmap":'<rect x="1.5" y="2.5" width="13" height="11" rx="1"/><path d="M2 12L6 8 9 11 11 9 14 12"/><circle cx="10" cy="6" r=".8"/>',
	"empty":'<path d="M3 8H13"/>'
}
var cache={}

# Classify the authored paint, independent of temporary visibility, pose and
# selection. A gradient multiplies the base color; it cannot make a channel
# visible when that channel is switched off (base alpha equals zero).
func _has_paint(color:Color,gradient)->bool:
	if color.a<=0:return false
	if not gradient or not gradient.stops:return true
	for stop in gradient.stops.colors:
		if stop.a>0:return true
	return false

# SVG fill implicitly closes an open path. Two cubic anchors may enclose
# an area with that closure; two ordinary straight anchors cannot. This is
# a style classification, not a geometric tessellation/validity test.
func _can_fill(curve:Curve2D)->bool:
	if not curve or curve.point_count<2:return false
	if curve.point_count>=3:return true
	var chord=curve.get_point_position(1)-curve.get_point_position(0)
	var outgoing=curve.get_point_out(0)
	var incoming=curve.get_point_in(1)
	return not is_zero_approx(chord.cross(outgoing)) or not is_zero_approx(chord.cross(incoming)) or not is_zero_approx(outgoing.cross(incoming))

# Use this same key on the parent artwork and every contour row. Auxiliary
# compound boundaries are not separately painted; the owner supplies paint.
func shape_kind(shape)->String:
	if not shape:return "empty"
	if not shape.png.is_empty():return "bitmap"
	if not shape.curve or shape.curve.point_count<2:return "empty"
	var stroke=shape.width>0 and _has_paint(shape.stroke,shape.stroke_gradient)
	var fill=_can_fill(shape.curve) and _has_paint(shape.fill,shape.fill_gradient)
	if fill:return "both" if stroke else "fill"
	if stroke:return "outline" if shape.closed else "line"
	return "empty"

func kind(art):
	if art.has_meta("atelier_image"):return "bitmap"
	var result="empty"
	for shape in art.document.get("shapes",[]):
		if shape.compound_owner!="" and shape.compound_owner!=shape.svg_id:continue
		var part=shape_kind(shape)
		# An unpainted contour is still editable, but does not by itself make
		# the painted contents of a neutral layer mixed. Visibility has its
		# own eye control; toggling it must not change the authored type.
		if part=="empty":continue
		if result!="empty" and result!=part:return "mixed"
		result=part
	return result

func icon(key):
	if not cache.has(key):
		var image=Image.new()
		var svg='<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="white" stroke-width="1.5" stroke-linejoin="round" stroke-linecap="round">'+GLYPHS[key]+'</svg>'
		if image.load_svg_from_string(svg,EditorInterface.get_editor_scale())!=OK:return null
		cache[key]=ImageTexture.create_from_image(image)
	return cache[key]

func description(key):
	match key:
		"line":return L10n.pair("Открытая линия","Open stroke")
		"outline":return L10n.pair("Замкнутый контур без заливки","Closed outline")
		"fill":return L10n.pair("Только заливка","Fill only")
		"both":return L10n.pair("Заливка и обводка","Fill and stroke")
		"mixed":return L10n.pair("Смешанный рисунок","Mixed artwork")
		"bitmap":return L10n.pair("Изображение","Image")
	return L10n.pair("Без видимого стиля","No visible paint")

func update(item,art):
	var key=kind(art)
	var texture=icon(key)
	if texture and item.get_icon(0)!=texture:item.set_icon(0,texture)
	var details=[description(key)]
	if is_instance_valid(art.driver):details.append(L10n.pair("Кость","Bone")+" "+str(art.driver.name))
	if art.warp:details.append("Warp")
	if art.skin_data:details.append(L10n.pair("Сетка","Skin"))
	if art.seam_rules:details.append(L10n.pair("Стык","Seam"))
	if art.effects.has("slide"):details.append(L10n.pair("Скользящий шов","Sliding seam"))
	if art.patch_rule:details.append("AutoPatch")
	if art.soft_settings:details.append(L10n.pair("Физика","Physics"))
	if art.relief or is_instance_valid(art.surface_target):details.append(L10n.pair("Поверхность","Surface"))
	var tip=" · ".join(details)+"\n"+item.get_metadata(1)
	if item.get_tooltip_text(0)!=tip:item.set_tooltip_text(0,tip)
