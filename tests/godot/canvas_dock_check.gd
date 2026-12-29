@tool
extends RefCounted

const UI=preload("xy_pin_check.gd")
const HEAD="@xy/head"
const GAZE="@xy/gaze"

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1640,960)
	await UI.frames(tree,60)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,24)
	var fig=EditorInterface.get_edited_scene_root()
	var art=fig.get_node("LeftPupil")
	var axis=fig.get_node("HeadX")
	var d=h.workspace.desk
	var canvas=h.edit_screen.canvas
	var pairs=d.pairs
	h.focus(art)
	d.show_dock()
	await UI.frames(tree,18)
	pairs.command(0,HEAD)
	await UI.frames(tree)
	var popup=d.shared_widgets[axis][3].get_popup()
	var layout=d.xy_layout(fig)
	if "--reopen" in OS.get_cmdline_user_args():
		var free=d.xy_pins[HEAD]
		assert(layout.loose.has("xy:"+HEAD))
		assert(free.position.is_equal_approx((layout.loose["xy:"+HEAD]*d.scale).round()))
		assert(d.xy_pins[GAZE].position.x<d.pin_box.position.x and popup.is_item_checked(4))
		assert(layout.left.has("xy:"+GAZE) and d.xy_pins[GAZE].position.x<30*d.scale)
		assert(art.driven.is_empty() and axis.value==0)
		print("PASS dock fresh session restores mixed order, loose XY position and pin check marks")
		tree.quit()
		return
	for id in [HEAD,GAZE]:
		if d.field_pinned(fig,id):d.unpin_field(id)
	if d.is_pinned(axis):d.toggle_pin(axis)
	# The non-reopen run exercises a fresh default layout, even after a previous test run.
	layout.stack.clear()
	layout.left.clear()
	layout.loose.clear()
	layout.positions.clear()
	popup.id_pressed.emit(4)
	await UI.frames(tree)
	var original_slider=d.pin_box.get_rect()
	for id in [HEAD,GAZE]:
		pairs.widgets[id].pin.pressed.emit()
		await UI.frames(tree)
	var a=d.xy_pins[HEAD]
	var b=d.xy_pins[GAZE]
	var slider=d.pin_box
	var title=d.pin_widgets[axis][2]
	var start=slider.get_rect()
	assert(start==original_slider and start.end.y<a.position.y and a.position.y==b.position.y)
	assert(start.position.x<=a.position.x and a.get_rect().end.x<b.position.x and start.end.x==b.get_rect().end.x)
	assert(canvas.size.x-start.end.x<=20*d.scale and b.get_rect().end.y<=canvas.size.y)
	var opacity=slider.get_child(0).get_child(0).get_child(0).get_popup().get_child(0)
	opacity.id_pressed.emit(0)
	assert(slider.get_theme_stylebox("panel").bg_color.a==0 and a.panel.bg_color.a==0 and a.modulate.a==1)
	opacity.id_pressed.emit(100)
	assert(slider.get_theme_stylebox("panel").bg_color.a>0.95 and a.panel.bg_color.a>0.95)
	print("PASS dock two XY fields share one row without moving 1D, frame opacity leaves controls visible")
	var grip=b.global_position+Vector2(40,10)*b.sc
	UI.drag(tree,grip,Vector2(grip.x,canvas.global_position.y+5))
	await UI.frames(tree)
	assert(b.position.y<slider.position.y and slider.position.y<a.position.y)
	var from=title.get_global_rect().get_center()
	UI.drag(tree,from,from+Vector2(-340,30))
	await UI.frames(tree)
	assert(layout.loose.has("1d:head_x") and slider.get_rect().end.x<b.position.x)
	from=title.get_global_rect().get_center()
	UI.drag(tree,from,from+Vector2(a.get_rect().end.x-slider.get_rect().end.x,b.get_rect().end.y-slider.position.y))
	await UI.frames(tree)
	assert(not layout.loose.has("1d:head_x") and b.position.y<slider.position.y and slider.position.y<a.position.y)
	assert(axis.value==0 and d.pairs.value(pairs.items[GAZE].axes).is_equal_approx(Vector2(0.4,0)))
	print("PASS dock reorder across card sizes and detach and redock a slider by title without editing the pose")
	grip=a.global_position+Vector2(40,10)*a.sc
	UI.drag(tree,grip,canvas.global_position+Vector2(125,85))
	await UI.frames(tree)
	var loose=a.position
	assert(layout.loose.has("xy:"+HEAD) and loose.x<150)
	grip=a.global_position+Vector2(40,10)*a.sc
	UI.drag(tree,grip,canvas.global_position+Vector2(canvas.size.x-95,slider.get_rect().end.y+20))
	await UI.frames(tree)
	assert(a.position.y>slider.position.y and not layout.loose.has("xy:"+HEAD))
	assert(a.get_rect().end.x==b.get_rect().end.x)
	grip=a.global_position+Vector2(40,10)*a.sc
	UI.mouse(tree,grip,true)
	var motion=InputEventMouseMotion.new()
	motion.position=grip-Vector2(150,0)
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(motion,true)
	assert(d.pin_layout.moving!="")
	var esc=InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	tree.root.push_input(esc,true)
	esc.pressed=false
	tree.root.push_input(esc,true)
	UI.mouse(tree,motion.position,false)
	await UI.frames(tree)
	assert(d.pin_layout.moving=="" and a.get_rect().end.x==b.get_rect().end.x)
	assert(not layout.loose.has("xy:"+HEAD))
	UI.drag(tree,grip,canvas.global_position+Vector2(125,85))
	await UI.frames(tree)
	assert(a.position==loose)
	print("PASS dock snap XY back and cancel a second drag with Escape")
	var camera=canvas.camera()
	canvas.zoom_at(canvas.size/2,1.1)
	await UI.frames(tree)
	assert(not camera.is_equal_approx(canvas.camera()) and a.position==loose)
	var edge=canvas.size.x-b.get_rect().end.x
	tree.root.size=Vector2i(1370,768)
	await UI.frames(tree,24)
	assert(a.position==loose and is_equal_approx(canvas.size.x-b.get_rect().end.x,edge))
	tree.root.size=Vector2i(1640,960)
	await UI.frames(tree,24)
	assert(a.position==loose and is_equal_approx(canvas.size.x-b.get_rect().end.x,edge))
	print("PASS dock floating XY and snapped edge survive zoom and editor resize")
	var extra=[fig.get_node("HeadY"),fig.get_node("GazeX"),fig.get_node("GazeY")]
	for control in extra:d.toggle_pin(control)
	await UI.frames(tree)
	assert(d.pin_widgets.size()==4)
	var additions=[]
	for i in 10:
		var source=d.Param.Shared.new()
		source.set_meta(d.Param.ID,"extra_"+str(i))
		source.parameter_title="Extra "+str(i)
		fig.add_child(source)
		source.owner=fig
		additions.append(source)
		d.toggle_pin(source)
	await UI.frames(tree)
	# Transfer seven sliders by their real title handles.
	for n in [axis]+additions.slice(0,6):
		var card=d.pin_widgets[n][3]
		var bar=d.pin_layout.scroll
		bar.value+=card.position.y-14*d.scale
		await UI.frames(tree,3)
		var handle=d.pin_widgets[n][2].get_global_rect().get_center()
		UI.drag(tree,handle,canvas.global_position+Vector2(15,60))
		await UI.frames(tree,3)
		assert(layout.left.has("1d:"+str(n.get_meta(d.Param.ID))))
	assert(layout.left.size()==7)
	var order=layout.stack.duplicate()
	pairs.widgets[HEAD].key.pressed.emit()
	await UI.frames(tree,20)
	assert(h.edit_screen.motion_visible())
	tree.root.size=Vector2i(1240,620) # Force overflow even with compact Linux fonts.
	await UI.frames(tree,25)
	var scroll=d.pin_layout.scroll
	assert(scroll.visible and scroll.get_rect().end.y<=canvas.size.y)
	scroll.value=scroll.max_value
	await UI.frames(tree)
	var left=d.pin_layout.left_scroll
	assert(left.visible and left.value==0)
	left.value=left.max_value
	await UI.frames(tree)
	assert(is_equal_approx(scroll.value,scroll.max_value-scroll.page))
	var bottom=d.pin_widgets[additions[-1]][3]
	var last_left
	for id in layout.stack:
		if layout.left.has(id):last_left=d.pin_layout.cards[id]
	for card in [last_left,bottom]:
		assert(card.visible and card.get_rect().end.y<=canvas.size.y-11*d.scale)
	assert(last_left.get_rect().end.x<bottom.position.x)
	var wheel=InputEventMouseButton.new()
	wheel.button_index=MOUSE_BUTTON_WHEEL_UP
	wheel.pressed=true
	wheel.factor=1
	wheel.position=d.pin_widgets[additions[-1]][2].get_global_rect().get_center()
	var before_scroll=scroll.value
	var before_zoom=canvas.zoom
	tree.root.push_input(wheel,true)
	await tree.create_timer(0.2).timeout
	assert(scroll.value<before_scroll and canvas.zoom==before_zoom and left.value==left.max_value-left.page,str([scroll.value,before_scroll,canvas.zoom,before_zoom]))
	scroll.value=scroll.max_value
	await UI.frames(tree)
	left.value=0
	print("PASS dock independent left and right overflow, last cards clear timeline")
	assert(bottom.get_rect().end.y<=canvas.size.y and bottom.position.y>0)
	scroll.value=0
	h.edit_screen.leave_motion()
	tree.root.size=Vector2i(1640,960)
	await UI.frames(tree,25)
	assert(layout.stack==order)
	for source in additions:
		d.toggle_pin(source)
		fig.remove_child(source)
		source.queue_free()
	await UI.frames(tree)
	from=d.pin_widgets[axis][2].get_global_rect().get_center()
	UI.drag(tree,from,canvas.global_position+Vector2(canvas.size.x-10,20))
	await UI.frames(tree)
	assert(layout.left.is_empty() and a.position==loose)
	for control in extra:d.toggle_pin(control)
	await UI.frames(tree)
	assert(d.pin_widgets.size()==1 and d.is_pinned(axis))
	print("PASS dock overflow scrolls inside the canvas with timeline open and restores after collapse")
	popup=d.shared_widgets[axis][3].get_popup()
	d.pin_toggle.pressed.emit()
	await UI.frames(tree)
	assert(not slider.visible and not a.visible and not b.visible and popup.is_item_checked(4))
	d.pin_toggle.pressed.emit()
	await UI.frames(tree)
	assert(slider.visible and a.visible and b.visible and a.position==loose)
	UI.click(tree,b.global_position+b.close_rect.get_center())
	await UI.frames(tree)
	assert(not d.field_pinned(fig,GAZE) and not pairs.widgets[GAZE].pin.button_pressed)
	pairs.widgets[GAZE].pin.pressed.emit()
	await UI.frames(tree)
	b=d.xy_pins[GAZE]
	grip=b.global_position+Vector2(40,10)*b.sc
	UI.drag(tree,grip,Vector2(grip.x,canvas.global_position.y+4))
	await UI.frames(tree)
	assert(b.position.y<slider.position.y and a.position==loose)
	UI.drag(tree,a.global_position+Vector2(40,10)*a.sc,canvas.global_position+canvas.size*0.45)
	await UI.frames(tree)
	UI.drag(tree,b.global_position+Vector2(40,10)*b.sc,canvas.global_position+Vector2(12,10))
	await UI.frames(tree)
	assert(layout.left.has("xy:"+GAZE) and b.position.x<30*d.scale)
	print("PASS dock hide, restore, close and re-pin keep the other cards and synchronize Pin")
	tree.quit()
