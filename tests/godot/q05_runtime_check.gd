extends SceneTree

const P=preload("q05_probe.gd")

func _initialize():
	call_deferred("test")

func photo(name):
	if DisplayServer.get_name()=="headless":return null
	await RenderingServer.frame_post_draw
	var image=root.get_texture().get_image()
	assert(image and not image.is_empty())
	assert(image.save_png("res://tests/proof/q05-game-"+name+".png")==OK)
	return image

func test():
	var scene=load(P.FILE)
	var first=scene.instantiate()
	root.add_child(first)
	var fig=first.get_node("Figure")
	var stem=fig.get_node("Trunk")
	var travel=fig.get_node("Travel")
	for i in 12:await process_frame
	assert(P.verify_links(fig))
	var img=await photo("saved")
	for name in P.ROLES:
		assert(P.check(fig.get_node(name),stem,img,root.canvas_transform,"game"))
	assert(P.path(travel)[0].distance_to(Vector2(620,248))<P.EPS)
	print("PASS Q05 runtime resolves every guide and directed segment without the editor")
	var second=scene.instantiate()
	root.add_child(second)
	second.position=Vector2(0,1200)
	var other=second.get_node("Figure")
	var copy=other.get_node("Travel")
	var saved=copy.slide_position
	assert(P.verify_links(other))
	assert(copy.slide_guide!=stem and other.get_node("Ribbon").seam_guides[0]!=stem)
	for step in [26.0,30.5,33.0]:
		travel.slide_position=step
		for i in 3:await process_frame
		assert(P.check(travel,stem,await photo(str(step)),root.canvas_transform,"game %.1f%%"%step))
		assert(P.check(copy,copy.slide_guide,null,root.canvas_transform,"other instance"))
		assert(is_equal_approx(copy.slide_position,saved))
	print("PASS Q05 runtime Travel moves on three frames and preserves the second instance")
	# Translate the entire Figure. Links must follow in world space with no rebinding.
	fig.position=Vector2(8,50)
	for i in 3:await process_frame
	img=await photo("translated")
	for name in P.ROLES:
		assert(P.check(fig.get_node(name),stem,img,root.canvas_transform,"game translated"))
	print("PASS Q05 all seven contacts follow a transformed Figure")
	quit(0)
