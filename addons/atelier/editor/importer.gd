@tool
extends RefCounted
const L10n = preload("localization.gd")

const Shape = preload("../runtime/shape.gd")
const PathData = preload("path.gd")
const SvgGradient=preload("svg_gradient.gd")
const SvgFill=preload("../runtime/svg_fill.gd")
const MAX_BYTES=16*1024*1024
const MAX_EXPANSION=30000
const MAX_PATH_BYTES=1024*1024
const MAX_SHAPES=10000
const DRAWABLES=["path","rect","circle","ellipse","line","polyline","polygon"]
const SUPPORTED_STYLE=["fill","stroke","stroke-width","fill-opacity","stroke-opacity","color","fill-rule","stroke-linecap","stroke-linejoin","stroke-miterlimit"]
const MAX_SPLIT_POINTS = 512
var error := ""
var ids := {}
var shapes: Array[Shape] = []
var seen := {}
var group_labels:Dictionary={}
var shape_labels:Dictionary={}
var hidden_groups:Dictionary={}
var hidden_shapes:Dictionary={}
const STROKE_NOTICE=": Atelier использует собственную геометрию штриха."
var split_notices:={}
var warnings:=PackedStringArray()

var group_opacity:Dictionary={}
var shape_opacity:Dictionary={}
var root_opacity:=1.0
var page_size:=Vector2.ZERO
var anchors:={}
var partial:=false
var visits:=0
var expanded_bytes:=0
var anonymous:=0
var used_refs:Dictionary={}
var paint_cache:Dictionary={}
var has_animation:=false
var has_stylesheet:=false
var anonymous_uses:Dictionary={}

func read(source:String,previous:Dictionary={}) -> Dictionary:
	return _read(source,previous,false)

func read_partial(source:String,previous:Dictionary={}) -> Dictionary:
	return _read(source,previous,true)

func _read(source:String,previous:Dictionary,allow_partial:bool) -> Dictionary:
	partial=allow_partial
	group_opacity={}
	shape_opacity={}
	root_opacity=1.0
	page_size=Vector2.ZERO
	anchors.clear()
	has_animation=false
	has_stylesheet=false
	anonymous_uses.clear()
	visits=0
	expanded_bytes=0
	anonymous=0
	used_refs.clear()
	paint_cache.clear()
	error = ""
	ids.clear()
	seen.clear()
	shapes = []
	group_labels={}
	shape_labels={}
	hidden_groups={}
	hidden_shapes={}
	split_notices.clear()
	warnings=PackedStringArray()
	var xml := XMLParser.new()
	var file=FileAccess.open(source,FileAccess.READ)
	if file and file.get_length()>MAX_BYTES:
		error=L10n.pair("SVG больше 16 МиБ.","SVG exceeds 16 MiB.")
		return {}
	var text=file.get_as_text() if file else ""
	if text.contains("<!ENTITY") or text.contains("<!DOCTYPE"):
		error=L10n.pair("SVG с DTD или сущностями запрещён.","SVG DTDs or entities are blocked.")
		return {}
	if not file or xml.open_buffer(text.strip_edges().to_utf8_buffer()) != OK:
		error = L10n.t("Не удалось открыть ") + source
		return {}
	var root := {"children":[]}
	var stack := [root]
	var count=0
	var status := xml.read()
	while status == OK:
		if xml.get_node_type() == XMLParser.NODE_ELEMENT:
			count+=1
			if count>MAX_EXPANSION or stack.size()>64 or xml.get_attribute_count()>256:
				error=L10n.pair("SVG слишком большой или глубокий.","SVG exceeds the size or nesting limit.")
				return {}
			var node := {"tag":xml.get_node_name(), "attrs":{}, "children":[]}
			if node.tag=="style":has_stylesheet=true
			if node.tag in ["animate","animateTransform","animateMotion","set"]:has_animation=true
			if node.tag in ["script","foreignObject"]:
				error=L10n.pair("Активное содержимое SVG запрещено.","SVG active content is blocked.")
				return {}
			for i in xml.get_attribute_count():
				var attr_name=xml.get_attribute_name(i)
				var attr_value=xml.get_attribute_value(i)
				if attr_name.to_lower().begins_with("on") or (attr_name in ["href","xlink:href"] and not attr_value.begins_with("#")):
					error=L10n.pair("Внешние ссылки и обработчики SVG запрещены.","External SVG references and handlers are blocked.")
					return {}
				node.attrs[attr_name] = attr_value
			var id: String = node.attrs.get("id", "")
			if id.length()>512:
				error=L10n.pair("Слишком длинный SVG id.","SVG id exceeds 512 characters.")
				return {}
			if id != "":
				if ids.has(id):
					error = L10n.t("Повтор ID ") + id
					return {}
				ids[id] = node
			stack.back().children.append(node)
			if not xml.is_empty():
				stack.append(node)
		elif xml.get_node_type() == XMLParser.NODE_ELEMENT_END:
			if stack.size() < 2 or stack.back().tag != xml.get_node_name():
				error = L10n.t("Нарушена вложенность SVG")
				return {}
			stack.pop_back()
		# External stylesheets are not evaluated. XMLParser may expose a processing
		# instruction as UNKNOWN; the file text check below also catches it.
		status = xml.read()
	if status != ERR_FILE_EOF or stack.size() != 1 or root.children.size() != 1 or root.children[0].tag != "svg":
		error = L10n.t("Ожидается SVG")
		return {}
	if text.contains("<?xml-stylesheet"):
		error=L10n.t("Внешняя таблица CSS не поддерживается. Запишите стиль прямо в атрибуты SVG.")
		return {}
	if has_stylesheet and _loss(L10n.pair("CSS · правила таблицы стилей пропущены.","CSS · stylesheet rules omitted.")):return {}
	if has_animation:
		var message=L10n.pair("SMIL · импорт статического рисунка без анимации SVG.","SMIL · static artwork only, SVG animation omitted.")
		if not partial:
			error=message
			return {}
		warn(message)
	_visit(root.children[0], {}, Transform2D.IDENTITY, PackedStringArray(), "", 0)
	if error != "":
		error+=L10n.pair(" Для просмотра попробуйте Файл → Подложка.", " For preview try File → Reference.")
		return {}
	if shapes.is_empty():
		error = L10n.t("Нет поддержанных контуров SVG.")
		return {}
	return _document(source,previous)

