extends SceneTree
const Sink=preload("res://addons/atelier/runtime/screen_renderer.gd")
const SIZE=Vector2i(640,360)
class Probe extends Node2D:
	var clipped=false
	var path:PackedVector2Array
	var xf=Transform2D.IDENTITY
	func drawable_rect():return Rect2(Vector2.ZERO,Vector2(SIZE))
	func _draw():
		draw_rect(drawable_rect(),Color.WHITE)
		var sink=Sink.new(self,xf,Color.WHITE,true)
		sink.draw_set_transform_matrix(Transform2D.IDENTITY)
		if clipped:sink.draw_polyline(path,Color("512f46"),7.0,true)
		else:sink.paint_line(path,Color("512f46"),7.0,null,Rect2())

func _initialize():run.call_deferred()

func sample(path,xf,clipped):
	var viewport=SubViewport.new()
	viewport.size=SIZE
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var painter=Probe.new()
	painter.clipped=clipped
	painter.path=path
	painter.xf=xf
	viewport.add_child(painter)
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var img=viewport.get_texture().get_image()
	viewport.queue_free()
	return img

func run():
	assert(DisplayServer.get_name()!="headless")
	var path=PackedVector2Array()
	for i in range(-48,49):path.append(Vector2(i*90,sin(i*.3)*19))
	var across=PackedVector2Array()
	for i in range(-80,-1):across.append(Vector2(i*90,80))
	across.append(Vector2(-600,80))
	across.append(Vector2(900,100))
	for i in range(12,75):across.append(Vector2(i*90,100))
	var cases=[[path,Transform2D(0.0,Vector2(320,180))],[path,Transform2D(Vector2(-3.98,0.3),Vector2(.16,2.1),Vector2(320,180))],[across,Transform2D.IDENTITY]]
	for case in cases:
		var original=await sample(case[0],case[1],false)
		var clipped=await sample(case[0],case[1],true)
		assert(original.get_size()==clipped.get_size())
		var a=original.get_data();var b=clipped.get_data()
		var max_delta=0
		var count=0
		for i in a.size():
			max_delta=maxi(max_delta,absi(int(a[i])-int(b[i])))
			if a[i]!=b[i]:count+=1
		assert(max_delta<=1,str([count,max_delta,case[1]]))
		print("PASS fast clipped vs complete stroke pixel max LSB=",max_delta," changed channels=",count)
	print("PASS culling GPU visible geometry, affine reflection and offscreen endpoints")
	quit()
