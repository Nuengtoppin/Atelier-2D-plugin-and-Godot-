@tool
extends RefCounted

# A break creates a second path, not a second Art node. Only these structural
# operations replace a whole document. Node insertion/deletion uses Topology
# and preserves the existing rig, bindings, material maps and animation.
const Profile=preload("../runtime/ink_profile.gd")
const T=preload("topology.gd")
const C=preload("contour.gd")
const L=preload("localization.gd")
const Art=preload("../runtime/art.gd")

static func blocker(art,s):
	var id=s.svg_id
	if not art.pose_corrections.get(id,[]).is_empty():
		return L.pair("Сначала снимите поправки позы с контура.","Remove the path pose corrections first.")
	if not s.curve or s.point_ids.size()!=s.curve.point_count or not s.ink_visible:
		return L.pair("Выберите видимую кривую с ID узлов.","Select a visible curve with node IDs.")
	if s.line_style.get("preset"):return L.pair("Сначала отвяжите профиль в «Линия и форма → Библиотека профилей».","Detach the profile in Line and shape → Profile library first.")
	if art.symbol or s.compound_owner!="" or s.compound_curves or art.document.get("source","")!="" or art.svg_source or art.document.get("bindings",{}).has(id):
		return L.pair("Сначала отвяжите символ или импортированный контур.","Detach the symbol or imported path first.")
	if art.skin_data or art.skin_owner() or art.warp or art.warp_space or art.relief or art.surface_target:
		return L.pair("Контур зависит от Mesh, Warp или Surface. Сначала снимите привязку.","Detach the Mesh, Warp or Surface binding first.")
	for param in art.parameters.values():
		for channel in ["tracks","bezier","line_keys","xy_corners"]:
			if param.get(channel,{}).has(id):
				return L.pair("Сохраните копию и снимите ключи контура перед разрезом, разворотом или соединением.","Save a copy and detach the path keys before cutting, reversing or joining.")
	if art.soft_settings.has(id) or art.effects.get("slide",{}).get("source")==id:
		return L.pair("Контур связан со швом или физикой. Сначала снимите назначение в Effects.","Remove the seam or physics assignment in Effects first.")
	for field in ["line_maps","line_bones","line_physics","line_warp","line_split","rules"]:
		if art.effects.get(field,{}).has(id):
			return L.pair("У контура есть карта влияния. Сначала снимите её в Effects.","Remove the path influence map in Effects first.")
	if "branch_rules" in art and art.branch_rules.any(func(r):return id in [r.stem,r.limb]):
		return L.pair("Сначала отсоедините ветвь от ствола.","Detach the branch from the stem first.")
	for r in art.seam_rules:
		if r.get("source")==id:return L.pair("Сначала снимите стык участка.","Remove the edge seam first.")
	for patch in [art.patch_rule]+art.patch_rule.get("additional",[]):
		if patch.get("source")==id:return L.pair("Сначала снимите разметку AutoPatch.","Remove the AutoPatch assignment first.")
	var root=EditorInterface.get_edited_scene_root()
	if not is_instance_valid(root):return L.pair("Откройте сцену.","Open a scene.")
	for node in root.find_children("*","Node2D",true,false):
		if not node is Art:continue
		if node.slide_guide==art and node.effects.get("slide",{}).get("guide")==id:
			return L.pair("Этот контур направляет шов.","A seam uses this guide.")
		for i in node.seam_rules.size():
			if i<node.seam_guides.size() and node.seam_guides[i]==art and node.seam_rules[i].get("shape")==id:
				return L.pair("Этот контур направляет стык.","An edge seam uses this guide.")
		if node.patch_mask==art or ("patch_masks" in node and art in node.patch_masks):
			for patch in [node.patch_rule]+node.patch_rule.get("additional",[]):
				if patch.get("mask")==id:return L.pair("Этот контур служит маской AutoPatch.","AutoPatch uses this path as a mask.")
	return ""

