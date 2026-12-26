@tool
extends RefCounted
const L10n=preload("localization.gd")
const Layer=preload("../runtime/layer.gd")
const Art=preload("../runtime/art.gd")
const KEY=&"atelier_draw_order_group"

static func active(n):
	while is_instance_valid(n):
		if n.has_meta(KEY):return n
		n=n.get_parent()
	return null

static func within(n):
	if not is_instance_valid(n):return null
	if active(n):return active(n)
	for child in n.find_children("*","Node2D",true,false):
		if child.has_meta(KEY):return child
	return null

static func affected_groups(n):
	var result=[]
	if not is_instance_valid(n):return result
	var a=active(n)
	if a:result.append(a)
	for child in n.find_children("*","Node2D",true,false):
		if child.has_meta(KEY) and child not in result:result.append(child)
	return result
static func refuse(ru,en):return {"why":L10n.pair(ru,en)}

static func plan(layers,folder)->Dictionary:
	if not is_instance_valid(folder) or not folder is Layer or folder is Art:
		return refuse("Выберите художественную папку.","Choose an artwork folder.")
	var why=layers.layer_problem(folder)
	if why!="":return {"why":why}
	if folder.has_meta(KEY):return restore(layers,folder)
	if within(folder):return refuse("Сначала отключите соседний режим одного слоя.","Turn off the overlapping draw-order group first.")
	why=layers.scope_problem()
	if why!="":return {"why":why}
	var block=layers.descendants(folder)
	if block.is_empty():return refuse("В папке нет рисунков.","The folder contains no artwork.")
	for art in block:
		if not layers.ordinary(art) or layers.protected(art) or not art.z_as_relative or layers.depth(art,{})!=layers.host.picking.depth(art):
			return refuse("Особый порядок, скрытый или защищённый рисунок.","Special order, hidden or protected artwork.")
	var rest=layers.order.filter(func(a):return a not in block)
	var desired=layers.order.find(block[0])
	var slots=range(rest.size()+1)
	slots.sort_custom(func(a,b):
		var da=absi(a-desired)
		var db=absi(b-desired)
		return a<b if da==db else da<db)
	for slot in slots:
		var hi=RenderingServer.CANVAS_ITEM_Z_MAX if slot==0 else layers.depth(rest[slot-1],{})-1
		var lo=RenderingServer.CANVAS_ITEM_Z_MIN if slot==rest.size() else layers.depth(rest[slot],{})+1
		lo+=block.size()-1
		for i in block.size():
			var parent_depth=layers.depth(block[i],{})-block[i].z_index
			lo=maxi(lo,RenderingServer.CANVAS_ITEM_Z_MIN+parent_depth+i)
			hi=mini(hi,RenderingServer.CANVAS_ITEM_Z_MAX+parent_depth+i)
		if hi<lo:continue
		var top=clampi(layers.depth(block[0],{}),lo,hi)
		var changes={}
		var entries=[]
		for i in block.size():
			var art=block[i]
			var parent_depth=layers.depth(art,{})-art.z_index
			var value=top-i-parent_depth
			changes[art]=value
			entries.append({"path":folder.get_path_to(art), "before":art.z_index, "after":value})
		entries.append({"path":NodePath("."),"before":folder.z_index,"after":folder.z_index})
		var wanted=rest.duplicate()
		for i in block.size():wanted.insert(slot+i,block[i])
		if not layers.plan_matches(wanted,changes):continue
		return {"changes":changes,"meta":{"entries":entries},"notice":L10n.pair("Папка стала одним слоем. Внутренние рисунки редактируются отдельно.","Folder acts as one layer. Its drawings remain editable.") if slot==desired else L10n.pair("Папка стала одним слоем в ближайшем свободном Z; прежний порядок сохранён для восстановления.","Folder moved to the nearest free Z as one layer; previous order is saved for restoration.")}
	return refuse("Нет свободного диапазона Z для целой папки.","No free Z range for the whole folder.")

static func restore(layers,folder):
	var saved=folder.get_meta(KEY)
	var changes={}
	for entry in saved.entries:
		var n=folder.get_node_or_null(entry.path)
		if not is_instance_valid(n) or not n is Node2D or layers.protected(n) or n.z_index!=entry.after:
			return refuse("Состав или внешний Z изменился. Верните его или отмените групповую перестановку.","Layer membership or external Z changed. Restore it or undo the group reorder first.")
		changes[n]=entry.before
	return {"changes":changes,"meta":null,"notice":L10n.pair("Прежний порядок восстановлен. Все рисунки остались редактируемыми.","Previous order restored. All drawings remain editable.")}

# Extend the reversible snapshot when the user explicitly moves this block
# or a drawing within it. Never overwrite another independent active group.
static func track_order(folder,changes):
	var saved=folder.get_meta(KEY).duplicate(true)
	for n in changes:
		var path=folder.get_path_to(n)
		var found=false
		for entry in saved.entries:
			if entry.path!=path:continue
			if entry.after!=n.z_index:return {}
			entry.after=changes[n]
			found=true
			break
		if not found:saved.entries.append({"path":path,"before":n.z_index,"after":changes[n]})
	return saved
