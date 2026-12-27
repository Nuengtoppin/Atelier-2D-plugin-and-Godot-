@tool
extends RefCounted
const L10n = preload("localization.gd")

const G=preload("gizmos.gd")
const C=preload("contour.gd")
const T=preload("topology.gd")
const Param=preload("../runtime/parameter.gd")
const Tangents=preload("../runtime/pose_tangents.gd")
const LineSkin=preload("../runtime/line_skin.gd")
const Heat=preload("../runtime/line_heat.gd")

const Correction=preload("pose_correction.gd")

enum { REST, BASE, KEY, CORRECTION }
var mode=REST
var token=""
var message=""
var owner_id=0
var held={}
var hover=[]
var ghost=PackedVector2Array()

func drivers(a,s=null):
	var list=[]
	if mode==CORRECTION and s:
		a.refresh_values()
		list=Correction.capture(a,s).axes.keys()
		if list.is_empty():
			token=""
			return list
	else:
		for id in a.parameters:
			if id!=Param.MANUAL and is_instance_valid(Param.find_source(a.figure,id)):list.append(id)
		list.append(Param.MANUAL)
	if owner_id!=a.get_instance_id() or token not in list:
		owner_id=a.get_instance_id()
		token=list[0]
		for id in list:
			if not is_zero_approx(value(a,id)):
				token=id
				break
	return list

func value(a,id):
	if id==Param.MANUAL:return a.manual_value
	var src=Param.find_source(a.figure,id)
	return Param.source_value(src) if is_instance_valid(src) else 0.0

func source_name(a,id):
	return a.parameters.get(id,{}).get("title",L10n.t("Вручную") if id==Param.MANUAL else id)

func set_value(n,x):
	var a=n.art
	if token=="" or not is_instance_valid(a) or n.drag or not n.usable() or n.host.workspace.layers.pose_lock_reason()!="":return
	var src=a if token==Param.MANUAL else Param.find_source(a.figure,token)
	if not is_instance_valid(src) or (src is Node2D and n.host.workspace.layers.protected(src)):return
	var prop="manual_value" if src==a else "rotation" if src is Bone2D else "value"
	var next=src.rest.get_rotation()+deg_to_rad(x) if src is Bone2D else x
	n.host.change(src,prop,src.get(prop),next,L10n.t("Поза · ")+source_name(a,token))
	n.host.rig.solve()
	a.refresh_values()
	message=""
	n.host.redraw_atelier()

func reason(n,s):
	var a=n.art
	if not a is G.Art or not is_instance_valid(a.figure):return L10n.t("Выберите рисунок Figure")
	if n.host.workspace.layers.pose_lock_reason()!="" or n.host.rig.has_preview():return L10n.t("Завершите предпросмотр позы")
	if a.symbol and not a.symbol_master:return L10n.t("Откройте оригинал символа")
	if not a.preview_key.is_empty() or not a.driven.is_empty():return L10n.t("Остановите воспроизведение")
	if s.point_ids.size()!=s.curve.point_count or absf(n.matrix().determinant())<0.000001:return L10n.t("Проверьте ID и масштаб")
	if a.dynamic(s) or a.has_surface():return L10n.t("Динамика или поверхность · только просмотр")
	if a.effects.get("slide",{}).get("source")==s.svg_id or a.paired_target(s):return L10n.t("Контактный шов · только просмотр")
	for rule in a.seam_rules:
		if rule.get("source")==s.svg_id and rule.get("enabled",true):return L10n.t("Стык управляет контуром · только просмотр")
	if a.masked(s):return L10n.t("Маска · только просмотр")
	if mode==CORRECTION and a.live_branches().any(func(rule):return rule.limb==s.svg_id):return L10n.pair("Развилка управляет концом · только просмотр","Fork controls the endpoint · preview only")
	var skin=a.skin_owner()
	if skin and (not skin.field or not skin.field.valid):return L10n.t("Сетка не готова")
	if mode==CORRECTION:
		var ids={}
		for id in s.point_ids:
			if id=="" or ids.has(id):return L10n.t("Проверьте ID и масштаб")
			ids[id]=true
		return Correction.blocker(Correction.capture(a,s))
	if mode==KEY:
		var x=value(a,token)
		if is_zero_approx(x):return L10n.pair("Нейтраль защищена · выберите другую позу","Neutral is protected · choose another pose")
		if absf(x-roundf(x))>0.001:return L10n.t("Укажите целую позицию ключа")
		if not a.effects.get("rules",{}).get(s.svg_id,{}).is_empty():return L10n.t("Для ключей с приоритетами используйте «Движение»")
	return ""

# Control vectors follow the skin + Warp map. The anchor
# itself always comes from the actual contour with material landmarks.
func mapped(a,s,i,p,offset,skin,bones,mask):
	if skin:
		var xf=skin.global_transform.affine_inverse()*a.global_transform*s.matrix
		var q=xf.affine_inverse()*skin.field.map(xf*p)
		p=LineSkin.position(bones,skin.field,xf,p,q,i) if bones else q
	p+=offset
	if a.has_warp():
		var xf=(a.warp_space.global_transform*a.warp.basis).affine_inverse()*a.global_transform*s.matrix
		var gain=a.parameter_value("warp",100.0)*0.01
		if mask:gain*=Heat.weight(mask,float(i))
		var v=xf*p
		p=xf.affine_inverse()*v.lerp(a.warp.map(v),gain)
	return p

