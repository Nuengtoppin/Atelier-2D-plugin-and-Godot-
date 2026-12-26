@tool
extends RefCounted

const L = preload("localization.gd")
const Art = preload("../runtime/art.gd")

# Drawings in one gesture share a pivot in Figure coordinates. Store its
# local frame per Art so the complete group continues to follow a rigid bone.
static func reason(g):
	var driver
	for m in g.members:
		var a = m.art
		if not is_instance_valid(a):return L.pair("Участник удалён.", "A member was removed.")
		if a.skin_owner() or a.seam_rules or a.effects.get("slide",{}).get("enabled",false):
			return L.pair("Сетка или шов у %s. Выберите «Форма · точки».", "Mesh or seam on %s. Choose Shape points.") % a.name
		var bone = a.driver if a.driver else a.upstream()
		if m == g.members[0]: driver = bone
		if bone != driver:
			return L.pair("У слоёв разные кости. Разделите выделение.", "Different bones. Transform each rigid group separately.")
		for id in a.parameters:
			if id != g.token and a.parameters[id].get("channels",{}).has("drawing_x"):
				return L.pair("У %s уже есть источник трансформации. Откройте его.", "%s already has a transform source. Edit that source.") % a.name
	return ""

static func begin(g, start, initializing=false):
	var error = reason(g)
	if error:
		g.fail(error)
		return {}
	var box
	for m in g.members:
		var xf = m.art.frame(m.art) * m.shape.matrix
		for i in m.shape.curve.point_count:
			var p = xf * m.shape.curve.get_point_position(i)
			box = Rect2(p, Vector2.ZERO) if box == null else box.expand(p)
	var parts = []
	var pivot
	for m in g.members:
		var a = m.art
		var frame = a.drawing_frame()
		if frame == null:
			frame = a.frame(a) * m.shape.matrix
			frame.origin -= box.get_center()
		var canvas = g.xf(a,m.shape) * frame.affine_inverse()
		var position = Vector2(a.parameter_value("drawing_x",0),a.parameter_value("drawing_y",0))
		var center = canvas * position
		if pivot != null and pivot.distance_to(center) > 0.05:
			g.fail(L.pair("Центры слоёв различаются. Выберите исходную группу.", "Pivots differ. Select the original group."))
			return {}
		pivot = center
		var values = {}
		for key in Art.DRAWING:
			values[key] = a.parameter_value(key,Art.DRAWING[key])
		parts.append({"art":a,"frame":frame,"values":values,"inverse":canvas.affine_inverse()})
	if not initializing and g.tools.tool.selected > g.tools.MOVE and start.distance_to(pivot)<2:
		g.fail(L.pair("Тяните от края, не от центра.", "Drag from the edge, away from the pivot."))
		return {}
	return {"whole":true,"parts":parts,"start":start,"pivot":pivot,"mode":g.tools.tool.selected,
			"prior":g.channel_drafts.duplicate(true)}

static func restore(g):
	g.channel_drafts=g.drag.prior.duplicate(true)
	for item in g.drag.parts:
		if is_instance_valid(item.art):
			item.art.preview_channels=g.channel_drafts.get(item.art,{}).duplicate()
			item.art.motion_version+=1
			item.art.queue_redraw()

static func apply(g,p):
	var drag=g.drag
	restore(g)
	if p.distance_to(drag.start)<0.5:return
	for item in drag.parts:
		var a=item.art
		var values=item.values.duplicate()
		var start=item.inverse.basis_xform(drag.start-drag.pivot)
		var end=item.inverse.basis_xform(p-drag.pivot)
		if drag.mode == g.tools.MOVE:
			values.drawing_x+=end.x-start.x
			values.drawing_y+=end.y-start.y
		elif drag.mode == g.tools.ROTATE:
			values.drawing_rotation+=start.angle_to(end)
		else:
			var ratio=clampf(end.length()/start.length(),0.01,100.0)
			if drag.mode!=g.tools.HEIGHT:values.drawing_scale_x*=ratio
			if drag.mode!=g.tools.WIDTH:values.drawing_scale_y*=ratio
		values.drawing_frame=item.frame
		var channels=g.channel_drafts.get(a,{})
		channels.merge(values,true)
		g.channel_drafts[a]=channels
		a.preview_channels=channels.duplicate()
		a.motion_version+=1
		a.queue_redraw()

static func draw(g,overlay):
	var box
	var pivot
	for m in g.members:
		var xf=g.xf(m.art,m.shape)
		for point in xf*g.pre_anchors(m.art,m.shape):
			box=Rect2(point,Vector2.ZERO) if box==null else box.expand(point)
		var frame=m.art.drawing_frame()
		if frame!=null:
			pivot=xf*m.art.drawing_transform()*(frame.affine_inverse()*Vector2.ZERO)
	if box==null:return
	if pivot==null:pivot=box.get_center()
	overlay.draw_rect(box,Color("65e5dc"),false,1.5)
	overlay.draw_circle(pivot,6,Color("162235"))
	overlay.draw_circle(pivot,4,Color("ffbf55"))
