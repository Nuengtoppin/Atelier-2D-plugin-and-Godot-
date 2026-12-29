@tool
extends RefCounted
const L10n = preload("localization.gd")

# A Figure is the independent template boundary. The native duplicate command
# alone does not establish a fresh SVG manifest or isolate shared Resources.
const Layer=preload("../runtime/layer.gd")
const Art=preload("../runtime/art.gd")

var nodes:Dictionary={}
var resources:Dictionary={}
var error:String=""
var serial:=0

func make(source:Node2D,scene:Node,portable=false,library:Dictionary={},local_layer=false)->Node2D:
	nodes.clear()
	resources.clear()
	error=""
	serial=0
	if not is_instance_valid(source) or (not source is Layer if local_layer else not source.has_meta("atelier_group")) or (source!=scene and source.owner!=scene):
		error=L10n.t("Выберите целую Figure в редактируемой сцене.")
		return null
	var all:Array=[source]
	all.append_array(source.find_children("*","",true,false))
	var owners:={scene:true}
	for n in all:
		# A layer stays within the same Figure. Never clone Figure-scoped
		# identities or silently reinterpret an external link in that scope.
		if local_layer and (not n is Layer or n.has_meta(Art.JOIN_ID) or n.has_meta(preload("../runtime/motion/controller.gd").UID) or n.has_meta("animate_name") or n.has_meta("animate_index") or n.has_meta("animate_slot") or (n is Art and n.symbol)):
			error=L10n.pair("Скопируйте целую Figure, чтобы сохранить связи.","Copy the entire Figure to preserve its links.")
			return null
		var local_symbol=source.has_meta("animate_name") and n.has_meta("animate_name") and (n.has_meta("animate_play") or n is Marker2D)
		var member=library.has(n.scene_file_path) and n.has_meta("animate_name") and n.get_meta("animate_name")==library[n.scene_file_path].name
		if (n!=scene and not owners.has(n.owner)) or (n.scene_file_path!="" and n!=scene and not member) or (n!=source and n.has_meta("atelier_group") and not local_symbol and not member):
			error=L10n.t("Вложенные сцены и Figure пока не копируются как шаблон.")
			return null
		if member:owners[n]=true
		var script=n.get_script()
		if (script and not script.resource_path.begins_with("res://addons/atelier/runtime/")) or (not script and n.get_class() not in ["Node","Node2D","Bone2D","Skeleton2D","Marker2D"]):
			error=L10n.t("Шаблон поддерживает узлы Atelier и обычные кости, без чужих сцен и скриптов.")
			return null
		for p in n.get_property_list():
			var usage=int(p.usage)
			if not (usage&PROPERTY_USAGE_STORAGE) or (usage&PROPERTY_USAGE_SCRIPT_VARIABLE) or str(p.name)=="script":continue
			if n.get(p.name) is Resource:
				error=L10n.t("Нативный ресурс вне Atelier в ")+str(n.name)+" · "+str(p.name)+L10n.t(". Копирование отменено.")
				return null
		for signal_info in n.get_signal_list():
			for link in n.get_signal_connection_list(signal_info.name):
				if int(link.flags)&Object.CONNECT_PERSIST:
					error=L10n.t("У шаблона есть пользовательский сигнал. Сохраните его отдельно.")
					return null
		if n is Art and n.symbol:
			# Preserve internal symbols only. If the selected figure borrows a
			# symbol from another figure it is not a self-contained template.
			var peers=n.symbol_members() if source.is_inside_tree() and source.scene_file_path=="" else all.filter(func(p):return p is Art and p.symbol==n.symbol)
			if peers.any(func(p):return p!=source and not source.is_ancestor_of(p)) or peers.filter(func(p):return p.symbol_master).size()!=1:
				error=L10n.t("Символ связан с другой фигурой. Отвяжите его перед копированием.")
				return null
	var clone=source.duplicate(Node.DUPLICATE_GROUPS|Node.DUPLICATE_SCRIPTS) as Node2D
	if not clone:
		error=L10n.t("Не удалось скопировать дерево Figure.")
		return null
	for n in all:
		var copied=clone.get_node_or_null(source.get_path_to(n))
		if not copied:
			error=L10n.t("Не удалось сопоставить вложенные узлы.")
			clone.free()
			return null
		nodes[n]=copied
		if copied.scene_file_path!="":copied.scene_file_path=""
	for n in all:
		for p in n.get_property_list():
			var usage=int(p.usage)
			if not (usage&PROPERTY_USAGE_STORAGE and usage&PROPERTY_USAGE_SCRIPT_VARIABLE):continue
			var key=str(p.name)
			var value=copy_value(n.get(key))
			if not error.is_empty():
				clone.free()
				return null
			nodes[n].set(key,value)
		for key in n.get_meta_list():
			var value=copy_value(n.get_meta(key))
			if not error.is_empty():
				clone.free()
				return null
			nodes[n].set_meta(key,value)
	# Geometry point IDs, bone IDs and internal guide IDs are deliberately
	# preserved within each new Figure. They are scoped to a Figure. Source
	# and source-item IDs are scene-global and must be fresh.
	var manifests={}
	var used_items={}
	for n in all:
		if not n is Layer or n.svg_source.is_empty():continue
		var m=nodes[n].svg_source
		var file=str(m.get("file",""))
		if portable and (not file.begins_with("res://") or not FileAccess.file_exists(file)):
			error=L10n.t("SVG-источник должен находиться в проекте Godot. Перенесите и перепривяжите его перед сохранением шаблона.")
			clone.free()
			return null
		var old_id=str(m.get("id",""))
		if old_id=="" or manifests.has(old_id):
			error=L10n.t("Неоднозначный ID SVG-источника. Проверьте шаблон.")
			clone.free()
			return null
		m.id=new_id(nodes[n])
		var items={}
		for key in m.items:
			var r=m.items[key]
			var old_item=str(r.get("id",""))
			if old_item=="" or items.has(old_item):
				error=L10n.t("Неоднозначный ID рисунка в SVG. Проверьте шаблон.")
				clone.free()
				return null
			r.id=new_id(nodes[n])
			items[old_item]=r.id
		nodes[n].svg_source=m
		manifests[old_id]={"id":m.id,"items":items}
	for n in all:
		if not n is Art:continue
		var doc=nodes[n].document
		if n.has_meta("atelier_image"):
			doc.item_id=new_id(nodes[n])
			continue
		var old_id=str(doc.get("source_id",""))
		# XFL shapes use the local cel slot here. It is not an SVG manifest.
		if n.has_meta("animate_slot") and old_id==str(n.get_meta("animate_slot")):
			doc.item_id=new_id(nodes[n])
			nodes[n].document=doc
			continue
		if old_id=="":continue
		var old_item=str(doc.get("item_id",""))
		if not manifests.has(old_id) or not manifests[old_id].items.has(old_item):
			error=L10n.t("Рисунок зависит от SVG-источника вне Figure.")
			clone.free()
			return null
		var pair=[old_id,old_item]
		if used_items.has(pair):
			error=L10n.t("Два рисунка указывают на один ID SVG-элемента.")
			clone.free()
			return null
		used_items[pair]=true
		doc.source_id=manifests[old_id].id
		doc.item_id=manifests[old_id].items[old_item]
		nodes[n].document=doc
	return clone

