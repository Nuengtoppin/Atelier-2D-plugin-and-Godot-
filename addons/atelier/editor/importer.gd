@tool
extends RefCounted
const L10n = preload("localization.gd")

const Shape = preload("../runtime/shape.gd")
const PathData = preload("path.gd")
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

func read(source: String, previous: Dictionary = {}) -> Dictionary:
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
	var text=file.get_as_text() if file else ""
	if not file or xml.open_buffer(text.strip_edges().to_utf8_buffer()) != OK:
		error = L10n.t("Не удалось открыть ") + source
		return {}
	var root := {"children":[]}
	var stack := [root]
	var status := xml.read()
	while status == OK:
		if xml.get_node_type() == XMLParser.NODE_ELEMENT:
			var node := {"tag":xml.get_node_name(), "attrs":{}, "children":[]}
			for i in xml.get_attribute_count():
				node.attrs[xml.get_attribute_name(i)] = xml.get_attribute_value(i)
			var id: String = node.attrs.get("id", "")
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
	_visit(root.children[0], {}, Transform2D.IDENTITY, PackedStringArray(), "", 0)
	if error != "":
		error+=L10n.pair(" Для просмотра попробуйте Импорт → Подложка.", " For preview try Import → Reference.")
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
	return {"source":source, "shapes":shapes, "bindings":bindings, "missing":missing,
		"group_labels":group_labels,"shape_labels":shape_labels,
		"hidden_groups":hidden_groups,"hidden_shapes":hidden_shapes,"warnings":warnings}

