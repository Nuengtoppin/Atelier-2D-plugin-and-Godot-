extends SceneTree
const FX=preload("res://addons/atelier/runtime/effects.gd")
const Patch=preload("res://addons/atelier/runtime/autopatch.gd")
const Stroke=preload("res://addons/atelier/runtime/stroke.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")
const Pick=preload("res://addons/atelier/editor/selection.gd")
class Sink:
	func draw_set_transform_matrix(_a):pass
	func draw_colored_polygon(_a,_b):pass
	func draw_polyline(_a,_b,_c,_d):pass
	func shade_triangles(_a,_b,_c):pass
func _initialize(): call_deferred("measure")
func measure():
	var data=FileAccess.open("res://tests/proof/TieIntegratedParity.bin",FileAccess.READ).get_var()
	var scene=load(data.scene).instantiate()
	root.add_child(scene)
	for i in 12:await process_frame
	var thread=scene.get_node(data.thread_path)
	var silk=scene.get_node(data.silk_path)
	var stripe=scene.get_node(data.stripe_path)
	var control=scene.get_node(data.control_path)
	var drawings=[thread,silk,stripe]
	var pick=Pick.new()
	var sh=thread.document.shapes[0]
	var marks=[]
	var line=thread.contour(sh,marks)
	var mask=thread.mask_for(sh)
	print("DETAIL thread path ",line.size()," mask ",mask.size())
	for a in drawings:
		var t=Time.get_ticks_usec()
		for j in 10:pick.geometry(a)
		print("DETAIL geometry ",a.name," usec ",(Time.get_ticks_usec()-t)/10.0)
	var cut_start=Time.get_ticks_usec()
	for j in 10:thread.Patch.cut(line,marks,thread.patch_rule.spans,mask)
	print("DETAIL cut only usec ",(Time.get_ticks_usec()-cut_start)/10.0)
	for phase in ["idle","moving"]:
		var ts=[0,0,0,0,0,0,0]
		var sink=Sink.new()
		for j in 100:
			if phase=="moving":control.value=-100+(j*2)%201
			var t=Time.get_ticks_usec()
			for a in drawings:a.refresh_values()
			ts[0]+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec()
			for a in drawings:a._process(0.0)
			ts[1]+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec()
			FX.guide_path(thread)
			ts[2]+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec()
			var fresh=[]
			for a in drawings:fresh.append(pick.geometry(a))
			assert(fresh.size()==3 and fresh.all(func(paths):return not paths.is_empty()))
			ts[3]+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec()
			for a in drawings:FX.solve(a,a.document.shapes[0],0)
			ts[4]+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec()
			if phase=="moving" or j==0:
				for a in drawings:a.render_to(sink,true)
			ts[5]+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec()
			for a in drawings:pick.visible_geometry(a)
			ts[6]+=Time.get_ticks_usec()-t
			if phase=="moving" or j==0:
				var actual_marks=[]
				var actual_line=thread.contour(sh,actual_marks)
				var actual_mask=thread.mask_for(sh)
				assert(Patch.cut(actual_line,actual_marks,thread.patch_rule.spans,actual_mask)==reference_cut(actual_line,actual_marks,thread.patch_rule.spans,actual_mask))
				for k in drawings.size():
					var vis=pick.visible_geometry(drawings[k])
					if vis!=fresh[k]:
						print("DIFF ",drawings[k].name," ",vis.size()," vs ",fresh[k].size())
						for a in mini(vis.size(),fresh[k].size()):
							print("  path ",a," ",vis[a][0].size()," vs ",fresh[k][a][0].size()," widths ",vis[a][2]," ",fresh[k][a][2]," first: ",vis[a][0][0]," ",fresh[k][a][0][0])
						assert(false)
			if j%10==0:await process_frame
		print("PERF ",phase," avg usec/iteration refresh3 idle_process3 guide geometry3 solve3 record3 visible3: ",ts.map(func(v):return v/100.0))
	print("PASS exact renderer paths and AutoPatch narrow phase parity at 101 sampled Tie poses")
	var rng=RandomNumberGenerator.new()
	rng.seed=1234
	for i in 200:
		var polygon=PackedVector2Array()
		var samples=12+i%18
		for j in samples:polygon.append(Vector2.from_angle(j*TAU/samples)*(10+rng.randf()*10))
		var path=PackedVector2Array([Vector2(-30,0),polygon[0],polygon[0]+Vector2(0,0.0005),Vector2(rng.randf_range(-10,10),rng.randf_range(-10,10)),Vector2(0,30)])
		var coords=[0.0,1.0,2.0,3.0,4.0]
		var spans=[Vector3(0,4,1)]
		assert(Patch.cut(path,coords,spans,polygon)==reference_cut(path,coords,spans,polygon))
	print("PASS exact AutoPatch runs, pieces, lengths at 200 deterministic near-boundary random geometries")
	if is_instance_valid(pick.multi.proxy):pick.multi.proxy.free()
	pick=null
	root.remove_child(scene)
	scene.free()
	quit()

func reference_cut(path,marks,spans,mask):
	var runs=[]
	var run_marks=[]
	var pieces=[]
	var line=PackedVector2Array()
	var line_marks=[]
	var removed=0.0
	for i in range(1,path.size()):
		var a=path[i-1]
		var b=path[i]
		var d=b-a
		if d.length_squared()<0.0000001:continue
		var u=marks[i-1]
		var v=marks[i]
		var cuts=[0.0,1.0]
		for span in spans:
			for x in [span.x,span.y]:
				if x>u and x<v:cuts.append((x-u)/(v-u))
		for j in mask.size():
			var hit=Geometry2D.segment_intersects_segment(a,b,mask[j-1],mask[j])
			if hit!=null:cuts.append(clampf((hit-a).dot(d)/d.length_squared(),0,1))
			elif Geometry2D.get_closest_point_to_segment(mask[j],a,b).distance_squared_to(mask[j])<0.000001:
				cuts.append(clampf((mask[j]-a).dot(d)/d.length_squared(),0,1))
		cuts.sort()
		for j in range(1,cuts.size()):
			var l=cuts[j-1]
			var r=cuts[j]
			if r-l<0.00000001:continue
			var mid=(l+r)*0.5
			var mode=Patch.mode_at(spans,lerpf(u,v,mid))
			var hide=mode==Patch.HIDE and mask.size()>=3 and Stroke.inside(a.lerp(b,mid),mask)
			var p=a.lerp(b,l)
			var q=a.lerp(b,r)
			pieces.append([p,q,mode,hide])
			if hide:
				removed+=p.distance_to(q)
				if line.size()>1:
					runs.append(line)
					run_marks.append(line_marks)
				line=PackedVector2Array()
				line_marks=[]
			else:
				if line.is_empty():
					line.append(p)
					line_marks.append(lerpf(u,v,l))
				line.append(q)
				line_marks.append(lerpf(u,v,r))
	if line.size()>1:
		if runs.size() and line[-1].is_equal_approx(runs[0][0]) and path[0]==path[-1]:
			line.append_array(runs[0].slice(1))
			runs[0]=line
			run_marks[0]=line_marks+run_marks[0].slice(1)
		else:
			runs.append(line)
			run_marks.append(line_marks)
	return {"runs":runs,"run_marks":run_marks,"pieces":pieces,"removed":removed}