# Compare the two translated stroke messages by exact code and wording.
# Split notices emitted by this read must still match verbatim, in order.
# [] is an invalid signature, distinct from two empty lists.
func _relink_signature(messages)->Array:
	if not (messages is PackedStringArray or messages is Array):return []
	var codes:=PackedStringArray()
	var parts:=PackedStringArray()
	for message in messages:
		if split_notices.has(message):
			parts.append(message)
			continue
		if not message is String:return []
		var key=message.get_slice(":",0)
		if key not in ["SVG stroke-linecap","SVG stroke-linejoin"]:return []
		if message!=key+STROKE_NOTICE and message!=key+L10n.EN[STROKE_NOTICE]:return []
		codes.append(key)
	codes.sort()
	return [codes,parts]

func same_relink_warnings(previous)->bool:
	var current=_relink_signature(warnings)
	return not current.is_empty() and current==_relink_signature(previous)

func warn(message:String):
	if warnings.size()>=256:
		if warnings.size()==256:warnings.append(L10n.pair("Отчёт ограничен 256 предупреждениями.","Report limited to 256 warnings."))
		return
	message=message.left(1000)
	if not warnings.has(message):warnings.append(message)

func _document(source: String, previous: Dictionary) -> Dictionary:
	var missing := PackedStringArray()
	var bindings: Dictionary = previous.get("bindings", {}).duplicate()
	for old in previous.get("shapes", []):
		if not seen.has(old.svg_id):
			missing.append(old.svg_id)
	for key in bindings:
		if not seen.has(key) and not missing.has(key):
			missing.append(key)
	return {"source":source, "shapes":shapes, "bindings":bindings, "missing":missing,"page_size":page_size,"anchors":anchors.duplicate(),
		"group_labels":group_labels,"shape_labels":shape_labels,
		"group_opacity":group_opacity,"shape_opacity":shape_opacity,"opacity":root_opacity,"partial":partial,
		"hidden_groups":hidden_groups,"hidden_shapes":hidden_shapes,"warnings":warnings}

func inline_style(source:Dictionary)->Dictionary:
	var attrs=source.duplicate()
	for item in attrs.get("style","").split(";",false):
		if item.strip_edges().is_empty():continue
		var pair=item.split(":",true,1)
		if pair.size()!=2 or pair[1].contains("!important"):
			error=L10n.t("Некорректный inline style (")+str(attrs.get("id",""))+L10n.t("). Примените обычные атрибуты.")
			return attrs
		attrs[pair[0].strip_edges().to_lower()]=pair[1].strip_edges()
	return attrs

func _loss(reason:String)->bool:
	if not partial:
		error=reason
		return true
	warn(reason)
	return false

