extends SceneTree
# Standalone neutral Look combination regression. No editor-generated proof dependency.
const Scene="res://examples/Look/Studio.tscn"
const Saved="user://butler_pose_effects_runtime.tscn"
const Art=preload("res://addons/atelier/runtime/art.gd")
const Shape=preload("res://addons/atelier/runtime/shape.gd")
const Warp=preload("res://addons/atelier/runtime/warp.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")
const Relief=preload("res://addons/atelier/runtime/relief.gd")
const EPS=0.01
const Residual=Vector2(6,-4)

func _initialize():run.call_deferred()

func frames(count=3):
	for i in count:await process_frame

# Material anchor sampled independently from the renderer's material marks.
func anchor(a,s,index=1):
	a.refresh_values()
	var marks=[]
	var path=a.contour(s,marks)
	assert(path.size()==marks.size())
	for i in marks.size():
		if absf(marks[i]-index)<0.00001:return path[i]
	return Vector2.INF

func world_anchor(a,s,index=1):return a.global_transform*s.matrix*anchor(a,s,index)

func bounds(points):
	var box=Rect2(points[0],Vector2.ZERO)
	for p in points:box=box.expand(p)
	return box

func quad(box):return PackedVector2Array([box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)])

func shape_node(fig,name,vertices,closed):
	var node=Art.new()
	node.name=name
	var s=Shape.new()
	s.svg_id=name
	s.curve=Curve2D.new()
	for p in vertices:s.curve.add_point(p)
	s.closed=closed
	s.fill=Color(0.7,0.2,0.1,1.0) if closed else Color.TRANSPARENT
	s.stroke=Color(0.2,0.6,0.7,1.0)
	s.width=2
	s.ensure_ids()
	node.document={"shapes":[s]}
	fig.add_child(node)
	node.owner=fig
	return node

func set_drivers(fig,head,gaze):
	fig.get_node("HeadX").value=head
	fig.get_node("HeadY").value=0.0
	fig.get_node("GazeX").value=gaze
	fig.get_node("GazeY").value=0.0
	fig.get_node("RightPupil").refresh_values()

func configure_rig(fig):
	var a=fig.get_node("RightPupil")
	var s=a.document.shapes[0]
	var silhouette=s.matrix*s.curve.tessellate()
	var box=bounds(silhouette).grow(18)
	var b0=Bone2D.new()
	var b1=Bone2D.new()
	var skeleton=fig.get_node("Skeleton2D")
	for bone in [b0,b1]:
		bone.set_autocalculate_length_and_angle(false)
		bone.set_length(16)
	var bones=[b0,b1]
	var ids=["butler-left","butler-right"]
	for i in 2:
		var bone=bones[i]
		bone.name="ButlerBone%d"%i
		bone.set_meta(Param.ID,ids[i])
		skeleton.add_child(bone)
		bone.owner=fig
		bone.position=skeleton.to_local(a.to_global(box.position.lerp(box.end,float(i))))
		bone.rest=bone.transform
	a.skin_data={"bounds":box,"cells":Vector2i.ONE,"vertices":quad(box),"rings":[PackedInt32Array([0,1,2,3])],"faces":PackedInt32Array([0,1,2,0,2,3]),"maps":{ids[0]:PackedFloat32Array([1,0,0,1]),ids[1]:PackedFloat32Array([0,1,1,0])},"order":ids}
	b0.rotation=deg_to_rad(5)
	b1.rotation=deg_to_rad(-8)
	a.update_skin(true)
	assert(a.field.valid and not a.field.missing and a.field.posed!=a.field.rest)
	assert(a.field.maps[ids[0]].size()==4 and a.field.maps[ids[1]].size()==4)
	for i in 4:assert(is_equal_approx(a.field.maps[ids[0]][i]+a.field.maps[ids[1]][i],1.0))
	var cage=Warp.new()
	var grid=Warp.Cage.grid(box.grow(65),3)
	grid.delta[4]=Vector2(9,-7)
	grid.delta[8]=Vector2(-3,4)
	grid.smooth=true
	assert(cage.try_grid(grid))
	assert(not cage.limited)
	a.warp=cage
	a.warp_space=a
	assert(a.has_warp())

