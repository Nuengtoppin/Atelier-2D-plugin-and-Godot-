@tool
extends RefCounted
const L10n = preload("localization.gd")

const Art=preload("../runtime/art.gd")
const KEY=&"atelier_pivot"
const MOVE=-1
const ROTATE=8
const PIVOT=9
const MOVE_HANDLE=10
const INK=Color("102535")
const Giz=preload("gizmos.gd")
const LINE=Giz.SELECTED
const ORANGE=Color("ffb64b")
var drag:Dictionary={}
var hover:=-2
var viewport_adapter:Callable

# Keep bounds and pivot in the selected object's coordinates. Only handles
# and hit tolerances are measured in viewport pixels.
func bounds(n:Node2D,world=false):
	return geometry_bounds(n,world,false)

func geometry_bounds(n:Node2D,world,rest,space=Transform2D.IDENTITY):
	var result=null
	var nodes=n.find_children("*","Node2D",true,false)
	nodes.append(n)
	if absf(n.global_transform.determinant())<0.000001:return null
	var inv:=n.global_transform.affine_inverse()
	if world:inv=space
	for art in nodes:
		if not art is Art or not art.is_visible_in_tree():continue
		if art.has_method("image_outline"):
			for point in (inv*art.global_transform)*art.image_outline(rest):
				result=Rect2(point,Vector2.ZERO) if result==null else result.expand(point)
			continue
		for shape in art.document.get("shapes",[]):
			if shape.curve==null:continue
			var xf:Transform2D=inv*art.global_transform*shape.matrix
			var box=null
			for point in (shape.curve.tessellate(6,2.0) if rest else art.contour(shape)):
				var p:Vector2=xf*point
				box=Rect2(p,Vector2.ZERO) if box==null else box.expand(p)
			if box==null:continue
			if shape.stroke.a>0 and shape.width>0:
				var basis=inv if art.preserve_stroke_width else xf
				var pad:Vector2=Vector2(Vector2(basis.x.x,basis.y.x).length(),Vector2(basis.x.y,basis.y.y).length())*shape.width*0.5
				box=Rect2(box.position-pad,box.size+pad*2)
			result=box if result==null else result.merge(box)
	if result!=null:
		var s:Vector2=result.size.max(Vector2.ONE)
		return Rect2(result.get_center()-s*0.5,s)
	return null

func pivot(n,box):
	if n.has_meta(KEY):return n.get_meta(KEY)
	for child in n.get_children():
		if child is Marker2D and child.has_meta("atelier_svg_anchor"):return child.position
	return box.get_center()

func view_for(n:Node2D)->Transform2D:
	return viewport_adapter.call(n) if viewport_adapter.is_valid() else n.get_viewport_transform()

func canvas(n:Node2D)->Transform2D:
	return view_for(n)*n.global_transform

# A scene root lives under the editor SubViewport. It has no inherited
# CanvasItem transform, but still needs the full camera (pan and zoom).
func parent_world(n:Node2D)->Transform2D:
	var parent=n.get_parent() as CanvasItem
	return parent.get_global_transform() if parent and not n.top_level else Transform2D.IDENTITY

func parent_canvas(n:Node2D)->Transform2D:
	return view_for(n)*parent_world(n)

func frame_axes():
	return Transform2D.IDENTITY

func frame_bounds(n, _axes):
	return bounds(n)