static func save(host,art,s,parts,title,removed=null):
	if not host.workspace.layers.guard("nodes") or host.workspace.layers.protected(art) or host.chosen!=art:
		return L.pair("Правка рисунка заблокирована.","Drawing is locked.")
	var index=art.document.shapes.find(s)
	if index<0 or (removed and not art.document.shapes.has(removed)):
		return L.pair("Выберите актуальный контур.","Select the current path.")
	var doc=art.document.duplicate()
	doc.shapes=art.document.shapes.duplicate()
	doc.shapes.remove_at(index)
	for i in parts.size():doc.shapes.insert(index+i,parts[i])
	if removed:doc.shapes.erase(removed)
	var history=host.get_undo_redo()
	history.create_action(title,UndoRedo.MERGE_DISABLE,art)
	history.add_do_property(art,"document",doc)
	history.add_undo_property(art,"document",art.document)
	history.commit_action()
	host.redraw_atelier()
	return ""

static func flip(s):
	var result=C.copy_shape(s)
	var c=s.curve
	result.curve.clear_points()
	result.point_ids.reverse()
	if C.joined(s):
		result.point_ids[0]=s.point_ids[0]
		result.point_ids[-1]=s.point_ids[-1]
	for i in range(c.point_count-1,-1,-1):
		result.curve.add_point(c.get_point_position(i),c.get_point_out(i),c.get_point_in(i))
	var style=s.line_style.duplicate(true)
	var start=style.get("start",{})
	var end=style.get("end",{})
	style.erase("start")
	style.erase("end")
	if start:style.end=start
	if end:style.start=end
	for p in style.get("profile",[]):
		var i=s.point_ids.find(p.anchor)
		p.anchor=result.point_ids[(s.curve.point_count-2-i)%s.curve.point_count]
		p.u=1.0-p.u
		if p.has("smooth_at"):p.smooth_at=1.0-p.smooth_at
		var left=p.left
		p.left=p.right
		p.right=left
	if style.has("profile"):style.profile.reverse()
	var dash=float(style.get("dash",0))
	var gap=float(style.get("gap",0))
	if dash>0 and gap>0:
		style.phase=fposmod(dash-Profile.lengths(s)[-1]-style.get("phase",0.0),dash+gap)
	result.line_style=style
	result.curve_smoothing={}
	for token in s.curve_smoothing:
		var rule=s.curve_smoothing[token].duplicate()
		var idx=posmod(s.curve.point_count-2-s.point_ids.find(token),s.curve.point_count)
		rule.end=result.point_ids[(idx+1)%result.point_ids.size()]
		result.curve_smoothing[result.point_ids[idx]]=rule
	return result

static func reverse(host,art,s):
	var error=blocker(art,s)
	if error!="":return error
	return save(host,art,s,[flip(s)],L.pair("Развернуть направление","Reverse direction"))

