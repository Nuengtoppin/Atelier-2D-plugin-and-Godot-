extends SceneTree

func _initialize():run.call_deferred()

func run():
	root.size=Vector2i(640,480)
	RenderingServer.set_default_clear_color(Color("202632"))
	var captures={}
	for name in ["Before","OneSlot","OneSlotMoved","Restored"]:
		var packed=load("res://tests/proof/LayerDemo_"+name+".tscn")
		assert(packed is PackedScene)
		var instance=packed.instantiate()
		root.add_child(instance)
		for i in 3:await process_frame
		await RenderingServer.frame_post_draw
		var image=root.get_texture().get_image()
		assert(not image.is_empty())
		captures[name]=image
		assert(image.save_png("res://tests/proof/LayerDemo_"+name+".png")==OK)
		root.remove_child(instance)
		instance.free()
		await process_frame
	var before=captures.Before
	var one=captures.OneSlot
	var moved=captures.OneSlotMoved
	var restored=captures.Restored
	assert(before.get_data()==restored.get_data())
	assert(before.get_data()!=one.get_data() and one.get_data()!=moved.get_data())
	print("PASS real GPU: ordinary grouping and restored order are pixel-identical; one slot and moving the block produce different composition")
	print("CAPTURE ",before.get_size()," ",before.get_pixel(325,280)," -> ",one.get_pixel(325,280)," -> ",restored.get_pixel(325,280))
	quit()