func layout(n:Node2D):
	var held=not drag.is_empty() and drag.node==n
	var axes:Transform2D=drag.axes if held else frame_axes()
	var box=drag.box if held else frame_bounds(n,axes)
	if box==null:return {}
	var xf:=canvas(n)
	var a:Vector2=box.position
	var z:Vector2=box.end
	var m:Vector2=box.get_center()
	var local:=[a,Vector2(m.x,a.y),Vector2(z.x,a.y),Vector2(z.x,m.y),z,Vector2(m.x,z.y),Vector2(a.x,z.y),Vector2(a.x,m.y)]
	var pts:=PackedVector2Array()
	for i in local.size():
		local[i]=axes*local[i]
		pts.append(xf*local[i])
	var outward:Vector2=(pts[1]-xf*(axes*m)).normalized()
	var radius:float=Giz.scale_ui()
	var anchor:Vector2=pivot(n,box) if axes==Transform2D.IDENTITY or n.has_meta(KEY) else axes*m
	# Keep the marker on the pivot-to-corner ray under a nonuniform or
	# skewed parent. Only a pivot beyond this corner needs a fallback.
	var corner:Vector2=(pts[2]-xf*anchor).normalized()
	var local_pivot:Vector2=axes.inverse()*anchor
	if corner.is_zero_approx() or (local_pivot.x>=z.x and local_pivot.y<=a.y):
		corner=((pts[2]-pts[1]).normalized()+(pts[2]-pts[3]).normalized()).normalized()
	pts.append(pts[2]+corner*18*radius)
	pts.append(xf*anchor)
	pts.append(pts[1]+outward*32*radius)
	return {"box":box,"pts":pts,"local":local,"xf":xf,"axes":axes,"anchor":anchor}

func move_handle(data,p):
	return not data.is_empty() and p.distance_to(data.pts[MOVE_HANDLE])<=10*Giz.scale_ui()

func contains(data,p):
	if data.is_empty():return false
	var pts=data.pts
	return move_handle(data,p) or Geometry2D.is_point_in_polygon(p,PackedVector2Array([pts[0],pts[2],pts[4],pts[6]]))

func hit(data,p):
	if data.is_empty() or move_handle(data,p):return MOVE
	var best=10.0*Giz.scale_ui()
	var result:=MOVE
	# The outside rotation band may never steal an actual scale or pivot
	# handle, especially on a thin stroke or a tightly zoomed-out selection.
	for i in [0,1,2,3,4,5,6,7,PIVOT]:
		var d:float=p.distance_to(data.pts[i])
		if d<=best:
			result=i
			best=d
	if result!=MOVE or contains(data,p):return result
	for i in [0,2,4,6]:
		if p.distance_to(data.pts[i])<=23*Giz.scale_ui():return ROTATE
	return MOVE

func paint_rotation(overlay,pivot_pos,color):
	if drag.is_empty() or drag.kind!=ROTATE:return
	overlay.draw_dashed_line(pivot_pos,drag.mouse,color,1.25,5)
	var sc=Giz.scale_ui()
	var font=overlay.get_theme_default_font()
	var px=roundi(13*sc)
	var caption="Δ %.1f°"%rad_to_deg(drag.get("angle",0.0))
	var size=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,px)+Vector2(12,6)*sc
	var pos=(drag.mouse+Vector2(16,14)*sc).clamp(Vector2.ZERO,(overlay.size-size).max(Vector2.ZERO))
	overlay.draw_rect(Rect2(pos,size),Color(INK,0.93))
	overlay.draw_string(font,pos+Vector2(6*sc,3*sc+font.get_ascent(px)),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color.WHITE)

