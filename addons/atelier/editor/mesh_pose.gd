@tool
extends RefCounted
const L10n = preload("localization.gd")

var button=Button.new()
var reset=Button.new()
var index=-1
var owner
var mesh
var before={}
var offsets=PackedVector2Array()
var accepted=PackedVector2Array()
var keys=preload("mesh_key_edit.gd").new()
var capture={}
var handles=preload("deform_handles.gd").new()
var origin:PackedVector2Array
var last_cursor=Vector2.INF
var clipped=false
enum { DRAG, EXPAND, CONTRACT }
var brush := OptionButton.new()
var interior := false
var brush_mode := DRAG
var brush_radius := 0.0
var minimum_radius := false
var radial := PackedVector2Array()
var overshoot := 0.0
var press_xf := Transform2D.IDENTITY
var hover := Vector2.INF

func setup(w):
	for title in [L10n.pair("Сдвиг","Drag"), L10n.pair("Расширить","Expand"), L10n.pair("Сжать","Contract")]:
		brush.add_item(title)
	brush.tooltip_text=L10n.pair("Тяните внутри треугольника. Расстояние задаёт величину изгиба. Shift — выделение.", "Drag inside a triangle. Distance controls the amount. Shift selects handles.")
	handles.bar.add_child(brush)
	handles.bar.move_child(brush,1)
	keys.setup(w)
	handles.bar.add_child(keys)
	handles.bar.move_child(keys,0)
	handles.level.item_selected.connect(func(i):
		brush.disabled = i == handles.FRAME
		hover = Vector2.INF)
	handles.radius.tooltip_text=L10n.pair("Радиус в % длинной стороны в осях сетки. Между узлами круг автоматически захватывает ближайший узел. При 0 за узел тянется только выделение.", "Radius as % of the longer side along the mesh axes. Inside a face the circle reaches at least one vertex. At 0, dragging a vertex moves only the selection.")
	handles.strength.tooltip_text=L10n.pair("Влияние кисти внутри грани и на соседей. Выделенные узлы следуют за указателем.", "Interior brush and neighbour strength. Selected vertices follow the pointer.")
	brush.item_selected.connect(func(_i):w.host.redraw_atelier())

# Use the same screen-space metric as the existing vertex falloff. If the
# circle misses every handle, keep the nearest one inside its active range.
func radius_for(pts: PackedVector2Array, center: Vector2, requested: float) -> float:
	var nearest := INF
	for point in pts:
		nearest = minf(nearest, point.distance_squared_to(center))
	minimum_radius = nearest >= requested * requested
	return maxf(1.0, sqrt(nearest) * 1.75) if minimum_radius else requested

func grab_face(w,m,pts: PackedVector2Array,pos: Vector2,requested:float):
	var xf: Transform2D = w.xf()
	if absf(xf.determinant()) < 0.000001:return
	var inv := xf.affine_inverse()
	if m.locate(inv*pos,m.posed,false).is_empty():return
	interior = true
	brush_mode = brush.selected
	press_xf = xf
	brush_radius = radius_for(pts,pos,requested)
	handles.influence.resize(pts.size())
	radial.resize(pts.size())
	for i in pts.size():
		var ray := pts[i] - pos
		var strength: float = handles.brush_weight(ray.length(),brush_radius)
		handles.influence[i] = strength
		if brush_mode != DRAG:
			radial[i] = inv.basis_xform(ray.normalized()) * strength * (-1.0 if brush_mode == CONTRACT else 1.0)
	begin(w,m,-1,pos)
	w.report()

func changes(p: Vector2,xf: Transform2D) -> PackedVector2Array:
	if not interior:return handles.changes(p,xf)
	if brush_mode == DRAG:return handles.changes(p,press_xf)
	var distance := p.distance_to(handles.start)
	# Discard travel beyond the first fold. The first inward pixel must
	# move the mesh back, even after a large outward overshoot.
	overshoot = minf(overshoot,distance)
	distance -= overshoot
	var result := radial.duplicate()
	for i in result.size():result[i] *= distance
	return result

func active():
	return (index>=0 or interior) and is_instance_valid(owner) and owner.field==mesh

func stop(w):
	handles.cancel()
	if active():
		if mesh.key_track:mesh.key_track.preview=false
		mesh.set_pose_offsets(offsets)
		owner.update_skin(true)
	capture={}
	index=-1
	interior=false
	hover=Vector2.INF
	owner=null
	mesh=null
	before={}
	clipped=false
	w.host.redraw_atelier()

