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
var handles=preload("deform_handles.gd").new()
var origin:PackedVector2Array
var last_cursor=Vector2.INF
var clipped=false

func active():
	return index>=0 and is_instance_valid(owner) and owner.field==mesh

func stop(w):
	handles.cancel()
	if active():
		mesh.set_pose_offsets(offsets)
		owner.update_skin(true)
	index=-1
	owner=null
	mesh=null
	before={}
	clipped=false
	w.host.redraw_atelier()

func matches(w):
	return active() and w.available() and w.target==owner and owner.skin_data==before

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
	var change=handles.changes(p,xf)
	var amount=translation_limit(change) if handles.mode==handles.MOVE else 1.0
	clipped=amount<1
	if not positive(amount,change):
		clipped=true
		var hi=amount
		amount=0.0
		for j in 15:
			var mid=(amount+hi)*0.5
			if positive(mid,change):amount=mid
			else:hi=mid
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
	if accepted==offsets:
		stop(w)
		w.report()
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
	if e is InputEventMouseMotion and active():
		if not (e.button_mask&MOUSE_BUTTON_MASK_LEFT):stop(w)
		else:drag(w,e.position)
		return true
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
	if not m.valid or m.safety<0.99999:return true
	var pts=w.xf()*m.posed
	var best=8.0*handles.Giz.scale_ui()
	var at=-1
	handles.prepare(w.target,m.rest,[])
	for i in handles.available:
		var d=pts[i].distance_to(e.position)
		if d<best:
			best=d
			at=i
	at=handles.press(e,pts,[],at)
	if at<0:
		w.host.redraw_atelier()
		return true
	begin(w,m,at,e.position)
	return true

func numeric_move(w):
	if not button.button_pressed or not button.is_visible_in_tree() or active() or not w.available() or not w.host.effect_context.overlay_visible() or not w.host.workspace.layers.pose_lock_reason().is_empty():return
	var m=w.target.field
	if not m or not m.valid or m.rings.is_empty() or m.safety<0.99999:return
	handles.prepare(w.target,m.rest,[])
	if not handles.numeric(w.xf()*m.posed,[]):return
	begin(w,m,handles.selected[0],Vector2.ZERO)
	drag(w,w.xf().basis_xform(Vector2(handles.dx.value,handles.dy.value)))
	finish(w)

func begin(w,m,at,pos):
	index=at
	owner=w.target
	mesh=m
	before=owner.skin_data.duplicate(true)
	offsets=m.pose_offsets.duplicate()
	accepted=offsets.duplicate()
	origin=m.posed.duplicate()
	last_cursor=pos

func draw(w,overlay,pts):
	var m=w.target.field
	for ring in m.rings:
		for i in ring.size():overlay.draw_line(pts[ring[i-1]],pts[ring[i]],Color("78e8cc"),1.3,true)
	handles.prepare(w.target,m.rest,[])
	for i in handles.available:
		overlay.draw_circle(pts[i],3,Color("13243a"))
		overlay.draw_circle(pts[i],2.1,Color("ffcb6b") if active() and i==index else Color("86e6cf"))
	handles.draw(overlay,pts)