func _visit(node:Dictionary,inherited:Dictionary,matrix:Transform2D,layers:PackedStringArray,instance:String,depth:int)->void:
	if error!="" or node.tag in ["defs","metadata","title","style","desc","sodipodi:namedview","animate","animateTransform","animateMotion","set","linearGradient","radialGradient"]:
		return
	if node.tag=="symbol" and not node.has("instance_viewport"):return
	visits+=1
	if visits>MAX_EXPANSION or depth>64 or shapes.size()>=MAX_SHAPES or expanded_bytes>MAX_BYTES:
		error=L10n.pair("Превышен лимит SVG, глубины или ссылок use.","SVG exceeds expansion, depth or use limits.")
		return
	var attrs=inline_style(node.attrs)
	if error!="":return
	var id:String=attrs.get("id","")
	var viewport:Vector2=inherited.get("_viewport",Vector2(300,150))
	if node.tag=="svg" and depth==0 and attrs.has("viewBox"):
		var box=_numbers(attrs.viewBox)
		if box.size()==4:viewport=Vector2(box[2],box[3])
	for key in ["x","y","width","height","x1","x2","y1","y2","cx","cy","r","rx","ry","stroke-width"]:
		if not attrs.has(key) or not attrs[key].ends_with("%"):continue
		var percent=attrs[key].trim_suffix("%")
		if not percent.is_valid_float() or not is_finite(float(percent)):
			error="SVG % · "+id+" · "+key
			return
		var factor=viewport.x if key in ["x","width","x1","x2","cx","rx"] else viewport.y
		if key in ["r","stroke-width"]:factor=viewport.length()/sqrt(2.0)
		attrs[key]=str(float(percent)*0.01*factor)
	for key in ["mask","clip-path","filter","stroke-dasharray","marker-start","marker-mid","marker-end","marker","vector-effect"]:
		if attrs.has(key) and attrs[key] not in ["none",""]:
			if _loss(L10n.t("Не поддерживается %s (%s). Сначала преобразуйте эффект в обычный контур.") % [key, id]):return
	if attrs.get("class","")!="" and _loss(L10n.t("CSS class (%s) не поддерживается. Запишите вычисленный стиль в SVG.") % id):return
	if attrs.get("paint-order","normal") not in ["normal","fill stroke markers"]:
		error=L10n.t("paint-order (%s) меняет наложение штриха. Преобразуйте штрих в обычный путь.") % id
		return
	if attrs.get("mix-blend-mode","normal")!="normal" or attrs.get("isolation","auto")!="auto":
		error=L10n.t("Режим смешивания (%s) не поддерживается.") % id
		return
	if attrs.get("visibility","visible") not in ["visible","inherit"]:
		error=L10n.t("visibility (%s) не поддерживается. Для скрытого слоя используйте display:none.") % id
		return
	if attrs.get("display","inline") not in ["inline","block","none","inherit"]:
		error=L10n.t("Не поддерживается display (%s).") % id
		return
	var style := inherited.duplicate()
	for key in SUPPORTED_STYLE:
		if attrs.has(key) and attrs[key]!="inherit":
			style[key] = attrs[key]
	# display:none in a parent always hides descendants even if their display
	# differs. Keep editable geometry and indicate initial visibility separately.
	var hidden=attrs.get("display","inline")=="none" or style.get("_hidden",false)
	style["_hidden"]=hidden
	var opacity=_fraction(attrs.get("opacity","1"),"opacity",id)
	if error!="":return
	if node.tag in ["svg","g","use","symbol"] and opacity>0.0 and opacity<1.0:
		if _loss(L10n.pair("Группа %s · прозрачность умножается у дочерних фигур, пересечения могут отличаться.","Group %s · opacity multiplies children, overlaps may differ.") % id):return
	if attrs.has("transform"):
		matrix = matrix * _transform(attrs.transform)
		if not matrix.is_finite() or not is_finite(matrix.determinant()) or matrix.determinant()==0.0:
			error=L10n.t("Вырожденная матрица transform ")+str(attrs.transform)
		if error != "":
			if id!="":error=id+" · "+error
			return
	var page=Vector2.ZERO
	var page_matrix=Transform2D.IDENTITY
	var first_shape=shapes.size()
	if node.tag in ["svg","symbol"]:
		if depth==0:root_opacity=opacity
		else:
			if not node.has("instance_viewport"):
				matrix=matrix.translated_local(Vector2(_length(attrs.get("x","0"),"x"),_length(attrs.get("y","0"),"y")))
			attrs.merge(node.get("instance_viewport",{}),true)
			if not attrs.has("width"):attrs.width=str(viewport.x)
			if not attrs.has("height"):attrs.height=str(viewport.y)
		var local_box=_viewbox(attrs)
		if error!="":return
		page_matrix=matrix
		matrix=matrix*local_box
		page=Vector2(_length(attrs.get("width",str(viewport.x)),"width"),_length(attrs.get("height",str(viewport.y)),"height"))
		if depth==0:page_size=page
		viewport=page/Vector2(local_box.x.x,local_box.y.y)
		if viewport.x<=0 or viewport.y<=0 or not viewport.is_finite():
			error=L10n.t("Некорректный viewport SVG.")
			return
		style["_viewport"]=viewport
	match node.tag:
		"svg","g","symbol":
			# Animate sometimes wraps a single unnamed fill in an explicitly
			# named FILL group. Keep that exact existing ID contract.
			if opacity==1.0 and node.tag=="g" and id.ends_with("_FILL") and node.children.size()==1 and node.children[0].tag=="path" and node.children[0].attrs.get("id","")=="":
				var named=node.children[0].duplicate(true)
				named.attrs.id=id
				if node.get("unstable_animate_id",false):named["unstable_animate_id"]=true
				if attrs.has("inkscape:label"):named.attrs["inkscape:label"]=attrs["inkscape:label"]
				_visit(named,style,matrix,layers,instance,depth+1)
				return
			if depth>0 and id=="" and (opacity!=1.0 or attrs.has("inkscape:label") or (node.tag=="g" and node.children.size()>1)):
				id=_anonymous_id()
				warn(L10n.pair("Группа без id · имя создано по порядку.","Unnamed group · generated an ordinal ID."))
			if depth>0 and id!="":
				if "/" in id:
					error=L10n.t("ID группы содержит '/': ")+id
					return
				layers = layers.duplicate()
				# Explicit uses of a group need instance-separated folder keys.
				layers.append(instance+"__"+id if instance!="" else id)
				var key="/"+"/".join(layers)
				group_labels[key]=attrs.get("inkscape:label",id)
				hidden_groups[key]=hidden
				group_opacity[key]=opacity
				style["_hidden"]=false
			for child in node.children:
				var count=shapes.size()
				_visit(child, style, matrix, layers, instance, depth + 1)
				if error=="":continue
				if not partial or visits>MAX_EXPANSION or expanded_bytes>MAX_BYTES or shapes.size()>=MAX_SHAPES:return
				while shapes.size()>count:
					var dropped=shapes.pop_back()
					seen.erase(dropped.svg_id)
				warn(L10n.pair("Пропуск ","Skipped ")+child.tag+" "+str(child.attrs.get("id",""))+" · "+error)
				error=""
			if page!=Vector2.ZERO and attrs.get("overflow","hidden")!="visible" and _outside_page(first_shape,page_matrix,page):
				if depth==0:
					warn(L10n.pair("Рисунок выходит за страницу SVG. Сохранены все части. Используйте «Вписать выделенное».","Artwork extends beyond the SVG page. All parts retained. Use Fit Selection."))
				else:
					_loss(L10n.pair("Вложенный viewport %s · содержимое за рамкой сохранено без обрезки.","Nested viewport %s · overflow kept unclipped.") % id)
		"use":
			var ref: String = attrs.get("href", attrs.get("xlink:href",""))
			if not ref.begins_with("#") or not ids.has(ref.substr(1)) or used_refs.has(ref):
				error = L10n.t("Внешний или повторный use ") + ref
				return
			if id=="":warn(L10n.t("use без собственного id: совпадение при повторном импорте не гарантируется. Добавьте id."))
			var offset := Vector2(_length(attrs.get("x","0"),"x"),_length(attrs.get("y","0"),"y"))
			if error!="":return
			var definition=ids[ref.substr(1)]
			# Animate export uses visual ordinal IDs (LayerN_M_FILL/STROKES)
			# behind anonymous <use>. They can refer to a different layer
			# after author reordering, so never use them as semantic identity.
			if id=="" and RegEx.create_from_string("^#Layer[0-9]+_[0-9]+(?:_[0-9]+)*_(?:FILL|STROKES)$").search(ref):
				definition=definition.duplicate(true)
				definition["unstable_animate_id"]=true
				warn("Adobe Animate: "+ref+L10n.t(" — порядковый ID экспорта. Для безопасного повторного импорта задайте явный ID в копии SVG."))
			if definition.tag in ["svg","symbol"]:
				definition=definition.duplicate()
				definition.instance_viewport={}
				for key in ["width","height"]:
					if attrs.has(key):definition.instance_viewport[key]=attrs[key]
			if id=="":
				if instance!="" or anonymous_uses.has(ref) or seen.has(ref.trim_prefix("#")) or (definition.tag in ["g","symbol","svg"] and not ref.ends_with("_FILL")):
					id=_anonymous_id()
				anonymous_uses[ref]=true
			var child_instance=id if instance=="" else instance+"__"+id
			if opacity!=1.0:
				if child_instance=="":child_instance=_anonymous_id()
				layers=layers.duplicate()
				layers.append(child_instance)
				var key="/"+"/".join(layers)
				group_labels[key]=attrs.get("inkscape:label",child_instance)
				group_opacity[key]=opacity
				hidden_groups[key]=hidden
				style["_hidden"]=false
			used_refs[ref]=true
			_visit(definition, style, matrix.translated_local(offset), layers, child_instance, depth + 1)
			used_refs.erase(ref)
		_:
			if node.tag not in DRAWABLES:
				error = L10n.t("Не поддерживается <") + node.tag + L10n.t(">. Преобразуйте в обычный SVG path.")
				return
			if attrs.get("points","").length()>MAX_PATH_BYTES or attrs.get("d","").length()>MAX_PATH_BYTES:
				error=L10n.pair("Слишком большой контур SVG","SVG path exceeds size limit")+" · "+id
				return
			var data=_path(attrs,node.tag)
			if error!="":return
			expanded_bytes+=data.length()
			if data.length()>MAX_PATH_BYTES or expanded_bytes>MAX_BYTES or not matrix.is_finite() or not is_finite(matrix.determinant()):
				error=L10n.pair("SVG · предел размера или трансформации","SVG size or transform limit")+" · "+id
				return
			var fill_paint=_gradient(style.get("fill","black"),style.get("color","black"),viewport)
			var stroke_paint=_gradient(style.get("stroke","none"),style.get("color","black"),viewport)
			if error!="":return
			var fill=Color.WHITE if fill_paint else _paint(style.get("fill","black"),style.get("color","black"))
			var stroke=Color.WHITE if stroke_paint else _paint(style.get("stroke","none"),style.get("color","black"))
			fill.a*=_fraction(style.get("fill-opacity","1"),"fill-opacity",id)
			stroke.a*=_fraction(style.get("stroke-opacity","1"),"stroke-opacity",id)
			var width=_length(style.get("stroke-width","1"),"stroke-width")
			if error!="":
				if id!="":error=id+" · "+error
				return
			if width<0.0:
				error=L10n.t("Толщина линии меньше нуля: ")+id
				return
			if node.tag=="line":
				fill=Color.TRANSPARENT
				fill_paint=null
			if opacity>0.0 and opacity<1.0 and fill.a>0 and stroke.a>0 and width>0:
				if _loss(L10n.pair("Заливка и штрих %s · прозрачность применяется по отдельности, пересечения могут отличаться.","Fill and stroke %s · opacity applied separately, overlaps may differ.") % id):return
			var own_ink=node.tag=="path" and attrs.get("data-atelier-ink","")=="1"
			if stroke.a>0 and width>0 and not own_ink:
				for k in ["stroke-linecap","stroke-linejoin","stroke-miterlimit"]:
					if style.has(k):
						warn("SVG "+k+L10n.t(STROKE_NOTICE))
			if style.get("fill-rule","nonzero") not in ["nonzero","evenodd"]:
				error=L10n.t("Неизвестный fill-rule: ")+id
				return
			# Preserve deterministic split IDs for existing independent paths.
			# Intersections, holes and bounding-box paint require a shared fill.
			var moves=RegEx.create_from_string("[Mm]").search_all(data)
			if moves.size()>MAX_SPLIT_POINTS:
				error=L10n.pair("Слишком много частей SVG","Too many SVG subpaths")+" · "+id
				return
			if not own_ink and moves.size()>1 and moves.size()*2<=MAX_SPLIT_POINTS and node.tag=="path" and id!="" and not fill_paint and not stroke_paint and data.strip_edges().begins_with("M") and not RegEx.create_from_string("[maA]").search(data):
				var first=shapes.size()
				for i in moves.size():
					var piece={"tag":"path","attrs":attrs.duplicate(),"children":[],"split_id":true}
					if node.get("unstable_animate_id",false):piece["unstable_animate_id"]=true
					piece.attrs.erase("transform")
					piece.attrs.erase("style")
					piece.attrs.id=id+"__"+str(i+1)
					piece.attrs.d=data.substr(moves[i].get_start(),(moves[i+1].get_start() if i+1<moves.size() else data.length())-moves[i].get_start())
					_visit(piece,style,matrix,layers,instance,depth+1)
					if error!="":return
				if _independent(first,style):
					var notice=id+L10n.pair(" · производные ID по порядку. Для изменения геометрии задайте отдельные id.", " · IDs derived by order. Use separate IDs for geometry edits.")
					split_notices[notice]=true
					warn(notice)
					return
				while shapes.size()>first:
					var dropped=shapes.pop_back()
					seen.erase(dropped.svg_id)
					shape_labels.erase(dropped.svg_id)
					shape_opacity.erase(dropped.svg_id)
					hidden_shapes.erase(dropped.svg_id)
			var shape := Shape.new()
			if node.get("unstable_animate_id",false):shape.set_meta("generated_svg_id",true)
			if id=="":
				shape.set_meta("generated_svg_id",true)
				var index=shapes.size()+1
				id="Path_"+str(index)
				while ids.has(id) or seen.has(id):
					index+=1
					id="Path_"+str(index)
				warn(L10n.t("Есть контуры без id. Для повторного импорта задайте явные уникальные id в источнике."))
			shape.svg_id = id
			if instance != "":
				shape.svg_id = instance + "/" + id
			if shape.svg_id == "" or seen.has(shape.svg_id) or (node.get("split_id",false) and ids.has(id)):
				error = L10n.t("Нужен уникальный ID контура или use: ") + shape.svg_id
				return
			if node.get("split_id",false):shape.set_meta("generated_split_id",true)
			shape.layers = layers
			shape.matrix = matrix
			shape.fill=fill
			shape.stroke=stroke
			shape.width=width
			shape.fill_gradient=fill_paint
			shape.stroke_gradient=stroke_paint
			shape.set_meta("svg_fill_rule",true)
			shape.even_odd=style.get("fill-rule","nonzero")=="evenodd"
			var reason := PathData.parse(shape, data)
			if reason=="" and own_ink:reason=preload("svg_ink.gd").apply(shape,attrs,style)
			elif reason=="" and stroke.a>0 and width>0:
				reason=preload("svg_ink.gd").apply_stroke_style(shape,style)
			if reason != "":
				error = shape.svg_id + " — " + reason
				return
			# Reject a compound fill before touching the scene if the renderer
			# cannot realize it within the tessellation limits.
			if shape.fill.a>0 and not shape.compound_curves.is_empty():
				var paths=[shape.curve.tessellate(6,2.0)]
				for curve in shape.compound_curves:paths.append(curve.tessellate(6,2.0))
				if SvgFill.tessellate(paths,shape.even_odd).is_empty():
					error=L10n.pair("Пустая или слишком сложная составная заливка · ","Empty or overly complex compound fill · ")+shape.svg_id
					return
			seen[shape.svg_id]=true
			shape_opacity[shape.svg_id]=opacity
			shape_labels[shape.svg_id]=attrs.get("inkscape:label",shape.svg_id)
			hidden_shapes[shape.svg_id]=bool(style.get("_hidden",false))
			shapes.append(shape)
			if fill.a==0 and stroke.a>0 and width>0:
				record_anchor(shape,node.tag)