func expected(a,s):
	# Ordinary parameter field (correction disabled only in a local deep copy
	# of the dictionary) plus post-skin residual, then the nonlinear Warp map.
	var saved=a.pose_corrections
	var residual=a.Corrections.field(a,s.svg_id).get(s.point_ids[1],[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])[0]
	a.pose_corrections={}
	var ordinary=a.offsets(s)[1]
	a.pose_corrections=saved
	var pre=a.base_anchors(s)[1]+ordinary+residual
	assert(a.anchors(s)[1].distance_to(pre)<EPS)
	var xf=(a.warp_space.global_transform*a.warp.basis).affine_inverse()*a.global_transform*s.matrix
	var target=xf.affine_inverse()*a.warp.map(xf*pre)
	assert(anchor(a,s).distance_to(target)<EPS,str([anchor(a,s),target]))
	# A second addition before Warp must visibly differ at the saved centre.
	if residual.length()>0.1:
		var twice=xf.affine_inverse()*a.warp.map(xf*(pre+residual))
		assert(anchor(a,s).distance_to(twice)>1.0)
		var trace=a.FX.solve(a,s,1).trace
		assert(trace[-1][1].distance_to(residual)<EPS)
	return target

func attach_seam(fig,a,s):
	var p=world_anchor(a,s)
	var follower=shape_node(fig,"ButlerFollower",PackedVector2Array([fig.to_local(p)+Vector2(0,35),fig.to_local(p)]),false)
	var fs=follower.document.shapes[0]
	follower.slide_guide=a
	follower.effects={"slide":{"source":fs.svg_id,"guide":s.svg_id,"count":fs.curve.point_count,"index":1,"anchor_id":fs.point_ids[1],"target_id":s.point_ids[1],"enabled":true,"mode":a.FX.POINT,"radius":0,"strength":100.0,"priority":9,"lo":0.0,"hi":100.0}}
	return follower

func attach_mask(fig,a,s):
	var path=a.global_transform*s.matrix*a.contour(s)
	var box=bounds(fig.global_transform.affine_inverse()*path)
	# Partial overlap, not an internal hole. The source rectangle straddles the
	# guide's right half, so clipping is nonempty and changes its area.
	var source_box=Rect2(Vector2(box.get_center().x,box.position.y-5),Vector2(box.size.x+22,box.size.y+10))
	var mask_source=shape_node(fig,"ButlerPatch",quad(source_box),true)
	var ms=mask_source.document.shapes[0]
	mask_source.patch_mask=a
	mask_source.patch_rule={"source":ms.svg_id,"count":ms.curve.point_count,"closed":true,"mask":s.svg_id,"enabled":true,"band":true,"spans":[],"fixed":false}
	return mask_source

func check_links(fig):
	var a=fig.get_node("RightPupil")
	var s=a.document.shapes[0]
	var follower=fig.get_node("ButlerFollower")
	var fs=follower.document.shapes[0]
	var seam=follower.FX.solve(follower,fs,1)
	assert(seam.warning=="",seam.warning)
	assert(follower.slide_guide==a and world_anchor(follower,fs).distance_to(world_anchor(a,s))<EPS)
	var mask_source=fig.get_node("ButlerPatch")
	var ms=mask_source.document.shapes[0]
	assert(mask_source.patch_mask==a)
	var path=a.global_transform*s.matrix*a.contour(s,[])
	if path[0]==path[-1]:path.resize(path.size()-1)
	var mask=mask_source.Patch.mask_path(mask_source,ms,a,s.svg_id)
	assert(mask.size()==path.size())
	for i in mask.size():assert((mask_source.global_transform*ms.matrix*mask[i]).distance_to(path[i])<EPS)
	var poly=mask_source.contour(ms,[])
	if poly[0]==poly[-1]:poly.resize(poly.size()-1)
	var cut=mask_source.clip_patches(poly,mask_source.Patch.prepare(mask_source,ms))
	assert(cut.error=="" and cut.clipped and not cut.pieces.is_empty() and cut.pieces!=[poly])
	return cut.pieces

