@tool
extends RefCounted

const Field=preload("res://addons/atelier/runtime/motion/pose_field.gd")
const ID="Tie XY"

static func frames(tree,count=10):
	for i in count:await tree.process_frame

static func mouse(tree,at,pressed,button=MOUSE_BUTTON_LEFT,twice=false):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=button
	e.pressed=pressed
	e.double_click=twice
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed and button==MOUSE_BUTTON_LEFT else 0
	tree.root.push_input(e,true)

static func drag(tree,from,to):
	mouse(tree,from,true)
	var e=InputEventMouseMotion.new()
	e.position=to
	e.global_position=to
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	e.relative=to-from
	tree.root.push_input(e,true)
	mouse(tree,to,false)

static func click(tree,at,twice=false):
	mouse(tree,at,true,MOUSE_BUTTON_LEFT,twice)
	mouse(tree,at,false)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	if DisplayServer.get_name()=="headless":tree.root.size=Vector2i(1540,900)
	await frames(tree,48)
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,24)
	var scene=EditorInterface.get_edited_scene_root()
	var fig=scene.get_node("Figure")
	var art=fig.get_node("tie/Tie/Blade/Stripe")
	var motor=fig.get_node("AtelierMotion")
	var shared=fig.get_node("Растяжение")
	var d=h.workspace.desk
	var canvas=h.edit_screen.canvas
	var pin
	var c=h.clips
	h.focus(art)
	d.show_dock()
	await frames(tree,18)
	if "--reopen" in OS.get_cmdline_user_args():
		pin=d.xy_pins[ID]
		assert(d.field_pinned(fig,ID) and pin.visible and d.is_pinned(shared))
		assert(pin.position.is_equal_approx(d.xy_layout(fig).positions[ID]*d.scale))
		assert(art.driven.is_empty())
		print("PASS XY pin restored in a fresh editor without applying a preview")
		tree.quit()
		return
	assert(d.field_widgets.keys()==[ID] and d.field_widgets[ID].is_visible_in_tree())
	if not d.is_pinned(shared):d.toggle_pin(shared)
	await frames(tree)
	await load("res://tests/godot/motion_exit_check.gd").click(tree,d.field_widgets[ID])
	await frames(tree)
	pin=d.xy_pins[ID]
	assert(pin.is_visible_in_tree() and pin.editable and d.field_widgets[ID].button_pressed)
	assert(not pin.get_rect().intersects(d.pin_box.get_rect()) and pin.points.size()==9)
	assert(pin.size.x<=137*d.scale and pin.size.y<=163*d.scale)
	var zoom=canvas.zoom
	var offset=canvas.offset
	var pos=pin.global_position
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	var version=undo.get_version()
	var clip=motor.clips[ID].duplicate(true)
	drag(tree,pos+pin.square.get_center(),pos+pin.square.end+Vector2(12,40))
	assert(motor.field_players.has(ID) and motor.field_points()[ID]==Vector2(100,100))
	assert(art.driven.slide==20 and art.driven.has("warp"))
	assert(not h.edit_screen.motion_visible() and motor.channels.bindings.is_empty())
	mouse(tree,pos+pin.square.get_center(),true,MOUSE_BUTTON_WHEEL_UP)
	mouse(tree,pos+pin.square.get_center(),false,MOUSE_BUTTON_WHEEL_UP)
	assert(canvas.zoom==zoom and canvas.offset==offset and not canvas.panning)
	assert(EditorInterface.get_selection().get_selected_nodes()==[art])
	assert(motor.clips[ID]==clip and undo.get_version()==version)
	print("PASS XY pin drives Warp and slide with one point, no selection, zoom, keys or undo edits")
	var slider=d.pin_widgets[shared][0]
	d.shared_start(shared)
	d.shared_adjust(50,shared)
	await frames(tree)
	d.refresh_pins()
	d.shared_finish(true,shared)
	await frames(tree)
	assert(slider.value==50 and motor.field_players.has(ID) and art.driven.slide==20)
	slider.value=100
	await frames(tree)
	assert(motor.field_points()[ID]==Vector2(100,100))
	click(tree,pos+pin.square.position+pin.square.size*Vector2(0.82,0.68))
	await frames(tree)
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		var img=tree.root.get_texture().get_image()
		img.save_png("res://tests/proof/XY-Atelier.png")
		var region=Rect2i(Vector2i(d.pin_box.global_position)-Vector2i(12,12),Vector2i(d.pin_box.size.x+24,pin.get_global_rect().end.y-d.pin_box.global_position.y+24))
		img.get_region(region).save_png("res://tests/proof/PinnedXY.png")
	var last=motor.field_points()[ID]
	var grip=pos+Vector2(42,12)*pin.sc
	drag(tree,grip,grip+Vector2(-180,24))
	await frames(tree)
	assert(pin.global_position!=pos and pin.position.is_equal_approx(d.xy_layout(fig).positions[ID]*d.scale) and motor.field_points()[ID]==last)
	var saved=pin.position
	h._apply_changes()
	await frames(tree)
	assert(art.driven.is_empty() and not motor.field_players.has(ID) and pin.visible and motor.axes==Vector2.ZERO)
	print("PASS XY title moves separately and save clears only temporary drives")
	click(tree,pin.global_position+pin.square.end)
	await frames(tree)
	assert(motor.field_players.has(ID) and motor.field_points()[ID]==Vector2(100,100))
	click(tree,pin.global_position+Vector2(40,12)*pin.sc)
	var pinned_slider=d.pin_box.position
	click(tree,pin.global_position+Vector2(40,12)*pin.sc,true)
	await frames(tree,18)
	assert(c.is_visible_in_tree() and c.pad.active() and c.selected==ID and not pin.visible)
	assert(c.x.value==100 and c.y.value==100 and not motor.field_players.has(ID))
	var header=canvas.global_position+c.pad.panel.position+Vector2(40,12)*c.pad.sc
	drag(tree,header,canvas.global_position+Vector2(2,2))
	await frames(tree,10)
	assert(canvas.drawable_rect().encloses(c.pad.panel),str([canvas.drawable_rect(),c.pad.panel]))
	header=canvas.global_position+c.pad.panel.position+Vector2(40,12)*c.pad.sc
	drag(tree,header,canvas.global_position+Vector2(canvas.size.x-290,100))
	await frames(tree,10)
	assert(d.pin_box.position==pinned_slider and not d.pin_box.get_rect().intersects(c.pad.panel),str([pinned_slider,d.pin_box.get_rect(),c.pad.panel]))
	c.pad.set_point(Vector2(-36,58))
	await frames(tree)
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		tree.root.get_texture().get_image().save_png("res://tests/proof/Workspace-full-XY-field.png")
	click(tree,canvas.global_position+c.pad.panel.position+Vector2(219,14)*c.pad.sc)
	await frames(tree,16)
	assert(pin.visible and not h.edit_screen.motion_visible() and motor.field_players.has(ID) and motor.field_points()[ID]==Vector2(-36,58))
	assert(pin.position==saved)
	print("PASS compact and full pad share the same clip and coordinates in both directions")
	click(tree,pin.global_position+pin.close_rect.get_center())
	await frames(tree)
	assert(not d.xy_pins.has(ID) and not d.field_widgets[ID].button_pressed and d.is_pinned(shared) and art.driven.is_empty())
	var data=motor.clips.duplicate(true)
	var axes=[-1.0,3.0,10.0,70.0]
	data[ID].axes=axes
	for track in data[ID].tracks.values():
		track.erase("triangles")
		track.samples={}
		Field.grid(track,50,axes)
	data[ID].channels=data["Shared Control Preview"].channels
	motor.clips=data
	shared.value=37
	d.pin_field(ID)
	await frames(tree)
	pin=d.xy_pins[ID]
	var zero=pin.screen(Vector2.ZERO)
	assert(is_equal_approx(zero.x,pin.square.position.x+pin.square.size.x*0.25) and zero.y<pin.square.position.y)
	click(tree,pin.global_position+pin.square.position+pin.square.size*Vector2(0.125,0.625))
	assert(motor.field_points()[ID].is_equal_approx(Vector2(-0.5,47.5)) and shared.value==37 and motor.channels.bindings.is_empty())
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		await frames(tree,6)
		var img=tree.root.get_texture().get_image()
		var region=Rect2i(Vector2i(pin.global_position)-Vector2i(12,12),Vector2i(pin.size)+Vector2i(24,24))
		img.get_region(region).save_png("res://tests/proof/PinnedXY-Ranges.png")
	d.dock.close()
	await frames(tree)
	var esc=InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	tree.root.push_input(esc,true)
	esc.pressed=false
	tree.root.push_input(esc,true)
	await frames(tree)
	assert(pin.is_visible_in_tree() and not motor.field_players.has(ID) and art.driven.is_empty())
	click(tree,pin.global_position+pin.screen(Vector2(0,40))+Vector2(2,1))
	assert(motor.field_players.has(ID) and motor.field_points()[ID]==Vector2(0,40))
	print("PASS asymmetric axes, true zero, pose snapping, time isolation, Esc and hidden dock")
	var visible_area=Vector2(280,235)
	assert(pin.arrange(visible_area,1.0,Vector2(900,900),[Rect2(Vector2(12,12),Vector2(245,30))]))
	assert(Rect2(Vector2.ZERO,visible_area).encloses(pin.get_rect()) and pin.position.y>=42)
	d.refresh_pins()
	EditorInterface.set_main_screen_editor("2D")
	await frames(tree)
	assert(not pin.is_visible_in_tree() and not motor.field_players.has(ID) and art.driven.is_empty())
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,18)
	assert(pin.is_visible_in_tree() and not motor.field_players.has(ID))
	print("PASS small canvas clamping, native 2D isolation, restored pin without drives")
	tree.quit()
