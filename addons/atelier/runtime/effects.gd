@tool
extends RefCounted
const L10n = preload("localization.gd")

const Param=preload("parameter.gd")
const Convex=preload("convex_slide.gd")
const Heat=preload("line_heat.gd")
const SEAM="@slide"
const POINT=3
const ZONE=4
const MESH=5
const WarpLink=preload("warp_link.gd")
const MeshAnchor=preload("mesh_anchor.gd")
const ZonePair=preload("zone_pair.gd")
# Ephemeral opt-in registry per Figure; no serialized metadata.
static var contact_figures={}

static func safe(owner,guide):
	var seen=[owner]
	while is_instance_valid(guide):
		if guide in seen or not guide.has_method("contour") or not guide.is_inside_tree() or guide.figure!=owner.figure:return false
		seen.append(guide)
		guide=guide.slide_guide
	return true

static func guide_data(owner):
	var target=owner.slide_guide
	var rule=owner.effects.get("slide",{})
	if rule.is_empty() or not rule.enabled or not is_instance_valid(target) or not safe(owner,target):return {}
	if rule.mode==MESH:return MeshAnchor.resolve(owner,target,rule) if named_shape(target,rule.guide) else {}
	for s in target.document.get("shapes",[]):
		if s.svg_id==rule.guide and s.curve and (rule.mode not in [2,ZONE] or s.closed):
			target.refresh_values()
			if absf((target.global_transform*s.matrix).determinant())<0.000001:return {}
			var marks=[]
			var path=target.global_transform*s.matrix*target.before_warp(s,marks if rule.mode==POINT else null)
			var data={"path":path,"shape":s}
			if rule.mode==POINT:
				var idx=s.point_ids.find(rule.get("target_id",""))
				if idx<0 or s.point_ids.size()!=s.curve.point_count or s.point_ids.count(rule.get("target_id",""))!=1 or marks.size()!=path.size():return {}
				for i in marks.size():
					if absf(marks[i]-idx)<0.00001:
						data.point=path[i]
						return data
				return {}
			return data
	return {}

static func guide_path(owner):
	return guide_data(owner).get("path",PackedVector2Array())

# Unilateral positional projection on a bounded convex closed target.
# No change inside; guide stays kinematic. No velocity/XPBD time integration.
static func zone_polygon(path):
	var p=path.duplicate()
	if p.size()>1 and p[0].is_equal_approx(p[-1]):p.resize(p.size()-1)
	if p.size()<3 or p.size()>512:return PackedVector2Array()
	# Convexity in O(n): every nonzero turn has one sign, total turn ±2π.
	# Star/self-crossing loops have the wrong winding; no expensive all-pairs.
	var turn=0.0
	var direction=0.0
	for i in p.size():
		var a=p[i]-p[posmod(i-1,p.size())]
		var b=p[(i+1)%p.size()]-p[i]
		if not a.is_finite() or not b.is_finite() or a.length_squared()<0.00000001 or b.length_squared()<0.00000001:return PackedVector2Array()
		var angle=a.angle_to(b)
		if absf(angle)<0.000001:continue
		if absf(angle)>PI-0.000001:return PackedVector2Array()
		if direction==0.0:direction=signf(angle)
		elif signf(angle)!=direction:return PackedVector2Array()
		turn+=angle
	if absf(absf(turn)-TAU)>0.001:return PackedVector2Array()
	return p

static func zone_contact(path,from):
	var p=zone_polygon(path)
	if p.is_empty():return {}
	if Geometry2D.is_point_in_polygon(from,p):return {"point":from,"contact":false}
	var loop=p.duplicate()
	loop.append(loop[0])
	var q=project(loop,from,-1).point
	return {"point":q,"contact":not q.is_equal_approx(from)}

# Ordinary Art/old scenes never scan other artworks for contact.
static func paired_rule(rule):
	return rule.get("mode")==ZONE and rule.get("paired",false) and rule.get("enabled",true)

