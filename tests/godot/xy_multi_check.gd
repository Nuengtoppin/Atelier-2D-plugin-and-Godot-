@tool
extends RefCounted

const UI=preload("xy_pin_check.gd")
const Field=UI.Field
const A="Изгиб"
const B="Полоса"
const C="Дубль"

# Two independent fields on the same drawing, with a second affected drawing,
# different axes, and a time channel which must remain idle during pin drags.
static func fixture(motor):
	var source=motor.clips[UI.ID]
	var data={}
	for id in [A,B,C]:
		var clip=source.duplicate(true)
		data[id]=clip
		for key in clip.tracks.keys():
			var track=clip.tracks[key]
			if track.kind!=("slide" if id==B else "warp"):clip.tracks.erase(key)
		if id!=B:continue
		clip.axes=[-1.0,3.0,10.0,70.0]
		clip.channels=motor.clips["Shared Control Preview"].channels.duplicate(true)
		var slide=clip.tracks.values()[0]
		slide.samples={}
		slide.erase("triangles")
		Field.grid(slide,50,clip.axes)
		for p in slide.samples:slide.samples[p]=float(p.y)+p.x
	motor.clips=data
	return data.duplicate(true)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	if DisplayServer.get_name()=="headless":tree.root.size=Vector2i(1540,900)
	await UI.frames(tree,48)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,24)
	var scene=EditorInterface.get_edited_scene_root()
	var fig=scene.get_node("Figure")
	var art=fig.get_node("tie/Tie/Blade/Stripe")
	var silk=fig.get_node("tie/Tie/Blade/Silk")
	var shared=fig.get_node("Растяжение")
	var motor=fig.get_node("AtelierMotion")
	var data=fixture(motor)
	var d=h.workspace.desk
	var c=h.clips
	var canvas=h.edit_screen.canvas
	h.focus(art)
	d.show_dock()
	await UI.frames(tree,20)
	var key=d.pin_key(fig)
	if "--reopen" in OS.get_cmdline_user_args():
		assert(d.xy_pins.size()==2 and d.is_pinned(shared))
		# The migrated preference predates rulers. A must move inside the
		# drawable area and return when the gutter is removed. B fits as saved.
		var persisted=EditorInterface.get_editor_settings().get_project_metadata("atelier_pinned_xy",key).duplicate(true)
		assert(persisted.positions[A]==Vector2(12,50))
		var original_rulers=canvas.guides.rulers
		for rulers in [true,false,original_rulers]:
			canvas.guides.rulers=rulers
			d.refresh_pins()
			await UI.frames(tree)
			var area=canvas.drawable_rect()
			var layout=d.xy_layout(fig)
			assert(layout==persisted)
			for id in [A,B]:
				var pin=d.xy_pins[id]
				assert(pin.visible and d.field_widgets[id].button_pressed)
				assert(layout.loose["xy:"+id]==persisted.positions[id])
				assert(area.encloses(pin.get_rect()) and not pin.get_rect().intersects(d.pin_box.get_rect()))
				var expected:Vector2=(persisted.positions[id]*d.scale).round()
				if id==A and rulers:expected.x=maxf(expected.x,canvas.ruler_gutter)
				assert(pin.position.is_equal_approx(expected),str([id,pin.position,expected,area]))
			assert(not d.xy_pins[A].get_rect().intersects(d.xy_pins[B].get_rect()))
			assert(motor.field_players.is_empty() and art.driven.is_empty() and silk.driven.is_empty())
		assert(EditorInterface.get_editor_settings().get_project_metadata("atelier_pinned_xy",key)==persisted)
		print("PASS multiple independent placements restored in a fresh session without posing artwork")
		tree.quit()
		return
	if not d.is_pinned(shared):d.toggle_pin(shared)
	await UI.frames(tree)
	var settings=EditorInterface.get_editor_settings()
	settings.set_project_metadata("atelier_pinned_xy",key,{"clip":A,"position":Vector2(12,50)})
	d.xy_state.erase(key)
	d.refresh_pins()
	await UI.frames(tree)
	assert(d.field_pinned(fig,A) and d.xy_pins[A].visible)
	var first=d.xy_pins[A]
	var old=first.position
	UI.click(tree,first.global_position+first.square.end)
	assert(art.driven.warp==70 and silk.driven.warp==70)
	await preload("motion_exit_check.gd").click(tree,d.field_widgets[B])
	await UI.frames(tree)
	assert(d.xy_pins.size()==2 and d.field_widgets[A].button_pressed and d.field_widgets[B].button_pressed)
	var second=d.xy_pins[B]
	assert(first.visible and second.visible and first.position==old and art.driven.warp==70)
	assert(not first.get_rect().intersects(second.get_rect()) and not second.get_rect().intersects(d.pin_box.get_rect()))
	print("PASS original pin metadata migrated, second pin added without moving or resetting the first")
	var selection=EditorInterface.get_selection().get_selected_nodes()
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	var version=undo.get_version()
	var base=shared.value
	var zoom=canvas.zoom
	var offset=canvas.offset
	UI.drag(tree,second.global_position+second.square.get_center(),second.global_position+second.screen(Vector2(2,25)))
	await UI.frames(tree)
	assert(first.point==Vector2(100,100) and second.point==Vector2(2,25))
	assert(art.driven.warp==70 and is_equal_approx(art.driven.slide,27) and silk.driven.warp==70)
	UI.click(tree,first.global_position+first.screen(Vector2(80,60)))
	await UI.frames(tree)
	assert(first.point==Vector2(80,60) and second.point==Vector2(2,25))
	assert(is_equal_approx(art.driven.warp,82) and is_equal_approx(art.driven.slide,27))
	assert(motor.clips==data and not motor.player and shared.value==base and canvas.zoom==zoom and canvas.offset==offset)
	assert(EditorInterface.get_selection().get_selected_nodes()==selection and undo.get_version()==version)
	print("PASS two pads on one figure and drawing combine independent ranges, affect several targets and leave time, scene and camera alone")
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		var img=tree.root.get_texture().get_image()
		img.save_png("res://tests/proof/Atelier-XY-Multi.png")
		var region=d.pin_box.get_global_rect().merge(first.get_global_rect()).merge(second.get_global_rect()).grow(12)
		img.get_region(Rect2i(region)).save_png("res://tests/proof/XY-Multi.png")
	var last=second.position
	var grip=second.global_position+Vector2(38,13)*second.sc
	UI.drag(tree,grip,grip+Vector2(-180,26))
	await UI.frames(tree)
	assert(first.position==old and second.position!=last and second.point==Vector2(2,25))
	last=second.position
	UI.click(tree,first.global_position+Vector2(40,12)*first.sc,true)
	await UI.frames(tree,18)
	assert(c.is_visible_in_tree() and c.pad.active() and c.selected==A and c.x.value==80 and c.y.value==60)
	assert(second.visible and not first.visible and is_equal_approx(art.driven.slide,27))
	UI.click(tree,second.global_position+second.screen(Vector2(1,55)))
	c.pad.set_point(Vector2(100,100))
	await UI.frames(tree)
	assert(art.driven.warp==70 and is_equal_approx(art.driven.slide,56))
	UI.click(tree,canvas.global_position+c.pad.panel.position+Vector2(219,14)*c.pad.sc)
	await UI.frames(tree,18)
	assert(not h.edit_screen.motion_visible() and first.visible and second.visible and second.position==last)
	assert(first.point==Vector2(100,100) and second.point==Vector2(1,55))
	assert(art.driven.warp==70 and is_equal_approx(art.driven.slide,56))
	print("PASS independent placement and full pad round trip with the other field live")
	d.pin_field(C)
	await UI.frames(tree)
	var third=d.xy_pins[C]
	assert(third.visible and not third.get_rect().intersects(first.get_rect()) and not third.get_rect().intersects(second.get_rect()))
	UI.click(tree,third.global_position+third.square.get_center())
	assert(art.driven.warp==100 and is_equal_approx(art.driven.slide,56))
	UI.click(tree,first.global_position+first.square.end)
	assert(art.driven.warp==70 and is_equal_approx(art.driven.slide,56))
	UI.click(tree,first.global_position+first.close_rect.get_center())
	await UI.frames(tree)
	assert(not d.field_widgets[A].button_pressed and d.field_widgets[B].button_pressed)
	assert(art.driven.warp==100 and is_equal_approx(art.driven.slide,56))
	UI.click(tree,third.global_position+third.close_rect.get_center())
	await UI.frames(tree)
	assert(not art.driven.has("warp") and silk.driven.is_empty() and is_equal_approx(art.driven.slide,56))
	assert(second.point==Vector2(1,55) and second.position==last and d.is_pinned(shared))
	print("PASS last moved wins per shared property, unpin restores the previous contributor without resetting the other pad")
	d.pin_field(A)
	await UI.frames(tree)
	first=d.xy_pins[A]
	assert(first.position==old and second.position==last)
	UI.click(tree,first.global_position+first.square.end)
	h._apply_changes()
	await UI.frames(tree)
	assert(art.driven.is_empty() and silk.driven.is_empty() and motor.field_players.is_empty() and motor.clips==data)
	assert(first.visible and second.visible and d.xy_layout(fig).pins.size()==2)
	print("PASS save clears only temporary drives and keeps both independent pins")
	tree.quit()