# Only unfilled marks in explicitly named guide groups are candidates.
# Preserve adjacent artwork even when the guide group also contains fills.
func record_anchor(shape:Shape,tag:String):
	var key:=""
	for layer in shape.layers:
		var before:=key
		key+="/"+layer
		var label:=str(group_labels.get(key,"")).strip_edges().to_lower().replace("_"," ")
		if label in ["registration point","точка регистрации","точка привязки","pivot","точка опоры"] or (tag=="circle" and label in ["guide","guides","направляющая","направляющие"]):
			var bounds=null
			for point in shape.curve.tessellate(6,2.0):
				bounds=Rect2(point,Vector2.ZERO) if bounds==null else bounds.expand(point)
			if bounds!=null and bounds.has_area():
				anchors[shape.svg_id]={"parent":before,"point":shape.matrix*bounds.get_center()}
			return

# Keep the entire drawing in editable mode. A nested viewport can clip a
# symbol, so require a loss choice only when its bounds actually overflow.
func _outside_page(first:int,frame:Transform2D,size:Vector2)->bool:
	if not frame.is_finite() or frame.determinant()==0:return true
	var local=frame.affine_inverse()
	for i in range(first,shapes.size()):
		var s=shapes[i]
		var xf=local*s.matrix
		var pad=Vector2.ZERO
		if s.stroke.a>0 and s.width>0:
			pad=Vector2(Vector2(xf.x.x,xf.y.x).length(),Vector2(xf.x.y,xf.y.y).length())*s.width*0.5
		var page=Rect2(pad,size-2.0*pad).grow(0.001)
		for curve in [s.curve]+s.compound_curves:
			for j in curve.point_count:
				var p=curve.get_point_position(j)
				if not page.has_point(xf*p) or not page.has_point(xf*(p+curve.get_point_in(j))) or not page.has_point(xf*(p+curve.get_point_out(j))):return true
	return false

