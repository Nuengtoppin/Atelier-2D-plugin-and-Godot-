extends SceneTree
const FX=preload("res://addons/atelier/runtime/effects.gd")

func _initialize():
	run.call_deferred()

static func anchor(n,index):
	var s=n.document.shapes[0]
	var marks=[]
	var path=n.global_transform*s.matrix*n.contour(s,marks)
	for i in marks.size():
		if absf(marks[i]-index)<0.00001:return path[i]
	return Vector2.INF

static func gap(a):
	var b=a.slide_guide
	var rule=a.effects.slide
	var point=anchor(a,rule.index)
	var s=b.document.shapes[0]
	if rule.mode==FX.POINT:return point.distance_to(anchor(b,s.point_ids.find(rule.target_id)))
	var path=b.global_transform*s.matrix*b.contour(s)
	var nearest=FX.project(path,point,-1).point
	var material=b.global_transform*s.matrix*b.before_warp(s)
	var expected=FX.project(material,Vector2.ZERO,a.slide_position*0.01).point
	var frame=b.warp_space.global_transform*b.warp.basis
	expected=frame*b.warp.map(frame.affine_inverse()*expected)
	return maxf(point.distance_to(expected),point.distance_to(nearest))

func run():
	var packed=load("res://tests/proof/WarpLinksB2.tscn")
	var counts={}
	for copy in 2:
		var scene=packed.instantiate()
		root.add_child(scene)
		for i in 4:await process_frame
		for a in scene.find_children("*","Node2D",true,false):
			if not a.has_method("contour") or not is_instance_valid(a.slide_guide):continue
			var rule=a.effects.slide
			counts[rule.mode]=counts.get(rule.mode,0)+1
			assert(gap(a)<0.01,str([a.name,gap(a)]))
			if rule.mode==1:
				for travel in [0,17,50,83,100]:
					a.slide_position=travel
					assert(gap(a)<0.01,str([travel,gap(a)]))
			var guide=a.slide_guide
			var stamp=a.motion_version
			var grid=guide.warp.grid.duplicate(true)
			grid.delta[4]+=Vector2(2,1)
			assert(guide.warp.try_grid(grid))
			for i in 3:await process_frame
			assert(a.motion_version>stamp and gap(a)<0.01)
			var src_grid=a.warp.grid.duplicate(true)
			src_grid.delta[4]+=Vector2(-3,1.5)
			assert(a.warp.try_grid(src_grid))
			var old_transform=guide.transform
			guide.transform=Transform2D(0.11,Vector2(1.05,0.95),0,Vector2(3,7))*old_transform
			assert(gap(a)<0.01,str(["curved",gap(a)]))
			guide.transform=old_transform
			var saved=guide.warp.basis
			guide.warp.basis=Transform2D(Vector2.ZERO,Vector2.DOWN,Vector2.ZERO)
			assert(FX.solve(a,a.document.shapes[0]).get("warp_fallback",false))
			guide.warp.basis=saved
			guide.slide_guide=a
			assert(not FX.solve(a,a.document.shapes[0]).warning.is_empty())
			guide.slide_guide=null
			assert(gap(a)<0.01)
		scene.free()
	assert(counts.get(1)==4 and counts.get(FX.POINT)==6,str(counts))
	print("PASS B2 two runtime instances, both directions, Travel, guide updates, singular basis and cycles")
	quit()
