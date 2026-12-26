@tool
extends RefCounted
const L10n = preload("../localization.gd")

const S=preload("source.gd")
const Geo=preload("geometry.gd")
const Art=preload("../../runtime/art.gd")
const Layer=preload("../../runtime/layer.gd")
const Controller=preload("../../runtime/motion/controller.gd")
var src=S.new()
var geo=Geo.new(src)
var library={}
var packed={}
var busy={}
var scenes=[]
var folder=""
var fps=24.0
var serial=0
var cost=0
var sizes={}
var dimensions=Vector2.ZERO
var in_memory:=false
var referenced:={}
var markers:=0

static func has_art(scene:PackedScene)->bool:
	var state:=scene.get_state()
	for i in state.get_node_count():
		for p in state.get_node_property_count(i):
			if state.get_node_property_name(i,p)==&"document":return true
	return false

static func is_anchor(id:String,scene:PackedScene)->bool:
	var role:=id.get_file().to_lower().replace(" ","").replace("_","")
	return role in ["targetpoint","registrationpoint","pivot","anchor"] and scene.get_state().get_node_count()<=3 and not has_art(scene)

func artwork_choices()->Dictionary:
	# A template can have only instructions on its stage. Offer the actual
	# drawing symbols, prioritising top-level compositions with many layers.
	var scores:={}
	for id in packed:
		if not has_art(packed[id]):continue
		var tl=S.child(S.child(library[id],"timeline"),"DOMTimeline")
		scores[id]=S.children(tl,"layers").size()+(0 if referenced.has(id) else 100000)
	var names=scores.keys()
	names.sort_custom(func(a,b):return scores[a]>scores[b] if scores[a]!=scores[b] else a.naturalnocasecmp_to(b)<0)
	var result:={}
	for id in names:result[id]=packed[id]
	return result

static func measure(node:Node2D,parent:Transform2D,area:Array,include_hidden=false):
	# Symbol coordinates are relative to the registration point, not the
	# stage. Include all exposed keyframes but ignore hidden guide layers.
	if not include_hidden and not node.visible and not node.has_meta("animate_slot"):return
	var world:=parent*node.transform
	if node is Art:
		for shape in node.document.shapes:
			var xf:Transform2D=world*shape.matrix
			var box=null
			for point in shape.curve.tessellate(6,2.0):
				var pos:Vector2=xf*point
				box=Rect2(pos,Vector2.ZERO) if box==null else box.expand(pos)
			if box==null:continue
			if shape.stroke.a>0 and shape.width>0:
				var pad:Vector2=Vector2(Vector2(xf.x.x,xf.y.x).length(),Vector2(xf.x.y,xf.y.y).length())*shape.width*0.5
				box=Rect2(box.position-pad,box.size+2*pad)
			area[0]=box if area[0]==null else area[0].merge(box)
	for child in node.get_children():
		if child is Node2D:measure(child,world,area,include_hidden)

static func as_document(scene:PackedScene):
	var figure=scene.instantiate()
	var area=[null]
	measure(figure,Transform2D.IDENTITY,area)
	# A template may consist entirely of reference layers. Size the document
	# from those layers without making them visible in the artwork.
	if area[0]==null:measure(figure,Transform2D.IDENTITY,area,true)
	if area[0]==null or not area[0].is_finite():
		figure.free()
		return null
	var offset:Vector2=area[0].position.floor()
	figure.position=-offset
	figure.set_meta("animate_stage",(area[0].end.ceil()-offset).max(Vector2.ONE))
	if not figure.get_node_or_null("Skeleton2D"):
		var skeleton:=Skeleton2D.new()
		skeleton.name="Skeleton2D"
		figure.add_child(skeleton)
		skeleton.owner=figure
	var result:=PackedScene.new()
	var ok:=result.pack(figure)==OK
	figure.free()
	return result if ok else null

# Add File needs complete, undoable local nodes. Keep conversion in memory
# until the artist has accepted all losses for every file in the batch.
func prepare(path):
	in_memory=true
	self.convert(path,"")
	return scenes if src.errors.is_empty() else []