func _anonymous_id()->String:
	anonymous+=1
	var id="Group_"+str(anonymous)
	while ids.has(id):
		anonymous+=1
		id="Group_"+str(anonymous)
	return id

func _gradient(paint:String,current:String,viewport:Vector2):
	if not paint.strip_edges().begins_with("url("):return null
	var key=[paint,current,viewport]
	if not paint_cache.has(key):
		if paint_cache.size()>=256:
			error=L10n.pair("Больше 256 градиентов.","More than 256 active gradients.")
			return null
		var field=SvgGradient.read(self,paint,viewport,current)
		if not field:return null
		paint_cache[key]=field
	return paint_cache[key]

# A Bezier segment lies inside its control hull. Accept only simple paths
# whose controls follow the convex boundary in order, or a single line.
# This deliberately rejects uncertain cases instead of sampling a curve.
func _boundary(s) -> PackedVector2Array:
	var c=s.curve
	var p=PackedVector2Array()
	if c.point_count>MAX_SPLIT_POINTS:return p
	for i in c.point_count:
		var a=c.get_point_position(i)
		if c.get_point_in(i)!=Vector2.ZERO:p.append(a+c.get_point_in(i))
		p.append(a)
		if c.get_point_out(i)!=Vector2.ZERO:p.append(a+c.get_point_out(i))
	if s.closed and p[-1]==p[0]:p.resize(p.size()-1)
	if p.size()==2 and not s.closed and p[0]!=p[1]:return p
	if p.size()<3 or p.size()>MAX_SPLIT_POINTS:return PackedVector2Array()
	for v in p:
		if not v.is_finite():return PackedVector2Array()
	var hull=Geometry2D.convex_hull(p)
	if hull.size()!=p.size()+1:return PackedVector2Array()
	var start=hull.find(p[0])
	if start<0:return PackedVector2Array()
	var step=1 if hull[(start+1)%p.size()]==p[1] else -1
	for i in p.size():
		if hull[posmod(start+step*i,p.size())]!=p[i]:return PackedVector2Array()
	return p