func run():
	var fig=load(Scene).instantiate()
	root.add_child(fig)
	await frames()
	var a=fig.get_node("RightPupil")
	var s=a.document.shapes[0]
	set_drivers(fig,12.375,0.7)
	a.pose_corrections={s.svg_id:[{"axes":{"head_x":{"at":12.375,"neutral":0.0,"left":12.375,"right":17.625},"gaze_x":{"at":0.7,"neutral":0.4,"left":0.3,"right":0.3}},"radius":1.0,"points":{s.point_ids[1]:[Residual,Vector2.ZERO,Vector2(4,3)]}}]}
	# Enter the ordered solver path intentionally, without modifying ordinary keys.
	a.effects={"rules":{s.svg_id:{"gaze_x":{"enabled":true,"priority":1,"strength":100.0,"mix":false}}}}
	configure_rig(fig)
	await frames()
	var corrected=expected(a,s)
	print("PASS correction + two-bone mesh + Warp: exact one post-mix residual at pre-Warp anchor and final mapped anchor")
	var follower=attach_seam(fig,a,s)
	var mask=attach_mask(fig,a,s)
	await frames()
	var cut=check_links(fig)
	assert(cut!=null)
	print("PASS corrected guide feeds one-way point seam and AutoPatch silhouette at same final material point")
	# Existing policy: linear Warp is deliberately not invertible by WarpLink.
	# Require the explicit fallback (rather than claiming a solved post-Warp seam).
	var smooth_grid=a.warp.grid.duplicate(true)
	var linear_grid=smooth_grid.duplicate(true)
	linear_grid.smooth=false
	assert(a.warp.try_grid(linear_grid))
	var fs=follower.document.shapes[0]
	var fallback=follower.FX.solve(follower,fs,1)
	assert(fallback.get("warp_fallback",false) and fallback.warning!="")
	assert(a.warp.try_grid(smooth_grid))
	cut=check_links(fig)
	assert(cut!=null)
	print("PASS explicit limitation: linear Warp link remains pre-Warp with warning; restoring smooth Warp resolves exact seam")
	var ids=s.point_ids.duplicate()
	var correction=a.pose_corrections.duplicate(true)
	var keys=a.parameters.duplicate(true)
	var pack=PackedScene.new()
	assert(pack.pack(fig)==OK)
	assert(ResourceSaver.save(pack,Saved)==OK)
	var reopened=ResourceLoader.load(Saved,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
	assert(reopened)
	var first=reopened.instantiate()
	var second=reopened.instantiate()
	root.add_child(first)
	root.add_child(second)
	await frames()
	var x=first.get_node("RightPupil")
	var y=second.get_node("RightPupil")
	var xs=x.document.shapes[0]
	var ys=y.document.shapes[0]
	assert(xs.point_ids==ids and ys.point_ids==ids and x.parameters==keys and x.pose_corrections==correction)
	assert(expected(x,xs).distance_to(corrected)<EPS and expected(y,ys).distance_to(corrected)<EPS)
	var first_cut=check_links(first)
	var second_cut=check_links(second)
	assert(first_cut!=null and second_cut!=null and first_cut==cut and second_cut==cut)
	print("PASS packed scene save/reopen restores correction IDs, bones, mesh, Warp and scene-local seam/AutoPatch references")
	set_drivers(first,12.375,0.4)
	await frames()
	assert(x.Corrections.field(x,xs.svg_id).is_empty() and expected(x,xs).distance_to(corrected)>1.0)
	assert(expected(y,ys).distance_to(corrected)<EPS and y.pose_corrections==correction and first.get_node("GazeX").value!=second.get_node("GazeX").value)
	first_cut=check_links(first)
	second_cut=check_links(second)
	assert(first_cut!=null and second_cut!=null and first_cut!=cut and second_cut==cut)
	set_drivers(first,12.375,0.7)
	await frames()
	first_cut=check_links(first)
	assert(first_cut!=null and expected(x,xs).distance_to(corrected)<EPS and first_cut==cut)
	print("PASS two instances: independent driver values, seam and mask follow authored correction and restore identically")
	# A Surface may be assigned *after* an authored correction. It reads the
	# solved corrected leader contour. This is not permission to edit a controlled
	# follower in pose correction mode (the editor explicitly refuses that).
	var rel=Relief.create(x,xs)
	assert(not rel.is_empty())
	rel.height=20.0
	rel.view=10.0
	x.relief=rel
	assert(x.surface_field().prepare(x))
	var center=x.surface_field().field.bounds.get_center()
	var rest=x.surface_field().field.map(center)
	var decal=shape_node(first,"ButlerSurfaceInk",PackedVector2Array([center-Vector2(3,0),center]),false)
	var doc=decal.document.duplicate()
	doc.surface_local=true
	decal.document=doc
	decal.surface_target=x
	var ds=decal.document.shapes[0]
	assert(decal.has_surface())
	assert(world_anchor(decal,ds).distance_to(x.global_transform*rest)<EPS)
	set_drivers(first,12.375,0.4)
	await frames()
	assert(x.surface_field().prepare(x))
	var moved=x.surface_field().field.map(center)
	assert(moved.distance_to(rest)>0.1)
	assert(world_anchor(decal,ds).distance_to(x.global_transform*moved)<EPS)
	print("PASS Surface created after saved correction uses changed solved leader contour and attached Ink follows material point; live correction authoring on Surface remains limited")
	fig.free()
	first.free()
	second.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Saved))
	quit()
