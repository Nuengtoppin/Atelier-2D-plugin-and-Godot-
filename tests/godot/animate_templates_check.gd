extends SceneTree
const Adapter=preload("res://addons/atelier/editor/file_adapter.gd")
const Store=preload("res://addons/atelier/editor/document_store.gd")
const Frame=preload("res://addons/atelier/editor/frame.gd")
const DOC="""<DOMDocument width="100" height="80"><symbols><Include href="Badge.xml"/><Include href="Anchor.xml"/></symbols>
<timelines><DOMTimeline name="Stage"><layers><DOMLayer name="Notes"><frames><DOMFrame><elements/></DOMFrame></frames></DOMLayer></layers></DOMTimeline></timelines></DOMDocument>"""
const BADGE="""<DOMSymbolItem name="Templates/Badge"><timeline><DOMTimeline><layers><DOMLayer name="Badge"><frames>
<DOMFrame><elements><DOMShape><fills><FillStyle index="1"><RadialGradient spreadMethod="reflect">
<matrix><Matrix a="0.05" d="0.05"/></matrix><GradientEntry color="#ff0000" ratio="0"/><GradientEntry color="#ffff00" ratio="1" alpha="0.75"/>
</RadialGradient></FillStyle></fills><edges><Edge fillStyle1="1" edges="!-400 -200S1|400 -200|400 200|-400 200|-400 -200"/><Edge cubics="auxiliary"/></edges></DOMShape>
<DOMSymbolInstance libraryItemName="TargetPoint"><matrix><Matrix tx="3" ty="4"/></matrix></DOMSymbolInstance></elements></DOMFrame>
</frames></DOMLayer></layers></DOMTimeline></timeline></DOMSymbolItem>"""
const ANCHOR="""<DOMSymbolItem name="TargetPoint"><timeline><DOMTimeline><layers><DOMLayer name="Anchor"/></layers></DOMTimeline></timeline></DOMSymbolItem>"""

func _initialize():
	var base="user://template-"+str(Time.get_ticks_usec())
	var path=base+".fla"
	var writer=ZIPPacker.new()
	assert(writer.open(path)==OK)
	for file in [["DOMDocument.xml",DOC],["LIBRARY/Badge.xml",BADGE],["LIBRARY/Anchor.xml",ANCHOR]]:
		assert(writer.start_file(file[0])==OK)
		assert(writer.write_file(file[1].to_utf8_buffer())==OK)
		assert(writer.close_file()==OK)
	assert(writer.close()==OK)
	var plan=Adapter.prepare(path,"auto")
	assert(plan.has("symbols") and not plan.has_stage and plan.symbols.keys()==["Templates/Badge"],str(plan))
	assert(plan.library.size()==2 and plan.library.has("TargetPoint"))
	assert(not Adapter.choose_symbol(plan,"") and Adapter.choose_symbol(plan,"Templates/Badge"))
	var figure=plan.scenes[0].instantiate()
	var shape=figure.get_node("Badge/Art_1").document.shapes[0]
	assert(shape.fill_gradient.stops is Gradient and is_equal_approx(shape.fill_gradient.stops.colors[1].a,0.75))
	assert(figure.position==Vector2(20,10) and figure.get_meta("animate_stage")==Vector2(40,20))
	assert(figure.get_node("Badge/TargetPoint") is Marker2D and figure.get_node("Badge/TargetPoint").position==Vector2(3,4))
	assert(figure.get_node("Skeleton2D") is Skeleton2D)
	figure.free()
	print("PASS empty stage opens a library symbol with a local gradient, Marker2D and full negative extents")
	var store=Store.new()
	store.staging=base
	assert(DirAccess.make_dir_absolute(base)==OK)
	plan.library["../Unplaced/Badge"]=plan.library["Templates/Badge"]
	assert(Store.Catalog.save(store,plan.library,base,plan.scenes,PackedStringArray(["Master.tscn"]),plan.symbol))
	var main=load(base+"/Master.tscn").instantiate()
	assert(main.get_node("Badge/TargetPoint").scene_file_path.begins_with(base+"/AnimateLibrary/"))
	assert(main.position==Vector2(20,10) and main.get_node("Skeleton2D") is Skeleton2D)
	assert(main.get_node("Badge/TargetPoint").position==Vector2(3,4))
	main.free()
	var catalog=Store.Catalog.new()
	assert(catalog.select_document(base+"/Master.tscn") and catalog.entries.size()==3)
	var previews=0
	for file in catalog.entries:
		assert(file.get_base_dir()==base+"/AnimateLibrary")
		var instance=load(file).instantiate()
		if instance is Marker2D:assert(instance.name=="TargetPoint")
		else:
			assert(catalog.icon(file)!=null)
			previews+=1
		instance.free()
	assert(previews==2)
	var hidden=plan.library["Templates/Badge"].instantiate()
	hidden.get_node("Badge").visible=false
	var blank=PackedScene.new()
	assert(blank.pack(hidden)==OK)
	hidden.free()
	var guide=Adapter.Animate.as_document(blank).instantiate()
	assert(guide.get_meta("animate_stage")==Vector2(40,20) and not guide.get_node("Badge").visible)
	guide.free()
	print("PASS catalog keeps unplaced symbols, same leaf names and markers under safe local paths")
	var bytes=FileAccess.get_file_as_bytes(path)
	var pos=bytes.size()-22
	assert(bytes.decode_u32(pos)==0x06054b50)
	bytes.encode_u32(pos+12,bytes.decode_u32(pos+12)+54)
	var out=FileAccess.open(path,FileAccess.WRITE)
	out.store_buffer(bytes)
	out.close()
	var fixed=Adapter.prepare(path,"auto")
	assert(fixed.has("symbols") and Adapter.choose_symbol(fixed,"Templates/Badge"),str(fixed))
	assert(FileAccess.get_file_as_bytes(path)==bytes)
	print("PASS mismatched ZIP length corrected in temporary copy only")
	bytes[30]=88
	out=FileAccess.open(path,FileAccess.WRITE)
	out.store_buffer(bytes)
	out.close()
	assert(Adapter.prepare(path,"auto").has("error"))
	print("PASS reject stale directory size with divergent local header")
	var svg=base+".svg"
	out=FileAccess.open(svg,FileAccess.WRITE)
	out.store_string('<svg width="200" height="100"><g id="arm" transform="translate(20 30)"><g id="guide"><rect width="100" height="50"/><circle id="joint" cx="30" cy="12" r="5" fill="none" stroke="red"/></g><circle id="art" cx="80" cy="25" r="4" fill="none" stroke="blue"/></g></svg>')
	out.close()
	var doc=Adapter.Reader.new().read(svg)
	assert(doc.anchors.size()==1)
	var raw=Adapter.svg_tree(svg,doc)
	assert(raw.get_node("arm/guide/joint").visible and raw.find_children("*","Marker2D",true,false).is_empty())
	raw.free()
	doc.use_markers=true
	var unit=Adapter.svg_tree(svg,doc)
	var group=unit.get_node("arm")
	assert(group.get_node("Anchor") is Marker2D and group.get_node("Anchor").position.is_equal_approx(Vector2(50,42)))
	assert(not group.get_node("guide/joint").visible and group.get_node("art").visible and group.get_node("guide").get_child(0).visible)
	assert(Frame.new().pivot(group,Rect2())==group.get_node("Anchor").position)
	assert(Store.vector_area(doc)==Rect2(0,0,200,100))
	unit.free()
	print("PASS optional SVG guide conversion keeps ordinary circles, nearby artwork and original outlines")
	quit()