static func piece(s,first,last,new_id="",duplicate_start=false):
	var out=C.copy_shape(s)
	var c=s.curve
	var n=T.Heat.count(s)
	var tokens=PackedStringArray()
	var modes={}
	var attrs=s.get_meta(C.MODES,{})
	var original_ids={}
	var style=s.line_style.duplicate(true)
	out.curve.clear_points()
	out.closed=false
	if s.closed and s.fill.a>0:
		var close_style={"fill":s.fill}
		if out.stroke.a==0 or out.width<=0:
			# Keep a fill-only shape selectable while it is open. If the
			# artist repaints this temporary stroke, retain the edited one.
			close_style.stroke=out.stroke
			close_style.width=out.width
			out.stroke=s.fill
			out.width=1.0
			close_style.preview=[out.stroke,out.width]
		out.set_meta("_atelier_pen_close",close_style)
		out.fill.a=0
	out.width_profile={}
	out.curve_smoothing={}
	if new_id!="":
		out.svg_id=new_id
		if out.contour_name!="":out.contour_name+=" · 2"
	for j in range(first,last+1):
		var i=j%n if s.closed else j
		var source=s.point_ids[i]
		var incoming=c.get_point_in(C.incoming_index(s,i))
		out.curve.add_point(c.get_point_position(i),incoming if j>first else Vector2.ZERO,c.get_point_out(i) if j<last else Vector2.ZERO)
		var token=source
		if tokens.has(source):
			token=s.point_ids[-1] if C.joined(s) else s.new_point_id()
		elif j==first and duplicate_start:token=s.new_point_id()
		tokens.append(token)
		if j<last:original_ids[source]=token
		if attrs.has(source):modes[token]=attrs[source]
		if s.width_profile.has(source):out.width_profile[token]=s.width_profile[source]
		if j<last and s.curve_smoothing.has(source):
			out.curve_smoothing[token]=s.curve_smoothing[source].duplicate()
	out.point_ids=tokens
	for i in tokens.size()-1:
		if out.curve_smoothing.has(tokens[i]):out.curve_smoothing[tokens[i]].end=tokens[i+1]
	if out.has_meta(C.MODES):out.set_meta(C.MODES,modes)
	if first!=0 or s.closed:style.erase("start")
	if last!=n or s.closed:style.erase("end")
	if style.has("corners"):
		var corners={}
		for key in style.corners:
			if original_ids.has(key):corners[original_ids[key]]=style.corners[key]
		if style.corners.has(tokens[-1]):corners[tokens[-1]]=style.corners[tokens[-1]]
		style.corners=corners
	if style.has("profile"):
		var profile=[]
		for p in style.profile:
			if original_ids.has(p.anchor):
				p.anchor=original_ids[p.anchor]
				profile.append(p)
		if not s.line_style.profile.is_empty():
			var source_profile=Profile.prepare(s)
			for j in [first,last]:
				if (j==0 or j==n) and not s.closed:continue
				var t=j%n if s.closed else j
				var endpoint=0 if j==first else last-first
				if not profile.any(func(pin):return is_equal_approx(Profile.position(out,pin),float(endpoint))):
					profile.append(Profile.cut_pin(out,endpoint,source_profile,t))
		style.profile=profile
	if style.get("dash",0.0)>0 and first>0:
		style.phase=style.get("phase",0.0)+Profile.lengths(s)[first]
	out.line_style=style
	return out

static func cut(host,art,s,at,t=-1.0):
	var error=blocker(art,s)
	if error!="":return error
	var source=s
	if t>=0.0:
		var operation=T.new()
		source=operation.subdivide(s,at,t)
		if source is String:return source
		var migrated=T.MaterialEdit.rest(operation,s,source)
		if migrated!="":return migrated
		at+=1
	var n=T.Heat.count(source)
	var parts=[]
	if source.closed:
		parts.append(piece(source,at,at+n))
	elif at>0 and at<n:
		parts.append(piece(source,0,at))
		parts.append(piece(source,at,n,C.fresh(art.document).svg_id,true))
		if t >= 0.0:
			# Local tip IDs only. Neither piece owns or drives the other.
			for i in 2:
				var part = parts[i]
				var tips := PackedStringArray([part.point_ids[-1 if i==0 else 0]])
				var other = part.point_ids[0 if i==0 else -1]
				if other in s.get_meta(&"_atelier_cut_tips", []):tips.append(other)
				part.set_meta(&"_atelier_cut_tips", tips)
	else:return L.pair("Выберите внутренний узел или участок.","Select an interior anchor or segment.")
	return save(host,art,s,parts,L.pair("Разрезать путь","Cut path"))

# The cursor picks one existing edge, not every stroke beneath it.
# Find the two circle crossings, then certify that the entire removed
# cubic stays inside the brush disk using its control hull.
static func _rim(c: Array, center: Vector2, radius: float, inside: float, outside: float) -> float:
	if c[0 if outside==0 else 3].distance_to(center)<=radius:return -1.0
	for iteration in 30:
		var t:float=(inside+outside)*0.5
		var q:Vector2=c[0].bezier_interpolate(c[1],c[2],c[3],t)
		if q.distance_to(center)<=radius:inside=t
		else:outside=t
	return inside