func matches(w):
	if not active() or not w.available() or w.target!=owner or owner.skin_data!=before:return false
	if not capture:return mesh.key_track==null and keys.mode.selected<=0
	return (is_instance_valid(keys.source) and keys.source==capture.source
		and keys.source.key_position()==capture.position and mesh.transforms==capture.transforms
		and keys.source.get_meta(mesh.ID,"")==capture.id)

func may_begin(w) -> bool:
	w.target.update_skin()
	var m=w.target.field
	if not m.valid or m.safety<0.99999:return false
	if keys.reason(w):
		w.report()
		return false
	return true

# Validate only the candidate positions, before publishing a field. In
# particular, never run the runtime fold recovery loop on rejected input.
func positive(step:float,change:PackedVector2Array)->bool:
	var faces:PackedInt32Array=mesh.triangles
	for i in range(0,faces.size(),3):
		var a:=faces[i]
		var b:=faces[i+1]
		var c:=faces[i+2]
		var x:=origin[b]-origin[a]
		var y:=origin[c]-origin[a]
		var area:=(x+step*(change[b]-change[a])).cross(y+step*(change[c]-change[a]))
		if area<=maxf(0.000002,x.cross(y)*0.01):return false
	return true

# All translations (including brush falloff) are parallel. Each triangle's
# signed area is therefore affine in the drag fraction. Solve its limit once.
func translation_limit(change:PackedVector2Array)->float:
	var faces:PackedInt32Array=mesh.triangles
	var amount=1.0
	for i in range(0,faces.size(),3):
		var a:=faces[i]
		var b:=faces[i+1]
		var c:=faces[i+2]
		if change[a]==change[b] and change[a]==change[c]:continue
		var x:=origin[b]-origin[a]
		var y:=origin[c]-origin[a]
		var area:=x.cross(y)
		var slope:=(change[b]-change[a]).cross(y)+x.cross(change[c]-change[a])
		if slope<0:amount=minf(amount,maxf(0.0,area-maxf(0.000004,area*0.015))/-slope)
	return amount

func drag(w,p):
	if not matches(w):
		stop(w)
		return
	var xf=w.xf()
	if absf(xf.determinant())<0.000001 or p==last_cursor:return
	last_cursor=p
	var change=changes(p,xf)
	var amount=1.0
	if interior and brush_mode!=DRAG:
		amount=mesh.motion_limit(origin,change,mesh.triangles).amount
	elif handles.mode==handles.MOVE:
		amount=translation_limit(change)
	clipped=amount<1
	if not positive(amount,change):
		clipped=true
		var hi=amount
		amount=0.0
		for j in 15:
			var mid=(amount+hi)*0.5
			if positive(mid,change):amount=mid
			else:hi=mid
	if interior and brush_mode!=DRAG and clipped:
		overshoot+=(p.distance_to(handles.start)-overshoot)*(1.0-amount)
	var next=offsets.duplicate()
	for i in next.size():next[i]+=change[i]*amount
	if next!=accepted and mesh.set_pose_offsets(next):
		owner.update_skin(true)
		if mesh.valid and mesh.safety>=0.99999:accepted=next
		else:
			mesh.set_pose_offsets(accepted)
			owner.update_skin(true)
			clipped=true
	w.report()
	if not w.host.edit_screen.active:w.host.redraw_atelier()

func finish(w):
	if not matches(w):
		stop(w)
		return
	var target=owner
	var old=before
	if accepted==offsets or (capture and keys.reason(w)!=""):
		stop(w)
		w.report()
		return
	if capture:
		var next_key=keys.write(target,accepted)
		stop(w)
		w.host.change(target,"skin_data",old,next_key,L10n.pair("Ключ сетки","Mesh key"))
		w.sync()
		w.host.workspace.desk.schedule()
		w.host.effect_context.schedule()
		return
	var next=before.duplicate(true)
	var nonzero=false
	for v in accepted:
		if not v.is_zero_approx():nonzero=true
	if nonzero:next.pose_offsets=accepted.duplicate()
	else:next.erase("pose_offsets")
	stop(w)
	w.host.change(target,"skin_data",old,next,L10n.t("Деформация общей сетки"))
	w.report()

