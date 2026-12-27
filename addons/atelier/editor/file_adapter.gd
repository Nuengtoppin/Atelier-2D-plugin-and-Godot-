@tool
extends RefCounted
## Preflight never mutates the edited scene or creates project files.
const L10n=preload("localization.gd")
const Bitmap=preload("bitmap_reader.gd")
const Reader=preload("importer.gd")
const SvgRaster=preload("svg_raster.gd")
const Manifest=preload("svg_manifest.gd")
const Animate=preload("animate/import_document.gd")
const ImageLayer=preload("../runtime/image_layer.gd")
const Layer=preload("../runtime/layer.gd")
const Art=preload("../runtime/art.gd")

static func probe(path:String)->String:
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>128*1024*1024:return ""
	var header:=file.get_buffer(mini(8,file.get_length()))
	var kind:=Bitmap.format_of(header)
	if kind!="":return kind
	if header.size()>=4 and header.decode_u32(0)==0x04034b50:return "animate"
	if path.get_extension().to_lower()=="xfl" and FileAccess.file_exists(path.get_base_dir().path_join("DOMDocument.xml")):
		return "animate"
	# Binary input must not reach XMLParser, which logs invalid UTF-8 before
	# Add File can return its normal unsupported-format explanation.
	if file.get_length()>48*1024*1024 or file.get_length()<5:return ""
	file.seek(0)
	var bytes:=file.get_buffer(file.get_length())
	var i:=3 if header.slice(0,3)==PackedByteArray([239,187,191]) else 0
	while i<bytes.size() and bytes[i] in [9,10,13,32]:i+=1
	if i>=bytes.size() or bytes[i]!=60:return ""
	var parser:=XMLParser.new()
	if parser.open_buffer(bytes)!=OK:return ""
	while parser.read()==OK:
		if parser.get_node_type()!=XMLParser.NODE_ELEMENT:continue
		var tag:=parser.get_node_name()
		if tag=="svg":return "svg"
		if tag.get_slice(":",tag.count(":"))=="DOMDocument" and path.get_file().to_lower()=="domdocument.xml":return "animate"
		break
	return ""

static func prepare(path:String,intent:String)->Dictionary:
	var kind:=probe(path)
	var plan:={"path":path,"kind":kind,"mode":intent,"warnings":PackedStringArray(),"choice":false}
	if kind in ["png","jpeg"]:
		var pixels:=Bitmap.read(path)
		if pixels.has("error"):return pixels
		plan.pixels=pixels
		if intent=="auto":plan.mode="image"
	elif kind=="svg":
		if intent=="auto":
			var reader:=Reader.new()
			plan.doc=reader.read(path)
			plan.mode="vector"
			if plan.doc.is_empty():
				var reason:=reader.error
				plan.doc=reader.read_partial(path)
				plan.choice=true
				if plan.doc.is_empty():
					plan.warnings.append(reason)
					if reason!=reader.error:plan.warnings.append(reader.error)
					plan.mode="image"
			if not plan.doc.is_empty():
				plan.warnings=plan.doc.warnings.duplicate()
				if not plan.doc.anchors.is_empty():plan.choice=true
		else:
			plan.choice=true
		if plan.choice:
			# Only offer a raster route if this exact document could be rendered.
			plan.pixels=SvgRaster.rasterize(path)
			if plan.pixels.has("error"):
				if plan.get("doc",{}).is_empty():
					var errors=plan.warnings.duplicate()
					errors.append(plan.pixels.error)
					return {"error":"\n".join(errors)}
				plan.warnings.append(plan.pixels.error)
			else:
				plan.scale=1.0
	elif kind=="animate" and intent=="auto":
		var job:=Animate.new()
		plan.scenes=job.prepare(path)
		if plan.scenes.is_empty():return {"error":"\n".join(job.src.errors)}
		plan.warnings=PackedStringArray(job.src.warnings)
		plan.stage=plan.scenes
		# The composition picker only lists drawings. Keep non-visual and
		# unreferenced symbols too when publishing the complete document.
		plan.library=job.packed
		plan.symbols=job.artwork_choices()
		plan.has_stage=plan.scenes.any(Animate.has_art)
		if not plan.has_stage:
			if plan.symbols.is_empty():return {"error":L10n.pair("В сценах и библиотеке Animate нет поддерживаемой графики.","No supported artwork in the Animate stage or library.")}
			plan.warnings.insert(0,L10n.pair("На сцене нет рисунка. Выберите символ из библиотеки Animate.","No artwork on stage. Choose an Animate library symbol."))
		# Show the conversion report even when the file has no omitted features.
		plan.choice=true
		plan.mode="animate"
		plan.summary=L10n.pair("Сцен %d · символов %d · %.2f кадр/с","%d scenes · %d symbols · %.2f fps")%[plan.scenes.size(),job.library.size(),job.fps]
		plan.summary+="\n"+L10n.pair("Кадр %s px · начало (0, 0)","Stage %s px · origin (0, 0)")%job.dimensions
		if job.markers:plan.warnings.append(L10n.pair("Пустые символы точек привязки перенесены в Marker2D.","Empty anchor symbols converted to Marker2D."))
	elif intent=="auto" and path.get_extension().to_lower() in ["psd","psb"]:
		return {"error":L10n.pair("Многослойный Photoshop пока не поддерживается. Экспортируйте отдельные детали в прозрачные PNG.","Layered Photoshop files are unsupported. Export individual parts as transparent PNGs.")}
	elif intent=="auto" and path.get_extension().to_lower()=="swf":
		return {"error":L10n.pair("Импорт SWF недоступен. Из исходного проекта экспортируйте рисунок или сохраните документ как XFL.","SWF import is unavailable. Export artwork from the source project or save the document as XFL.")}
	elif intent=="auto" and path.get_extension().to_lower() in ["fla","xfl"]:
		return {"error":L10n.pair("Нужен FLA в формате ZIP или распакованный XFL. В Animate сохраните копию как XFL и выберите DOMDocument.xml.","Expected a ZIP-based FLA or unpacked XFL. In Animate save a copy as XFL and choose DOMDocument.xml.")}
	else:
		return {"error":L10n.pair("Неизвестный формат или файл недоступен. Проверьте содержимое файла.","Unsupported or unreadable file. Check its contents.")}
	return plan