static func gap_reason(host,art,s):
	var error=blocker(art,s)
	if error!="":return error
	if s.closed or s.stroke.a<=0 or s.width<=0 or not C.simple_stroke(s) or s.stroke_gradient or s.curve_smoothing:
		return L.pair("Нужен открытый штрих без профиля, градиента и поправок.","Choose a plain open stroke without a profile, gradient or corrections.")
	return host.edit_screen.color_tools.region_subject_reason(host.edit_screen,art)

static func erase_gap(host,art,s,edge,t,xf,radius):
	var reason=gap_reason(host,art,s)
	if reason!="":return reason
	var giz=preload("gizmos.gd")
	var controls=giz.segment_controls(s,xf,edge)
	var center=xf*s.curve.sample(edge,t)
	var lo=_rim(controls,center,radius,t,0.0)
	var hi=_rim(controls,center,radius,t,1.0)
	if lo<=0.001 or hi>=0.999 or hi<=lo:
		return L.pair("Увеличьте масштаб или отступите от узла.","Zoom in or move farther from the anchor.")
	var first=T.new().subdivide(s,edge,hi)
	if first is String:return first
	var divided=T.new().subdivide(first,edge,lo/hi)
	if divided is String:return divided
	for q in giz.segment_controls(divided,xf,edge+1):
		if q.distance_to(center)>radius+0.01:
			return L.pair("Слишком крутой изгиб. Увеличьте масштаб.","Tight bend. Zoom in to erase here.")
	var left=piece(divided,0,edge+1)
	var right=piece(divided,edge+2,T.Heat.count(divided),C.fresh(art.document).svg_id)
	return save(host,art,s,[left,right],L.pair("Стереть часть штриха","Erase part of stroke"))

static func remove_edges(host,art,s,edges):
	var error=blocker(art,s)
	if error!="":return error
	var n=T.Heat.count(s)
	var order=edges.duplicate()
	order.sort()
	if not order or order[-1]>=n or order[0]<0 or order.size()!=order[-1]-order[0]+1:
		return L.pair("Выберите непрерывную цепочку сегментов.","Select a continuous range of segments.")
	var first=order[0]
	var last=order[-1]+1
	var parts=[]
	if s.closed:
		if last-first<n:parts.append(piece(s,last,n+first))
	else:
		if first>=1:parts.append(piece(s,0,first))
		if last<n:parts.append(piece(s,last,n,C.fresh(art.document).svg_id if parts else ""))
	if parts.is_empty():return L.pair("Для всего контура используйте ластик на панели.","Use the toolbar eraser to remove the whole path.")
	return save(host,art,s,parts,L.pair("Вырезать участок","Erase segment range"))

