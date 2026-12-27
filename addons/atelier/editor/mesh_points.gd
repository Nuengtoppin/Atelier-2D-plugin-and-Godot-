@tool
extends RefCounted
const L10n = preload("localization.gd")
const Giz=preload("gizmos.gd")

const ExactWeights=preload("vertex_weights.gd")
const Silhouette=preload("silhouette.gd")
var button=Button.new()
var drag=-1
var start=Vector2.ZERO
var pointer=Vector2.ZERO
var source

func cancel():
	drag=-1
	source=null

func draw(overlay,pts,m):
	if drag>=0 and source==m:
		var delta=pointer-start
		if overlay.has_method("gesture_view"):delta=overlay.gesture_view().basis_xform(delta)
		var q=pts[drag]+delta
		for j in m.adjacent[drag]:overlay.draw_line(q,pts[j],Color("ffb448"),1.5,true)
		Giz.knob(overlay,q,Color.WHITE,false,false,true)
	var rim={}
	for ring in m.rings:
		for i in ring.size():
			overlay.draw_line(pts[ring[i-1]],pts[ring[i]],Color("ffe2a5"),1.4,true)
			rim[ring[i]]=true
	for i in pts.size():
		overlay.draw_circle(pts[i],3.4*Giz.scale_ui(),Color("102338"))
		overlay.draw_circle(pts[i],2.2*Giz.scale_ui(),Giz.HOT if rim.has(i) else Giz.IDLE)

func commit(w,mesh,data,title):
	if not w.available() or w.target.skin_data.has("pose_offsets"):return
	if not mesh.triangulate():
		w.hint.text=L10n.t("Изменение отменено. Проверьте пересечения, совпадение точек и границу.")
		return
	mesh.write(data)
	w.host.change(w.target,"skin_data",w.target.skin_data,data,title)
	w.report()
	w.host.redraw_atelier()

func erase(w,idx):
	if ExactWeights.pinned(w.target.skin_data,idx):
		w.hint.text=L10n.pair("Снимите защиту весов перед удалением вершины.","Unprotect weights before deleting this vertex.")
		return
	var data=w.target.skin_data.duplicate(true)
	var mesh=Silhouette.new()
	mesh.read(data)
	for j in mesh.rings.size():
		var ring=mesh.rings[j]
		if ring.has(idx):
			if ring.size()<=3:
				w.hint.text=L10n.t("На границе нужны минимум три точки.")
				return
			ring.remove_at(ring.find(idx))
		for k in ring.size():
			if ring[k]>idx:ring[k]-=1
		mesh.rings[j]=ring
	mesh.vertices.remove_at(idx)
	for id in data.maps:data.maps[id].remove_at(idx)
	commit(w,mesh,data,L10n.t("Удалить вершину"))

func add(w,pts,p):
	var m=w.target.field
	var data=w.target.skin_data.duplicate(true)
	var mesh=Silhouette.new()
	mesh.read(data)
	var f=[]
	var best=5.0*Giz.scale_ui()
	var at=-1
	var loop=-1
	for j in m.rings.size():
		var ring=m.rings[j]
		for i in ring.size():
			var a=ring[i-1]
			var b=ring[i]
			var q=Geometry2D.get_closest_point_to_segment(p,pts[a],pts[b])
			if q.distance_to(p)>=best:continue
			best=q.distance_to(p)
			var t=pts[a].distance_to(q)/maxf(0.00001,pts[a].distance_to(pts[b]))
			f=[a,b,b,1.0-t,t,0.0]
			at=i
			loop=j
	if loop>=0:
		mesh.rings[loop].insert(at,m.rest.size())
	else:
		f=m.locate(p,pts,false)
		if f.is_empty():
			w.hint.text=L10n.t("Добавьте точку внутри сетки или на её краю.")
			return
	var pos=Vector2.ZERO
	var total=0.0
	for k in 3:
		f[k+3]=maxf(f[k+3],0)
		total+=f[k+3]
	for k in 3:
		f[k+3]/=total
		pos+=m.rest[f[k]]*f[k+3]
	mesh.vertices.append(pos)
	for id in data.maps:
		var a=m.maps[id]
		data.maps[id].append(a[f[0]]*f[3]+a[f[1]]*f[4]+a[f[2]]*f[5])
	commit(w,mesh,data,L10n.t("Добавить вершину"))

func move(w,idx,delta):
	var m=w.target.field
	var data=w.target.skin_data.duplicate(true)
	var mesh=Silhouette.new()
	mesh.read(data)
	var basis=Transform2D.IDENTITY
	if not m.order.is_empty():
		var x=Vector2.ZERO
		var y=Vector2.ZERO
		for j in m.order.size():
			var weight=m.maps[m.order[j]][idx]
			x+=m.transforms[j].x*weight
			y+=m.transforms[j].y*weight
		basis=Transform2D(m.transforms[0].x.lerp(x,m.safety),m.transforms[0].y.lerp(y,m.safety),Vector2.ZERO)
	var xf=w.xf()*basis
	if absf(xf.determinant())<0.000001:return
	var pinned=ExactWeights.pinned(data,idx)
	if pinned:data.protected_weights.erase(mesh.vertices[idx])
	mesh.vertices[idx]+=xf.affine_inverse().basis_xform(delta)
	if pinned:data.protected_weights[mesh.vertices[idx]]=true
	commit(w,mesh,data,L10n.t("Переместить вершину"))

func input(w,e):
	var m=w.target.field
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE:
			if drag<0:w.stop()
			else:cancel()
			w.host.redraw_atelier()
			return true
		if e.ctrl_pressed:cancel()
		return false
	if e is InputEventMouseMotion and drag>=0:
		if (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:
			cancel()
			return true
		pointer=e.position
		w.host.redraw_atelier()
		return true
	if not e is InputEventMouseButton or e.button_index not in [1,2]:return false
	if not e.pressed:
		if drag>=0 and source==m and e.button_index==1 and e.position.distance_to(start)>1:
			move(w,drag,e.position-start)
		cancel()
		w.host.redraw_atelier()
		return true
	if drag>=0:
		cancel()
		w.host.redraw_atelier()
		return true
	var pts=w.xf()*m.posed
	var idx=-1
	var best=7.0*Giz.scale_ui()
	for i in pts.size():
		var d=pts[i].distance_to(e.position)
		if d<best:
			idx=i
			best=d
	if e.button_index==2:
		if idx>=0:erase(w,idx)
	elif idx>=0:
		drag=idx
		source=m
		start=e.position
		pointer=start
	else:add(w,pts,e.position)
	return true