func _visit(node: Dictionary, inherited: Dictionary, matrix: Transform2D, layers: PackedStringArray, instance: String, depth: int) -> void:
	if error != "" or node.tag in ["defs","metadata","title","desc","sodipodi:namedview"]:
		return
	if depth > 64:
		error = L10n.t("Слишком глубокая вложенность или цикл use")
		return
	var attrs: Dictionary = node.attrs.duplicate()
	var id: String = attrs.get("id", "")
	for item in attrs.get("style","").split(";", false):
		var pair = item.split(":", true, 1)
		if pair.size() != 2 or pair[1].contains("!important"):
			error=L10n.t("Некорректный inline style (")+id+L10n.t("). Примените обычные атрибуты.")
			return
		attrs[pair[0].strip_edges().to_lower()] = pair[1].strip_edges()
	for key in ["mask","clip-path","filter","stroke-dasharray","marker-start","marker-mid","marker-end","marker","vector-effect"]:
		if attrs.has(key) and attrs[key] not in ["none",""]:
			error = L10n.t("Не поддерживается %s (%s). Сначала преобразуйте эффект в обычный контур.") % [key, id]
			return
	if attrs.get("class","")!="":
		error=L10n.t("CSS class (%s) не поддерживается. Запишите вычисленный стиль в SVG.") % id
		return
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
	if attrs.get("display","inline")=="none":style["_hidden"]=true
	var opacity=_fraction(attrs.get("opacity","1"),"opacity",id)
	if error!="":return
	if node.tag in ["svg","g","use"] and opacity!=1.0:
		error=L10n.t("Групповая opacity (%s) требует композиции. Используйте непрозрачную группу и fill-opacity/stroke-opacity на рисунках.") % id
		return
	if attrs.has("transform"):
		matrix = matrix * _transform(attrs.transform)
		if error != "":
			if id!="":error=id+" · "+error
			return
	if node.tag=="svg":
		if depth!=0:
			error=L10n.t("Вложенный svg не поддерживается.")
			return
		matrix=matrix*_viewbox(attrs)
		if error!="":return
	match node.tag:
		"svg","g":
			# Animate sometimes wraps a single unnamed fill in an explicitly
			# named FILL group. Keep that exact existing ID contract.
			if node.tag=="g" and id.ends_with("_FILL") and node.children.size()==1 and node.children[0].tag=="path" and node.children[0].attrs.get("id","")=="":
				var named=node.children[0].duplicate(true)
				named.attrs.id=id
				if node.get("unstable_animate_id",false):named["unstable_animate_id"]=true
				if attrs.has("inkscape:label"):named.attrs["inkscape:label"]=attrs["inkscape:label"]
				_visit(named,style,matrix,layers,instance,depth+1)
				return
			if node.tag == "g" and id != "":
				if "/" in id:
					error=L10n.t("ID группы содержит '/': ")+id
					return
				layers = layers.duplicate()
				# Explicit uses of a group need instance-separated folder keys.
				layers.append(instance+"__"+id if instance!="" else id)
				var key="/"+"/".join(layers)
				group_labels[key]=attrs.get("inkscape:label",id)
				hidden_groups[key]=bool(style.get("_hidden",false))
			elif node.tag=="g" and attrs.has("inkscape:label"):
				warn(L10n.t("Группа «")+str(attrs["inkscape:label"])+L10n.t("» без id: вложенность не гарантируется. Сохраните явный id."))
			for child in node.children:
				_visit(child, style, matrix, layers, instance, depth + 1)
		"use":
			var ref: String = attrs.get("href", attrs.get("xlink:href",""))
			if not ref.begins_with("#") or not ids.has(ref.substr(1)) or instance != "":
				error = L10n.t("Внешний или повторный use ") + ref
				return
			if id=="":warn(L10n.t("use без собственного id: совпадение при повторном импорте не гарантируется. Добавьте id."))
			if attrs.has("width") or attrs.has("height"):
				error=L10n.t("use с viewport (%s) не поддерживается.") % id
				return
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
			_visit(definition, style, matrix.translated_local(offset), layers, id, depth + 1)
		_:
			if node.tag not in DRAWABLES:
				error = L10n.t("Не поддерживается <") + node.tag + L10n.t(">. Преобразуйте в обычный SVG path.")
				return
			var data=_path(attrs,node.tag)
			if error!="":return
			var fill=_paint(style.get("fill","black"),style.get("color","black"))
			var stroke=_paint(style.get("stroke","none"),style.get("color","black"))
			fill.a*=_fraction(style.get("fill-opacity","1"),"fill-opacity",id)
			stroke.a*=_fraction(style.get("stroke-opacity","1"),"stroke-opacity",id)
			var width=_length(style.get("stroke-width","1"),"stroke-width")
			if error!="":
				if id!="":error=id+" · "+error
				return
			if width<0.0:
				error=L10n.t("Толщина линии меньше нуля: ")+id
				return
			if node.tag=="line":fill=Color.TRANSPARENT
			if opacity>0.0 and opacity<1.0 and fill.a>0 and stroke.a>0 and width>0:
				error=L10n.t("Общая opacity заливки со штрихом (%s) требует композиции. Используйте fill-opacity/stroke-opacity отдельно.") % id
				return
			fill.a*=opacity
			stroke.a*=opacity
			if stroke.a>0 and width>0:
				for k in ["stroke-linecap","stroke-linejoin","stroke-miterlimit"]:
					if style.has(k):
						warn("SVG "+k+L10n.t(STROKE_NOTICE))
			if style.get("fill-rule","nonzero") not in ["nonzero","evenodd"]:
				error=L10n.t("Неизвестный fill-rule: ")+id
				return
			# Only absolute moves reset the current point independently.
			var moves=RegEx.create_from_string("[Mm]").search_all(data)
			if moves.size()>1 and node.tag=="path":
				if id=="" or not data.strip_edges().begins_with("M") or RegEx.create_from_string("[maA]").search(data):
					error=(id if id!="" else "<path>")+L10n.pair(" · нужны явный ID и независимые пути с M без дуг.", " · use an explicit ID and independent M paths without arcs.")
					return
				if moves.size()*2>MAX_SPLIT_POINTS or not matrix.is_finite() or not is_finite(matrix.determinant()) or is_zero_approx(matrix.determinant()):
					error=id+L10n.pair(" · слишком много частей или вырожденное преобразование.", " · too many parts or singular transform.")
					return
				var first=shapes.size()
				for i in moves.size():
					var piece={"tag":"path","attrs":attrs.duplicate(),"children":[],"split_id":true}
					if node.get("unstable_animate_id",false):piece["unstable_animate_id"]=true
					piece.attrs.erase("transform")
					piece.attrs.erase("style")
					piece.attrs.id=id+"__"+str(i+1)
					piece.attrs.d=data.substr(moves[i].get_start(),(moves[i+1].get_start() if i+1<moves.size() else data.length())-moves[i].get_start())
					# Each piece inherits the already merged style; no double transforms.
					_visit(piece,style,matrix,layers,instance,depth+1)
					if error!="":return
				if not _independent(first,style):
					error=id+L10n.pair(" · возможны отверстие, наложение или сложный контур. Разделите независимые пути в копии SVG.", " · possible hole, overlap or complex contour. Separate independent paths in a copy of the SVG.")
					return
				var notice=id+L10n.pair(" · производные ID по порядку. Для изменения геометрии задайте отдельные id.", " · IDs derived by order. Use separate IDs for geometry edits.")
				split_notices[notice]=true
				warn(notice)
				return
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
			seen[shape.svg_id] = true
			if node.get("split_id",false):shape.set_meta("generated_split_id",true)
			shape.layers = layers
			shape.matrix = matrix
			shape.fill=fill
			shape.stroke=stroke
			shape.width=width
			var reason := PathData.parse(shape, data)
			if reason != "":
				error = shape.svg_id + " — " + reason
				return
			shape_labels[shape.svg_id]=attrs.get("inkscape:label",shape.svg_id)
			hidden_shapes[shape.svg_id]=bool(style.get("_hidden",false))
			shapes.append(shape)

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
		error=L10n.t("Градиент, узор или внешний paint server ")+value+L10n.pair(" не поддерживается. Используйте сплошной цвет или откройте SVG как подложку в Edit → Импорт → Подложка PNG/JPEG/SVG…", " is unsupported. Use a solid color or open the SVG in Edit → Import → Reference PNG/JPEG/SVG…")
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

# Absolute lengths (CSS px, 96 px/in); percent/em need a separate viewport or
# text layout context, and are explicitly unsupported here.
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
	if align[0]!="none":
		if align[0] not in ["xMinYMin","xMidYMin","xMaxYMin","xMinYMid","xMidYMid","xMaxYMid","xMinYMax","xMidYMax","xMaxYMax"] or align.size()>2 or (align.size()==2 and align[1]!="meet"):
			error=L10n.t("preserveAspectRatio с обрезкой/slice не поддерживается.")
			return Transform2D.IDENTITY
		sx=minf(sx,sy)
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
