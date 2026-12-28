@tool
extends RefCounted
const L10n = preload("localization.gd")

const MaterialEdit=preload("material_edit.gd")
const Heat=preload("../runtime/line_heat.gd")
const Contour=preload("contour.gd")
const Relief=preload("../runtime/relief.gd")
const Art=preload("../runtime/art.gd")

# Coordinates of corresponding material landmarks before and after the edit.
var old_marks=[]
var new_marks=[]
var blends={}
var inserted=-1
var split_at=0.0
var removed=-1
var source_a=0
var source_b=0
var fraction=0.0

func material_position(x,from,to):
	if from.is_empty():return x
	if x<=from[0]:return to[0]
	for i in range(1,from.size()):
		if x<=from[i]:return remap(x,from[i-1],from[i],to[i-1],to[i])
	return to[-1]+x-from[-1]

static func segment_length(c,j):
	var k=(j+1)%c.point_count
	var seg=Curve2D.new()
	seg.add_point(c.get_point_position(j),Vector2.ZERO,c.get_point_out(j))
	seg.add_point(c.get_point_position(k),c.get_point_in(k))
	return seg.get_baked_length()

func split(host,art,s,j,t):
	var result=subdivide(s,j,t)
	if result is String:return result
	return commit(host,art,result,L10n.t("Вставить узел"))

func subdivide(s,j,t):
	if j<0 or j>=Heat.count(s) or t<=0.001 or t>=0.999:return L10n.t("Выберите место между узлами.")
	var next=Contour.copy_shape(s)
	var c=next.curve
	var k=(j+1)%c.point_count
	var a=c.get_point_position(j)
	var d=c.get_point_position(k)
	var b=a+c.get_point_out(j)
	var z=d+c.get_point_in(k)
	var u=a.lerp(b,t)
	var v=b.lerp(z,t)
	var w=z.lerp(d,t)
	var l=u.lerp(v,t)
	var r=v.lerp(w,t)
	var p=l.lerp(r,t)
	c.set_point_out(j,u-a)
	c.set_point_in(k,w-d)
	inserted=j+1
	split_at=t
	c.add_point(p,l-p,r-p,inserted)
	next.point_ids=next.point_ids.duplicate()
	next.point_ids.insert(inserted,next.new_point_id())
	source_a=j
	source_b=k
	var left=segment_length(c,j)
	var right=segment_length(c,j+1)
	if minf(left,right)<0.001:return L10n.t("Слишком близко к соседнему узлу.")
	fraction=left/(left+right)
	old_marks=[j,j+fraction,j+1]
	new_marks=[j,j+1,j+2]
	if j>0:
		old_marks.push_front(0)
		new_marks.push_front(0)
	return next

func erase(host,art,s,i,allow_shape_change=false):
	var n=Contour.count(s)
	if n<=(3 if s.closed else 2):return L10n.t("Недостаточно узлов для удаления.")
	if i<0 or i>=n:return L10n.t("Выберите узел.")
	if i==0 or (not s.closed and i==n-1):return L10n.t("Начало и конец защищены. Можно удалить промежуточный узел.")
	var rule=art.effects.get("slide",{})
	if rule.get("source")==s.svg_id and rule.index==i:return L10n.t("Здесь шов. Сначала перенесите его на другой узел.")
	for param in art.parameters.values():
		for values in param.tracks.get(s.svg_id,{}).values():
			if i<values.size() and not values[i].is_zero_approx():return L10n.t("Узел участвует в ключе. Чтобы не потерять поправку, оставьте его.")
	var recovered=MaterialEdit.reconstruct(s,i)
	if recovered.is_empty() and not allow_shape_change:
		return L10n.pair("Удаление изменит форму сегмента. Подтвердите правку.","Removing this point changes the curve. Confirm the edit.")
	removed=i
	var next=Contour.copy_shape(s)
	if recovered:
		next.curve.set_point_out(i-1,recovered.out)
		next.curve.set_point_in((i+1)%s.curve.point_count,recovered["in"])
	next.curve.remove_point(i)
	next.point_ids=next.point_ids.duplicate()
	next.point_ids.remove_at(i)
	var a=segment_length(s.curve,i-1)
	var b=segment_length(s.curve,i)
	if minf(a,b)<0.001:return L10n.t("Проверьте совпадающие узлы.")
	old_marks=[i-1,i,i+1]
	new_marks=[i-1,i-1+a/(a+b),i]
	if i>1:
		old_marks.push_front(0)
		new_marks.push_front(0)
	return commit(host,art,next,L10n.t("Удалить узел"))

