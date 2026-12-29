@tool
extends RefCounted
const L10n = preload("localization.gd")

# Screen space throughout. Only geometry is transformed by the camera.
const Gesture=preload("gesture.gd")
const Heat=preload("../runtime/line_heat.gd")
const Art=preload("../runtime/art.gd")
const INK=Color("142033")
const IDLE=Color("adbed1")
const HOT=Color("80d8ff")
const SELECTED=Color("459bff")
const ACTIVE=Color("ffb84d")
# Darker orange is identifiable against both white paper and dark UI.
const DRAG=Color("c25b16")
const LINK=Color("b78aff")
const OK=Color("50d6a0")
const BAD=Color("ff626e")
const A=Color("54e0cd")
const B=Color("ffbd69")

static func scale_ui():
	return EditorInterface.get_editor_scale()

static func path(o,p,color,width=1.5):
	if p.size()<2:return
	var u=scale_ui()
	# Coordinates are already in screen space; one crisp stroke, not two coats.
	o.draw_polyline(p,color,clampf(width,0.85,1.8)*u,true)

static func knob(o,p,color,square=true,hollow=false,large=false):
	var u=scale_ui()
	# Visual diameter is independent of the generous existing hit radius.
	var r=(4.0 if large else 2.75)*u
	if square:o.draw_rect(Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2).grow(u),INK,false if hollow else true,1 if hollow else -1)
	else:o.draw_circle(p,r+u,INK,not hollow,1 if hollow else -1,true)
	if square:
		var box=Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2)
		if hollow:o.draw_rect(box,color,false,1.1*u,true)
		else:o.draw_rect(box,color)
	else:
		o.draw_circle(p,r,color,not hollow,1.1*u if hollow else -1.0,true)

static func ring(o,p,color,r=10.0):
	var u=scale_ui()
	o.draw_arc(p,r*u,0,TAU,32,color,1.15*u,true)

static func nearest(items,pos):
	var best=10.0*scale_ui()
	var hit=[]
	for h in items:
		var d=pos.distance_to(h[2])
		if d<best:
			hit=h
			best=d
	return hit

# A cubic stays within its control hull. Reject distant segments before
# tessellation, but never reject a visible arc whose endpoints are off screen.
static func segment_controls(s,xf,i):
	var c=s.curve
	var j=(i+1)%c.point_count
	var a=xf*c.get_point_position(i)
	var b=xf*c.get_point_position(j)
	return [a,a+xf.basis_xform(c.get_point_out(i)),b+xf.basis_xform(c.get_point_in(j)),b]

static func hull_intersects(points,rect:Rect2):
	var box=Rect2(points[0],Vector2.ZERO)
	for p in points:box=box.expand(p)
	return box.grow(0.01).intersects(rect,true)

static func draw_area(overlay) -> Rect2:
	return overlay.drawable_rect() if overlay.has_method("drawable_rect") else Rect2(Vector2.ZERO, overlay.size)

static func viewport_rect(o):
	return draw_area(o).grow(16.0 * scale_ui())

static func segment(s,xf,i):
	return sample_controls(segment_controls(s,xf,i))

static func sample_controls(c):
	var a=c[0]
	var x=c[1]
	var y=c[2]
	var b=c[3]
	var pts=PackedVector2Array([a])
	var steps=clampi(ceili((a.distance_to(x)+x.distance_to(y)+y.distance_to(b))/6.0),12,192)
	for k in range(1,steps+1):pts.append(a.bezier_interpolate(x,y,b,float(k)/steps))
	return pts

# Stationary points of squared distance satisfy (B-p) dot B' = 0.
# Multiply the cubic and quadratic in Bernstein form. Sign variation
# bounds roots on each half, even on loops where one Newton seed fails.
static func _isolate(coef: PackedFloat64Array, lo: float, hi: float, roots: Array) -> void:
	var positive := false
	var negative := false
	for x in coef:
		positive = positive or x>0
		negative = negative or x<0
	if not positive or not negative:return
	var mid := (lo+hi)*0.5
	if hi-lo<1.0e-8:
		roots.append(mid)
		return
	var row := coef.duplicate()
	var left := coef.duplicate()
	var right := coef.duplicate()
	for level in range(1,6):
		for i in 6-level:row[i]=(row[i]+row[i+1])*0.5
		left[level]=row[0]
		right[5-level]=row[5-level]
	if row[0]==0.0:roots.append(mid)
	_isolate(left,lo,mid,roots)
	_isolate(right,mid,hi,roots)

