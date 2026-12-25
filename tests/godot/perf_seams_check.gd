extends SceneTree
const Seams=preload("res://addons/atelier/runtime/seams.gd")
const EPS=0.000001
func _initialize():call_deferred("measure")
func measure():
	var data=FileAccess.open("res://tests/proof/TieIntegratedParity.bin",FileAccess.READ).get_var()
	var scene=load(data.scene).instantiate()
	root.add_child(scene)
	for i in 12:await process_frame
	var stripe=scene.get_node(data.stripe_path)
	var thread=scene.get_node(data.thread_path)
	var control=scene.get_node(data.control_path)
	var shape=stripe.document.shapes[0]
	var timings=[0,0]
	for v in range(-100,101,5):
		control.value=v
		for a in [scene.get_node(data.silk_path),thread,stripe]:
			a.refresh_values()
			a._process(0.0)
		for path in [stripe.free_contour(shape,[]),stripe.contour(shape,[])]:
			var t=Time.get_ticks_usec()
			var old=reference_loop(path)
			timings[0]+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec()
			var new=Seams.valid_loop(path)
			timings[1]+=Time.get_ticks_usec()-t
			assert(old==new)
	print("PASS seam 82 actual composed closed contours match original validity; avg old/new usec ",timings.map(func(t):return t/82.0))
	var rng=RandomNumberGenerator.new()
	rng.seed=1234
	for i in 300:
		var loop=PackedVector2Array()
		var n=5+i%30
		for j in n:loop.append(Vector2.from_angle(j*TAU/n)*(10+rng.randf()*15))
		if i%3==1:loop[2]=loop[-2]+Vector2(0,0.0000005)
		if i%3==2:loop[2]=loop[3]
		loop.append(loop[0])
		assert(Seams.valid_loop(loop)==reference_loop(loop))
		var source=PackedVector2Array()
		var marks=[]
		var guide=PackedVector2Array()
		for j in 3+i%100:
			source.append(Vector2(j,rng.randf()*10))
			marks.append(j*0.1)
		for j in 4+i%80:guide.append(Vector2(j,rng.randf()*10))
		assert(Seams.match_arc(source,marks,guide)==reference_match(source,marks,guide))
	print("PASS seam 300 deterministic simple, crossing, near-boundary and degenerate loops plus exact match_arc samples")
	root.remove_child(scene)
	scene.free()
	quit()

func reference_sample(seq, knots, t):
	for i in range(1,knots.size()):
		if t == knots[i]: return seq[i]
		if t < knots[i]:
			return lerp(seq[i-1],seq[i],inverse_lerp(knots[i-1],knots[i],t))
	return seq[-1]

func reference_match(source, marks, guide):
	var a = Seams.lengths(source)
	var b = Seams.lengths(guide)
	if a.is_empty() or b.is_empty(): return {}
	var knots = b.duplicate()
	for t in a:
		if not knots.has(t): knots.append(t)
	knots.sort()
	var shared = PackedVector2Array()
	var material = []
	for t in knots:
		var q = reference_sample(guide,b,t)
		if not shared.is_empty() and q == shared[-1]: continue
		shared.append(q)
		material.append(reference_sample(marks,a,t))
	return {"path":shared,"marks":material}

func reference_loop(p):
	if p.size()<4 or p[0]!=p[-1]: return false
	var flat = p.slice(0,-1)
	if Geometry2D.triangulate_polygon(flat).is_empty(): return false
	for i in flat.size():
		var a = p[i]
		var b = p[i+1]
		if a.distance_to(b)<EPS: return false
		for j in range(i+2,flat.size()):
			if i==0 and j==flat.size()-1: continue
			if Geometry2D.segment_intersects_segment(a,b,p[j],p[j+1])!=null: return false
			for v in [p[j],p[j+1]]:
				if Geometry2D.get_closest_point_to_segment(v,a,b).distance_to(v)<EPS: return false
	return true
