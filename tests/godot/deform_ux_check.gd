@tool
extends RefCounted
const I=preload("edit09_check.gd")
const R=preload("edit10_rig_check.gd")
const D=preload("edit12_deform_check.gd")

static func profile(c,a,p,q,label):
	var samples=[]
	var render=[]
	var s=a.document.shapes[0]
	D.mouse(c,p,true)
	for i in 24:
		var begin=Time.get_ticks_usec()
		I.motion(c,p.lerp(q,(i+1)/24.0),MOUSE_BUTTON_MASK_LEFT)
		var end=Time.get_ticks_usec()
		assert(not a.warp.limited)
		samples.append(end-begin)
		var path=a.rendered_contour(s,[],c.camera()*a.global_transform*s.matrix)
		render.append(Time.get_ticks_usec()-end)
		assert(path.size()>3 and path[0].is_equal_approx(path[-1]))
	samples.sort()
	var cold=render[0]
	render.sort()
	print("PROFILE ",label," 24 motion events input us median/p95 ",samples[12],"/",samples[22]," max ",samples[-1]," contour us ",render[12],"/",render[22]," cold ",cold)
	D.mouse(c,q,false)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 60:await tree.process_frame
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	for i in 20:await tree.process_frame
	var w=h.edit_screen
	var c=w.canvas
	w.create_figure.pressed.emit()
	w.draw_buttons.ellipse.pressed.emit()
	c.zoom_at(c.drawable_rect().get_center(),1.0/c.zoom)
	var center=c.drawable_rect().get_center()
	D.drag(c,center-Vector2(145,105),center+Vector2(145,105))
	var a=h.chosen
	var s=a.document.shapes[0]
	var ids=s.point_ids.duplicate()
	var scene=EditorInterface.get_edited_scene_root()
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	w.modes.warp.pressed.emit()
	for i in 6:await tree.process_frame
	var wt=h.warp_tool
	assert(wt.valid())
	for n in [3,5,9]:
		wt.reset()
		if n>3:wt.density(n)
		c.zoom_at(center,(1.72 if n==3 else 3.01)/c.zoom)
		c.offset+=c.drawable_rect().get_center()-wt.points()[n*n/2]
		var p=wt.points()[n*n/2]
		assert(c.drawable_rect().has_point(p))
		if n==3:
			D.mouse(c,p,true)
			I.motion(c,p+Vector2(240,5),MOUSE_BUTTON_MASK_LEFT)
			var first=wt.points()[4]
			I.motion(c,p+Vector2(350,9),MOUSE_BUTTON_MASK_LEFT)
			assert(not a.warp.limited and wt.points()[4].distance_to(first)<3)
			R.key(c,KEY_ESCAPE)
		profile(c,a,p,p+Vector2(350,9),"Warp "+str(n))
		var reached=wt.points()[n*n/2]-p
		assert(reached.x>10 and reached.x<350 and not a.warp.limited and wt.Cage.failure(a.warp.grid)<0)
		print("PROFILE warp result ",reached," limited ",a.warp.limited)
		var marks=[]
		var path=a.rendered_contour(s,marks,c.camera()*a.global_transform*s.matrix)
		var deviation=curve_error(a,s,path,c)
		print("PROFILE geometric deviation px ",deviation)
		assert(deviation<0.25)
		assert(path.size()==marks.size() and Geometry2D.triangulate_polygon(path.slice(0,-1)).size()>0)
		for j in range(1,marks.size()):assert(marks[j]>=marks[j-1]-0.00001)
		var mid=wt.points()[n*n/2]
		D.mouse(c,mid,true)
		I.motion(c,mid+Vector2(350,9),MOUSE_BUTTON_MASK_LEFT)
		assert(not a.warp.limited and (wt.points()[n*n/2]-mid).length()<2)
		I.motion(c,mid-Vector2(6,0),MOUSE_BUTTON_MASK_LEFT)
		assert(absf(wt.points()[n*n/2].x-mid.x+6)<0.1)
		R.key(c,KEY_ESCAPE)
		assert(wt.points()[n*n/2].distance_to(mid)<0.01)
		assert(s.point_ids==ids)
	print("PASS Warp 3/5/9 limit, immediate reverse, Escape, contour and marks")
	wt.reset()
	fit_handles(c,wt.points(),44.0*wt.handles.Giz.scale_ui())
	var pts9=wt.points()
	var handles=wt.handles
	level(handles,1)
	D.drag(c,pts9[40],pts9[40]+Vector2(42,9))
	assert(handles.available.size()==9 and a.warp.grid.delta.size()==81)
	assert(not a.warp.grid.delta[39].is_zero_approx() and a.warp.grid.delta[0].is_zero_approx())
	var broad=a.warp.grid.duplicate(true)
	history.undo()
	assert(not a.warp.active)
	history.redo()
	assert(a.warp.grid==broad)
	level(handles,0)
	var p9=wt.points()
	box(c,p9[30]-Vector2(14,14),p9[50]+Vector2(14,14))
	assert(handles.selected.size()>=6)
	var picked=handles.selected.duplicate()
	D.drag(c,p9[40],p9[40]+Vector2(4,3))
	for i in p9.size():
		assert(wt.points()[i].distance_to(p9[i]+(Vector2(4,3) if i in picked else Vector2.ZERO))<0.01)
	level(handles,2)
	wt.prepare_handles()
	var bounds=handles.bounds(wt.points())
	var corner=bounds.end+Vector2.ONE*12*handles.Giz.scale_ui()
	assert(c.drawable_rect().has_point(corner))
	D.drag(c,corner,bounds.get_center()+1.04*(corner-bounds.get_center()))
	assert(absf(handles.bounds(wt.points()).size.x/bounds.size.x-1.04)<0.001)
	bounds=handles.bounds(wt.points())
	var top=bounds.get_center()-Vector2(0,bounds.size.y*0.5+24*handles.Giz.scale_ui())
	assert(c.drawable_rect().has_point(top))
	var old=wt.points()[0]
	D.drag(c,top,bounds.get_center()+(top-bounds.get_center()).rotated(0.1))
	assert(wt.points()[0].distance_to(bounds.get_center()+(old-bounds.get_center()).rotated(0.1))<0.02)
	var turned = handles.frame_layout(wt.points())
	assert(absf(angle_difference(turned.xf.x.angle(), 0.1)) < 0.0001)
	assert(turned.pivot.distance_to(bounds.get_center()) < 0.02)
	print("PASS Sparse 3x3 over 81, Shift box, group move, frame scale + rotation, Undo/Redo")
	wt.reset()
	level(handles,0)
	var pin=wt.points()[39]
	I.mouse(c,pin,MOUSE_BUTTON_LEFT,true,false,true)
	I.mouse(c,pin,MOUSE_BUTTON_LEFT,false,false,true)
	level(handles,1)
	handles.radius.value=80
	D.drag(c,wt.points()[40],wt.points()[40]+Vector2(30,2))
	assert(a.warp.grid.delta[39]==Vector2.ZERO and a.warp.grid.delta[41]!=Vector2.ZERO)
	print("PASS Pins survive neighbour falloff")
	wt.reset()
	w.modes.weights.pressed.emit()
	for i in 5:await tree.process_frame
	var weights=h.weights
	weights.density.value=22
	weights.build(false)
	weights.cage_pose.button.button_pressed=true
	var m=a.field
	# Profile at the original 301% zoom, independent of the frame/lasso fit.
	center=c.drawable_rect().get_center()
	c.zoom_at(center,3.01/c.zoom)
	var mesh_bounds=Rect2(weights.xf()*m.posed[0],Vector2.ZERO)
	for v in weights.xf()*m.posed:mesh_bounds=mesh_bounds.expand(v)
	c.offset+=center-mesh_bounds.get_center()
	assert(absf(c.zoom-3.01)<0.00001)
	var pts=weights.xf()*m.posed
	var idx=0
	for i in pts.size():
		if pts[i].distance_to(center)<pts[idx].distance_to(center):idx=i
	assert(c.drawable_rect().has_point(pts[idx]))
	profile(c,a,pts[idx],pts[idx]+Vector2(350,9),"Mesh "+str(pts.size()))
	print("PROFILE mesh result ",weights.xf()*a.field.posed[idx]-pts[idx])
	assert(a.field.pose_active and a.field.safety==1.0 and a.field.rest==m.rest and a.field.triangles==m.triangles)
	assert(a.field.posed!=m.rest and s.point_ids==ids)
	var bent=a.skin_data.duplicate(true)
	history.undo()
	assert(not a.field.pose_active)
	history.redo()
	assert(a.skin_data==bent)
	var mh=weights.cage_pose.handles
	level(mh,1)
	weights.cage_pose.button.button_pressed=true
	mh.prepare(a,a.field.rest,[])
	var at=weights.xf()*a.field.posed[mh.available[4]]
	D.drag(c,at,at+Vector2(12,1))
	assert(a.skin_data!=bent and a.field.rest==m.rest and a.field.triangles==m.triangles)
	level(mh,0)
	fit_handles(c,weights.xf()*a.field.posed,32.0)
	var all=weights.xf()*a.field.posed
	var rect=Rect2(all[0],Vector2.ZERO)
	for v in all:rect=rect.expand(v)
	box(c,rect.position-Vector2.ONE*16,rect.end+Vector2.ONE*16)
	assert(mh.selected.size()==all.size())
	D.drag(c,all[0],all[0]+Vector2(8,5))
	var after=weights.xf()*a.field.posed
	for i in all.size():assert(after[i].distance_to(all[i]+Vector2(8,5))<0.01)
	assert(a.skin_data.maps==bent.maps and a.skin_data.faces==bent.faces)
	print("PASS Mesh limit, sparse pose, Shift box and rigid translation preserve faces/weights")
	w.modes.warp.pressed.emit()
	var center9=wt.points()[40]
	D.drag(c,center9,center9+Vector2(30,2))
	assert(a.warp.active and a.field.pose_active)
	w.modes.chain.pressed.emit()
	assert(w.mode=="chain")
	fit_handles(c,PackedVector2Array([h.rig.canvas()*Vector2(70,30),h.rig.canvas()*Vector2(130,140)]),16.0)
	for v in [Vector2(70,30),Vector2(130,140)]:assert(c.drawable_rect().has_point(h.rig.canvas()*v))
	R.drag(h,Vector2(70,30),Vector2(130,140))
	R.key(c,KEY_ENTER)
	assert(h.rig.bones().size()==1)
	w.modes.pick.pressed.emit()
	h.focus(a)
	w.modes.nodes.pressed.emit()
	assert(w.mode=="nodes" and s.point_ids==ids)
	w.modes.pick.pressed.emit()
	for i in 4:await tree.process_frame
	var path="res://tests/proof/DeformUX.tscn"
	var shape_path=scene.get_path_to(a)
	var rendered=a.rendered_contour(s,[],c.camera()*a.global_transform*s.matrix)
	EditorInterface.save_scene_as(path,false)
	assert(FileAccess.file_exists(path))
	var proof=FileAccess.open("res://tests/proof/DeformUX.bin",FileAccess.WRITE)
	proof.store_var([shape_path,ids,rendered,a.field.rest,a.field.triangles])
	proof.close()
	var copy=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var layer=copy.get_node(shape_path)
	assert(layer.warp.grid==a.warp.grid and layer.skin_data==a.skin_data and layer.document.shapes[0].point_ids==ids)
	copy.free()
	print("PASS Deform to Rig to Draw and scene save/reopen")

