@tool
extends RefCounted

# A Figure is the independent template boundary. The native duplicate command
# alone does not establish a fresh SVG manifest or isolate shared Resources.
const Layer=preload("../runtime/layer.gd")
const Art=preload("../runtime/art.gd")

var nodes:Dictionary={}
var resources:Dictionary={}
var error:String=""
var serial:=0

func make(source:Node2D,scene:Node)->Node2D:
	nodes.clear()
	resources.clear()
	error=""
	serial=0
	if not is_instance_valid(source) or not source.has_meta("atelier_group") or source.owner!=scene or source==scene:
		error="Выберите целую Figure в редактируемой сцене."
		return null
	var all:Array=[source]
	all.append_array(source.find_children("*","",true,false))
	for n in all:
		if n.owner!=scene or n.scene_file_path!="" or (n!=source and n.has_meta("atelier_group")):
			error="Вложенные сцены и Figure пока не копируются как шаблон."
			return null
		var script=n.get_script()
		if (script and not script.resource_path.begins_with("res://addons/atelier/runtime/")) or (not script and n.get_class() not in ["Node","Node2D","Bone2D","Skeleton2D"]):
			error="Шаблон поддерживает узлы Atelier и обычные кости, без чужих сцен и скриптов."
			return null
		for p in n.get_property_list():
			var usage=int(p.usage)
			if not (usage&PROPERTY_USAGE_STORAGE) or (usage&PROPERTY_USAGE_SCRIPT_VARIABLE) or str(p.name)=="script":continue
			if n.get(p.name) is Resource:
				error="Нативный ресурс вне Atelier в "+str(n.name)+" · "+str(p.name)+". Копирование отменено."
				return null
		for signal_info in n.get_signal_list():
			for link in n.get_signal_connection_list(signal_info.name):
				if int(link.flags)&Object.CONNECT_PERSIST:
					error="У шаблона есть пользовательский сигнал. Сохраните его отдельно."
					return null
		if n is Art and n.symbol:
			# Preserve internal symbols only. If the selected figure borrows a
			# symbol from another figure it is not a self-contained template.
			var peers=n.symbol_members()
			if peers.any(func(p):return not source.is_ancestor_of(p)) or not peers.any(func(p):return p.symbol_master):
				error="Символ связан с другой фигурой. Отвяжите его перед копированием."
				return null
	var clone=source.duplicate(Node.DUPLICATE_GROUPS|Node.DUPLICATE_SCRIPTS) as Node2D
	if not clone:
		error="Не удалось скопировать дерево Figure."
		return null
	for n in all:
		var copied=clone.get_node_or_null(source.get_path_to(n))
		if not copied:
			error="Не удалось сопоставить вложенные узлы."
			clone.free()
			return null
		nodes[n]=copied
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
		var old_id=str(m.get("id",""))
		if old_id=="" or manifests.has(old_id):
			error="Неоднозначный ID SVG-источника. Проверьте шаблон."
			clone.free()
			return null
		m.id=new_id(nodes[n])
		var items={}
		for key in m.items:
			var r=m.items[key]
			var old_item=str(r.get("id",""))
			if old_item=="" or items.has(old_item):
				error="Неоднозначный ID рисунка в SVG. Проверьте шаблон."
				clone.free()
				return null
			r.id=new_id(nodes[n])
			items[old_item]=r.id
		nodes[n].svg_source=m
		manifests[old_id]={"id":m.id,"items":items}
	for n in all:
		if not n is Art:continue
		var doc=nodes[n].document
		var old_id=str(doc.get("source_id",""))
		if old_id=="":continue
		var old_item=str(doc.get("item_id",""))
		if not manifests.has(old_id) or not manifests[old_id].items.has(old_item):
			error="Рисунок зависит от SVG-источника вне Figure."
			clone.free()
			return null
		var pair=[old_id,old_item]
		if used_items.has(pair):
			error="Два рисунка указывают на один ID SVG-элемента."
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
		error="Есть ссылка на узел вне Figure. Сделайте шаблон самостоятельным."
		return null
	if value is Script:return value
	if value is Resource:
		var script=value.get_script()
		if (script and not script.resource_path.begins_with("res://addons/atelier/runtime/")) or (not script and not value is Curve2D and value.get_class()!="Resource"):
			error="Неподдерживаемый тип ресурса в шаблоне."
			return null
		if resources.has(value):return resources[value]
		var copy=value.duplicate(false)
		if copy==null:
			error="Не удалось создать независимый ресурс."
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
		error="Неподдерживаемая ссылка в данных шаблона."
		return null
	return value
