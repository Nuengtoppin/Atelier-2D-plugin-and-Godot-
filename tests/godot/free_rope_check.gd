extends SceneTree
# Loaded scene, actual soft-contour runtime, fixed timestep; no test-only solver.
func _initialize():run.call_deferred()

func length(b):
	var total=0.0
	for i in b.p.size()-1:total+=b.p[i].distance_to(b.p[i+1])
	return total

func prepare(art,s,pins,resistance,free=true,gravity=1500.0):
	var effects=art.effects.duplicate(true)
	var m=effects.line_physics[s.svg_id]
	m.pins=pins
	m.whole_path=true
	m.path_value=1.0
	art.effects=effects
	var cfg=art.soft_settings.duplicate(true)
	cfg[s.svg_id].free_rope=free
	cfg[s.svg_id].stretch=resistance
	cfg[s.svg_id].gravity=gravity
	cfg[s.svg_id].elastic=0.0
	cfg[s.svg_id].damping=4.0
	art.soft_settings=cfg
	var b=art.body_for(s)
	b.reset()
	return b

func run():
	var source=load("res://examples/Willow/Studio.tscn")
	var scene=source.instantiate()
	var other=source.instantiate()
	root.add_child(scene)
	root.add_child(other)
	var a=scene.get_node("Figure/Silk")
	var b=other.get_node("Figure/Silk")
	a.set_process(false)
	b.set_process(false)
	var s=a.document.shapes[0]
	var t=b.document.shapes[0]
	var quiet=b.body_for(t)
	var pinned={0:1}
	var stiff=prepare(a,s,pinned,1.0)
	var total=stiff.perimeter
	for i in 600:stiff.advance(1.0/60)
	var tight=length(stiff)/total
	print("one pin high resistance length ratio ",tight," end offset ",stiff.p[-1]-stiff.p[0])
	assert(stiff.p[0]==stiff.rest[0])
	assert(stiff.p[-1].y-stiff.p[0].y>total*0.65)
	assert(absf(stiff.p[-1].x-stiff.p[0].x)<total*0.6)
	var floppy=prepare(a,s,pinned,0.0)
	for i in 600:floppy.advance(1.0/60)
	var loose=length(floppy)/total
	print("one pin low resistance length ratio ",loose)
	assert(loose>tight+0.15)
	var end=a.effects.line_physics[s.svg_id].knots.size()-1
	var double=prepare(a,s,{0:1,end:1},0.95)
	for i in 240:double.advance(1.0/60)
	assert(double.p[0]==double.rest[0] and double.p[-1]==double.rest[-1])
	assert(double.p[double.p.size()/2].distance_to(double.rest[double.p.size()/2])>1)
	var falling=prepare(a,s,{},0.95)
	var initial=falling.p[0]
	for i in 120:falling.advance(1.0/60)
	assert(falling.p[0].y>initial.y+100.0)
	assert(quiet.p==quiet.rest and quiet.held==-1)
	var old=prepare(a,s,pinned,0.95,false)
	for i in 600:old.advance(1.0/60)
	assert(old.p[-1].distance_to(old.rest[-1])<total*0.5)
	print("PASS free rope with zero, one, two pins, stretch settings and legacy memory; separate instance unaffected")
	check_leaf(a,a.document.shapes[1])
	check_branch(scene.get_node("Figure/Willow"))
	quit()

func check_leaf(a,s):
	var b=a.body_for(s)
	var largest=0.0
	for k in 8:
		b.reset()
		b.held=b.p.size()/3
		b.goal=b.rest[b.held]+Vector2.RIGHT.rotated(k*PI/4)*30
		b.wake()
		for i in 70:b.advance(1.0/60)
		b.release()
		var before=b.p.duplicate()
		for i in 30:
			b.advance(1.0/60)
			assert(b.valid_loop(b.p))
			for j in b.p.size():largest=maxf(largest,b.p[j].distance_to(before[j]))
			before=b.p.duplicate()
		assert(b.held<0)
	# Construct a severe post-release attempted fold at an otherwise valid
	# translated pose. A rejected step must not teleport to the drawn rest.
	b.reset()
	b.config=b.config.duplicate()
	b.config.area=1.0
	for i in b.p.size():b.p[i]+=Vector2(50,40)
	b.wake()
	b.velocity[0]=Vector2(300000,-400000)
	b.step()
	assert(b.limited>0)
	assert(b.p[0].distance_to(b.rest[0])>10)
	assert(b.valid_loop(b.p))
	print("PASS Q08 rejected post-release fold retains last valid pose; maximum sample displacement after normal release ",largest)

func check_branch(art):
	art.set_process(false)
	var rule=art.branch_rules[0]
	var stem=art.Branch.find(art,rule.stem)
	var limb=art.Branch.find(art,rule.limb)
	var cfg=art.soft_settings.duplicate(true)
	cfg[limb.svg_id]={"enabled":true,"elastic":0.0,"damping":4.0,"gravity":1500.0,"area":0.0,"free_rope":true,"stretch":1.0}
	art.soft_settings=cfg
	var b=art.body_for(limb)
	var first=limb.point_ids[0]==rule.end
	var pin=0 if first else b.p.size()-1
	assert(b.mobility[pin]==0)
	for i in 120:b.advance(1.0/60)
	var posed=art.contour(limb)
	var anchor=art.Branch.anchor_at(art.Branch.pose(art,stem),stem.point_ids.find(rule.anchor))
	assert((limb.matrix*posed[0 if first else -1]).distance_to(stem.matrix*anchor)<0.001)
	assert(b.p[pin]==b.rest[pin])
	assert(b.p[-1 if first else 0].distance_to(b.rest[-1 if first else 0])>1)
	print("PASS free rope with one-way T/Y branch support and zero visible seam gap")
