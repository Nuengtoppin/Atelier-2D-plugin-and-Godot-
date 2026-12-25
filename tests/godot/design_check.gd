@tool
extends RefCounted

static func capture(tree,tag):
	for i in 12:await tree.process_frame
	await RenderingServer.frame_post_draw
	var img=tree.root.get_texture().get_image()
	assert(img.save_png("res://tests/proof/"+tag+".png")==OK)
	img.resize(img.get_width()*2/3,img.get_height()*2/3,Image.INTERPOLATE_LANCZOS)
	img.save_png("res://tests/proof/"+tag+"-small.png")

static func check(host):
	var tree=host.get_tree()
	OS.low_processor_usage_mode=false
	for i in 19:await tree.process_frame
	var d=host.workspace.desk
	var k=host.keys
	var root=EditorInterface.get_edited_scene_root()
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(host.rig.root))
	print("DESIGN ",root.scene_file_path," / ",d.visible_tracks.size()," / ",d.info.text)
	match root.scene_file_path:
		"res://examples/Studies/Petals.tscn":
			await capture(tree,"petals")
			assert(d.visible_tracks.size()==7)
			d.snapshot.pressed.emit()
			var t=d.visible_tracks[2]
			var slider=d.widgets[t.key][1]
			var v=t.node.manual_value
			var rect=slider.get_global_rect()
			var click=InputEventMouseButton.new()
			click.pressed=true
			click.button_index=MOUSE_BUTTON_LEFT
			click.button_mask=MOUSE_BUTTON_MASK_LEFT
			click.position=rect.get_center()
			tree.root.push_input(click,true)
			await tree.process_frame
			var motion=InputEventMouseMotion.new()
			motion.button_mask=MOUSE_BUTTON_MASK_LEFT
			motion.position=rect.get_center()+Vector2(20,0)
			motion.relative=Vector2(20,0)
			tree.root.push_input(motion,true)
			await tree.process_frame
			click.button_mask=0
			click.pressed=false
			click.position=motion.position
			tree.root.push_input(click,true)
			await tree.process_frame
			print("CHECK real slider drag ",v," -> ",t.node.manual_value)
			assert(t.node.manual_value!=v and d.drag=="")
			history.undo()
			assert(t.node.manual_value==v)
			slider.drag_started.emit()
			for i in [51,45,33]:
				slider.value=i
				await tree.process_frame
			slider.drag_ended.emit(true)
			await tree.process_frame
			assert(k.art==t.node and k.bound() and is_equal_approx(t.node.manual_value,33.0))
			history.undo()
			assert(is_equal_approx(t.node.manual_value,v))
			history.redo()
			await tree.process_frame
			assert(is_equal_approx(t.node.manual_value,33.0))
			d.widgets[t.key][3].pressed.emit()
			assert(is_equal_approx(t.node.manual_value,v))
			d.scope.button_pressed=true
			d.toggle_scope()
			for i in 3:await tree.process_frame
			assert(d.visible_tracks.size()==1)
			d.scope.button_pressed=false
			d.toggle_scope()
			for i in 3:await tree.process_frame
			d.play(t)
			await capture(tree,"play")
			assert(host.motors.entries[host.motors.picked].node==t.node and t.node.driven.has("manual"))
			d.show_dock()
			assert(t.node.driven.is_empty())
			print("PASS slider, one undo per gesture, redo, snapshot, filter, chosen motor and exit preview")
		"res://examples/Studies/Keys.tscn":
			assert(d.visible_tracks.size()==1)
			var t=d.visible_tracks[0]
			d.adjust(90,t)
			assert(k.bone and is_equal_approx(k.current(),90.0) and k.editing())
			await capture(tree,"bend")
			var base=k.shape.curve.get_point_position(3)
			var before=k.keys().duplicate(true)
			d.adjust(45,t)
			var event=InputEventMouseButton.new()
			event.button_index=MOUSE_BUTTON_LEFT
			event.position=k.xf()*k.art.anchors(k.shape)[3]
			event.pressed=true
			assert(host._forward_canvas_gui_input(event))
			event.position+=Vector2(7,-6)
			event.pressed=false
			assert(host._forward_canvas_gui_input(event))
			assert(k.keys().has(45) and k.keys()[90]==before[90] and k.shape.curve.get_point_position(3)==base)
			history.undo()
			assert(k.keys()==before)
			print("PASS 90 degrees, intermediate auto key by mouse, undo, base unchanged")
		"res://examples/Studies/Slide.tscn":
			var f=host.influences
			assert(f.ready() and f.row.item_count==3)
			await capture(tree,"effects")
			d.select_fx(0)
			var old=f.art.effects.duplicate(true)
			f.priority.value=79
			f.apply()
			assert(f.art.effects!=old)
			history.undo()
			assert(f.art.effects==old)
			for chan in ["seam","linewarp","physics"]:
				d.activate(chan)
				assert(f.heat.button.button_pressed and f.heat.channel==("warp" if chan=="linewarp" else chan))
				if chan=="seam":await capture(tree,"heat")
			print("PASS stack, priority, undo, seam, warp, physics")
		"res://examples/Studies/GlobeXY.tscn":
			await capture(tree,"pad")
			assert(host.clips.pad.active())
			assert(d.widgets.size()==9)
			var q=Vector2(100,-100)
			d.widgets[q].pressed.emit()
			for i in 3:await tree.process_frame
			assert(host.clips.x.value==q.x and host.clips.y.value==q.y)
			assert(d.widgets[q].button_pressed)
			await capture(tree,"pad-right")
			for point in d.widgets:
				d.widgets[point].pressed.emit()
				await tree.process_frame
				assert(Vector2(host.clips.x.value,host.clips.y.value)==point)
			print("PASS XY field")
	while history.has_undo():history.undo()
	tree.quit()