# A strict separating axis excludes holes, contact and overlap, including
# the stroke on both sides. Projection is in the common local SVG space.
func _separated(a,b,padding):
	for p in [a,b]:
		for i in p.size():
			var side=(p[i]-p[i-1]).normalized()
			for axis in [side,side.orthogonal()]:
				var lo=INF
				var hi=-INF
				for v in a:
					var x=axis.dot(v)
					lo=minf(lo,x)
					hi=maxf(hi,x)
				var left=true
				var right=true
				for v in b:
					var x=axis.dot(v)
					left=left and x<lo-padding and not is_equal_approx(x,lo-padding)
					right=right and x>hi+padding and not is_equal_approx(x,hi+padding)
				if left or right:return true
	return false

func _independent(first,style):
	var ink=shapes[first]
	var padding=0.0
	if ink.stroke.a>0 and ink.width>0:
		var cap=style.get("stroke-linecap","butt")
		var join=style.get("stroke-linejoin","miter")
		var limit=str(style.get("stroke-miterlimit","4"))
		if cap not in ["butt","square","round"] or join not in ["miter","round","bevel"]:return false
		if not limit.is_valid_float() or float(limit)<1 or not is_finite(float(limit)):return false
		var scale=sqrt(2.0) if cap=="square" else 1.0
		if join=="miter" and shapes.slice(first).any(func(s):return s.closed or s.curve.point_count>2):
			scale=maxf(scale,float(limit))
		padding=ink.width*scale
	var margin=0.00001
	var prior=[]
	var count=0
	for i in range(first,shapes.size()):
		var s=shapes[i]
		if not s.closed and s.fill.a>0:return false
		var boundary=_boundary(s)
		count+=boundary.size()
		if boundary.is_empty() or count>MAX_SPLIT_POINTS:return false
		# Leave room for rounding in projected coordinates near contact.
		for v in boundary:margin=maxf(margin,0.000001*v.length())
		for other in prior:
			if not _separated(boundary,other,padding+margin):return false
		prior.append(boundary)
	return true