func geometry(n,s):
	var a=n.art
	var marks=[]
	var path=n.matrix()*a.contour(s,marks)
	var anchors={}
	for i in mini(path.size(),marks.size()):
		var k=roundi(marks[i])
		if absf(marks[i]-k)<0.00001:anchors[k]=path[i]
	var c=a.pose_curve(s)
	var items=[]
	var offsets=a.offsets(s)
	var skin=a.skin_owner()
	if skin and (not skin.field or not skin.field.valid):skin=null
	var bones=LineSkin.available(a,s) if skin else {}
	var mask=Heat.get_map(a,s,"warp") if a.has_warp() else {}
	for i in c.point_count:
		var idx=0 if i==c.point_count-1 and C.joined(s) else i
		if not anchors.has(idx):continue
		var center=anchors[idx]
		if i==idx:items.append([i,0,center,center])
		var offset=offsets[i]+a.pose_draft.get("delta",{}).get(i,Vector2.ZERO)
		var p=c.get_point_position(i)
		var base=mapped(a,s,i,p,offset,skin,bones,mask)
		for part in [1,2]:
			if part==1 and i==0 or part==2 and i==c.point_count-1:continue
			var v=c.get_point_in(i) if part==1 else c.get_point_out(i)
			if v.is_zero_approx() and not (held and held.i==i and held.part==part):continue
			var q=mapped(a,s,i,p+v,offset,skin,bones,mask)
			items.append([i,part,center+n.matrix().basis_xform(q-base),center])
	return {"items":items,"path":path,"anchors":anchors}

func draw(n,o,s):
	var a=n.art
	var g=geometry(n,s)
	if held:G.path(o,ghost,Color(G.IDLE,0.65),1.0)
	var tone=G.ACTIVE if mode==CORRECTION else G.LINK if mode==KEY else G.OK
	G.path(o,g.path,tone,1.8)
	G.draw_controls(o,g.items,n.selection,[],hover,not held.is_empty())
	var label=L10n.t("В позе · ")+(L10n.t("Ключ") if mode==KEY else L10n.t("Основа"))
	if mode==CORRECTION:label=L10n.pair("Поправка позы","Pose correction")
	var entries=[[tone,label,true]]
	var why=reason(n,s)
	if mode==CORRECTION and why=="":
		entries.append([G.HOT,L10n.pair("Тяните узел или ручку · Esc отменяет","Drag a point or handle · Esc cancels"),false])
	elif mode!=CORRECTION and token!="":
		var src=Param.find_source(a.figure,token)
		var caption=src.caption() if src is Param.Shared else str(value(a,token))
		entries.append([G.HOT,source_name(a,token)+" · "+caption,false])
	if n.selection:entries.append([G.ACTIVE,L10n.t("Узел ")+str(n.selection[0]%C.count(s)+1),true])
	if why!="":entries.append([G.BAD,why,false])
	elif message!="":entries.append([G.IDLE,message,false])
	G.legend(o,entries)

func begin(n,s,e):
	var a=n.art
	a.refresh_values()
	drivers(a,s)
	var g=geometry(n,s)
	var hit=G.nearest(g.items,e.position)
	if not hit:return false
	var i=hit[0]
	var part=hit[1]
	if e.alt_pressed and not part:
		part=1 if e.ctrl_pressed else 2
		if part==1 and i==0 and C.joined(s):i=s.curve.point_count-1
		if part==1 and i==0 or part==2 and i==s.curve.point_count-1:return true
	n.reset_detail()
	n.selection=[i,part]
	message=reason(n,s)
	if message!="":return true
	ghost=g.path
	var curve=a.pose_curve(s)
	var pos=curve.get_point_position(i) if not part else curve.get_point_in(i) if part==1 else curve.get_point_out(i)
	held={"a":a,"s":s,"i":i,"part":part,"curve":curve,"start":pos,"pos":pos,
		"mouse":e.position,"handle":hit[2],"x":value(a,token),"token":token,
		"xf":n.matrix(),"doc":a.document,"params":a.parameters,"valid":true}
	if mode==CORRECTION:
		held.capture=Correction.capture(a,s)
		held.records=a.pose_corrections
		held.radius=n.host.edit_screen.corrections.next_radius
	n.drag=self
	a.pose_draft={"shape":s,"curve":curve.duplicate(),"delta":{}}
	return true