func new_id(n):
	serial+=1
	return Resource.generate_scene_unique_id()+"_"+str(n.get_instance_id())+"_"+str(serial)

func copy_value(value):
	if value is Node:
		if nodes.has(value):return nodes[value]
		error=L10n.t("Есть ссылка на узел вне Figure. Сделайте шаблон самостоятельным.")
		return null
	if value is Script:return value
	if value is Resource:
		var script=value.get_script()
		var native=value is Curve2D or value is Gradient or value is PortableCompressedTexture2D or value.get_class()=="Resource"
		if (script and not script.resource_path.begins_with("res://addons/atelier/runtime/")) or (not script and not native):
			error=L10n.t("Неподдерживаемый тип ресурса в шаблоне.")
			return null
		if resources.has(value):return resources[value]
		var copy=value.duplicate(false)
		if copy==null or (value is PortableCompressedTexture2D and (copy.get_size()!=value.get_size() or copy.get_width()==0)):
			error=L10n.t("Не удалось создать независимый ресурс.")
			return null
		resources[value]=copy
		for p in value.get_property_list():
			# Built-in resources such as Curve2D already duplicate their native
			# data. Recurse script-owned members for Shape and Warp.
			var usage=int(p.usage)
			if not (usage&PROPERTY_USAGE_STORAGE and usage&PROPERTY_USAGE_SCRIPT_VARIABLE):continue
			copy.set(p.name,copy_value(value.get(p.name)))
			if not error.is_empty():return null
		return copy
	if value is Dictionary:
		var d=value.duplicate(false)
		d.clear()
		for key in value:
			d[copy_value(key)]=copy_value(value[key])
			if not error.is_empty():return null
		return d
	if value is Array:
		var a=value.duplicate(false)
		for i in value.size():
			a[i]=copy_value(value[i])
			if not error.is_empty():return null
		return a
	if value is Object:
		error=L10n.t("Неподдерживаемая ссылка в данных шаблона.")
		return null
	return value
