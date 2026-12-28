@tool
extends RefCounted

## A branch attaches one terminal of an open Ink path to a named material
## node on another open path in the same Ink. No resampling is serialized.
const Stroke=preload("variable_stroke.gd")
const Fill=preload("svg_fill.gd")
const Union=preload("stroke_union.gd")
const Clip=preload("branch_clip.gd")
const L=preload("localization.gd")
const EPS=0.00001

static func find(art,id):
	if art.pen_preview and Engine.is_editor_hint() and art.pen_preview.svg_id==id:return art.pen_preview
	for s in art.document.get("shapes",[]):
		if s.svg_id==id:return s
	return null

static func eligible(s):
	return s!=null and s.curve and not s.closed and s.curve.point_count>=2 and s.point_ids.size()==s.curve.point_count and not is_zero_approx(s.matrix.determinant())

# A fractional anchor uses the same material marks as width and contour keys.
# Legacy rules omit anchor_fraction and continue to bind to a named node.
static func anchor_mark(stem,r) -> float:
	var i=stem.point_ids.find(r.anchor)
	var fraction=float(r.get("anchor_fraction",0.0))
	if i<0 or not is_finite(fraction) or fraction<0.0 or fraction>=1.0 or i+fraction>stem.curve.point_count-1:return -1.0
	return i+fraction

static func reason(art,r,rules):
	var stem=find(art,r.stem)
	var limb=find(art,r.limb)
	if stem==limb or not eligible(stem) or not eligible(limb) or anchor_mark(stem,r)<0 or not limb.point_ids.find(r.end) in [0,limb.curve.point_count-1]:
		return L.pair("Нужны конец ветви и узел другого открытого контура.","Pick a branch endpoint and a node of another open path.")
	for other in rules:
		if other.id==r.id:continue
		if other.limb==r.limb or other.limb==r.stem or other.stem==r.limb:
			return L.pair("Один ствол может иметь несколько ветвей. Вложенные развилки пока не поддерживаются.","One stem can have multiple branches. Nested forks are not supported.")
	var slide=art.effects.get("slide",{})
	if slide.get("source")==r.limb and slide.get("anchor_id")==r.end and slide.get("enabled",true):
		return L.pair("Этим концом уже управляет точечный шов.","A point link already drives this endpoint.")
	return ""

static func limb_rule(art,id):
	for r in art.live_branches():
		if r.limb==id:return r
	return {}

static func pose(art,s):
	var marks=[]
	var path=art.before_junction(s,marks)
	var effective=art.line_material(s)
	if not effective.line_style.get("corners",{}).is_empty():path=Stroke.fillet(effective,path,marks)
	return {"path":path,"marks":marks}

static func anchor_at(data,index):
	var marks=data.marks
	var path=data.path
	if marks.size()!=path.size():return Vector2.INF
	for k in marks.size():
		if absf(marks[k]-index)<EPS:return path[k]
		if k>0 and marks[k]>index and marks[k-1]<index:
			return path[k-1].lerp(path[k],inverse_lerp(marks[k-1],marks[k],index))
	return Vector2.INF

# Join the post-deformation centreline. Cubic ease has zero derivative at
# both anchors so a curved limb keeps its authored endpoint tangents.
static func attach(art,s,path,marks,r):
	if path.size()<2 or path.size()!=marks.size() or not reason(art,r,art.live_branches()).is_empty():return path
	var stem=find(art,r.stem)
	var point=anchor_at(pose(art,stem),anchor_mark(stem,r))
	if not point.is_finite():return path
	var first=s.point_ids[0]==r.end
	var delta=s.matrix.affine_inverse()*(stem.matrix*point)-path[0 if first else -1]
	if delta.is_zero_approx():return path
	var moved=path.duplicate()
	for k in marks.size():
		var t=marks[k] if first else marks[-1]-marks[k]
		if t<1.0:moved[k]+=delta*(1.0-smoothstep(0.0,1.0,t))
	return moved

# Under a nonuniform scale, the distance between the two transformed
# parallel stroke edges is |det(M)| / |M * unit_tangent| times their width.
static func width_scale(art,s,index):
	if art.preserve_stroke_width:return 1.0
	var xf=art.global_transform*s.matrix
	if is_equal_approx(xf.x.length_squared(),xf.y.length_squared()) and is_zero_approx(xf.x.dot(xf.y)):return xf.x.length()
	var marks=[]
	var path=art.contour(s,marks)
	if path.size()<2 or path.size()!=marks.size():return 1.0
	if not s.line_style.get("corners",{}).is_empty():path=Stroke.fillet(s,path,marks)
	var k=clampi(marks.bsearch(float(index)),0,path.size()-1)
	var before=maxi(k-1,0)
	var after=mini(k+1,path.size()-1)
	var tangent=(path[after]-path[before]).normalized()
	var scale=xf.basis_xform(tangent).length()
	return absf(xf.determinant())/scale if scale>EPS else 1.0