static func contact_unregister(owner):
	if not is_instance_valid(owner.figure):return
	var id=owner.figure.get_instance_id()
	var entries=contact_figures.get(id,{})
	var key=owner.get_instance_id()
	if not entries.has(key):return
	var record=entries[key]
	var target=record.target.get_ref()
	var prior=record.plan
	entries.erase(key)
	if entries.is_empty():contact_figures.erase(id)
	if prior.get("source_shift",Vector2.ZERO)!=Vector2.ZERO:owner.motion_version+=1
	owner.queue_redraw()
	if is_instance_valid(target):
		if has_delta(prior.get("target_delta",PackedVector2Array())):target.motion_version+=1
		target.queue_redraw()

static func contact_sync(owner):
	if not owner.is_inside_tree() or not is_instance_valid(owner.figure):return
	var rule=owner.effects.get("slide",{})
	var target=owner.slide_guide
	if not paired_rule(rule) or not is_instance_valid(target):
		contact_unregister(owner)
		return
	var id=owner.figure.get_instance_id()
	var key=owner.get_instance_id()
	var entries=contact_figures.get(id,{})
	if entries.has(key):
		if entries[key].target.get_ref()==target:return
		contact_unregister(owner)
		entries=contact_figures.get(id,{})
	entries[key]={"source":weakref(owner),"target":weakref(target),"stamp":[],"plan":{}}
	contact_figures[id]=entries
	owner.queue_redraw()
	target.queue_redraw()

static func contact_record(owner):
	if not is_instance_valid(owner.figure):return {}
	var entries=contact_figures.get(owner.figure.get_instance_id(),{})
	var key=owner.get_instance_id()
	if entries.has(key):return entries[key]
	for entry in entries.values():
		if entry.target.get_ref()==owner:return entry
	return {}

static func has_contact(owner):
	return not contact_record(owner).is_empty()

static func named_shape(art,id):
	if not is_instance_valid(art) or not "document" in art:return null
	var found=null
	for s in art.document.get("shapes",[]):
		if s.svg_id==id:
			if found!=null:return null
			found=s
	return found

static func contact_shape_stamp(s):
	if not is_instance_valid(s) or not s.curve:return []
	var coords=[]
	for i in s.curve.point_count:
		coords.append([s.curve.get_point_position(i),s.curve.get_point_in(i),s.curve.get_point_out(i)])
	return [s.get_instance_id(),s.matrix,s.closed,s.point_ids,coords]

static func contact_stamp(a,b,sa,sb,rule,entries):
	a.refresh_values()
	b.refresh_values()
	var skin=a.skin_owner()
	return [Engine.get_process_frames(),a.global_transform,b.global_transform,contact_shape_stamp(sa),contact_shape_stamp(sb),
		hash(rule),hash(a.parameters),hash(b.parameters),hash(a.effects),hash(b.effects),hash(a.values),hash(b.values),
		hash(a.preview_key),hash(b.preview_key),hash(a.line_preview),hash(b.line_preview),
		a.motion_version,b.motion_version,a.is_visible_in_tree(),b.is_visible_in_tree(),entries.size(),
		hash(skin.field.posed) if skin else 0,b.skin_owner()!=null,a.has_warp(),b.has_warp(),
		hash(a.soft_settings),hash(b.soft_settings),a.has_surface(),b.has_surface(),hash(a.seam_rules),hash(b.seam_rules)]

static func has_delta(points):
	for p in points:
		if not p.is_zero_approx():return true
	return false

static func contact_plan(owner):
	var record=contact_record(owner)
	if record.is_empty():return {}
	var a=record.source.get_ref()
	var b=record.target.get_ref()
	if not is_instance_valid(a) or not is_instance_valid(b) or not b.has_method("contour"):return {"warning":L10n.t("Парная зона: направляющая потеряна.")}
	var rule=a.effects.get("slide",{})
	var sa=named_shape(a,rule.get("source",""))
	var sb=named_shape(b,rule.get("guide",""))
	var entries=contact_figures.get(a.figure.get_instance_id(),{})
	var stamp=contact_stamp(a,b,sa,sb,rule,entries)
	if stamp==record.stamp:return record.plan
	var previous=record.plan
	var next=contact_snapshot(a,b,sa,sb,rule,entries.size())
	record.plan=next
	# Dependent masks and interval seams use motion_version. Update versions
	# only when actual correction changes (including valid->invalid); never
	# once per evaluation/frame. Refresh stamp after bump to prevent repeats.
	var source_change=previous.get("source_shift",Vector2.ZERO)!=next.get("source_shift",Vector2.ZERO)
	var old_target=previous.get("target_delta",PackedVector2Array())
	var new_target=next.get("target_delta",PackedVector2Array())
	var target_change=old_target!=new_target and (has_delta(old_target) or has_delta(new_target))
	if source_change:a.motion_version+=1
	if target_change:b.motion_version+=1
	record.stamp=contact_stamp(a,b,sa,sb,rule,entries) if source_change or target_change else stamp
	# Both consumers use the same snapshot, independent of requester order.
	if previous!=next:
		a.queue_redraw()
		b.queue_redraw()
	return next