func paint(overlay,n,active,tint=null):
	var data=layout(n)
	if data.is_empty():return
	var pts:PackedVector2Array=data.pts
	if active and drag.is_empty():
		var mouse:Vector2=overlay.get_local_mouse_position()
		hover=hit(data,mouse)
		if hover==MOVE and not move_handle(data,mouse):hover=-2
	var edge:=PackedVector2Array([pts[0],pts[2],pts[4],pts[6],pts[0]])
	if tint!=null:
		overlay.draw_polyline(edge,tint,1.25,true)
		if not active:return
		var focus=hover if drag.is_empty() else drag.kind
		overlay.draw_line(pts[1],pts[MOVE_HANDLE],tint,1.25,true)
		Giz.knob(overlay,pts[MOVE_HANDLE],tint,true,false,focus==MOVE)
		for i in 8:Giz.knob(overlay,pts[i],Giz.DRAG if focus==i else tint,true,false,focus==i)
		overlay.draw_arc(pts[ROTATE],6*Giz.scale_ui(),0,TAU,32,Giz.DRAG if focus==ROTATE else tint,1.25,true)
		var pivot_pos=pts[PIVOT]
		paint_rotation(overlay,pivot_pos,tint)
		overlay.draw_arc(pivot_pos,7,0,TAU,32,Giz.DRAG if focus==PIVOT else tint,1.25,true)
		for axis in [Vector2.RIGHT,Vector2.DOWN]:
			overlay.draw_line(pivot_pos-axis*4,pivot_pos+axis*4,tint,1.25,true)
		return
	Giz.path(overlay,edge,LINE,1.3)
	if not active:return
	var hot:int=hover if drag.is_empty() else drag.kind
	var accent=Giz.HOT if drag.is_empty() else Giz.DRAG
	Giz.path(overlay,PackedVector2Array([pts[1],pts[MOVE_HANDLE]]),LINE)
	Giz.knob(overlay,pts[MOVE_HANDLE],LINE,true,false,hot==MOVE)
	for i in 8:Giz.knob(overlay,pts[i],accent if hot==i else LINE,true,false,hot==i)
	Giz.ring(overlay,pts[8],accent if hot==ROTATE else LINE,6)
	var origin:=pts[PIVOT]
	paint_rotation(overlay,origin,ORANGE)
	overlay.draw_arc(origin,7,0,TAU,32,Giz.DRAG if hot==PIVOT else ORANGE,1.25,true)
	for d in [Vector2.RIGHT,Vector2.DOWN]:
		overlay.draw_line(origin-d*4,origin+d*4,ORANGE,1.5,true)

func set_anchor(n,value):
	n.set_meta(KEY,value)

func remember_anchor(host,n,old,value):
	if old==value:return
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Точка опоры"),UndoRedo.MERGE_DISABLE,n)
	h.add_do_method(n,"set_meta",KEY,value)
	h.add_undo_method(n,"set_meta",KEY,old)
	h.commit_action()

func reset(host,n):
	cancel(host)
	if is_instance_valid(n) and n.has_meta(KEY):
		remember_anchor(host,n,n.get_meta(KEY),null)
	host.update_overlays()

func begin(host,n:Node2D,e):
	# MultiFrame uses a detached proxy; its actual members are guarded
	# before beginning. The proxy isn't a hidden scene drawing.
	if n.is_inside_tree() and host.workspace.layers.protected(n,true):return
	var data=layout(n)
	var kind:int=hit(data,e.position)
	if not data.is_empty() and e.ctrl_pressed:kind=PIVOT
	if e.double_click and kind==PIVOT:
		reset(host,n)
		return
	var xf:=canvas(n)
	if absf(xf.determinant())<0.000001:return
	var box:Rect2=data.get("box",Rect2())
	var anchor:Vector2=data.get("anchor",pivot(n,box))
	var axes:Transform2D=data.get("axes",Transform2D.IDENTITY)
	var parent_xf:Transform2D=parent_canvas(n)
	if absf(parent_xf.determinant())<0.000001:return
	var old=n.get_meta(KEY) if n.has_meta(KEY) else null
	var start:Vector2=e.position
	drag={"node":n,"kind":kind,"from":start,"mouse":start,"base":n.transform,"old":old,
		"box":box,"axes":axes,"anchor":anchor,"inv":xf.affine_inverse(),"parent_inv":parent_xf.affine_inverse()}
	if kind==MOVE and host.edit_screen.active and host.edit_screen.canvas.grid_snap:
		# A shared frame has a single pivot. Snap it once in the press view.
		var view=host.edit_screen.canvas
		drag.grid_anchor=xf*anchor-view.camera().origin
		drag.grid_step=Vector2.ONE*view.grid_pixels()
	if kind==PIVOT and e.ctrl_pressed:
		drag.anchor=drag.inv*start
		set_anchor(n,drag.anchor)
	if kind>=0 and kind<8:
		var fixed:Vector2=anchor if e.alt_pressed else data.local[(kind+4)%8]
		var distance:Vector2=axes.inverse()*(data.local[kind]-fixed)
		if kind==1 or kind==5:distance.x=0
		if kind==3 or kind==7:distance.y=0
		drag.fixed=fixed
		drag.distance=distance

