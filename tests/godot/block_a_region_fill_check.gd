extends SceneTree

const Region=preload("res://addons/atelier/editor/region_fill.gd")

func edge(a:Vector2,b:Vector2,xf:=Transform2D.IDENTITY,out_handle:=Vector2.ZERO,in_handle:=Vector2.ZERO)->Dictionary:
	var c:=Curve2D.new()
	c.add_point(a,Vector2.ZERO,out_handle)
	c.add_point(b,in_handle)
	return {"curve":c,"transform":xf}

func rectangle(top_left:Vector2,size:Vector2)->Array:
	var a:=top_left
	var b:=a+Vector2(size.x,0)
	var c:=a+size
	var d:=a+Vector2(0,size.y)
	# Intentionally reverse two independent paths.
	return [edge(a,b),edge(c,b),edge(c,d),edge(a,d)]

func _initialize():
	var paths:=rectangle(Vector2.ZERO,Vector2(100,80))
	var result:=Region.find_region(paths,Vector2(50,40))
	assert(result.status=="ok" and result.path_indices.size()==4 and result.curve.point_count==5)
	assert(result.curve.get_point_position(0)==result.curve.get_point_position(4))
	assert(paths[0].curve.point_count==2)
	print("PASS region fill: four independent edges, including reversed edges, form a new editable closed curve")

	var xf:=Transform2D(0.35,Vector2(1.2,0.8),0.12,Vector2(200,40))
	var curved:=rectangle(Vector2.ZERO,Vector2(100,80))
	curved[0]=edge(Vector2.ZERO,Vector2(100,0),Transform2D.IDENTITY,Vector2(20,-30),Vector2(-20,-30))
	for path in curved:path.transform=xf
	var original:Curve2D=curved[0].curve
	var handle:=original.get_point_out(0)
	result=Region.find_region(curved,xf*Vector2(50,30))
	assert(result.status=="ok")
	assert(result.curve.get_point_out(0).is_equal_approx(xf.basis_xform(handle)))
	assert(original.get_point_out(0)==handle and original.point_count==2)
	print("PASS region fill: copied cubic handles survive a shared affine space without mutating sources")

	var gap:=rectangle(Vector2.ZERO,Vector2(100,80))
	gap[-1]=edge(Vector2(0,0.01),Vector2(0,80))
	assert(Region.find_region(gap,Vector2(50,40)).status!="ok")
	var branch:=paths.duplicate()
	branch.append(edge(Vector2.ZERO,Vector2(-30,20)))
	assert(Region.find_region(branch,Vector2(50,40)).status!="ok")
	assert(Region.find_region(paths,Vector2(140,40)).status!="ok")
	assert(Region.find_region(paths,Vector2(0,40)).status=="boundary")
	print("PASS region fill: open gaps, degree-three branches, outside and boundary clicks do not create a fill")

	var separated:=paths+rectangle(Vector2(200,0),Vector2(80,60))
	assert(Region.find_region(separated,Vector2(240,30)).status=="ok")
	var crossing:=paths.duplicate(true)
	crossing.append(edge(Vector2(-20,40),Vector2(120,40)))
	assert(Region.find_region(crossing,Vector2(50,20)).status=="ambiguous")
	var nested:=paths+rectangle(Vector2(30,20),Vector2(40,40))
	assert(Region.find_region(nested,Vector2(10,10)).status=="nested")
	assert(Region.find_region(nested,Vector2(50,40)).status=="ambiguous")
	var closed:=Curve2D.new()
	for p in [Vector2(30,20),Vector2(70,20),Vector2(70,60),Vector2(30,60)]:closed.add_point(p)
	var blocker:={"curve":closed,"closed":true}
	assert(Region.find_region(paths+[blocker],Vector2(10,10)).status=="nested")
	assert(Region.find_region([blocker],Vector2(50,40)).status=="existing_closed")
	var bow:=[edge(Vector2(0,0),Vector2(100,80)),edge(Vector2(100,80),Vector2(0,80)),edge(Vector2(0,80),Vector2(100,0)),edge(Vector2(100,0),Vector2(0,0))]
	assert(Region.find_region(bow,Vector2(50,10)).status!="ok")
	print("PASS region fill: distinct loops work, crossings, nested cycles and self-intersection refuse")

	var many:=[]
	many.resize(Region.MAX_PATHS+1)
	assert(Region.find_region(many,Vector2.ZERO).status=="limit")
	print("PASS region fill: path budget refuses oversized input")
	var top=Region.intersection_face(crossing,Vector2(50,20))
	assert(top.status=="ok" and top.curve.point_count==5 and top.path_indices.size()==4,str(top))
	assert(top.path_indices.has(4) and not top.path_indices.has(2))
	for i in top.curve.point_count:assert(top.curve.get_point_position(i).y<=40)
	crossing.append(edge(Vector2(50,-20),Vector2(50,100)))
	for at in [Vector2(25,20),Vector2(75,20),Vector2(25,60),Vector2(75,60)]:
		var cell=Region.intersection_face(crossing,at)
		assert(cell.status=="ok" and cell.curve.point_count==5,str(cell))
		for i in cell.curve.point_count:
			var diff=(cell.curve.get_point_position(i)-at).abs()
			assert(diff.is_equal_approx(Vector2(25,20)))
	assert(Region.intersection_face(crossing,Vector2(50,20)).status=="boundary")
	assert(Region.intersection_face(crossing,Vector2(-8,-8)).status=="outside")
	assert(Region.intersection_face(nested,Vector2(5,5)).status!="ok")
	assert(Region.intersection_face(gap,Vector2(50,40)).status!="ok")
	assert(Region.intersection_face(paths+[paths[0]],Vector2(50,40)).status!="ok")
	assert(Region.intersection_face(curved,xf*Vector2(50,40)).status=="ok")
	for item in crossing:item.transform=xf
	assert(Region.intersection_face(crossing,xf*Vector2(25,20)).status=="ok")
	print("PASS explicit face walk selects four split cells, affine, no overlaps, gaps, holes or curved approximations")
	# The two cubic arches meet at t=1/4 and 3/4. Both directed edges
	# have identical endpoints but different tangent order.
	var lens:=[]
	for side in [1,-1]:
		var y:float=0 if side==1 else 90
		lens.append(edge(Vector2(0,y),Vector2(120,y),Transform2D.IDENTITY,Vector2(40,side*80),Vector2(-40,side*80)))
	var center:=Vector2(60,45)
	var full=Region.intersection_face(lens,center)
	assert(full.status=="ok" and full.path_indices.size()==2 and full.curve.point_count==3,str(full))
	for j in 2:
		for k in 101:
			var p:Vector2=full.curve.sample(j,k/100.0)
			var t:=p.x/120.0
			assert(t>=0.24999 and t<=0.75001)
			assert(absf(absf(p.y-45.0)-(240.0*t*(1.0-t)-45.0))<0.0001,str(p))
	assert(Region.intersection_face(lens,Vector2(30,45)).status=="boundary")
	assert(Region.intersection_face(lens,Vector2(10,45)).status=="outside")
	var divided:=lens+[edge(Vector2(60,-10),Vector2(60,100))]
	var left=Region.intersection_face(divided,Vector2(45,45))
	assert(left.status=="ok" and left.curve.point_count==4 and left.path_indices.size()==3,str(left))
	var filled:={"closed":true,"fill_only":true,"curve":left.curve}
	assert(Region.intersection_face(divided+[filled],Vector2(45,45)).status=="existing_closed")
	assert(Region.intersection_face(divided+[filled],Vector2(75,45)).status=="ok")
	assert(Region.intersection_face(divided+[{"closed":true,"fill_only":true,"curve":full.curve}],Vector2(75,45)).status!="ok")
	for item in divided:item.transform=xf
	for x in [45,75]:
		var half=Region.intersection_face(divided,xf*Vector2(x,45))
		assert(half.status=="ok" and half.curve.point_count==4,str(half))
		for j in 3:
			var q:Vector2=xf.affine_inverse()*half.curve.sample(j,0.5)
			assert(absf(q.x-60)<0.0001 or absf(absf(q.y-45)-(q.x*(120-q.x)/60.0-45))<0.0002,str(q))
	print("PASS exact two-arc lens, affine mixed line cuts, adjacent curved cells and prior paint")
	var arc=edge(Vector2.ZERO,Vector2(120,0),Transform2D.IDENTITY,Vector2(40,80),Vector2(-40,80))
	for y in [60.0,59.999996,60.000004]:
		assert(Region.intersection_face([arc,edge(Vector2(0,y),Vector2(120,y))],center).status!="ok")
	assert(Region.intersection_face([arc,arc],center).status!="ok")
	assert(Region.intersection_face([null],center).status=="invalid_input")
	assert(Region.intersection_face([arc],Vector2(NAN,1)).status=="invalid_input")
	var bad:=arc.duplicate()
	bad.transform=Transform2D(0,Vector2(INF,0))
	assert(Region.intersection_face([bad],center).status=="invalid_input")
	print("PASS tangency, near tangency, coincidence and non-finite inputs refused")
	# Three transverse roots of the same pair produce two separate lenses.
	var wave=edge(Vector2(0,-20),Vector2(120,20),Transform2D.IDENTITY,Vector2(40,100),Vector2(-40,-100))
	var rail=edge(Vector2(0,0),Vector2(120,0))
	for p in [Vector2(38,3),Vector2(82,-3)]:
		var lobe=Region.intersection_face([wave,rail],p)
		assert(lobe.status=="ok" and lobe.curve.point_count==3,str(lobe))
	var overlap:Dictionary=rectangle(Vector2(30,10),Vector2(10,10))[0]
	overlap.curve.add_point(Vector2(40,20))
	overlap.curve.add_point(Vector2(30,20))
	overlap.closed=true
	overlap.fill_only=true
	assert(Region.intersection_face(paths+[overlap],Vector2(71,47)).status!="ok")
	print("PASS triple crossing and partial paint overlap away from click")
	var ring=Region.intersection_face(nested,Vector2(5,5),true)
	assert(ring.status=="ok" and ring.path_indices.size()==8 and ring.hole.point_count==5,str(ring))
	assert(Region.intersection_face(nested,Vector2(40,30),true).status!="ok")
	assert(Region.intersection_face(nested+rectangle(Vector2(40,30),Vector2(10,10)),Vector2(5,5),true).status!="ok")
	assert(Region.intersection_face(nested+[edge(Vector2(0,0),Vector2(-10,0))],Vector2(5,5),true).status!="ok")
	var round_hole=rectangle(Vector2(30,20),Vector2(40,40))
	round_hole[0].curve.set_point_out(0,Vector2(10,-12))
	round_hole[0].curve.set_point_in(1,Vector2(-10,-12))
	for part in round_hole:part.transform=xf
	var band=Region.intersection_face(curved+round_hole,xf*Vector2(10,10),true)
	assert(band.status=="ok" and band.hole.get_point_out(0).is_equal_approx(xf.basis_xform(Vector2(10,-12))),str(band))
	print("PASS single compound annulus, affine cubic hole, inner clicks, extra cycles and branches refused")
	quit()