static func contact_snapshot(a,b,sa,sb,rule,pairs):
	var invalid={"warning":"","source":a,"target":b,"source_id":rule.get("source",""),"target_id":rule.get("guide","")}
	if pairs!=1:
		invalid.warning=L10n.t("Парная зона: пока только одна пара на Figure.")
		return invalid
	if not paired_rule(rule) or a.slide_guide!=b or not safe(a,b) or not a.is_visible_in_tree() or not b.is_visible_in_tree() or b.effects.has("slide"):
		invalid.warning=L10n.t("Парная зона: конфликт или недоступная направляющая.")
		return invalid
	if not sa or not sb or not sa.curve or not sb.curve or not sb.closed or sa.point_ids.size()!=sa.curve.point_count or sb.point_ids.size()!=sb.curve.point_count or sb.point_ids!=rule.get("target_points",PackedStringArray()):
		invalid.warning=L10n.t("Парная зона: контур или порядок целевых узлов изменился.")
		return invalid
	var seen={}
	for id in sb.point_ids:
		if id=="" or seen.has(id):
			invalid.warning=L10n.t("Парная зона: повтор ID целевого узла.")
			return invalid
		seen[id]=true
	var idx=rule.get("index",-1)
	if idx<0 or idx>=sa.curve.point_count or rule.count!=sa.curve.point_count or sa.point_ids[idx]!=rule.get("anchor_id",""):
		invalid.warning=L10n.t("Парная зона: исходный узел изменился.")
		return invalid
	if b.skin_owner() or a.dynamic(sa) or b.dynamic(sb) or a.has_warp() or b.has_warp() or a.has_surface() or b.has_surface() or not a.seam_rules.is_empty() or not b.seam_rules.is_empty():
		invalid.warning=L10n.t("Парная зона: отключите Warp, мягкий контур, поверхность и стыки; целевая сетка пока не поддержана.")
		return invalid
	var ax=a.global_transform*sa.matrix
	var bx=b.global_transform*sb.matrix
	if absf(ax.determinant())<0.000001 or absf(bx.determinant())<0.000001:
		invalid.warning=L10n.t("Парная зона: нулевой масштаб.")
		return invalid
	# Phase A: both pre-constraint fields. before_slide cannot consult pair state.
	var base_a=solve(a,sa,-1,true)
	var base_b=solve(b,sb,-1,true)
	var source=ax*(a.base_anchors(sa)[idx]+base_a.delta[idx])
	var marks=[]
	var path=bx*b.before_warp(sb,marks,base_b.delta)
	if zone_polygon(path).is_empty() or marks.size()!=path.size():
		invalid.warning=L10n.t("Парная зона: нужна выпуклая замкнутая опора до 512 отсчётов.")
		return invalid
	var duplicate=sb.curve.get_point_position(0)==sb.curve.get_point_position(sb.curve.point_count-1)
	var count=sb.curve.point_count-int(duplicate)
	var weights=PackedFloat32Array()
	weights.resize(count)
	var source_weight=clampf(float(rule.get("source_mobility",100.0))*0.01,0,1)
	var target_weight=clampf(float(rule.get("target_mobility",100.0))*0.01,0,1)
	var target_map=Heat.get_map(b,sb)
	if base_a.rank[idx]>rule.priority:source_weight=0.0
	for i in count:
		var rank=base_b.rank[i]
		if duplicate and i==0:rank=maxi(rank,base_b.rank[-1])
		weights[i]=0.0 if rank>rule.priority else target_weight*(Heat.weight(target_map,i,-1) if not target_map.is_empty() else 1.0)
	# Phase B: one Jacobi-style unilateral projection of that snapshot.
	var computed=ZonePair.solve(path,marks,source,source_weight,weights,count,float(rule.strength)*0.01)
	if computed.is_empty():
		invalid.warning=L10n.t("Парная зона: не удалось сопоставить материал границы.")
		return invalid
	var target_delta=PackedVector2Array()
	target_delta.resize(sb.curve.point_count)
	for i in computed.target_shift:
		var shift=bx.affine_inverse().basis_xform(computed.target_shift[i])
		target_delta[i]=shift
		if i==0 and duplicate:target_delta[-1]=shift
	var proposal=base_b.delta.duplicate()
	for i in proposal.size():proposal[i]+=target_delta[i]
	# No self-intersecting/degenerated target permitted.
	if not computed.target_shift.is_empty() and zone_polygon(bx*b.before_warp(sb,null,proposal)).is_empty():
		invalid.warning=L10n.t("Парная зона: эта поправка нарушит выпуклость опоры; уменьшите силу или смещение.")
		return invalid
	var support=[]
	var target_point=computed.point
	if not computed.support.is_empty():
		var i=computed.support[0]
		var j=computed.support[1]
		var alpha=float(computed.support[2])
		support=[sb.point_ids[i],sb.point_ids[j],alpha]
		target_point+=computed.target_shift.get(i,Vector2.ZERO)*(1.0-alpha)+computed.target_shift.get(j,Vector2.ZERO)*alpha
	return {"warning":"","source":a,"target":b,"source_id":sa.svg_id,"target_id":sb.svg_id,"path":path,
		"start":source,"point":computed.point,"target_point":target_point,"source_shift":computed.source_shift,"target_delta":target_delta,
		"support":support,"contact":computed.contact,"blocked":computed.blocked}