static func join(host,art,s,at,dest,end):
	for item in [s,dest]:
		var error=blocker(art,item)
		if error!="":return error
	if s.closed or dest.closed or at not in [0,s.curve.point_count-1] or end not in [0,dest.curve.point_count-1]:
		return L.pair("Выберите два открытых конца.","Select two open ends.")
	if s==dest:
		if at==end:return L.pair("Выберите другой конец.","Select the other end.")
		var closed=C.copy_shape(s)
		C.connect_ends(closed)
		C.restore_fill(closed)
		closed.ensure_ids()
		return save(host,art,s,[closed],L.pair("Замкнуть путь","Close path"))
	if s.matrix!=dest.matrix or s.stroke!=dest.stroke or s.width!=dest.width or s.stroke_gradient!=dest.stroke_gradient or s.fill!=dest.fill or s.fill_gradient!=dest.fill_gradient:
		return L.pair("Сначала выровняйте цвет, толщину и трансформацию обоих контуров.","Match color, width and path transforms before joining.")
	var a=flip(s) if at==0 else C.copy_shape(s)
	var b=flip(dest) if end!=0 else C.copy_shape(dest)
	var style=a.line_style.duplicate(true)
	var other=b.line_style.duplicate(true)
	for key in ["profile","corners","start","end","version"]:
		style.erase(key)
		other.erase(key)
	if style!=other or style.get("dash",0.0)>0:
		return L.pair("Согласуйте свойства обводки и отключите пунктир перед соединением.","Match stroke settings and disable dashes before joining.")
	a.line_style=a.line_style.duplicate(true)
	a.curve_smoothing=a.curve_smoothing.duplicate(true)
	a.width_profile=a.width_profile.duplicate()
	var same=a.curve.get_point_position(a.curve.point_count-1).is_equal_approx(b.curve.get_point_position(0))
	var head=b.point_ids[0]
	var tail=a.point_ids[-1]
	if same:
		if a.width_profile.get(tail,100.0)!=b.width_profile.get(head,100.0):
			return L.pair("У совпадающих концов разная ширина.","Coincident ends differ in width.")
		a.curve.set_point_out(a.curve.point_count-1,b.curve.get_point_out(0))
	else:a.curve.set_point_out(a.curve.point_count-1,Vector2.ZERO)
	for i in range(int(same),b.curve.point_count):
		if a.point_ids.has(b.point_ids[i]):return L.pair("Совпадают ID узлов. Перерисуйте копию.","Duplicate point IDs. Redraw the copy.")
		a.curve.add_point(b.curve.get_point_position(i),b.curve.get_point_in(i) if i else Vector2.ZERO,b.curve.get_point_out(i))
		a.point_ids.append(b.point_ids[i])
	var modes=a.get_meta(C.MODES,{}).duplicate()
	for pair in [[a.width_profile,b.width_profile],[a.curve_smoothing,b.curve_smoothing],[modes,b.get_meta(C.MODES,{})]]:
		for key in pair[1]:pair[0][tail if same and key==head else key]=pair[1][key]
	if modes:a.set_meta(C.MODES,modes)
	if b.line_style.has("end"):a.line_style.end=b.line_style.end.duplicate(true)
	else:a.line_style.erase("end")
	for mark in b.line_style.get("profile",[]):
		var point=mark.duplicate()
		if same and point.anchor==head:point.anchor=tail
		if not a.line_style.has("profile"):a.line_style.profile=[]
		a.line_style.profile.append(point)
	for key in b.line_style.get("corners",{}):
		if not a.line_style.has("corners"):a.line_style.corners={}
		a.line_style.corners[tail if same and key==head else key]=b.line_style.corners[key]
	return save(host,art,s,[a],L.pair("Соединить пути","Join paths"),dest)

static func bend(host,art,s,edges,straight):
	var next=C.copy_shape(s)
	var c=next.curve
	var modes=s.get_meta(C.MODES,{}).duplicate()
	for i in edges:
		var j=(i+1)%c.point_count
		var third=Vector2.ZERO if straight else (c.get_point_position(j)-c.get_point_position(i))/3.0
		c.set_point_out(i,third)
		c.set_point_in(j,-third)
		for index in [i,j]:modes[s.point_ids[index%C.count(s)]]=0
	next.set_meta(C.MODES,modes)
	return T.new().commit(host,art,next,L.pair("Выпрямить","Straighten") if straight else L.pair("Создать ручки","Add handles"))