func input(w,e):
	if handles.box_event(e):
		w.host.redraw_atelier()
		return true
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE:
			if active() or handles.boxing:stop(w)
			else:w.stop()
			return true
		if e.is_command_or_control_pressed() and e.keycode==KEY_Z:stop(w)
		return false
	if e is InputEventMouseMotion:
		if active():
			if not (e.button_mask&MOUSE_BUTTON_MASK_LEFT):stop(w)
			else:drag(w,e.position)
			return true
		hover=e.position if not e.shift_pressed else Vector2.INF
		if not w.host.edit_screen.active:w.host.redraw_atelier()
		return false
	if not e is InputEventMouseButton:return false
	if e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:
		if active() or handles.boxing:stop(w)
		else:w.stop()
		return true
	if e.button_index!=MOUSE_BUTTON_LEFT:return false
	if not e.pressed:
		if active():
			drag(w,e.position)
			finish(w)
		return true
	if active():stop(w)
	if not w.available() or not w.target.field or w.target.field.rings.is_empty():return true
	var m=w.target.field
	if not may_begin(w):return true
	var pts=w.xf()*m.posed
	var best=8.0*handles.Giz.scale_ui()
	var at=-1
	handles.prepare(w.target,m.rest,[])
	for i in handles.available:
		var d=pts[i].distance_to(e.position)
		if d<best:
			best=d
			at=i
	var face_allowed=at<0 and not e.shift_pressed and handles.level.selected!=handles.FRAME
	var requested=handles.radius_in_pixels(m.posed,w.xf())
	at=handles.press(e,pts,[],at,requested)
	if at<0:
		if face_allowed:grab_face(w,m,pts,e.position,requested)
		w.host.redraw_atelier()
		return true
	begin(w,m,at,e.position)
	return true

func numeric_move(w):
	if not button.button_pressed or not button.is_visible_in_tree() or active() or not w.available() or not w.host.effect_context.overlay_visible() or not w.host.workspace.layers.pose_lock_reason().is_empty():return
	var m=w.target.field
	if not m or m.rings.is_empty() or not may_begin(w):return
	handles.prepare(w.target,m.rest,[])
	var xf=w.xf()
	if not handles.numeric(xf*m.posed,[],handles.radius_in_pixels(m.posed,xf)):return
	begin(w,m,handles.selected[0],Vector2.ZERO)
	drag(w,w.xf().basis_xform(Vector2(handles.dx.value,handles.dy.value)))
	finish(w)

func begin(w,m,at,pos):
	index=at
	owner=w.target
	mesh=m
	before=owner.skin_data.duplicate(true)
	capture={}
	if keys.mode.selected>0:
		capture={"source":keys.source,"position":keys.source.key_position(),
			"transforms":m.transforms.duplicate(),"id":keys.source.get_meta(m.ID,"")}
		if m.key_track:m.key_track.preview=true
	offsets=m.pose_offsets.duplicate()
	accepted=offsets.duplicate()
	origin=m.posed.duplicate()
	overshoot=0.0
	last_cursor=pos

func draw(w,overlay,pts):
	var m=w.target.field
	if m.key_track and m.key_track.limit and not active():
		var start=m.key_track.limit.face*3
		for j in 3:
			var a=pts[m.triangles[start+j]]
			var b=pts[m.triangles[start+(j+1)%3]]
			overlay.draw_line(a,b,Color("ff8357"),3.0,true)
	for ring in m.rings:
		for i in ring.size():overlay.draw_line(pts[ring[i-1]],pts[ring[i]],Color("78e8cc"),1.3,true)
	handles.prepare(w.target,m.rest,[])
	for i in handles.available:
		overlay.draw_circle(pts[i],3,Color("13243a"))
		overlay.draw_circle(pts[i],2.1,Color("ffcb6b") if active() and i==index else Color("86e6cf"))
	handles.draw(overlay,pts)
	if handles.boxing or handles.level.selected==handles.FRAME:return
	var center:Vector2=handles.start if interior else hover
	var r:=brush_radius
	if not interior:
		if active() or not center.is_finite():return
		var xf:Transform2D=w.xf()
		if absf(xf.determinant())<0.000001 or m.locate(xf.affine_inverse()*center,m.posed,false).is_empty():return
		for i in handles.available:
			if pts[i].distance_to(center)<8.0*handles.Giz.scale_ui():return
		r=radius_for(pts,center,handles.radius_in_pixels(m.posed,xf))
	var ink:=Color("ffb453") if clipped else Color("93ecff")
	overlay.draw_arc(center,r,0,TAU,64,Color("152339"),3.0,true)
	overlay.draw_arc(center,r,0,TAU,64,ink,1.4,true)
	if interior:overlay.draw_dashed_line(center,last_cursor,ink,1.5,5)
	if minimum_radius:
		var font=overlay.get_theme_default_font()
		var px:=roundi(13*handles.Giz.scale_ui())
		var label=L10n.pair("Мин. радиус %d пкс","Min radius %d px")%roundi(r)
		var pos:=center+Vector2(10,-10)
		overlay.draw_string_outline(font,pos,label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,Color("152339"))
		overlay.draw_string(font,pos,label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)