static func ids(owner,s):
	var result=[]
	for id in owner.parameters:
		if owner.parameters[id].tracks.get(s.svg_id,{}) or owner.parameters[id].get("xy_corners",{}).has(s.svg_id):result.append(id)
	# Scene text sorts dictionary keys. Keep unplaced tracks deterministic too.
	result.sort()
	if result.has(Param.MANUAL):
		result.erase(Param.MANUAL)
		result.append(Param.MANUAL)
	var sorted=[]
	for id in owner.effects.get("orders",{}).get(s.svg_id,[]):
		if result.has(id) and not sorted.has(id):sorted.append(id)
	for id in result:
		if not sorted.has(id):sorted.append(id)
	return sorted

static func settings(owner,s,id):
	if id==SEAM:return owner.effects.slide
	return owner.effects.get("rules",{}).get(s.svg_id,{}).get(id,{"enabled":true,"priority":0,"strength":100.0,"mix":false})

static func section(path,lo,hi):
	var lens=[0.0]
	for i in range(1,path.size()):lens.append(lens[-1]+path[i-1].distance_to(path[i]))
	var result=PackedVector2Array()
	for i in range(1,path.size()):
		var a=lens[i-1]
		var b=lens[i]
		var l=maxf(a,lo*lens[-1])
		var h=minf(b,hi*lens[-1])
		if h<=l:continue
		if result.is_empty():result.append(path[i-1].lerp(path[i],(l-a)/(b-a)))
		result.append(path[i-1].lerp(path[i],(h-a)/(b-a)))
	return result

static func project(path,p,travel):
	var distance=0.0
	var lengths=[0.0]
	var best=INF
	var point=path[0]
	for i in range(1,path.size()):
		var q=Geometry2D.get_closest_point_to_segment(p,path[i-1],path[i])
		var d=q.distance_squared_to(p)
		if d<best:
			best=d
			point=q
			distance=lengths[-1]+path[i-1].distance_to(q)
		lengths.append(lengths[-1]+path[i-1].distance_to(path[i]))
	var fraction=distance/maxf(0.000001,lengths[-1])
	if travel>=0:
		fraction=clampf(travel,0,1)
		for i in range(1,path.size()):
			if lengths[i]>=lengths[-1]*fraction and lengths[i]>lengths[i-1]:
				point=path[i-1].lerp(path[i],inverse_lerp(lengths[i-1],lengths[i],lengths[-1]*fraction))
				break
	return {"point":point,"fraction":fraction}