func current(n):
	if not held or not is_instance_valid(held.a) or n.art!=held.a:return false
	var a=held.a
	if held.has("capture"):
		a.refresh_values()
		if mode!=CORRECTION or not is_same(a.pose_corrections,held.records) or held.capture!=Correction.capture(a,held.s):return false
	return is_same(a.document,held.doc) and is_same(a.parameters,held.params) and n.active>=0 and n.active<a.document.shapes.size() and a.document.shapes[n.active]==held.s and token==held.token and is_equal_approx(value(a,token),held.x) and n.matrix().is_equal_approx(held.xf) and not n.host.workspace.layers.protected(a) and reason(n,held.s)==""

func trial(n,p):
	var h=held
	var draft=h.a.pose_draft
	var c=draft.curve
	var i=h.i
	if h.part==0:
		if mode==BASE:
			c.set_point_position(i,p)
			if i==0 and C.joined(h.s):c.set_point_position(c.point_count-1,p)
		else:
			draft.delta[i]=p-h.start
			if i==0 and C.joined(h.s):draft.delta[c.point_count-1]=p-h.start
	else:
		var incoming=h.part==1
		if incoming:c.set_point_in(i,p)
		else:c.set_point_out(i,p)
		var mate=i
		if C.joined(h.s) and i in [0,c.point_count-1]:mate=0 if incoming else c.point_count-1
		var old=h.curve.get_point_out(mate) if incoming else h.curve.get_point_in(mate)
		if n.tangents.selected!=0 and (incoming and mate<c.point_count-1 or not incoming and mate>0):
			var other=-p if n.tangents.selected==2 else -p.normalized()*old.length()
			if incoming:c.set_point_out(mate,other)
			else:c.set_point_in(mate,other)
	var g=geometry(n,h.s)
	for item in g.items:
		if item[0]==i and item[1]==h.part:return item[2]
	return Vector2.INF

# Numerical inverse in pixels. All trials use the non-serialized draft.
func move(n,mouse):
	if not current(n):
		cancel(n)
		message=L10n.t("Поза изменилась · отменено")
		return
	var target=held.handle+(mouse-held.mouse)
	var p=held.pos
	var valid=false
	for step in 9:
		var q=trial(n,p)
		if not q.is_finite():break
		if q.distance_to(target)<0.1:
			valid=true
			break
		var eps=0.1
		var dx=(trial(n,p+Vector2(eps,0))-q)/eps
		var dy=(trial(n,p+Vector2(0,eps))-q)/eps
		var jac=Transform2D(dx,dy,Vector2.ZERO)
		if not jac.is_finite() or jac.determinant()*held.xf.determinant()<=0 or absf(jac.determinant())<0.000001:break
		var dp=jac.affine_inverse().basis_xform(target-q)
		if not dp.is_finite() or dp.length()>10000:break
		p+=dp
	if valid:held.pos=p
	else:trial(n,held.pos)
	held.valid=valid
	message="" if valid else L10n.t("Недостижимо · правка не запишется")
	held.a.queue_redraw()
	n.host.redraw_atelier()

func cancel(n):
	if held and is_instance_valid(held.a):
		held.a.pose_draft={}
		held.a.queue_redraw()
	held={}
	n.drag=null
	hover=[]
	n.host.redraw_atelier()

func finish(n):
	if not current(n) or not held.valid or held.start.is_equal_approx(held.pos):
		cancel(n)
		return
	var h=held
	var draft=h.a.pose_draft
	var extra={}
	for i in h.curve.point_count:
		var left=draft.curve.get_point_in(i)-h.curve.get_point_in(i)
		var right=draft.curve.get_point_out(i)-h.curve.get_point_out(i)
		if left!=Vector2.ZERO:extra[2*i]=left
		if right!=Vector2.ZERO:extra[2*i+1]=right
	cancel(n)
	if mode==CORRECTION:
		message=Correction.commit(n,h,draft.delta,extra)
	elif mode==KEY:
		var data=Tangents.write(h.a,h.s,h.token,roundi(h.x),draft.delta,extra)
		n.host.change(h.a,"parameters",h.a.parameters,data,L10n.t("Ключ Безье · ")+str(h.x))
		message=L10n.t("Ключ записан")
	else:
		var next=C.copy_shape(h.s)
		if not h.part:C.change(next,h.i,"anchor",h.pos,false)
		for k in extra:
			var i=int(k/2)
			if k%2:next.curve.set_point_out(i,next.curve.get_point_out(i)+extra[k])
			else:next.curve.set_point_in(i,next.curve.get_point_in(i)+extra[k])
		var error=T.new().commit(n.host,h.a,next,L10n.t("Основа в позе"))
		message=error if error!="" else L10n.t("Основа изменена")
	n.host.redraw_atelier()

func input(n,s,e):
	if held:
		if e is InputEventMouseMotion:move(n,e.position)
		elif e is InputEventMouseButton:
			if e.button_index==1 and not e.pressed:
				move(n,e.position)
				if held:finish(n)
			elif e.button_index==2 and e.pressed:cancel(n)
		elif e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:cancel(n)
		return true
	if e is InputEventMouseMotion:
		hover=G.nearest(geometry(n,s).items,e.position).slice(0,2)
		return false
	if e is InputEventMouseButton and e.pressed and e.button_index==1:return begin(n,s,e)
	return false