# Width matching is a local tip override in the evaluated stroke. A profile
# authored by hand, or keyed on this path, is never modified.
static func style(art,s):
	var rule=limb_rule(art,s.svg_id)
	if rule.is_empty() or not reason(art,rule,art.live_branches()).is_empty():return s
	if rule.get("clean_contact",false) and not rule.get("match_width",false) and not rule.get("proportional",false):
		var result=s.duplicate()
		result.line_style=s.line_style.duplicate(true)
		result.line_style["clean_contact"]=true
		return result
	if not (rule.get("match_width",false) or rule.get("proportional",false)):return s
	var stem=art.line_material(find(art,rule.stem))
	var first=s.point_ids[0]==rule.end
	var root_index=0 if first else s.curve.point_count-1
	var stem_index=anchor_mark(stem,rule)
	# Proportional mode is independent of the authored cap, profile and keys.
	if rule.get("proportional",false):
		var rest=find(art,rule.stem)
		var base=Stroke.width(rest,stem_index)
		if base<=EPS:return s
		var current=Stroke.width(stem,stem_index)
		var strength=clampf(rule.get("width_strength",1.0),0.0,1.0)
		var out=s.duplicate()
		out.line_style=s.line_style.duplicate(true)
		out.line_style["fork_width"]={"reverse":not first,"tip":lerpf(1.0,clampf(current/base,0,64),strength),"length":maxf(0.1,rule.get("length",25.0)),"curve":"smooth"}
		return out
	var raw=Stroke.width(s,root_index)*width_scale(art,s,root_index)
	var target=Stroke.width(stem,stem_index)*width_scale(art,stem,stem_index)
	if raw<=EPS or target<=EPS:return s
	var result=s.duplicate()
	result.line_style=s.line_style.duplicate(true)
	var key="start" if first else "end"
	var cap=result.line_style.get(key,{}).duplicate(true)
	cap.tip=clampf(target/raw,0,64)
	cap.length=rule.get("length",25.0)
	cap.curve="smooth"
	cap.cap="butt"
	result.line_style[key]=cap
	return result

# In the distinct-colour/translucent case, don't blend two strokes over
# each other in the contact. Preserve the branch's original RGBA samples.
static func trim(art,s,ink):
	var rule=limb_rule(art,s.svg_id)
	if not rule.get("clean_contact",false) or rule.get("merge",false) or not reason(art,rule,art.live_branches()).is_empty():return ink
	var stem=find(art,rule.stem)
	var material=art.line_material(stem).duplicate()
	material.line_style=material.line_style.duplicate(true)
	# Explicit mesh representation so both native and variable strokes clip.
	if material.line_style.is_empty():material.line_style={"join":"miter"}
	if material.line_style.get("dash",0)>0 and material.line_style.get("gap",0)>0:return ink
	if art.masked(material):return ink
	var data=pose(art,stem)
	var r=art.stroke_representation(material,data.path,data.marks)
	if r.kind!="mesh":return ink
	var mark=anchor_mark(stem,rule)
	var xf=s.matrix.affine_inverse()*stem.matrix
	var contact=xf*anchor_at(data,mark)
	var radius=maxf(Stroke.width(material,mark)*maxf(xf.x.length(),xf.y.length()),s.width)*2.0
	var direction=Vector2.ZERO
	var before=anchor_at(data,maxf(0.0,mark-0.02))
	var after=anchor_at(data,minf(stem.curve.point_count-1.0,mark+0.02))
	if before.is_finite() and after.is_finite():
		var tangent=(xf*after-xf*before).normalized()
		var limb=art.contour(s)
		if limb.size()>1 and not tangent.is_zero_approx():
			var first=s.point_ids[0]==rule.end
			var outward=(limb[1]-limb[0] if first else limb[-2]-limb[-1]).normalized()
			var normal=tangent.orthogonal()
			var side=normal.dot(outward)
			if absf(side)>0.1:direction=normal*signf(side)
	var out=Clip.clip(ink,r.ink,xf,contact,maxf(radius,1.0),direction)
	if out.is_empty():return ink
	return out

static func solid(s):
	if s.stroke_gradient or s.fill.a>0.0 or s.width<=0 or s.stroke.a<=0:return false
	if s.line_style.get("dash",0)>0 and s.line_style.get("gap",0)>0:return false
	for side in ["start","end"]:
		if s.line_style.get(side,{}).get("alpha",false):return false
	return true