func prepend(host,art,next,title):
	old_marks=[0,next.curve.point_count-2]
	new_marks=[1,next.curve.point_count-1]
	return commit(host,art,next,title)

func transfer_map(m,next):
	var out=Heat.create(next,{})
	for key in ["path_value","whole_path"]:
		if m.has(key):out[key]=m[key]
	var old_end=m.starts.size()-1
	for i in out.knots.size():
		var u=clampf(material_position(out.knots[i],new_marks,old_marks),0,old_end)
		var j=mini(floori(u),old_end-1)
		var pos=lerpf(m.starts[j],m.starts[j+1],u-j)
		var k=mini(floori(pos),m.weights.size()-2)
		out.weights[i]=lerpf(m.weights[k],m.weights[k+1],pos-k)
	if next.closed:out.weights[-1]=out.weights[0]
	for pin in m.pins:
		var t=material_position(m.knots[pin],old_marks,new_marks)
		var j=mini(floori(t),out.starts.size()-2)
		var idx=roundi(lerpf(out.starts[j],out.starts[j+1],t-j))
		if next.closed and idx==out.weights.size()-1:idx=0
		if out.pins.has(idx):return {}
		out.pins[idx]=m.pins[pin]
	return out

func commit(host,art,next,title):
	if host.group_keys.active:return host.group_keys.lock_reason()
	if host.workspace.layers.protected(art):return L10n.t("Рисунок защищён или скрыт.")
	if art.symbol and not art.symbol_master:return L10n.t("Откройте оригинал в библиотеке или отвяжите экземпляр.")
	var targets=[art]
	if art.symbol:
		for member in art.symbol_members():
			if member==art:continue
			if member.symbol_master:return L10n.t("Два оригинала. Отвяжите лишний в библиотеке.")
			if member.owner!=EditorInterface.get_edited_scene_root():return L10n.t("Недоступен экземпляр вложенной сцены.")
			if host.workspace.layers.protected(member):return L10n.t("Связанный экземпляр защищён или скрыт.")
			var shapes=art.document.shapes
			if member.document.shapes.size()!=shapes.size():return L10n.t("Разные контуры у ")+str(member.name)
			for i in shapes.size():
				var peer=member.document.shapes[i]
				if peer.svg_id!=shapes[i].svg_id or peer.point_ids!=shapes[i].point_ids or peer.closed!=shapes[i].closed:
					return L10n.t("Проверьте контур ")+str(member.name)
			targets.append(member)
	var plans=[]
	next.ensure_ids()
	for node in targets:
		var changes=prepare(node,next)
		if changes is String:return str(node.name)+" · "+changes
		plans.append(changes)
	var h=host.get_undo_redo()
	h.create_action(title,UndoRedo.MERGE_DISABLE,art)
	for i in targets.size():
		for prop in plans[i]:
			h.add_do_property(targets[i],prop,plans[i][prop])
			h.add_undo_property(targets[i],prop,targets[i].get(prop))
	h.commit_action()
	return ""

func transfer_surface(data,s,next):
	# Remap the original samples instead of deriving a new cage from a
	# possibly posed/warped drawing. Keep the rest loop and paint intact.
	if data.get("ids")!=s.point_ids or not Relief.valid_marks(data,Heat.count(s)):return {}
	if not next.closed or old_marks.is_empty() or (inserted<0 and removed<0):return {}
	var prior=data.get("control_marks")
	var positions=PackedFloat64Array()
	for i in data.controls.size():
		var u=i*0.25 if prior==null else prior[i]
		positions.append(material_position(u,old_marks,new_marks))
	var result=data.duplicate()
	result.ids=next.point_ids.duplicate()
	result.control_marks=positions
	if not Relief.valid_marks(result,Heat.count(next)):return {}
	return result

