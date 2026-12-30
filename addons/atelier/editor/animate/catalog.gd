@tool
extends RefCounted
## Each document carries its own native scenes. Original names are labels
## only, never paths supplied to ResourceSaver or ResourceLoader.
const Animate=preload("import_document.gd")
const Art=preload("../../runtime/art.gd")
const DIR="AnimateLibrary"
const INDEX="catalog.json"
var entries:Dictionary={}
var folder:String=""
var document:String=""

static func filename(i:int)->String:
	return "%04d.tscn"%(i+1)

# Preflight and Add File keep fully editable local trees. For a saved document
# replace only the outermost occurrences, using the original cel's overrides.
static func link_children(parent:Node,owner:Node,masters:Dictionary)->bool:
	for node in parent.get_children():
		if not node.has_meta("animate_slot") or not node.has_meta("animate_name"):
			if not link_children(node,owner,masters):return false
			continue
		var id=node.get_meta("animate_name")
		if not masters.has(id):return false
		var instance:Node2D=masters[id].instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		if not instance:return false
		instance.name=node.name
		instance.transform=node.transform
		instance.visible=node.visible
		instance.modulate=node.modulate
		instance.set_meta("animate_slot",node.get_meta("animate_slot"))
		if node.has_meta("animate_play"):instance.set_meta("animate_play",node.get_meta("animate_play"))
		var at:=node.get_index()
		parent.remove_child(node)
		node.free()
		parent.add_child(instance)
		parent.move_child(instance,at)
		instance.owner=owner
	return true

static func linked_scene(root:Node2D,masters:Dictionary)->PackedScene:
	var result:=PackedScene.new()
	var ok:=link_children(root,root,masters) and result.pack(root)==OK
	root.free()
	return result if ok else null

# A selected composition is itself a library symbol. A native inherited scene
# keeps the layer tree and the stage offset without copying its contents.
static func stage_text(document:PackedScene,source:String)->String:
	var node:=document.instantiate() as Node2D
	var text:='[gd_scene format=3]\n\n[ext_resource type="PackedScene" path="%s" id="1_base"]\n\n'%source.c_escape()
	text+='[node name="Figure" instance=ExtResource("1_base")]\n'
	text+='position = %s\nmetadata/animate_stage = %s\n'%[var_to_str(node.position),var_to_str(node.get_meta("animate_stage"))]
	text+='\n[node name="Skeleton2D" type="Skeleton2D" parent="."]\n'
	node.free()
	return text

static func save(store,symbols:Dictionary,directory:String="res://",documents:Array=[],names:PackedStringArray=PackedStringArray(),selected:String="")->bool:
	if symbols.is_empty():return true
	var ids:=symbols.keys()
	ids.sort_custom(func(a,b):return a.naturalnocasecmp_to(b)<0)
	var paths:={}
	var rows:={}
	for id in ids:
		paths[id]=DIR.path_join(filename(rows.size()))
		rows[id]={"name":id,"anchor":Animate.is_anchor(id,symbols[id]),"art":Animate.has_art(symbols[id])}
	# ImportDocument finishes children before their parents. Pack against a
	# private resource namespace, so opening the same FLA twice cannot take
	# over a live tab or a different project's res://AnimateLibrary resources.
	var cache:="res://.atelier-symbols-"+Resource.generate_scene_unique_id()+"-"+str(Time.get_ticks_usec())
	var masters:={}
	for id in symbols:
		var packed:PackedScene=symbols[id]
		var row=rows[id]
		var root:Node2D
		if row.anchor:
			root=Marker2D.new()
			root.set_meta("atelier_group",true)
			root.set_meta("animate_name",id)
		else:
			root=packed.instantiate()
		var label:String=id.get_file().validate_node_name().strip_edges()
		root.name=label if label!="" else "Symbol"
		if row.art:row.preview=thumbnail(root)
		var master:=linked_scene(root,masters)
		if not master:return false
		master.resource_path=cache.path_join(paths[id])
		masters[id]=master
	var stages:=[]
	if selected=="":
		for document in documents:
			var stage:=linked_scene(document.instantiate(),masters)
			if not stage:return false
			stages.append(stage)
	elif not masters.has(selected) or documents.size()!=1:return false
	# The final directory is published atomically after saving. Set only
	# the path serialized into ext_resource, without registering that path.
	for id in masters:
		masters[id].resource_path=""
		masters[id].set_path_cache(directory.path_join(paths[id]))
	for id in masters:
		var path:String=store.target(paths[id])
		if path=="" or ResourceSaver.save(masters[id],path)!=OK:return false
	for i in names.size():
		if selected!="":
			if not store.write_file(names[i],stage_text(documents[i],directory.path_join(paths[selected]))):return false
		elif ResourceSaver.save(stages[i],store.target(names[i]))!=OK:return false
	return store.write_file(DIR.path_join(INDEX),JSON.stringify({"version":1,"symbols":rows.values()}))