# Pan/zoom like an artist before grabbing a frame or lasso outside the ruler.
# The preceding precision and drag-limit checks retain their fixed zoom levels.
static func fit_handles(c,points,margin):
	var bounds=Rect2(points[0],Vector2.ZERO)
	for p in points:bounds=bounds.expand(p)
	var view=c.drawable_rect().grow(-margin)
	assert(view.size.x>0 and view.size.y>0)
	c.offset+=view.get_center()-bounds.get_center()
	var scale=minf(1.0,minf(view.size.x/maxf(1.0,bounds.size.x),view.size.y/maxf(1.0,bounds.size.y)))
	c.zoom_at(view.get_center(),scale)

static func level(handles,index):
	handles.level.select(index)
	handles.level.item_selected.emit(index)

static func box(c,p,q):
	I.mouse(c,p,MOUSE_BUTTON_LEFT,true,true)
	I.motion(c,q,MOUSE_BUTTON_MASK_LEFT)
	I.mouse(c,q,MOUSE_BUTTON_LEFT,false,true)

# Compare the displayed polygon against direct evaluation of the original
# cubic through the same validated material map, independently of AA.
static func curve_error(a,s,path,c):
	var local=a.global_transform*s.matrix
	var xf=(a.warp_space.global_transform*a.warp.basis).affine_inverse()*local
	var screen=c.camera()*local
	var visible=screen*path
	var worst=0.0
	for k in s.curve.point_count-1:
		for j in 100:
			var v=s.curve.sample(k,j/100.0)
			var point=screen*(xf.affine_inverse()*a.warp.map(xf*v))
			var best=INF
			for i in range(1,visible.size()):
				best=minf(best,point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,visible[i-1],visible[i])))
			worst=maxf(worst,sqrt(best))
	return worst