static func union_reason():
	return L.pair("Оставлено касание. Для силуэта нужны соседние линии одного цвета без заливки, градиента, маски, пунктира и локальной прозрачности.","Contact retained. A silhouette requires adjacent same-colour lines without fills, gradients, masks, dashes or local fades.")

# The horizontal slabs of a winding union contain T-junctions where one
# long side meets two short sides. Under rotation, raster rounding at an
# unshared vertex can shade the same pixel twice. Re-triangulate a simple
# outer ring with shared indices. Keep winding fill for holes and islands.
static func joint_mesh(mesh):
	var outlines=Union.extract(mesh)
	if outlines.size()!=1:return mesh
	var path=PackedVector2Array()
	var loop=outlines[0]
	for k in loop.size()-1:
		var p=mesh.points[loop[k]]
		if path.is_empty() or p.distance_squared_to(path[-1])>0.000001:path.append(p)
	if path.size()>2 and path[0].distance_squared_to(path[-1])<0.000001:path.resize(path.size()-1)
	# Drop intermediate slab vertices on the same straight outline edge.
	for k in range(path.size()-1,-1,-1):
		if path.size()<4:break
		if Geometry2D.get_closest_point_to_segment(path[k],path[k-1],path[(k+1)%path.size()]).distance_squared_to(path[k])<0.000001:path.remove_at(k)
	if path.size()<3 or path.size()>1024:return mesh
	var indices=Geometry2D.triangulate_polygon(path)
	if indices.size()!=3*(path.size()-2):return mesh
	var ring=PackedInt32Array(range(path.size()))
	ring.append(0)
	return {"points":path,"indices":indices,"union_outlines":[ring]}

# Use a single winding union, not one transparent stroke on top of another.
# Separate path records remain available for picking and editor overlays.
static func combine(art,shapes,ids):
	var pieces=[]
	var overlay=[]
	var slots=[]
	var color=null
	for i in shapes.size():
		var s=shapes[i]
		if not s.svg_id in ids:continue
		var m=art.styled_shape(s)
		if not m.ink_visible or art.preview_layer!="" and not art.preview_layer in m.layers:continue
		if not solid(m) or art.masked(m) or color!=null and m.stroke!=color:return {}
		color=m.stroke
		var marks=[]
		var path=art.contour(s,marks)
		if not m.line_style.get("corners",{}).is_empty():path=Stroke.fillet(m,path,marks)
		if path.size()<2:return {}
		if m.line_style.is_empty():
			m=m.duplicate()
			m.line_style={"join":"miter"}
		var mesh=art.stroke_representation(m,path,marks)
		if mesh.kind!="mesh":return {}
		for c in mesh.ink.colors:
			if not is_equal_approx(c.a,m.stroke.a):return {}
		var pts=m.matrix*mesh.ink.points
		var indices=mesh.ink.indices
		if pieces.size()*3+indices.size()>Fill.MAX_EDGES:return {}
		for j in range(0,indices.size(),3):
			var tri=PackedVector2Array([pts[indices[j]],pts[indices[j+1]],pts[indices[j+2]]])
			if Geometry2D.is_polygon_clockwise(tri):tri.reverse()
			pieces.append(tri)
		slots.append(i)
		overlay.append([m.matrix,path,false,0.0,i,Stroke.editor_ink(mesh.ink)])
	# Drawing one silhouette at the last slot must not reorder other paths.
	if slots.size()<2 or slots[-1]-slots[0]+1!=slots.size():return {}
	var ink=Fill.tessellate(pieces,false)
	if ink.is_empty():return {}
	return {"ink":joint_mesh(ink),"color":color,"overlay":overlay,"slots":slots}

static func plan(art,shapes):
	var groups={}
	var result={}
	for rule in art.live_branches():
		var why=reason(art,rule,art.live_branches())
		if why!="":
			art.branch_warning=why
			continue
		if not rule.get("merge",false):continue
		if not groups.has(rule.stem):groups[rule.stem]=[rule.stem]
		groups[rule.stem].append(rule.limb)
	for key in groups:
		var joined=combine(art,shapes,groups[key])
		if joined.is_empty():
			art.branch_warning=union_reason()
			continue
		for i in joined.slots:result[i]=joined if i==joined.slots[-1] else {}
	return result

static func emit(art,entry,sink,record):
	if entry.is_empty():return
	sink.draw_set_transform_matrix(Transform2D.IDENTITY)
	if sink.has_method("shade_union"):sink.shade_union(entry.ink,entry.color)
	elif sink.has_method("paint_mesh"):sink.paint_mesh(entry.ink,entry.color,null,Rect2())
	else:
		var colors=PackedColorArray()
		colors.resize(entry.ink.points.size())
		colors.fill(entry.color)
		sink.shade_triangles(entry.ink.indices,entry.ink.points,colors)
	if record:art.overlay_paths.append_array(entry.overlay)