func _fraction(value:String,field:String,id:String)->float:
	var text=value.strip_edges()
	var percent=text.ends_with("%")
	if percent:text=text.trim_suffix("%")
	if not text.is_valid_float() or not is_finite(float(text)):
		error=L10n.t("Некорректное ")+field+" ("+id+"): "+value
		return 1.0
	return clampf(float(text)/(100.0 if percent else 1.0),0.0,1.0)

func _paint(value: String, current:String="black") -> Color:
	value=value.strip_edges()
	if value=="none":return Color.TRANSPARENT
	if value.to_lower()=="currentcolor":value=current
	if value.begins_with("url("):
		error=L10n.t("Градиент, узор или внешний paint server ")+value+L10n.pair(" не поддерживается. Используйте сплошной цвет или откройте SVG как подложку в Edit → Файл → Подложка PNG/JPEG/SVG…", " is unsupported. Use a solid color or open the SVG in Edit → File → Reference PNG/JPEG/SVG…")
		return Color.TRANSPARENT
	if value.begins_with("rgb(") or value.begins_with("rgba("):
		if not value.ends_with(")"):
			error=L10n.t("Некорректный цвет ")+value
			return Color.TRANSPARENT
		var raw=value.get_slice("(",1).trim_suffix(")").replace(","," ").replace("/"," ").replace("\t"," ").replace("\n"," ")
		var parts=raw.split(" ",false)
		if parts.size() not in [3,4]:
			error=L10n.t("Некорректный цвет ")+value
			return Color.TRANSPARENT
		var rgb=[]
		for i in 3:
			var p=parts[i]
			var percent=p.ends_with("%")
			p=p.trim_suffix("%")
			if not p.is_valid_float() or not is_finite(float(p)):
				error=L10n.t("Некорректный цвет ")+value
				return Color.TRANSPARENT
			rgb.append(clampf(float(p)/(100 if percent else 255),0,1))
		return Color(rgb[0],rgb[1],rgb[2],_fraction(parts[3],"alpha",value) if parts.size()==4 else 1.0)
	var color := Color.from_string(value, Color(0,0,0,-1))
	if color.a < 0:
		error = L10n.t("Неизвестная краска ") + value
	return color

# Absolute CSS lengths use 96 px/in. Percentages are resolved by the caller
# against either the current viewport or the gradient coordinate system.
func _length(value:String,field:String)->float:
	var text=value.strip_edges()
	var unit=""
	var ratio=1.0
	for key in {"px":1.0,"mm":96.0/25.4,"cm":96.0/2.54,"in":96.0,"pt":96.0/72.0,"pc":16.0,"Q":96.0/101.6}:
		if text.ends_with(key):
			unit=key
			ratio={"px":1.0,"mm":96.0/25.4,"cm":96.0/2.54,"in":96.0,"pt":96.0/72.0,"pc":16.0,"Q":96.0/101.6}[key]
			break
	if unit!="":text=text.trim_suffix(unit)
	if not text.is_valid_float() or not is_finite(float(text)):
		error=L10n.t("Не поддерживается размер ")+field+"="+value+L10n.t(" (используйте px/абсолютные единицы).")
		return 0.0
	return float(text)*ratio

func _numbers(value:String)->PackedFloat64Array:
	var numbers:=PackedFloat64Array()
	for arg in PathData.tokens(value):
		if not arg.is_valid_float() or not is_finite(float(arg)):
			error=L10n.t("Ошибка чисел: ")+value
			return PackedFloat64Array()
		numbers.append(float(arg))
	return numbers

func _viewbox(attrs:Dictionary)->Transform2D:
	if not attrs.has("viewBox"):return Transform2D.IDENTITY
	var v=_numbers(attrs.viewBox)
	if v.size()!=4 or v[2]<=0.0 or v[3]<=0.0:
		error=L10n.t("Некорректный viewBox.")
		return Transform2D.IDENTITY
	var w=_length(attrs.get("width",str(v[2])),"width")
	var h=_length(attrs.get("height",str(v[3])),"height")
	if w<=0.0 or h<=0.0:
		error=L10n.t("Некорректный viewport SVG.")
		return Transform2D.IDENTITY
	var align=str(attrs.get("preserveAspectRatio","xMidYMid meet")).strip_edges().replace("\t"," ").split(" ",false)
	if align.is_empty():align=PackedStringArray(["xMidYMid","meet"])
	var sx=w/v[2]
	var sy=h/v[3]
	var offset=Vector2.ZERO
	if align[0]=="none" and (align.size()>2 or (align.size()==2 and align[1] not in ["meet","slice"])):
		error="preserveAspectRatio · "+str(attrs.preserveAspectRatio)
		return Transform2D.IDENTITY
	if align[0]!="none":
		if align[0] not in ["xMinYMin","xMidYMin","xMaxYMin","xMinYMid","xMidYMid","xMaxYMid","xMinYMax","xMidYMax","xMaxYMax"] or align.size()>2 or (align.size()==2 and align[1] not in ["meet","slice"]):
			error="preserveAspectRatio · "+str(attrs.preserveAspectRatio)
			return Transform2D.IDENTITY
		sx=maxf(sx,sy) if align.size()==2 and align[1]=="slice" else minf(sx,sy)
		sy=sx
		offset.x=(w-v[2]*sx)*(0.5 if align[0].begins_with("xMid") else (1.0 if align[0].begins_with("xMax") else 0.0))
		offset.y=(h-v[3]*sy)*(0.5 if align[0].ends_with("YMid") else (1.0 if align[0].ends_with("YMax") else 0.0))
	return Transform2D(Vector2(sx,0),Vector2(0,sy),offset-Vector2(v[0]*sx,v[1]*sy))

