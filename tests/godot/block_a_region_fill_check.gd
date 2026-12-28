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
	var crossing:=paths.duplicate()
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
	quit()