func add(parent,node,title,root):
	var clean=str(title).validate_node_name().strip_edges()
	node.name=clean if clean!="" else "Element"
	parent.add_child(node,true)
	node.owner=root
	if node is Layer:node.set_meta("artwork",true)
	return node

func convert(path,output):
	var result=convert_source(path,output)
	src.close()
	return result

func convert_source(path,output):
	var doc=src.read(path)
	if doc.get("tag")!="DOMDocument":
		if src.errors.is_empty():src.errors.append(L10n.t("Нет корневого DOMDocument"))
		return ""
	if not in_memory and (not output.begins_with("res://") or ".." in output or DirAccess.dir_exists_absolute(output) or output.get_file()==""):
		src.errors.append(L10n.t("Нужна новая папка внутри проекта"))
		return ""
	fps=float(doc.a.get("frameRate",24))
	if not is_finite(fps) or fps<1 or fps>240:
		src.errors.append(L10n.t("Некорректная частота кадров"))
		return ""
	dimensions=Vector2(float(doc.a.get("width",550)),float(doc.a.get("height",400)))
	var tls=S.children(doc,"timelines")
	if tls.is_empty():
		src.errors.append(L10n.t("Нет сцен"))
		return ""
	for item in S.children(doc,"symbols"):
		var href=item.a.get("href","")
		var sym=src.xml("LIBRARY/"+href)
		if sym.get("tag")!="DOMSymbolItem" or not sym.a.has("name"):
			src.errors.append(L10n.t("Не прочитан символ ")+href)
			return ""
		if library.has(sym.a.name):
			src.errors.append(L10n.t("Повтор имени символа ")+sym.a.name)
			return ""
		library[sym.a.name]=sym
	folder=output
	if not in_memory and DirAccess.make_dir_recursive_absolute(folder+"/Library")!=OK:
		src.errors.append(L10n.t("Не удалось создать каталог"))
		return ""
	for id in library:
		symbol(id)
		if src.errors:return ""
	for tl in tls:
		var file=folder+"/Scene_%02d.tscn"%(scenes.size()+1)
		var scene=build(tl,file,tl.a.get("name","Scene"))
		if src.errors:return ""
		scenes.append(scene if in_memory else file)
	if in_memory:return ""
	return scenes[0]

func symbol(id):
	if packed.has(id):return packed[id]
	if not library.has(id) or busy.has(id) or busy.size()>24:
		src.errors.append(L10n.t("Потерянная или циклическая ссылка: ")+id)
		return null
	busy[id]=true
	var item=library[id]
	var tl=S.child(S.child(item,"timeline"),"DOMTimeline")
	if not tl.has("tag"):src.errors.append(L10n.t("Нет шкалы у ")+id)
	var file=folder+"/Library/%03d_"%(library.keys().find(id)+1)+id.get_file().validate_filename().left(64)+".tscn"
	var result=build(tl,file,id)
	busy.erase(id)
	packed[id]=result
	return result

