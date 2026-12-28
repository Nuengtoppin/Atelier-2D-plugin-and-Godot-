extends SceneTree
## Run with a renderer. Compare inherited Modulate to compositing the same
## overlapping opaque image layers once through a native CanvasGroup.
const ImageLayer=preload("res://addons/atelier/runtime/image_layer.gd")
const Layer=preload("res://addons/atelier/runtime/layer.gd")
const EditCanvas=preload("res://addons/atelier/editor/edit_canvas.gd")
const Cage=preload("res://addons/atelier/runtime/cage.gd")
const Warp=preload("res://addons/atelier/runtime/warp.gd")

class Preview extends Node2D:
	const Sink=preload("res://addons/atelier/runtime/screen_renderer.gd")
	var source
	var canvas
	func _draw():
		for art in source.get_children():
			if not art.has_method("render_to"):continue
			art.render_to(Sink.new(self,art.global_transform,canvas.tint_for(art)),true)

func _initialize():
	run.call_deferred()

func viewport():
	var view=SubViewport.new()
	view.size=Vector2i(96,64)
	view.transparent_bg=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	return view

func artwork(parent):
	for i in 2:
		var layer=ImageLayer.new()
		layer.position=Vector2(8+32*i,8)
		var image=Image.create_empty(48,48,false,Image.FORMAT_RGBA8)
		image.fill(Color.BLUE if i else Color.RED)
		layer.source=ImageLayer.ImageSource.new()
		assert(layer.source.encode(image,Rect2(0,0,48,48),"ink.png"))
		parent.add_child(layer)

func run():
	if DisplayServer.get_name()=="headless":
		push_error("Layer opacity requires a GPU renderer.")
		quit(1)
		return
	var native=viewport()
	var edit=viewport()
	var composite=viewport()
	var group=Layer.new()
	group.set_meta("atelier_group",true)
	group.modulate.a=0.5
	native.add_child(group)
	artwork(group)
	var preview=Preview.new()
	preview.source=group
	preview.canvas=EditCanvas.new()
	preview.canvas.scene=group
	edit.add_child(preview)
	var isolated=CanvasGroup.new()
	isolated.self_modulate.a=0.5
	composite.add_child(isolated)
	artwork(isolated)
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var scene=native.get_texture().get_image()
	var canvas=edit.get_texture().get_image()
	var merged=composite.get_texture().get_image()
	assert(scene.get_size()==Vector2i(96,64) and scene.get_data()==canvas.get_data())
	var left=scene.get_pixel(20,25)
	var right=scene.get_pixel(74,25)
	var overlap=scene.get_pixel(48,25)
	var combined=merged.get_pixel(48,25)
	print("GPU alpha single / inherited overlap / composite overlap: ",left.a," / ",overlap.a," / ",combined.a)
	assert(left.r>left.b and right.b>right.r and overlap.b>overlap.r)
	assert(absf(left.a-0.5)<0.01 and absf(right.a-0.5)<0.01)
	assert(absf(overlap.a-0.75)<0.01 and absf(combined.a-0.5)<0.01)
	assert(scene.get_pixel(0,0).a==0.0 and combined.b>combined.r)
	print("PASS Layers GPU: Edit and native image pixels match, group modulation and isolated compositing differ at the overlap")
	var art=group.get_child(0)
	var grid=Cage.grid(Rect2(0,0,48,48))
	for i in [0,3,6]:grid.delta[i]=Vector2(12,0)
	art.warp_space=art
	art.warp=Warp.new()
	art.warp.grid=grid
	preview.queue_redraw()
	for i in 3:await RenderingServer.frame_post_draw
	scene=native.get_texture().get_image()
	canvas=edit.get_texture().get_image()
	assert(scene.get_data()==canvas.get_data())
	assert(scene.get_pixel(10,25).a==0.0 and scene.get_pixel(24,25).a>0.48)
	assert(art.image_outline()[0].is_equal_approx(Vector2(12,0)))
	print("PASS distorted Image UV grid follows the Warp and matches Edit")
	art.warp=null
	art.warp_space=null
	var skeleton=Skeleton2D.new()
	group.add_child(skeleton)
	var bone=Bone2D.new()
	bone.set_autocalculate_length_and_angle(false)
	bone.rest=Transform2D.IDENTITY
	skeleton.add_child(bone)
	art.driver=bone
	bone.position.x=8.0
	for i in 3:await RenderingServer.frame_post_draw
	assert(art.position==Vector2(16,8))
	assert(native.get_texture().get_image().get_pixel(12,25).a==0.0)
	print("PASS rigid bone moves Image and rendered texture")
	# This isolated renderer uses an unmounted EditCanvas, so its normal
	# UI parents never claim the controls created by the constructor.
	for control in [
		preview.canvas.view_menu,
		preview.canvas.frame_options,
		preview.canvas.inherited_frame,
		preview.canvas.area_trace_overlay,
		preview.canvas.ruler_overlay,
	]:
		if not control.get_parent():control.free()
	preview.canvas.free()
	for view in [edit,native,composite]:view.queue_free()
	await process_frame
	await RenderingServer.frame_post_draw
	quit()