func prepare(art,next):
	var s=null
	for item in art.document.get("shapes",[]):
		if item.svg_id==next.svg_id:s=item
	next.ensure_ids()
	var updates={"document":Contour.replace(art.document,next)}
	if s and (s.point_ids!=next.point_ids or s.curve.point_count!=next.curve.point_count or s.closed!=next.closed):
		if art.has_method("paired_target") and art.paired_target(s):return L10n.t("Опора парной зоны: сначала отключите парный режим, затем измените топологию.")
		var id=s.svg_id
		var n=s.curve.point_count
		if "branch_rules" in art and inserted<0 and removed<0 and art.branch_rules.any(func(r):return id==r.limb):
			return L10n.pair("Сначала отсоедините ветвь от ствола.","Detach the branch from the stem first.")
		if s.point_ids.size()!=n or next.point_ids.size()!=next.curve.point_count:return L10n.t("Несовместимые ID узлов.")
		for anchor in s.point_ids:
			if not next.point_ids.has(anchor) and art.references_anchor(s,anchor):return L10n.t("Узел закреплён в стыке. Сначала измените границы стыка.")
		var correction_paths=art.pose_corrections.get(id,[])
		if not correction_paths.is_empty():
			# A correction stores stable point IDs, but offsets are blended over
			# the *posed* segment arc and may also change its length via tangents.
			# Without an exact transfer for both, preserve the saved result.
			var affected=[]
			if inserted>=0:
				affected=[s.point_ids[source_a],s.point_ids[source_b]]
			elif removed>=0:
				affected=[s.point_ids[removed-1],s.point_ids[removed],s.point_ids[(removed+1)%n]]
			else:return L10n.pair("Контур использует поправки позы. Сначала снимите их.","Path uses pose corrections. Remove them first.")
			for record in correction_paths:
				for point_id in record.points:
					if point_id in affected or not next.point_ids.has(point_id):return L10n.pair("Этот участок используется в поправке позы. Сначала снимите поправку.","This segment is used in a pose correction. Remove that correction first.")
		if "relief" in art and art.relief.get("shape")==id:
			var surface=transfer_surface(art.relief,s,next)
			if not surface:
				return L10n.pair("Не удалось сохранить опоры поверхности. Проверьте привязку в «Поверхности».","Cannot preserve surface anchors. Check the binding in Surface.")
			updates.relief=surface
		var material_error=MaterialEdit.rest(self,s,next)
		if material_error!="":return material_error
		# Fractional fork anchors are material coordinates, not screen coordinates.
		# Map through the same split/removal landmarks used for width profiles.
		var forks=art.branch_rules.duplicate(true)
		var fork_changed=false
		for fork in forks:
			if fork.stem!=id or not fork.has("anchor_fraction"):continue
			if old_marks.is_empty():return L10n.pair("Сначала отсоедините развилку.","Detach fractional fork before replacing topology.")
			var marker=Art.Branch.anchor_mark(s,fork)
			if marker<0:return L10n.pair("Проверьте развилку.","Check the fork anchor.")
			var u=clampf(material_position(marker,old_marks,new_marks),0,next.curve.point_count-1)
			if absf(roundf(u)-u)<0.00001:u=roundf(u)
			fork.anchor=next.point_ids[floori(u)]
			fork.anchor_fraction=u-floorf(u)
			fork_changed=true
		if fork_changed:updates.branch_rules=forks
		var params=art.parameters.duplicate(true)
		var effects=art.effects.duplicate(true)
		var patch=art.patch_rule.duplicate(true)
		var lookup=[]
		for token in next.point_ids:lookup.append(s.point_ids.find(token))
		for param in params.values():
			var line_keys=param.get("line_keys",{}).get(id,{})
			for frame in line_keys:
				var style_key=line_keys[frame]
				var style_error=MaterialEdit.transfer(self,s,next,style_key.get("line_style",{}),style_key.get("width_profile",{}))
				if style_error!="":return style_error
			var xy_error=MaterialEdit.xy(self,s,next,param.get("xy_corners",{}).get(id,{}))
			if xy_error!="":return xy_error
			var handles=param.get("bezier",{}).get(id,{})
			var original_handles=handles.duplicate()
			for frame in handles:
				var previous=handles[frame]
				if previous.size()!=n*2:return L10n.t("Проверьте ключи ручек Безье.")
				for idx in n:
					if idx not in lookup and (previous[idx*2]!=Vector2.ZERO or previous[idx*2+1]!=Vector2.ZERO):return L10n.t("Узел участвует в ключе ручек.")
				var mapped=PackedVector2Array()
				for idx in lookup:
					mapped.append(previous[idx*2] if idx>=0 else Vector2.ZERO)
					mapped.append(previous[idx*2+1] if idx>=0 else Vector2.ZERO)
				handles[frame]=mapped
			var centers=param.get("bezier_centers",{}).get(id,{})
			var original_centers=centers.duplicate()
			for frame in centers:
				var prior=centers[frame]
				if prior.size()!=n:return L10n.t("Проверьте ключи ручек Безье.")
				var moved=PackedVector2Array()
				for idx in n:
					if idx not in lookup and not prior[idx].is_zero_approx():return L10n.t("Узел участвует в ключе ручек.")
				for idx in lookup:moved.append(prior[idx] if idx>=0 else Vector2.ZERO)
				centers[frame]=moved
			var keys=param.tracks.get(id,{})
			for key in keys:
				var prior=keys[key]
				if prior.size()!=n:return L10n.t("У ключа нарушена привязка. Правка отменена.")
				for index in n:
					if not lookup.has(index) and not prior[index].is_zero_approx():return L10n.t("Узел участвует в ключе.")
				var values=PackedVector2Array()
				for i in lookup.size():
					if lookup[i]>=0:values.append(prior[lookup[i]])
					elif blends.has(i):
						var mix=blends[i]
						values.append(prior[mix[0]].lerp(prior[mix[1]],mix[2]))
					elif i==inserted:values.append(prior[source_a].lerp(prior[source_b],fraction))
					elif next.closed and i==lookup.size()-1:values.append(prior[0])
					elif i==0:values.append(prior[0])
					elif i==lookup.size()-1:values.append(prior[-1])
					else:values.append(Vector2.ZERO)
				if inserted>=0:
					var cubic=param.get("cubic_keys",{}).get(id,{}).has(key) and not art.skin_owner() and not art.effects and not art.FX.has_contact(art)
					if cubic or original_handles.has(key) or original_centers.has(key):
						var mapped=handles.get(key,PackedVector2Array())
						var shift=centers.get(key,PackedVector2Array())
						MaterialEdit.split_key(self,prior,original_handles.get(key,PackedVector2Array()),values,mapped,cubic,original_centers.get(key,PackedVector2Array()),shift)
						if shift.size():
							if not param.has("bezier_centers"):param.bezier_centers={}
							if not param.bezier_centers.has(id):param.bezier_centers[id]=centers
							centers[key]=shift
						if not param.has("bezier"):param.bezier={}
						if not param.bezier.has(id):param.bezier[id]=handles
						handles[key]=mapped
				keys[key]=values
		var rule=effects.get("slide",{})
		if rule.get("source")==id:
			if rule.count!=n or not lookup.has(rule.index) or rule.index<0 or rule.index>=n:return L10n.t("Не удалось сохранить точку шва.")
			if rule.has("anchor_id") and rule.anchor_id!=s.point_ids[rule.index]:return L10n.t("Проверьте привязку шва.")
			rule.index=lookup.find(rule.index)
			rule.count=lookup.size()
			rule.anchor_id=next.point_ids[rule.index]
		for key in ["line_maps","line_physics","line_warp","line_bones"]:
			var maps=effects.get(key,{})
			if not maps.has(id):continue
			var old=maps[id]
			if old.count!=n or old.closed!=s.closed:return L10n.t("Карта линии не соответствует контуру.")
			var result=transfer_map(old,next)
			if result.is_empty():return L10n.t("Два крепления совпадут. Правка отменена.")
			if key=="line_bones":
				result.channels={}
				for bone in old.channels:
					var src=old.duplicate()
					src.weights=old.channels[bone]
					result.channels[bone]=transfer_map(src,next).weights
			maps[id]=result
		for rule_patch in [patch]+patch.get("additional",[]):
			if rule_patch.get("source")!=id:continue
			if rule_patch.count!=n:return L10n.t("Проверьте разметку автопатча.")
			for i in rule_patch.spans.size():
				var span=rule_patch.spans[i]
				rule_patch.spans[i]=Vector3(material_position(span.x,old_marks,new_marks),material_position(span.y,old_marks,new_marks),span.z)
			rule_patch.count=lookup.size()
			rule_patch.closed=next.closed
		updates.parameters=params
		updates.effects=effects
		updates.patch_rule=patch
	return updates

