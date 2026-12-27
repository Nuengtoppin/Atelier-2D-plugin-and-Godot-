extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var packed=ResourceLoader.load("res://tests/proof/RevisionMixedImport.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
	assert(packed is PackedScene)
	var scene=packed.instantiate()
	root.add_child(scene)
	var figure=scene.get_child(0)
	var first=figure.get_children().filter(func(n):return n.get_meta("qa_mixed_image",-1)==0)[0]
	var second=figure.get_children().filter(func(n):return n.get_meta("qa_mixed_image",-1)==1)[0]
	var vector=figure.get_children().filter(func(n):return n.has_meta("qa_mixed_vector"))[0]
	var player=figure.get_node("AtelierMotion")
	player.set_process(false)
	assert(player.current=="ImageTravel")
	assert(vector.svg_source.id==vector.get_meta("qa_mixed_vector") and not vector.svg_source.items.is_empty())
	assert(first.source.texture.get_image().get_pixel(48,12).a==0.0)
	assert(is_equal_approx(second.source.texture.get_image().get_pixel(48,12).a,0.6))
	var start=second.position
	var still=first.position
	player._process(0.5)
	assert(second.position.is_equal_approx(start+Vector2(40,0)))
	assert(first.position.is_equal_approx(still))
	print("PASS Reopened mixed Figure plays embedded transparent PNG and editable SVG with independent image motion")
	quit()