# Build small first-frame swatches once, before publishing. Browsing the
# library never instantiates symbol scenes or runs their scripts.
static func draw(node:Node2D,parent:Transform2D,alpha:float,paths:PackedStringArray,area:Array):
	if not node.visible:return
	var world:=parent*node.transform
	alpha*=node.modulate.a
	if node is Art:
		for shape in node.document.shapes:
			if not shape.curve or shape.curve.point_count<2:continue
			var xf:Transform2D=world*shape.matrix
			var points:=PackedStringArray()
			for p in shape.curve.tessellate(4,5.0):
				var q:Vector2=xf*p
				area[0]=Rect2(q,Vector2.ZERO) if area[0]==null else area[0].expand(q)
				points.append("%.3f,%.3f"%[q.x,q.y])
			var fill:Color=shape.fill
			if shape.fill_gradient:fill*=shape.fill_gradient.sample(0.5)
			var stroke:Color=shape.stroke
			if shape.stroke_gradient:stroke*=shape.stroke_gradient.sample(0.5)
			var width:float=shape.width*sqrt(absf(xf.determinant()))
			paths.append('<path d="M%s%s" fill="#%s" fill-opacity="%f" stroke="#%s" stroke-opacity="%f" stroke-width="%f"/>'%[" L".join(points)," Z" if shape.closed else "",fill.to_html(false),fill.a*alpha,stroke.to_html(false),stroke.a*alpha,width])
	for child in node.get_children():
		if child is Node2D:draw(child,world,alpha,paths,area)

static func thumbnail(root:Node2D)->String:
	var area:=[null]
	var paths:=PackedStringArray()
	draw(root,Transform2D.IDENTITY,1.0,paths,area)
	if area[0]==null or not area[0].is_finite():return ""
	var edge:=maxf(1.0,maxf(area[0].size.x,area[0].size.y)*1.15)
	var origin:Vector2=area[0].get_center()-Vector2.ONE*edge*0.5
	var svg:='<svg xmlns="http://www.w3.org/2000/svg" width="80" height="80" viewBox="%f %f %f %f">%s</svg>'%[origin.x,origin.y,edge,edge,"".join(paths)]
	var image:=Image.new()
	if image.load_svg_from_string(svg)!=OK:return ""
	return Marshalls.raw_to_base64(image.save_png_to_buffer())

func select_document(path:String,rescan=false)->bool:
	if path==document and not rescan:return false
	document=path
	var dir:=path.get_base_dir()
	if dir.get_file()!=DIR or not FileAccess.file_exists(dir.path_join(INDEX)):dir=dir.path_join(DIR)
	if path=="" or not FileAccess.file_exists(dir.path_join(INDEX)):dir=""
	if folder==dir and not rescan:return false
	folder=dir
	var previous:=entries
	entries={}
	if dir=="":return true
	var file:=FileAccess.open(dir.path_join(INDEX),FileAccess.READ)
	if not file or file.get_length()>64*1024*1024:return true
	var data=JSON.parse_string(file.get_as_text())
	if not data is Dictionary or data.get("version")!=1 or not data.get("symbols") is Array:return true
	for i in data.symbols.size():
		var row=data.symbols[i]
		var resource:=dir.path_join(filename(i))
		if row is Dictionary and row.get("name") is String and FileAccess.file_exists(resource):
			row.erase("icon")
			if previous.has(resource) and previous[resource].get("preview")==row.get("preview") and previous[resource].has("icon"):
				row.icon=previous[resource].icon
			entries[resource]=row
	return true

func icon(path:String):
	var row=entries[path]
	if row.has("icon"):return row.icon
	row.icon=null
	var text=row.get("preview","")
	if not text is String or text=="" or text.length()>65536:return null
	var bytes:=Marshalls.base64_to_raw(text)
	# IHDR stores both 80-pixel dimensions in big-endian order.
	if bytes.size()<24 or bytes.decode_u32(16)!=0x50000000 or bytes.decode_u32(20)!=0x50000000:return null
	var image:=Image.new()
	if image.load_png_from_buffer(bytes)==OK:row.icon=ImageTexture.create_from_image(image)
	return row.icon
