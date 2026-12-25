extends SceneTree
const Art=preload("res://addons/atelier/runtime/art.gd")
const Picking=preload("res://addons/atelier/editor/selection.gd")
class Sink:
	func draw_set_transform_matrix(_a):pass
	func draw_colored_polygon(_a,_b):pass
	func draw_polyline(_a,_b,_c,_d):pass
	func shade_triangles(_a,_b,_c):pass
func _initialize():call_deferred("measure")
func stats(a):
	a.sort()
	return [float(a.reduce(func(x,y):return x+y,0))/a.size()/1000.0,a[int(a.size()/2)]/1000.0,a[mini(a.size()-1,ceili(0.95*a.size())-1)]/1000.0]
func paths(pick,a,fast):
	return pick.call("visible_geometry",a) if fast else pick.geometry(a)
func render(a,sink,fast):
	if fast:a.call("render_to",sink,true)
	else:a.render_to(sink)
func measure():
	var file=FileAccess.open("res://tests/proof/PerfCanonical05Parity.bin",FileAccess.READ)
	if file==null:file=FileAccess.open("res://tests/proof/TieIntegratedParity.bin",FileAccess.READ)
	var data=file.get_var()
	file.close()
	var scene=load(data.scene).instantiate()
	root.add_child(scene)
	for i in 12:await process_frame
	var drawings=scene.find_children("*","Node2D",true,false).filter(func(n):return n is Art and n.is_visible_in_tree())
	print("FULL TIE artworks ",drawings.map(func(n):return str(n.name)))
	assert(drawings.size()>0)
	var control=scene.get_node(data.control_path)
	var pick=Picking.new()
	var sink=Sink.new()
	var fast=pick.has_method("visible_geometry")
	for phase in ["idle","moving"]:
		var process_times=[]
		var render_times=[]
		var overlay_times=[]
		var sum_times=[]
		for a in drawings:render(a,sink,fast)
		for j in 30:
			if phase=="moving":control.value=-100+j*200.0/29.0
			var t=Time.get_ticks_usec()
			for a in drawings:a.refresh_values()
			for a in drawings:a._process(0.0)
			var process_usec=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec()
			if phase=="moving":
				for a in drawings:render(a,sink,fast)
			var render_usec=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec()
			var actual=[]
			for a in drawings:actual.append(paths(pick,a,fast))
			assert(actual.any(func(v):return not v.is_empty()))
			var overlay_usec=Time.get_ticks_usec()-t
			process_times.append(process_usec)
			render_times.append(render_usec)
			overlay_times.append(overlay_usec)
			sum_times.append(process_usec+render_usec+overlay_usec)
			if fast:
				for a in drawings:assert(paths(pick,a,true)==paths(pick,a,false))
			if j%10==0:await process_frame
		print("FULL TIE fast=",fast," ",phase," ms avg/p50/p95 process ",stats(process_times)," render ",stats(render_times)," overlay ",stats(overlay_times)," sum ",stats(sum_times))
	if fast:
		root.canvas_transform=Transform2D(0.0,Vector2(1.7,1.7),0.0,Vector2(24,18))
		for a in drawings:assert(paths(pick,a,true)==paths(pick,a,false))
		print("PASS all visible tie paths exact at 60 samples and after canvas zoom/translation")
	if is_instance_valid(pick.multi.proxy):pick.multi.proxy.free()
	root.remove_child(scene)
	scene.free()
	quit()
