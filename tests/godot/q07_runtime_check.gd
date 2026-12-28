extends SceneTree

# The editor saves the original IDs beside the scene, so a fresh process
# can detect accidental regeneration, even if all the references agree.
const SCENE="res://tests/proof/Q07Ribbon.tscn"
const IDS="res://tests/proof/Q07-ids.bin"
const AXIS="ribbon-wave"

static func identity(scene):
	var figure=scene.get_node("Figure")
	var silk=figure.get_node("Ribbon/Silk")
	var ids=[]
	for name_ in ["Paper","Ribbon/Silk","Ribbon/Hem","Thread","Clasp"]:
		var art=figure.get_node(name_)
		for s in art.document.shapes:
			ids.append([name_,s.contour_name,s.svg_id,s.point_ids])
	var gold=silk.document.shapes[1]
	for marker in gold.line_style.profile:ids.append([marker.id,marker.anchor])
	ids.append(silk.relief.ids)
	ids.append(figure.get_node("Ribbon").skin_data.order)
	ids.append(silk.parameters[AXIS].tracks.keys())
	return ids

static func verify(scene):
	var file=FileAccess.open(IDS,FileAccess.READ)
	assert(file and file.get_var()==identity(scene))
	var figure=scene.get_node("Figure")
	# The generated identity manifest alone cannot detect an originally malformed sheet.
	var paper=figure.get_node("Paper")
	assert(paper.document.shapes.size()==1)
	var sheet=paper.document.shapes[0]
	assert(sheet.closed and sheet.curve.point_count==5)
	var corners=[Vector2.ZERO,Vector2(960,0),Vector2(960,640),Vector2(0,640),Vector2.ZERO]
	for i in corners.size():assert((sheet.matrix*sheet.curve.get_point_position(i)).distance_to(corners[i])<0.01)
	var ribbon=figure.get_node("Ribbon")
	var silk=ribbon.get_node("Silk")
	var hem=ribbon.get_node("Hem")
	var thread=figure.get_node("Thread")
	var bone=figure.get_node("Skeleton2D/Bone_1")
	assert(figure.get_node("Clasp").driver==bone and bone.get_child(0) is Bone2D)
	assert(silk.warp and silk.warp.active and silk.warp==hem.warp and silk.warp_space==ribbon and not thread.warp)
	assert(ribbon.field.valid and not ribbon.field.missing and ribbon.field.maps.size()==2)
	var exact=0
	var weights=ribbon.field.maps.values()
	for i in weights[0].size():
		assert(is_equal_approx(weights[0][i]+weights[1][i],1.0))
		if is_equal_approx(minf(weights[0][i],weights[1][i]),0.435):exact+=1
	assert(exact>=2)
	var body=silk.document.shapes[0]
	var gold=silk.document.shapes[1]
	assert(body.closed and body.point_ids.size()==9 and gold.point_ids.size()==5)
	var relief=silk.relief
	assert(relief.ids==body.point_ids and relief.controls.size()==28 and relief.control_marks.size()==28)
	assert(relief.height==48 and relief.pitch==-16 and relief.stamps.size()>0)
	assert(thread.surface_target==silk and thread.has_surface() and silk.surface_field().prepare(silk))
	assert(gold.line_style.end.cap=="taper" and gold.get_meta(&"_atelier_node_modes")[gold.point_ids[3]]==0)
	var keys=silk.parameters[AXIS]
	for s in [body,gold]:assert(keys.tracks[s.svg_id][100].size()==s.point_ids.size())
	var keyed=keys.line_keys[gold.svg_id][100]
	var pin=keyed.line_style.profile[1]
	var base=gold.line_style.profile[1]
	assert(pin.id==base.id and pin.anchor==base.anchor and pin.anchor==gold.point_ids[2])
	assert(is_equal_approx(pin.u,base.u) and is_equal_approx(pin.left,1.68) and is_equal_approx(pin.alpha,0.38))
	assert(gold.width==9 and keyed.width==15)
	return true

static func stripe(figure):
	var n=figure.get_node("Thread")
	var s=n.document.shapes[0]
	return n.global_transform*s.matrix*n.contour(s,[])

static func visible_stripe(image,figure,xf):
	var points=stripe(figure)
	var color=figure.get_node("Thread").document.shapes[0].stroke
	var checked=0
	for i in points.size():
		if points[i].x<320 or points[i].x>655:continue
		var p=Vector2i((xf*points[i]).round())
		assert(Rect2i(Vector2i.ZERO,image.get_size()).has_point(p),str(p))
		var pixel=image.get_pixelv(p)
		assert(maxf(absf(pixel.r-color.r),maxf(absf(pixel.g-color.g),absf(pixel.b-color.b)))<0.03,str([p,pixel,color]))
		checked+=1
	return checked>12

func _initialize():
	run.call_deferred()

func photo(figure,stage):
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var image=root.get_texture().get_image()
	assert(image.save_png("res://tests/proof/Q07-game-"+stage+".png")==OK)
	assert(visible_stripe(image,figure,Transform2D.IDENTITY))

func run():
	root.size=Vector2i(960,640)
	var scene=load(SCENE).instantiate()
	root.add_child(scene)
	for i in 4:await process_frame
	assert(verify(scene))
	var figure=scene.get_node("Figure")
	var axis=figure.get_node("Wave")
	var silk=figure.get_node("Ribbon/Silk")
	var pin=figure.get_node("Clasp")
	var gold=silk.document.shapes[1]
	var rest=stripe(figure)
	await photo(figure,"rest")
	print("PASS Q07 runtime restores all IDs, two bones, normalized mesh weights, Warp, Surface stamps, profile and keys")
	var clasp=pin.transform
	var bone=pin.driver
	var neutral=bone.rotation
	bone.rotation+=deg_to_rad(5)
	for i in 3:await process_frame
	assert(pin.transform!=clasp and stripe(figure)!=rest)
	var bent=stripe(figure)
	axis.value=50
	for i in 3:await process_frame
	var mid=silk.styled_shape(gold)
	assert(is_equal_approx(mid.width,12) and is_equal_approx(mid.line_style.profile[1].alpha,0.69))
	assert(stripe(figure)!=bent)
	await photo(figure,"bent")
	axis.value=100
	for i in 3:await process_frame
	assert(silk.styled_shape(gold).width==15 and gold.width==9 and silk.surface_field().prepare(silk))
	bone.rotation=neutral
	axis.value=0
	for i in 3:await process_frame
	assert(pin.transform.is_equal_approx(clasp) and silk.styled_shape(gold).width==gold.width)
	var reset=stripe(figure)
	assert(reset.size()==rest.size())
	for i in rest.size():assert(reset[i].distance_to(rest[i])<0.001)
	print("PASS Q07 FK plus Wave drives the projected ink, keyed width and alpha, then returns to rest")
	scene.free()
	quit()