func motion(host,e):
	var n:Node2D=drag.node
	var base:Transform2D=drag.base
	var d:Vector2=e.position-drag.from
	var delta:Vector2=drag.inv.basis_xform(d)
	var center:Vector2=drag.anchor
	drag.mouse=e.position
	match drag.kind:
		MOVE:
			var minor:=0 if absf(d.x)<absf(d.y) else 1
			if drag.has("grid_anchor") and not d.is_zero_approx():
				var start:Vector2=drag.grid_anchor
				d=(start+d).snapped(drag.grid_step)-start
			if e.shift_pressed:d[minor]=0
			base.origin+=drag.parent_inv.basis_xform(d)
			n.transform=base
		PIVOT:
			set_anchor(n,center+delta)
		ROTATE:
			var fixed:Vector2=base*center
			var a:Vector2=drag.parent_inv*drag.from-fixed
			var b:Vector2=drag.parent_inv*e.position-fixed
			if a.length_squared()<0.000001 or b.length_squared()<0.000001:return
			var angle:=a.angle_to(b)
			if e.shift_pressed:angle=snappedf(angle,PI/12)
			drag.angle=angle
			var rot:=Transform2D(angle,Vector2.ZERO)
			rot.origin=fixed-rot*fixed
			n.transform=rot*base
		_:
			var axis:Vector2=drag.distance
			delta=drag.axes.inverse()*delta
			var s:=Vector2.ONE
			for j in 2:
				if absf(axis[j])>0.0001:s[j]=maxf(0.01,1.0+delta[j]/axis[j])
			if e.shift_pressed and axis.length_squared()>0.000001:
				s=Vector2.ONE*maxf(0.01,1.0+delta.dot(axis)/axis.length_squared())
			var scale_xf:Transform2D=drag.axes*Transform2D(Vector2(s.x,0),Vector2(0,s.y),Vector2.ZERO)*drag.axes.inverse()
			scale_xf.origin=drag.fixed-scale_xf*drag.fixed
			if absf((base*scale_xf).determinant())>0.00001:n.transform=base*scale_xf
	if drag.kind!=PIVOT:apply_motion(host)

func apply_motion(host):
	host.rig.solve()

func cancel(host):
	hover=-2
	if drag.is_empty():return
	if is_instance_valid(drag.node):
		drag.node.transform=drag.base
		if drag.kind==PIVOT:set_anchor(drag.node,drag.old)
		if is_instance_valid(host.rig.root):host.rig.solve()
	drag={}

func finish(host):
	var n:Node2D=drag.node
	var kind:int=drag.kind
	var base:Transform2D=drag.base
	var old=drag.old
	drag={}
	if kind==PIVOT:
		remember_anchor(host,n,old,n.get_meta(KEY) if n.has_meta(KEY) else null)
	else:
		var title:=L10n.t("Поворот") if kind==ROTATE else (L10n.t("Перенос") if kind==MOVE else L10n.t("Масштаб"))
		host.change(n,"transform",base,n.transform,title)
		host.rig.solve()

func input(host,n,e):
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE:
			if drag.is_empty():host.stop_move()
			else:cancel(host)
			return true
		if e.ctrl_pressed and e.keycode==KEY_Z:cancel(host)
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_RIGHT and e.pressed and not drag.is_empty():
			cancel(host)
			return true
		if e.button_index!=MOUSE_BUTTON_LEFT:return false
		if e.pressed:
			if not drag.is_empty():cancel(host)
			begin(host,n,e)
		elif not drag.is_empty():
			# A release may be newer than the last coalesced motion event.
			if e.position!=drag.mouse:motion(host,e)
			finish(host)
		return true
	if e is InputEventMouseMotion:
		if not drag.is_empty():
			if (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:
				cancel(host)
				return false
			motion(host,e)
			return true
		var picked:int=hit(layout(n),e.position)
		if hover!=picked:
			hover=picked
			host.update_overlays()
	return false