static func nearest_parameter(c: Array, p: Vector2) -> float:
	var coef := PackedFloat64Array()
	coef.resize(6)
	const BINOM3 = [1,3,3,1]
	const BINOM2 = [1,2,1]
	const BINOM5 = [1,5,10,10,5,1]
	for i in 4:
		var r: Vector2 = c[i]-p
		for j in 3:
			var d: Vector2 = c[j+1]-c[j]
			coef[i+j]+=(r.x*d.x+r.y*d.y)*BINOM3[i]*BINOM2[j]/BINOM5[i+j]
	var roots := [1.0]
	_isolate(coef,0.0,1.0,roots)
	var parameter := 0.0
	var best := p.distance_squared_to(c[0])
	for t in roots:
		var q: Vector2 = c[0].bezier_interpolate(c[1],c[2],c[3],t)
		var d:=p.distance_squared_to(q)
		if d<best:
			best=d
			parameter=t
	return parameter

static func nearest_cubic(c: Array, p: Vector2) -> Vector2:
	return c[0].bezier_interpolate(c[1],c[2],c[3],nearest_parameter(c,p))

static func edge_at(s,xf,pos):
	var best=7.0*scale_ui()
	var index=-1
	for i in Heat.count(s):
		var controls=segment_controls(s,xf,i)
		if not hull_intersects(controls,Rect2(pos-Vector2.ONE*best,Vector2.ONE*best*2)):continue
		var d=nearest_cubic(controls,pos).distance_to(pos)
		if d<best:
			best=d
			index=i
	return index

static func draw_curve(o,s,xf,items,active,others,hot,dragging,edges,hover_edge):
	var count=Heat.count(s)
	var view=viewport_rect(o)
	for i in count:
		var controls=segment_controls(s,xf,i)
		if not hull_intersects(controls,view):continue
		var color=IDLE
		if i in edges:color=ACTIVE if i==edges.back() else SELECTED
		elif i==hover_edge:color=HOT
		path(o,sample_controls(controls),color,1.65 if i in edges or i==hover_edge else 1.0)
	draw_controls(o,items,active,others,hot,dragging)

static func draw_controls(o,items,active,others,hot,dragging):
	var view=viewport_rect(o)
	for h in items:
		if h[1]!=0 and hull_intersects([h[3],h[2]],view):
			path(o,PackedVector2Array([h[3],h[2]]),Color(HOT,0.85),1.0)
	for h in items:
		if not view.has_point(h[2]):continue
		var key=[h[0],h[1]]
		var current=key==active
		var other=h[1]==0 and h[0] in others
		var color=IDLE if h[1]==0 else HOT
		if other:color=SELECTED
		if current:color=DRAG if dragging else ACTIVE
		if hot==key and not dragging:ring(o,h[2],HOT,7.5)
		knob(o,h[2],color,h[1]==0,not current and not other,current)

static func find_shape(node,id):
	if not is_instance_valid(node) or not node is Art:return null
	for s in node.document.get("shapes",[]):
		if s.svg_id==id and s.curve:return s
	return null

static func span(node,s,a,b,wrap):
	if s==null:return []
	var i=s.point_ids.find(a)
	var j=Heat.count(s) if wrap else s.point_ids.find(b)
	if i<0 or j<i or j>Heat.count(s):return []
	return [node,s,i,j]

# A point-to-point seam has two stable anchors. A sliding guide has
# no fixed target vertex, so keep its existing source-only marker.
static func point_assignment(owner,from_a):
	var r=owner.effects.slide
	var target=owner.slide_guide
	var source=Art.FX.named_shape(owner,r.get("source",""))
	var guide=Art.FX.named_shape(target,r.get("guide","")) if Art.FX.safe(owner,target) else null
	var i=int(r.get("index",-1))
	var id=r.get("target_id","")
	var a=[]
	var b=[]
	if (source and source.curve and source.curve.point_count==r.get("count",-1)
			and source.point_ids.size()==source.curve.point_count and i>=0 and i<source.point_ids.size()
			and r.get("anchor_id",source.point_ids[i])==source.point_ids[i]):
		a=[owner,source,i,i]
	if (guide and guide.curve and guide.point_ids.size()==guide.curve.point_count
			and id!="" and guide.point_ids.count(id)==1):
		var j=guide.point_ids.find(id)
		b=[target,guide,j,j]
	var peer=b if from_a else a
	var label=L10n.t("Точечный шов")+" · "+("A → " if from_a else "B ← ")
	if peer:
		var name=peer[1].contour_name if peer[1].contour_name!="" else peer[1].svg_id
		label+="%s / %s · %d"%[peer[0].name,name,peer[2]+1]
	else:label+="?"
	return [label,a if from_a else b,peer,r.get("enabled",true),not a or not b,-1,false]