func _transform(value: String) -> Transform2D:
	var regex=RegEx.create_from_string("([A-Za-z]+)\\s*\\(([^()]*)\\)")
	var result=Transform2D.IDENTITY
	var end=0
	for m in regex.search_all(value):
		if not value.substr(end,m.get_start()-end).replace(",","").strip_edges().is_empty():
			error=L10n.t("Ошибка transform ")+value
			return Transform2D.IDENTITY
		var kind=m.get_string(1)
		var n=_numbers(m.get_string(2))
		if error!="":return Transform2D.IDENTITY
		var next=Transform2D.IDENTITY
		if kind=="matrix" and n.size()==6:
			next=Transform2D(Vector2(n[0],n[1]),Vector2(n[2],n[3]),Vector2(n[4],n[5]))
		elif kind=="translate" and n.size() in [1,2]:
			next=Transform2D(0,Vector2(n[0],n[1] if n.size()==2 else 0.0))
		elif kind=="scale" and n.size() in [1,2]:
			next=Transform2D(Vector2(n[0],0),Vector2(0,n[1] if n.size()==2 else n[0]),Vector2.ZERO)
		elif kind=="rotate" and n.size() in [1,3]:
			next=Transform2D(deg_to_rad(n[0]),Vector2.ZERO)
			if n.size()==3:
				var center=Vector2(n[1],n[2])
				next.origin=center-next*center
		elif kind=="skewX" and n.size()==1:
			next.y=Vector2(tan(deg_to_rad(n[0])),1)
		elif kind=="skewY" and n.size()==1:
			next.x=Vector2(1,tan(deg_to_rad(n[0])))
		else:
			error=L10n.t("Не поддерживается transform ")+value
			return Transform2D.IDENTITY
		if not next.is_finite() or absf(next.determinant())<0.00000001:
			error=L10n.t("Вырожденная матрица transform ")+value
			return Transform2D.IDENTITY
		result=result*next
		end=m.get_end()
	if end==0 or not value.substr(end).strip_edges().is_empty() or not result.is_finite() or absf(result.determinant())<0.00000001:
		error=L10n.t("Ошибка transform ")+value
		return Transform2D.IDENTITY
	return result

func _path(attrs:Dictionary,tag:String)->String:
	if tag=="path":return attrs.get("d","")
	if tag in ["polyline","polygon"]:
		var p=_numbers(attrs.get("points",""))
		if p.size()<4 or p.size()%2!=0:
			error=L10n.t("Некорректные точки ")+tag
			return ""
		var data="M %s %s" % [p[0],p[1]]
		for i in range(2,p.size(),2):data+=" L %s %s" % [p[i],p[i+1]]
		return data+(" Z" if tag=="polygon" else "")
	if tag=="line":
		return "M %s %s L %s %s" % [_length(attrs.get("x1","0"),"x1"),_length(attrs.get("y1","0"),"y1"),_length(attrs.get("x2","0"),"x2"),_length(attrs.get("y2","0"),"y2")]
	if tag in ["circle","ellipse"]:
		var x=_length(attrs.get("cx","0"),"cx")
		var y=_length(attrs.get("cy","0"),"cy")
		var rx=_length(attrs.get("r" if tag=="circle" else "rx","0"),"rx")
		var ry=rx if tag=="circle" else _length(attrs.get("ry","0"),"ry")
		if rx<=0.0 or ry<=0.0:
			error=L10n.t("Нулевой радиус ")+tag
			return ""
		return "M %s %s A %s %s 0 0 1 %s %s A %s %s 0 0 1 %s %s A %s %s 0 0 1 %s %s A %s %s 0 0 1 %s %s Z" % [x+rx,y,rx,ry,x,y+ry,rx,ry,x-rx,y,rx,ry,x,y-ry,rx,ry,x+rx,y]
	var x=_length(attrs.get("x","0"),"x")
	var y=_length(attrs.get("y","0"),"y")
	var w=_length(attrs.get("width","0"),"width")
	var h=_length(attrs.get("height","0"),"height")
	if w<=0.0 or h<=0.0:
		error=L10n.t("Нулевой размер rect")
		return ""
	var rx=_length(attrs.get("rx",attrs.get("ry","0")),"rx")
	var ry=_length(attrs.get("ry",attrs.get("rx","0")),"ry")
	if rx<0 or ry<0:
		error=L10n.t("Отрицательный радиус rect")
		return ""
	rx=minf(rx,w/2)
	ry=minf(ry,h/2)
	if rx==0.0 or ry==0.0:return "M %s %s L %s %s L %s %s L %s %s Z" % [x,y,x+w,y,x+w,y+h,x,y+h]
	return "M %s %s L %s %s A %s %s 0 0 1 %s %s L %s %s A %s %s 0 0 1 %s %s L %s %s A %s %s 0 0 1 %s %s L %s %s A %s %s 0 0 1 %s %s Z" % [x+rx,y,x+w-rx,y,rx,ry,x+w,y+ry,x+w,y+h-ry,rx,ry,x+w-rx,y+h,x+rx,y+h,rx,ry,x,y+h-ry,x,y+ry,rx,ry,x+rx,y]
