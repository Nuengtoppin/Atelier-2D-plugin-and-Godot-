@tool
extends RefCounted
## Run from the editor harness in a disposable copy of Workshop.tscn.
const History=preload("native_history_check_helper.gd")
const Channels=preload("res://addons/atelier/runtime/motion/channels.gd")
const ImageLayer=preload("res://addons/atelier/runtime/image_layer.gd")
const Shape=preload("res://addons/atelier/runtime/shape.gd")
const Copier=preload("res://addons/atelier/editor/template_copy.gd")

class Routes:
	var calls=[]
	func open(parent=null):calls.append(["open",parent])
	func open_reference():calls.append(["reference"])
	func fit_selection():calls.append(["fit"])
	func fit_reference():calls.append(["fit_ref"])
	func replace_image(image):calls.append(["replace",image])
	func drop(paths,parent=null):calls.append(["drop",paths,parent])

static func frames(tree,count=10):
	for i in count:await tree.process_frame

static func mouse(tree,pos,down,button=MOUSE_BUTTON_LEFT):
	var event=InputEventMouseButton.new()
	event.position=pos
	event.pressed=down
	event.button_index=button
	event.button_mask=(1<<(button-1)) if down else 0
	tree.root.push_input(event,true)
	await tree.process_frame

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await frames(tree,60)
	var scene=EditorInterface.get_edited_scene_root()
	var l=h.workspace.layers
	var w=h.edit_screen
	tree.root.size=Vector2i(1600,1000)
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,30)
	l.show()
	h.workspace.run("pick")
	h.new_group()
	var figure=h.chosen
	var group=h.item("Paper",null)
	var a=ImageLayer.new()
	a.name="Red"
	var image=Image.create_empty(40,40,false,Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	a.source=ImageLayer.ImageSource.new()
	assert(a.source.encode(image,Rect2(0,0,40,40),"red.png"))
	group.add_child(a)
	var b=h.item("Blue",group,true)
	var shape=Shape.new()
	shape.curve=Curve2D.new()
	for point in [Vector2(12,10),Vector2(48,10),Vector2(48,50),Vector2(12,50)]:shape.curve.add_point(point)
	shape.closed=true
	shape.fill=Color.WHITE
	shape.fill_gradient=Shape.SvgPaint.new()
	shape.fill_gradient.stops=Gradient.new()
	shape.fill_gradient.stops.colors=PackedColorArray([Color.BLUE,Color(0,1,1,0.5)])
	b.document={"shapes":[shape]}
	group.modulate=Color(0.7,0.6,0.4,0.8)
	a.modulate.a=0.25
	b.modulate.a=0.75
	a.self_modulate.a=0.5
	h.add_tree(figure,group,"Artwork")
	h.focus(group)
	await frames(tree,18)
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	var version=undo.get_version()
	var ui=l.opacity
	var slider=ui.slider
	var before=group.modulate
	assert(slider.is_visible_in_tree() and slider.editable and is_equal_approx(slider.value,80.0))
	var rect=slider.get_global_rect()
	var pos=rect.position+rect.size*Vector2(0.2,0.5)
	await mouse(tree,pos,true)
	for fraction in [0.3,0.35,0.4,0.45,0.5]:
		var event=InputEventMouseMotion.new()
		event.button_mask=MOUSE_BUTTON_MASK_LEFT
		event.position=rect.position+rect.size*Vector2(fraction,0.5)
		event.relative=event.position-pos
		pos=event.position
		tree.root.push_input(event,true)
		await tree.process_frame
	assert(undo.get_version()==version and group.modulate.a<0.7 and group.modulate.a>0.3)
	await mouse(tree,pos,false)
	var after=group.modulate
	assert(after==Color(before,after.a) and is_equal_approx(ui.number.value,after.a*100))
	assert(a.modulate.a==0.25 and b.modulate.a==0.75 and a.self_modulate.a==0.5)
	assert(is_equal_approx(w.canvas.tint_for(a).a,after.a*0.125))
	assert(is_equal_approx(w.canvas.tint_for(b).a,after.a*0.75))
	assert(History.native(w) and group.modulate==before and undo.get_version()==version)
	assert(History.native(w,true) and group.modulate==after)
	print("PASS Layers: native slider drag, inherited tint, single Undo and Redo")
	ui.number.value=63.2
	assert(is_equal_approx(group.modulate.a,0.632))
	var clock=Channels.new()
	clock.bind(group,{"channels":[{"kind":"alpha","path":"Paper","keys":{0.0:30.0,1.0:80.0}}]})
	clock.apply_clock({"time":0.5})
	await frames(tree,20)
	assert(is_equal_approx(slider.value,55.0))
	assert(ui.number.get_line_edit().text.contains("55"))
	clock.reset()
	await frames(tree,20)
	assert(is_equal_approx(slider.value,63.2) and is_equal_approx(group.modulate.a,0.632))
	print("PASS Layers: numeric input, alpha key interpolation and restoration")
	var saved=l.files
	var routes=Routes.new()
	l.files=routes
	var popup=l.add_menu.get_popup()
	for id in [l.ADD_FILE,l.ADD_REFERENCE,l.FIT_SELECTION,l.FIT_REFERENCE]:
		assert(popup.get_item_index(id)>=0)
		popup.id_pressed.emit(id)
	assert(routes.calls==[["open",null],["reference"],["fit"],["fit_ref"]])
	var blank=l.list.global_position+l.list.size-Vector2(32,26)
	await mouse(tree,blank,true,MOUSE_BUTTON_RIGHT)
	await mouse(tree,blank,false,MOUSE_BUTTON_RIGHT)
	assert(l.context.visible and l.context.get_item_index(l.ADD_FILE)>=0)
	l.context.hide()
	await frames(tree,5)
	var point=l.list.get_item_area_rect(l.items[group],0).get_center()
	await mouse(tree,l.list.global_position+point,true,MOUSE_BUTTON_RIGHT)
	await mouse(tree,l.list.global_position+point,false,MOUSE_BUTTON_RIGHT)
	assert(l.context.visible and l.context.get_item_index(l.ADD_FILE)>=0)
	l.context.id_pressed.emit(l.ADD_FILE)
	l.context.hide()
	assert(routes.calls.back()==["open",group])
	var payload={"type":"files","files":PackedStringArray(["res://art.png"])}
	assert(l.can_drop_layer(point,payload))
	l.drop_layer(point,payload)
	assert(routes.calls.back()==["drop",payload.files,group])
	group.set_meta("_edit_lock_",true)
	h.focus(group)
	l.refresh()
	assert(not slider.editable and not l.can_drop_layer(point,payload))
	group.remove_meta("_edit_lock_")
	print("PASS Layers: Add and Fit commands, empty space context, drop target and lock")
	h.focus(a)
	l.refresh()
	l.edit_more.get_popup().popup()
	await tree.process_frame
	assert(l.edit_more.get_popup().get_item_index(l.REPLACE_IMAGE)>=0)
	l.edit_more.get_popup().hide()
	assert(not l.guard("nodes") and l.guard("bind") and l.guard("warp"))
	l.on_command(l.REPLACE_IMAGE)
	assert(routes.calls.back()==["replace",a])
	l.on_command(l.DUPLICATE_IMAGE)
	var copy=h.chosen
	assert(copy!=a and copy.get_parent()==group and copy.modulate==a.modulate)
	assert(copy.source!=a.source and copy.source.texture.get_size()==Vector2(40,40) and copy.document.item_id!=a.document.item_id)
	assert(copy.get_index()==a.get_index()+1)
	var index=copy.get_index()
	l.on_command(l.DELETE_IMAGE)
	assert(not copy.is_inside_tree() and History.native(w))
	assert(copy.get_parent()==group and copy.owner==scene and copy.get_index()==index)
	assert(History.native(w) and not copy.is_inside_tree())
	l.files=saved
	print("PASS Layers: image replacement routing, guarded tools, duplicate and delete Undo")
	var copier=Copier.new()
	var clone=copier.make(figure,scene,true)
	assert(clone!=null,copier.error)
	var cloned=clone.get_node("Paper/Blue").document.shapes[0].fill_gradient
	cloned.stops.set_color(1,Color.YELLOW)
	assert(shape.fill_gradient.stops.get_color(1)==Color(0,1,1,0.5))
	for child in clone.find_children("*","",true,false):child.owner=clone
	var packed=PackedScene.new()
	var path="res://tests/proof/_layer_opacity.tscn"
	assert(packed.pack(clone)==OK and ResourceSaver.save(packed,path)==OK)
	clone.free()
	var saved_scene=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var reopened=copier.make(saved_scene,saved_scene,true)
	assert(reopened!=null,copier.error)
	assert(reopened.get_node("Paper/Red").source.texture.get_size()==Vector2(40,40))
	assert(reopened.get_node("Paper/Blue").document.shapes[0].fill_gradient.stops.get_color(1)==Color.YELLOW)
	assert(is_equal_approx(reopened.get_node("Paper").modulate.a,0.632))
	reopened.free()
	saved_scene.free()
	h.focus(group)
	assert(h.workspace.library.place(a,false))
	assert(h.chosen is ImageLayer and h.chosen.source!=a.source and h.chosen.source.texture.get_size()==Vector2(40,40))
	assert(h.chosen.modulate==a.modulate and h.chosen.self_modulate==a.self_modulate)
	print("PASS Layers: independent gradients, embedded images and opacity survive template save, reopen and library copy")