# The eraser tests the centerline in the frozen press view. A swept disc
# is a union of capsules. Accept whole spans inside a convex capsule and
# prune spans whose enclosing ball misses it. Only rim cells are refined.
class Sweep:
	var remaining=80000
	var spans=[]
	var failed=false

	func visit(c,a,b,r,lo,hi,depth):
		remaining-=1
		if remaining<0 or depth>26 or spans.size()>4096:
			failed=true
			return
		var size=0.0
		var inside=true
		var center=c[0].lerp(c[3],0.5)
		for p in c:
			size=maxf(size,p.distance_to(center))
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))>r:inside=false
		if not inside:
			var d=center.distance_to(Geometry2D.get_closest_point_to_segment(center,a,b))
			if d>=r+size:return
			if size>0.005:
				var u=c[0].lerp(c[1],0.5)
				var v=c[1].lerp(c[2],0.5)
				var w=c[2].lerp(c[3],0.5)
				var x=u.lerp(v,0.5)
				var y=v.lerp(w,0.5)
				var p=x.lerp(y,0.5)
				var mid=(lo+hi)*0.5
				visit([c[0],u,x,p],a,b,r,lo,mid,depth+1)
				if not failed:visit([p,y,w,c[3]],a,b,r,mid,hi,depth+1)
				return
			if d>=r:return
		spans.append([lo,hi])

	func ranges():
		spans.sort_custom(func(a,b):return a[0]<b[0])
		var merged=[]
		for pair in spans:
			if merged and pair[0]<=merged[-1][1]:
				merged[-1][1]=maxf(pair[1],merged[-1][1])
			else:merged.append(pair)
		return merged

static func swept_parts(doc,s,xf,trail,radius):
	var busy=L.pair("Слишком сложный разрез. Сократите жест или увеличьте масштаб.","Complex cut. Shorten the gesture or zoom in.")
	if not xf.is_finite() or is_zero_approx(xf.determinant()) or not is_finite(radius) or radius<=0:return busy
	var n=s.curve.point_count-1
	if n<1 or n>1024 or trail.is_empty() or trail.size()>1024 or n*trail.size()>60000:return busy
	for p in trail:
		if not p.is_finite():return busy
	var sweep=Sweep.new()
	for edge in n:
		var c=preload("gizmos.gd").segment_controls(s,xf,edge)
		for p in c:
			if not p.is_finite():return busy
		for i in range(1,maxi(2,trail.size())):
			sweep.visit(c,trail[i-1],trail[mini(i,trail.size()-1)],radius,float(edge),float(edge+1),0)
			if sweep.failed:return busy
	var cuts=sweep.ranges()
	if not cuts:return []
	if cuts.size()>32:return busy
	var keep=[]
	var start=0.0
	for pair in cuts:
		if pair[0]>start:keep.append([start,pair[0]])
		start=pair[1]
	if start<n:keep.append([start,float(n)])
	if not keep:return L.pair("Жест охватил весь путь. Используйте «Целый контур».","Entire path covered. Use Whole path.")
	# Work backwards so segment indices before each split stay valid.
	var divided=s
	var limits=[]
	for span in keep:limits.append_array(span)
	var upper=float(n)
	var knots=[]
	for i in n+1:knots.append(float(i))
	limits.reverse()
	for t in limits:
		var edge=floori(t)
		if t!=edge:
			var fraction=(t-edge)/(minf(upper,edge+1.0)-edge)
			var split=T.new().subdivide(divided,edge,fraction)
			if split is String:return split
			divided=split
			knots.insert(edge+1,t)
		upper=t
	var result=[]
	var reserve=doc
	for span in keep:
		var id=C.fresh(reserve).svg_id if result else ""
		var part=piece(divided,knots.find(span[0]),knots.find(span[1]),id)
		if result and s.contour_name!="":part.contour_name=s.contour_name+" · "+str(result.size()+1)
		result.append(part)
		reserve=C.replace(reserve,part)
	return result

static func sweep_erase(host,art,s,xf,trail,radius):
	var reason=gap_reason(host,art,s)
	if reason!="":return reason
	var parts=swept_parts(art.document,s,xf,trail,radius)
	if parts is String:return parts
	if not parts:return L.pair("Нет пересечения с выбранной линией.","Missed the selected centerline.")
	return save(host,art,s,parts,L.pair("Стереть участок","Erase section"))