func build(tl,file,title):
	var root=Node2D.new()
	root.name="Figure"
	root.set_meta("atelier_group",true)
	root.set_meta("animate_name",title)
	root.set_meta("animate_stage",dimensions)
	var motor=add(root,Controller.new(),"AtelierMotion",root)
	var layers=S.children(tl,"layers")
	var rows=[]
	var nodes={}
	var total=1
	for i in layers.size():
		var a=layers[i].a
		var node=Layer.new()
		nodes[i]=node
		var kind=a.get("layerType","normal")
		if not kind in ["folder","normal"]:src.warn(L10n.t("Слой ")+kind+L10n.t(" без специального эффекта"))
		node.visible=a.get("visible","true")!="false" and kind!="guide"
		if a.get("locked","false")=="true":node.set_meta("_edit_lock_",true)
		node.set_meta("animate_index",i)
	for i in layers.size():
		var layer=layers[i]
		var parent=int(layer.a.get("parentLayerIndex",-1))
		if parent>=i or parent< -1:
			src.warn(L10n.t("Неизвестная папка слоя"))
			parent=-1
		var node=add(nodes.get(parent,root),nodes[i],layer.a.get("name","Layer"),root)
		var frames=[]
		var end=0
		for f in S.children(layer,"frames"):
			var at=int(f.a.get("index",0))
			var span=int(f.a.get("duration",1))
			if at<end or span<1 or span>1000000 or at>1000000:
				src.errors.append(L10n.t("Неверные границы кадра ")+str(node.name))
				break
			if f.a.get("tweenType","none")!="none":src.warn(L10n.t("Tween показан удержанием ключа: ")+str(node.name))
			if f.a.has("soundName"):src.warn(L10n.t("Звук пропущен"))
			end=at+span
			total=maxi(total,end)
			serial+=1
			var key={"at":at,"span":span,"slot":serial,"label":f.a.get("name",""),"blank":true}
			for el in S.children(f,"elements"):
				element(el,node,root,key,Transform2D.IDENTITY)
			frames.append(key)
		if frames:rows.append({"label":str(node.name),"keys":frames,"index":i})
	# XFL stores the front layer first; Godot paints it last.
	for parent in [root]+nodes.values():
		for node in parent.get_children():
			if node.has_meta("animate_index"):parent.move_child(node,0)
	var clip={"duration":float(total)/fps,"tracks":{},"fps":fps,"frames":total,"cels":rows}
	motor.clips={"Timeline":clip}
	motor.autoplay="Timeline"
	sizes[title]=root.find_children("*","",true,false).size()+1
	var result=PackedScene.new()
	if in_memory:
		for node in root.find_children("*","",true,false):node.owner=root
	if not src.errors and (result.pack(root)!=OK or (not in_memory and ResourceSaver.save(result,file)!=OK)):src.errors.append(L10n.t("Не удалось сохранить ")+file)
	root.free()
	if src.errors:return null
	if in_memory:return result
	return load(file)

func element(el,parent,root,key,xf):
	var m=xf*S.matrix(el)
	if el.tag=="DOMGroup":
		src.warn(L10n.t("Внутренние группы раскрыты, матрицы сохранены"))
		for item in S.children(el,"members"):element(item,parent,root,key,m)
		return
	var node
	var title
	if el.tag=="DOMShape":
		var shapes=geo.build(el)
		if not shapes:return
		node=Art.new()
		node.document={"shapes":shapes,"item_id":Resource.generate_scene_unique_id(),"source_id":str(key.slot)}
		title="Art_"+str(key.at+1)
	elif el.tag=="DOMSymbolInstance":
		var id=el.a.get("libraryItemName","")
		referenced[id]=true
		var ps=symbol(id)
		if not ps:return
		cost+=sizes.get(id,1)
		if cost>30000:
			src.errors.append(L10n.t("Слишком много экземпляров"))
			return
		title=el.a.get("name",id.get_file())
		if is_anchor(id,ps):
			node=Marker2D.new()
			node.set_meta("animate_name",id)
			node.transform=m
			node.set_meta("animate_slot",key.slot)
			node.visible=key.at==0
			add(parent,node,title,root)
			key.blank=false
			markers+=1
			return
		node=ps.instantiate()
		var type=el.a.get("symbolType",library[id].a.get("symbolType","movie clip"))
		if type=="button":src.warn(L10n.t("Кнопка показана первым кадром"))
		node.set_meta("animate_play",{"kind":type,"first":int(el.a.get("firstFrame",0)),"mode":el.a.get("loop","loop")})
	else:
		src.warn(L10n.t("Элемент пропущен: ")+el.tag)
		return
	var color=S.child(S.child(el,"color"),"Color").a
	if color:
		node.modulate.a=clampf(float(color.get("alphaMultiplier",1)),0,1)
		if color.size()>1 or not color.has("alphaMultiplier"):src.warn(L10n.t("Из цветовых эффектов перенесена только альфа"))
	node.transform=m
	node.set_meta("animate_slot",key.slot)
	node.visible=key.at==0
	add(parent,node,title,root)
	key.blank=false