# Rules belong to A even when the inspector is looking at B.
static func assignments(art,s):
	var result=[]
	if not art is Art or s==null:return result
	var owners=[art]
	if is_instance_valid(art.figure):
		for n in art.figure.find_children("*","Node2D",true,false):
			if not n is Art or n==art or n.figure!=art.figure:continue
			if art in n.seam_guides:owners.append(n)
			var incoming=n.effects.get("slide",{})
			if n.slide_guide==art and incoming.get("mode")==Art.FX.POINT and incoming.get("guide")==s.svg_id:
				result.append(point_assignment(n,false))
	for owner in owners:
		for i in owner.seam_rules.size():
			var r=owner.seam_rules[i]
			var g=owner.seam_guides[i] if i<owner.seam_guides.size() else null
			var from_a=owner==art and r.get("source")==s.svg_id
			if not from_a and not (g==art and r.get("shape")==s.svg_id):continue
			var a=span(owner,find_shape(owner,r.get("source")),r.get("a",""),r.get("b",""),r.get("end_wrap",false))
			var b=span(g,find_shape(g,r.get("shape")),r.get("c",""),r.get("d",""),r.get("guide_wrap",false))
			var local=a if from_a else b
			var peer=b if from_a else a
			var title=L10n.t("Стык · ")+("A → " if from_a else "B ← ")+(str(peer[0].name) if peer else "?")
			result.append([title,local,peer,r.get("enabled",true),not a or not b,i,r.get("reverse",false)])
	var slide=art.effects.get("slide",{})
	if slide.get("source")==s.svg_id and slide.get("mode")==Art.FX.POINT:
		result.append(point_assignment(art,true))
	elif slide.get("source")==s.svg_id:
		var idx=int(slide.get("index",-1))
		var valid=idx>=0 and idx<s.point_ids.size() and slide.get("anchor_id",s.point_ids[idx])==s.point_ids[idx]
		result.append([L10n.t("Точечный шов"),[art,s,idx,idx] if valid else [],[],slide.get("enabled",true),not valid or not is_instance_valid(art.slide_guide),-1,false])
	for id in s.curve_smoothing:
		var i=s.point_ids.find(id)
		if i>=0 and i<Heat.count(s):result.append([L10n.t("Смягчение · ")+str(i+1),[art,s,i,i+1],[],true,false,-1,false])
	for id in s.width_profile:
		var i=s.point_ids.find(id)
		if i>=0:result.append([L10n.t("Ширина · ")+str(i+1),[art,s,i,i],[],true,false,-1,false])
	return result

static func match_selection(row,pts,edges):
	if not row[1] or (not pts and not edges):return true
	var a=row[1]
	for i in pts:
		if i>=a[2] and i<=a[3] or i==0 and a[1].closed and a[3]==Heat.count(a[1]):return true
	for i in edges:
		if a[2]<=i and i<a[3]:return true
	return false

static func paint_links(o,host,rows,focus,filter):
	for row in rows:
		var chosen=focus==row
		if not chosen and (filter==0 or filter==2 and not row[4]):continue
		var color=BAD if row[4] else LINK if row[3] else IDLE
		var ends=[]
		for side in [row[1],row[2]]:
			if not side or not is_instance_valid(side[0]) or not side[0].is_visible_in_tree():continue
			var s=side[1]
			if not s.ink_visible or (side[0].preview_layer!="" and (s.layers.is_empty() or s.layers[0]!=side[0].preview_layer)):continue
			var xf=host.canvas_for(side[0])*s.matrix
			var pair=[]
			for i in [side[2],side[3]]:
				var p=xf*s.curve.get_point_position(i%s.curve.point_count)
				if p not in pair:
					pair.append(p)
					ring(o,p,color,12 if chosen else 10)
			ends.append(pair)
			if chosen or focus.is_empty():
				for i in range(side[2],side[3]):
					var controls=segment_controls(s,xf,i)
					if not hull_intersects(controls,viewport_rect(o)):continue
					var pts=sample_controls(controls)
					o.draw_polyline(pts,Color(color,0.9 if chosen else 0.48),(1.8 if chosen else 1.15)*scale_ui(),true)
		if chosen and ends.size()==2:
			if row[6]:ends[1].reverse()
			for i in mini(ends[0].size(),ends[1].size()):
				o.draw_dashed_line(ends[0][i],ends[1][i],LINK,1.8*scale_ui(),6*scale_ui())

static func legend(overlay, entries):
	var area := draw_area(overlay)
	var scale: float = scale_ui()
	if area.size.y < 38 * scale:
		return
	var font: Font = overlay.get_theme_default_font()
	var size_px := int(13 * scale)
	var corner := area.position + Vector2(12, 12) * scale
	for item in entries:
		var width := font.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x + 32 * scale
		if corner.x + width > area.end.x:
			break
		overlay.draw_rect(Rect2(corner, Vector2(width, 26 * scale)), Color(INK, 0.93))
		knob(overlay, corner + Vector2(12, 13) * scale, item[0], item[2])
		overlay.draw_string(font, corner + Vector2(23, 18) * scale, item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color.WHITE)
		corner.x += width + 3 * scale