static func choose_symbol(plan:Dictionary,id:String)->bool:
	if id=="":
		if not plan.has_stage:return false
		plan.scenes=plan.stage
	elif plan.symbols.has(id):
		var scene=Animate.as_document(plan.symbols[id])
		if not scene:return false
		plan.scenes=[scene]
	else:return false
	plan.symbol=id
	return true

static func name_for(path:String)->String:
	var result:=path.get_file().get_basename().validate_node_name().strip_edges()
	return result if result!="" else "Artwork"

static func svg_tree(path:String,doc:Dictionary):
	var unit:=Layer.new()
	unit.name=name_for(path)
	unit.set_meta("artwork",true)
	unit.svg_source=Manifest.create(path,doc)
	unit.modulate.a=doc.get("opacity",1.0)
	var groups:={}
	for shape in doc.shapes:
		var parent=unit
		var key:=""
		for id in shape.layers:
			key+="/"+id
			if not groups.has(key):
				var folder:=Layer.new()
				folder.name=str(doc.group_labels.get(key,id)).validate_node_name()
				folder.set_meta("artwork",true)
				folder.set_meta("atelier_svg_folder",key)
				folder.visible=not doc.hidden_groups.get(key,false)
				folder.modulate.a=doc.get("group_opacity",{}).get(key,1.0)
				parent.add_child(folder,true)
				groups[key]=folder
			parent=groups[key]
		var art:=Art.new()
		art.name=str(doc.shape_labels.get(shape.svg_id,shape.svg_id)).validate_node_name()
		art.set_meta("artwork",true)
		art.visible=not doc.hidden_shapes.get(shape.svg_id,false)
		Manifest.register_shape(unit.svg_source,art,shape)
		parent.add_child(art,true)
		if doc.get("use_markers",false) and doc.anchors.has(shape.svg_id):
			var info=doc.anchors[shape.svg_id]
			var marker:=Marker2D.new()
			marker.name="Anchor"
			marker.position=info.point
			marker.set_meta("atelier_svg_anchor",shape.svg_id)
			groups.get(info.parent,unit).add_child(marker,true)
			art.visible=false
	return unit

static func build(plan:Dictionary)->Array:
	match plan.mode:
		"vector":return [svg_tree(plan.path,plan.doc)]
		"image":
			var data=plan.pixels
			var asset:=ImageLayer.ImageSource.new()
			if not asset.encode(data.image,Rect2(data.get("origin",Vector2.ZERO),data.size),plan.path):return []
			var node:=ImageLayer.new()
			node.name=name_for(plan.path)
			node.source=asset
			return [node]
		"animate":
			var result:=[]
			for packed in plan.scenes:
				var figure=packed.instantiate()
				figure.name=name_for(plan.path) if plan.scenes.size()==1 else str(figure.get_meta("animate_name")).validate_node_name()
				result.append(figure)
			return result
	return []
