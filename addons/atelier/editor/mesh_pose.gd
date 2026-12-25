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
var start=Vector2.ZERO
var clipped=false

func active():
	return index>=0 and is_instance_valid(owner) and owner.field==mesh

func stop(w):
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

func drag(w,p):
	if not matches(w):
		stop(w)
		return
	var xf=w.xf()
	if absf(xf.determinant())<0.000001:return
	var next=offsets.duplicate()
	next[index]+=xf.affine_inverse().basis_xform(p-start)
	if not mesh.set_pose_offsets(next):return
	owner.update_skin(true)
	# Do not leave a folded mesh or commit a displacement that was not reached.
	# A smaller valid displacement can be painted by moving the pointer back.
	clipped=not mesh.valid or mesh.safety<0.99999
	if clipped:
		mesh.set_pose_offsets(accepted)
		owner.update_skin(true)
	else:accepted=next
	w.report()
	w.host.redraw_atelier()

func finish(w):
	if not matches(w):
		stop(w)
		return
	var target=owner
	var old=before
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
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE:
			if active():stop(w)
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
		if active():stop(w)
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
	var best=8.0
	var at=-1
	for i in pts.size():
		var d=pts[i].distance_to(e.position)
		if d<best:
			best=d
			at=i
	if at<0:return true
	index=at
	owner=w.target
	mesh=m
	before=owner.skin_data.duplicate(true)
	offsets=m.pose_offsets.duplicate()
	accepted=offsets.duplicate()
	start=e.position
	return true

func draw(w,overlay,pts):
	var m=w.target.field
	for ring in m.rings:
		for i in ring.size():overlay.draw_line(pts[ring[i-1]],pts[ring[i]],Color("78e8cc"),1.3,true)
	for i in pts.size():
		overlay.draw_circle(pts[i],3,Color("13243a"))
		overlay.draw_circle(pts[i],2.1,Color("ffcb6b") if active() and i==index else Color("86e6cf"))