static func solve(owner,s,watch=-1,before_slide=false):
	var n=s.curve.point_count
	var result=PackedVector2Array()
	result.resize(n)
	var trace=[]
	var info={"delta":result,"trace":trace,"warning":"","blocked":false}
	var rank=PackedInt32Array()
	rank.resize(n)
	rank.fill(-1)
	var rows=[]
	var order=ids(owner,s)
	var preview=owner.preview_key.get("id","")
	if preview!="" and owner.preview_key.get("shape")==s.svg_id and not order.has(preview) and owner.parameters.has(preview):order.append(preview)
	for id in order:
		var r=settings(owner,s,id)
		if not r.enabled or r.strength<=0:continue
		var field=Param.shape_sample(owner,s,id)
		if owner.preview_key.get("shape")==s.svg_id and owner.preview_key.get("id")==id:
			for i in owner.preview_key.delta:field[i]+=owner.preview_key.delta[i]
		rows.append([id,r,field])
		for i in n:
			if not field[i].is_zero_approx():rank[i]=maxi(rank[i],r.priority)
	for row in rows:
		var id=row[0]
		var r=row[1]
		for i in n:
			var v=row[2][i]
			if v.is_zero_approx():continue
			var prev=result[i]
			var blocked=r.priority<rank[i]
			if not blocked:
				var k=r.strength*0.01
				result[i]=prev.lerp(v,k) if r.mix else prev+v*k
			if i==watch:trace.append([owner.parameter_name(id),result[i]-prev,blocked])
	if owner.preview_key.get("shape")==s.svg_id and not owner.preview_key.has("id"):
		for i in owner.preview_key.delta:result[i]+=owner.preview_key.delta[i]
	# Apply residuals to the mixed shape before enforcing links and contacts.
	if owner.pose_corrections.has(s.svg_id):
		var previous=result[watch] if watch>=0 and watch<n else Vector2.ZERO
		owner.Corrections.displace(owner,s,result)
		if watch>=0 and watch<n and previous!=result[watch]:
			trace.append([L10n.pair("Поправка позы","Pose correction"),result[watch]-previous,false])
	info.rank=rank
	if before_slide:return info
	var pair=contact_plan(owner) if has_contact(owner) else {}
	if not pair.is_empty() and pair.get("target")==owner and pair.get("target_id")==s.svg_id and pair.get("warning","")=="" and pair.has("target_delta"):
		for i in n:
			var change=pair.target_delta[i]
			result[i]+=change
			if i==watch and not change.is_zero_approx():trace.append([L10n.t("Парная зона · опора"),change,false])
		info.contact=pair.contact
		info.support=pair.support
		return info
	var rule=owner.effects.get("slide",{})
	if rule.is_empty() or rule.source!=s.svg_id or not rule.enabled or rule.strength<=0:return info
	if n!=rule.count or rule.index<0 or rule.index>=n:
		info.warning=L10n.t("Изменилось число узлов. Назначьте шов заново.")
		return info
	var paired=paired_rule(rule)
	if paired and (pair.is_empty() or pair.get("warning","")!=""):
		info.warning=pair.get("warning",L10n.t("Парная зона: связь недоступна."))
		return info
	var guide={"path":pair.path} if paired else guide_data(owner)
	var path=guide.get("path",PackedVector2Array())
	if path.size()<2:
		if rule.mode==MESH:
			info.warning=L10n.t("Сетка или её топология изменились. Снимите и назначьте крепление заново.")
			return info
		info.warning=L10n.t("Направляющая недоступна или замкнут цикл.")
		return info
	var xf=owner.global_transform*s.matrix
	if absf(xf.determinant())<0.000001:return info
	var idx=rule.index
	if rule.has("anchor_id") and (s.point_ids.size()!=n or s.point_ids[idx]!=rule.anchor_id):
		info.warning=L10n.t("Узел шва изменился. Проверьте назначение.")
		return info
	var travel=owner.parameter_value("slide",owner.slide_position)/100.0
	var base=owner.base_anchors(s)
	var from=xf*(base[idx]+result[idx])
	var shift=Vector2.ZERO
	if rule.mode==2:
		var body=xf*owner.before_warp(s,null,result)
		if path[0].is_equal_approx(path[-1]):path.resize(path.size()-1)
		if body.size() and body[0].is_equal_approx(body[-1]):body.resize(body.size()-1)
		var track=Convex.route(path,body) if s.closed and path.size()*body.size()<=100000 else {}
		if track.is_empty():
			info.warning=L10n.t("Для контакта нужны две замкнутые выпуклые формы до 100 000 пар вершин.")
			return info
		var t=lerpf(rule.lo,rule.hi,travel)*0.01
		shift=Convex.sample(track,t,0,0,0).offset
		path=Transform2D(0.0,from)*track.points
	elif rule.mode in [POINT,MESH]:
		if not guide.has("point"):return info
		shift=guide.point-from
	elif rule.mode==ZONE:
		if paired:
			# Strength already factored into shared plan; preserve existing
			# radius/temperature propagation and priority on source.
			shift=pair.source_shift/maxf(rule.strength*0.01,0.000001)
			info.contact=pair.contact
			info.support=pair.support
			info.guide_start=pair.point
			info.guide_end=pair.target_point
		else:
			var contact=zone_contact(path,from)
			if contact.is_empty():
				info.warning=L10n.t("Зона требует выпуклого замкнутого контура (до 512 отсчётов).")
				return info
			shift=contact.point-from
			info.contact=contact.contact
	else:
		path=section(path,rule.lo*0.01,rule.hi*0.01)
		if path.size()<2:
			info.warning=L10n.t("Слишком короткий путь.")
			return info
		var sample=project(path,from,-1 if rule.mode==0 else travel)
		shift=sample.point-from
	if rule.mode in [0,1,POINT] and (WarpLink.active(owner) or WarpLink.active(owner.slide_guide)):
		var source=WarpLink.new()
		var target=WarpLink.new()
		var corrected=Vector2.INF
		if source.prepare(owner,s) and target.prepare(owner.slide_guide,guide.shape):
			var destination=target.forward(from+shift)
			if destination.is_finite():corrected=source.preimage(destination,from+shift)
			if corrected.is_finite():
				shift=corrected-from
				info.warp_end=destination
				info.warp_target=target
				info.warp_source=source
		if not corrected.is_finite():
			info.warp_fallback=true
			info.warning=L10n.pair("Связь оставлена до Warp. Проверьте сетку, маску влияния, поверхность и стыки.","Link kept before Warp. Check the grid, influence mask, surface and stitches.")
	info.path=path
	info.start=from
	info.end=from+pair.source_shift if paired else from+shift
	var local=xf.affine_inverse().basis_xform(shift)
	var count=n-int(s.closed and s.curve.get_point_position(0)==s.curve.get_point_position(n-1))
	var rigid=rule.mode==2
	var locked=rank[idx]>rule.priority
	if rigid:
		for value in rank:
			if value>rule.priority:locked=true
	var profile={} if rigid else Heat.get_map(owner,s)
	if not profile.is_empty():
		info.line=profile
		info.before=result.duplicate()
		info.anchor=idx
		info.shift=Vector2.ZERO if locked else local*rule.strength*0.01
		info.gates=[]
		for level in rank:info.gates.append(float(level<=rule.priority))
	for i in n:
		var distance=absi(i-idx)
		if s.closed:distance=mini(distance,count-distance)
		var w=1.0 if rigid else 1.0-smoothstep(0.0,rule.radius+1.0,float(distance))
		if not profile.is_empty():w=Heat.weight(profile,i,idx)
		if w<=0:continue
		var blocked=locked or rank[i]>rule.priority
		var change=Vector2.ZERO if blocked else local*w*rule.strength*0.01
		result[i]+=change
		if i==watch:trace.append([L10n.t("Шов"),change,blocked])
	if locked:info.warning=L10n.t("Источник закреплён ключом; опора может уступить.") if paired else L10n.t("Шов уступил ключу с более высоким приоритетом.")
	elif rigid and rule.strength<100:info.warning=L10n.t("Неполная сила допускает зазор или пересечение. Для контакта задайте 100%.")
	if paired and pair.blocked:info.warning=L10n.t("Обе стороны удерживаются; поправка равна нулю.")
	info.blocked=locked or (paired and pair.blocked)
	return info

