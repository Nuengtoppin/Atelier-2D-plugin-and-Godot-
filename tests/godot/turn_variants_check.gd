@tool
extends RefCounted
const UI=preload("edit20_palette_check.gd")
const Library=preload("clip_library_check.gd")
const Publish=preload("publish_check.gd")
const BASE="res://tests/proof/TurnVariants"

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,60)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,24)
	var fig=EditorInterface.get_edited_scene_root()
	EditorInterface.save_scene_as(BASE+".tscn",false)
	await UI.frames(tree)
	h.focus(fig.get_node("RightPupil"))
	var turn=fig.get_node("Turn")
	var desk=h.workspace.desk
	desk.show_dock()
	await UI.frames(tree,18)
	var c=h.clips
	var lib=c.library
	var ch=c.channels
	desk.shared_command(3,turn)
	await UI.frames(tree)
	assert(lib.visible and lib.uses.has("Look"))
	var original=c.motor.clips.Look.duplicate(true)
	for variant in [["Slow",2,0.25],["Quick",3,0.75],["Hold",1,0.0]]:
		var id=variant[0]
		if id!="Slow":lib.open_library()
		lib.name_field.text=id
		await Library.activate(tree,lib.buttons.new if id=="Slow" else lib.buttons.copy)
		assert(c.selected==id)
		if id=="Slow":
			for t in [0.0,1.0]:
				c.seek(t)
				ch.numeric.value=t
				ch.write_key()
		ch.pick(0,0.5)
		if c.strip.current!="channel":c.strip.toggle("channel")
		await Library.activate(tree,ch.graph_button)
		assert(ch.graph.visible)
		ch.graph.shape_menu.item_selected.emit(variant[1])
		await Library.activate(tree,ch.graph.get_ok_button())
		c.seek(0.5)
		assert(is_equal_approx(turn.value,variant[2]))
		var published=await Publish.publish(tree,c,BASE)
		assert(published.has_animation(id) and c.motor.clips.Look==original)
		assert(c.selected==id and c.is_visible_in_tree())
	await UI.click_button(tree,h.edit_screen.end_motion_button)
	assert(not h.edit_screen.locked and turn.value==0.0)
	print("PASS Turn created, duplicated twice, edited, published independently and exited to rest")
	tree.quit()
