@tool
extends RefCounted
const L10n=preload("localization.gd")
const Layer=preload("../runtime/layer.gd")
const Art=preload("../runtime/art.gd")
const DrawOrderGroup=preload("draw_order_group.gd")
const Motion=preload("../runtime/motion/controller.gd")
const Actions=preload("../runtime/motion/actions.gd")
var layers
var scene
var figure
var future_parents={}
var future_children={}
var moved=[]
var original_parents={}
var original_indices={}
var original_local={}
var future_local={}
var old_z={}
var new_z={}
var created:Node2D
var removed:Node2D
var group_parent:Node2D
var group_index=0
var edits=[]
var tracks=[]
var problem=""

func fail(ru,en):
	problem=L10n.pair(ru,en)
	return false

func parent(n):return future_parents.get(n,n.get_parent())

func ancestry(n,virtual:bool):
	var result=[]
	while is_instance_valid(n):
		result.push_front(n)
		if n==scene:break
		n=parent(n) if virtual else n.get_parent()
	return result

func new_path(base,target,absolute=false)->String:
	var a=ancestry(base,true)
	var b=ancestry(target,true)
	if b.is_empty() or b[0]!=scene:return ""
	if absolute:
		var names=[]
		for n in b: names.append(str(n.name))
		return str(scene.get_path()).get_base_dir()+"/"+"/".join(names)
	if a.is_empty() or a[0]!=scene:return ""
	var i=0
	while i<mini(a.size(),b.size()) and a[i]==b[i]:i+=1
	var path=[]
	for j in range(i,a.size()):path.append("..")
	for j in range(i,b.size()):path.append(str(b[j].name))
	return "." if path.is_empty() else "/".join(path)

func rewrite(base,path:NodePath)->NodePath:
	if path.is_empty() or not is_instance_valid(base):return path
	var name_path=String(path.get_concatenated_names())
	if path.is_absolute():name_path="/"+name_path.trim_prefix("/")
	if name_path.is_empty():return path
	var target=base.get_node_or_null(NodePath(name_path))
	if not is_instance_valid(target):return path
	if target==removed:
		fail("На группу есть ссылка. Сначала переназначьте её.","The group is referenced. Reassign that link first.")
		return path
	if ancestry(base,false)==ancestry(base,true) and ancestry(target,false)==ancestry(target,true):return path
	if path.is_absolute():
		fail("Абсолютная ссылка зависит от пути запущенной сцены.","Absolute reference depends on the instantiated scene path.")
		return path
	var result=new_path(base,target,false)
	if result.is_empty():
		fail("Ссылка выходит за границы сцены.","A reference leaves the edited scene.")
		return path
	return NodePath(result+(":"+String(path.get_concatenated_subnames()) if path.get_subname_count() else ""))

func remap_refs(base,value,level=0):
	if problem!="":return value
	if level>24:
		fail("Слишком глубокие данные ссылок.","Reference data nested too deeply.")
		return value
	if value is NodePath:return rewrite(base,value)
	if value is Node and value==removed:
		fail("На группу есть ссылка. Сначала переназначьте её.","The group is referenced. Reassign that link first.")
		return value
	if not (value is Array or value is Dictionary):return value
	var result=value
	var dict=value is Dictionary
	for key in (value.keys() if dict else range(value.size())):
		if dict and key is NodePath and rewrite(base,key)!=key:
			fail("Путь используется как ключ словаря.","A path is used as a dictionary key.")
			return value
		var before=value[key]
		if not (before is NodePath or before is Array or before is Dictionary or before is Node):continue
		var origin=base.figure if base is Art and dict and key is String and key=="mesh_anchor" else base
		var after=remap_refs(origin,before,level+1)
		if is_same(before,after):continue
		if is_same(result,value):result=value.duplicate()
		result[key]=after
	return result

func influence(n):
	var result=[]
	while n is Layer:
		if n.field or is_instance_valid(n.driver):result.append(n)
		n=n.get_parent()
	return result

func color_chain(n):
	var result=Color.WHITE
	while n is CanvasItem:
		result*=n.modulate
		n=n.get_parent()
	return result

func folder_in_figure(n):
	return n==figure or (n is Layer and not n is Art and n.figure==figure)

func animation_boundary(n):
	while is_instance_valid(n) and n!=scene:
		if n.has_meta("animate_index") or n.has_meta("animate_slot"):return true
		n=n.get_parent()
	return false

func children(n):
	if not future_children.has(n):future_children[n]=Array(n.get_children())
	return future_children[n]

func reorder_tree(n,ranks,counter):
	ranks[n]=counter[0]
	counter[0]+=1
	for c in children(n):reorder_tree(c,ranks,counter)

func depth_before(n):return layers.depth(n,{})

func future_depth(n):
	var z=0
	while n is CanvasItem:
		z+=int(new_z.get(n,n.z_index))
		if not n.z_as_relative or n.top_level:break
		n=parent(n)
	return z

func preserve_order()->bool:
	var ranks={}
	reorder_tree(scene,ranks,[0])
	var order=layers.order
	var preview=order.duplicate()
	preview.sort_custom(func(a,b):
		var az=future_depth(a)
		var bz=future_depth(b)
		return az>bz if az!=bz else ranks[a]>ranks[b])
	if preview==order:return true
	# Only affected depth bands may be redistributed, and never across Figures.
	var i=0
	while i<order.size():
		var end=i
		while end+1<order.size() and depth_before(order[end+1])==depth_before(order[i]):end+=1
		var changed=false
		for j in range(i,end+1):
			if preview[j]!=order[j]:changed=true
		if changed:
			var hi=RenderingServer.CANVAS_ITEM_Z_MAX if i==0 else depth_before(order[i-1])-1
			var lo=RenderingServer.CANVAS_ITEM_Z_MIN if end==order.size()-1 else depth_before(order[end+1])+1
			lo+=end-i
			for j in range(i,end+1):
				var a=order[j]
				if a.figure!=figure or layers.protected(a) or not layers.ordinary(a):return fail("В одном Z есть защищённые слои или другая Figure.","The shared Z band contains protected layers or another Figure.")
				var base=future_depth(parent(a))
				lo=maxi(lo,RenderingServer.CANVAS_ITEM_Z_MIN+base+j-i)
				hi=mini(hi,RenderingServer.CANVAS_ITEM_Z_MAX+base+j-i)
			if lo>hi:return fail("Не хватает Z для сохранения порядка.","No free Z to preserve draw order.")
			var top=clampi(depth_before(order[i]),lo,hi)
			for j in range(i,end+1):new_z[order[j]]=top-(j-i)-future_depth(parent(order[j]))
		i=end+1
	preview=order.duplicate()
	preview.sort_custom(func(a,b):
		var az=future_depth(a)
		var bz=future_depth(b)
		return az>bz if az!=bz else ranks[a]>ranks[b])
	if preview!=order:return fail("Не удалось сохранить порядок отрисовки.","Exact draw order could not be preserved.")
	return true

func moves_child_of(n)->bool:
	for a in moved:
		if original_parents[a]==n or parent(a)==n:return true
	return false

func changes_inherited(n)->bool:
	for a in moved:
		if n==a:continue
		if (n in ancestry(a,false))!=(n in ancestry(a,true)):return true
	return false

func local_changes(n)->bool:
	return future_local.has(n) and not future_local[n].is_equal_approx(original_local[n])

func motion_edits(n):
	var before=n.clips
	var result=before.duplicate(true)
	var root=n.get_parent()
	if root==removed:return fail("Группа содержит контроллер движения.","The group contains a motion controller.")
	for id in result:
		var clip=result[id]
		var changed={}
		for row in clip.get("channels",[]):
			if row.kind in ["audio","event"]:continue
			var target=root.get_node_or_null(NodePath(str(row.path)))
			if not is_instance_valid(target):continue
			if target==removed or changes_inherited(target) or (row.kind=="drawing" and moves_child_of(target)):
				return fail("Перенос меняет смысл дорожки движения или смены рисунков.","Reparenting changes the meaning of a motion or drawing-swap track.")
			if row.kind in ["x","y","rotation","sx","sy"] and local_changes(target):
				return fail("Ключи трансформации зависят от координат родителя.","Transform keys depend on parent coordinates.")
			var path=rewrite(root,NodePath(str(row.path)))
			if problem!="":return false
			if str(path)!=str(row.path):
				var old=Actions.channel_id(row)
				row.path=str(path)
				changed[old]=Actions.channel_id(row)
		for action in clip.get("actions",{}).values():
			for i in action.links.size():action.links[i]=changed.get(action.links[i],action.links[i])
	if result!=before:edits.append([n,"clips",before,result])
	return true

func capture_refs()->bool:
	var all=[scene]+scene.find_children("*","",true,false)
	var uses={}
	for n in all:
		if n is AnimationMixer:
			for key in n.get_animation_list():
				var anim=n.get_animation(key)
				uses[anim]=uses.get(anim,0)+1
	for n in all:
		if n==removed or (n!=scene and n.owner==null):continue
		if n.get_script()==Motion and not motion_edits(n):return false
		for prop in n.get_property_list():
			if not (prop.usage&PROPERTY_USAGE_STORAGE) or prop.name in ["owner","script"] or (prop.name=="clips" and n.get_script()==Motion):continue
			if prop.type not in [TYPE_NODE_PATH,TYPE_ARRAY,TYPE_DICTIONARY,TYPE_NIL,TYPE_OBJECT]:continue
			var before=n.get(prop.name)
			var after=remap_refs(n,before)
			if problem!="":return false
			if is_same(before,after):continue
			if n!=scene and (n.owner!=scene or n.scene_file_path!="") or prop.usage&PROPERTY_USAGE_READ_ONLY:
				return fail("Ссылка находится во внешнем экземпляре.","Reference belongs to an external scene instance.")
			edits.append([n,prop.name,before,after])
		if not n is AnimationMixer:continue
		var root=n.get_node_or_null(n.root_node)
		for key in n.get_animation_list():
			var anim=n.get_animation(key)
			for i in anim.get_track_count():
				var old=anim.track_get_path(i)
				var target=root.get_node_or_null(NodePath(String(old.get_concatenated_names()))) if is_instance_valid(root) else null
				if is_instance_valid(target) and (target==removed or changes_inherited(target) or local_changes(target)):
					return fail("Нативная анимация зависит от старого родителя.","Native animation depends on the old parent.")
				var path=rewrite(root,old)
				if problem!="":return false
				if path==old:continue
				if uses.get(anim,0)>1:return fail("Общая анимация использует этот путь.","A shared animation uses this path.")
				if not anim.is_built_in() or (anim.resource_path!="" and not anim.resource_path.begins_with(scene.scene_file_path+"::")):
					return fail("Внешняя анимация использует этот путь.","An external animation uses this path.")
				for row in tracks:
					if row[0]==anim and row[1]==i:
						return fail("Дорожка используется общей анимацией.","The track belongs to a shared animation.")
				tracks.append([anim,i,old,path])
	return true

# Lightweight validation of direct folder drops. Do not compute new tree paths,
# traverse the complete scene/order, allocate a group or change a resource.
# The same checks also run in plan() before its full reference/Z transaction.
func direct_reparent_problem(l,selection:Array,dest)->String:
	layers=l
	scene=l.scene
	if selection.is_empty() or not is_instance_valid(scene):return L10n.pair("Выберите слои.","Select layers.")
	var first=selection[0]
	if not is_instance_valid(first) or not first is Layer or not is_instance_valid(first.figure):return L10n.pair("Выберите слои внутри Figure.","Choose layers inside a Figure.")
	figure=first.figure
	if not is_instance_valid(dest) or not folder_in_figure(dest) or layers.protected(dest) or animation_boundary(dest):
		return L10n.pair("Назначение должно быть обычной открытой папкой той же Figure.","Destination must be an ordinary unlocked folder in the same Figure.")
	if DrawOrderGroup.active(dest):
		return L10n.pair("Сначала отключите режим одного слоя в папке назначения.","Turn off single-layer draw order in the destination first.")
	var names={}
	for child in dest.get_children():names[str(child.name)]=true
	var target_influence=influence(dest)
	var target_color=color_chain(dest)
	var target_z=layers.depth(dest,{})
	if absf(dest.global_transform.determinant())<0.000001:return L10n.pair("Перенос меняет унаследованную кость, сетку, цвет или масштаб.","Move changes inherited bone, mesh, color or singular scale.")
	for n in selection:
		if not is_instance_valid(n) or not n is Layer or n.figure!=figure or n.owner!=scene or animation_boundary(n):
			return L10n.pair("Слой защищён или находится в другой Figure.","The layer is protected or belongs to another Figure.")
		if DrawOrderGroup.within(n):return L10n.pair("Сначала отключите режим одного слоя.","Turn off single-layer draw order first.")
		if not n.z_as_relative or n==dest or n.is_ancestor_of(dest) or n.get_parent()==dest:
			return L10n.pair("Нельзя перенести слой в себя или ту же папку.","Cannot move a layer into itself or the same folder.")
		if selection.any(func(a):return a!=n and is_instance_valid(a) and a.is_ancestor_of(n)):
			return L10n.pair("Выберите ветку, а не одновременно её потомка.","Select a branch, not both it and its child.")
		if names.has(str(n.name)):return L10n.pair("В папке уже есть это имя.","A layer in the folder already has that name.")
		names[str(n.name)]=true
		var old=n.get_parent()
		if influence(old)!=target_influence or not color_chain(old).is_equal_approx(target_color):
			return L10n.pair("Перенос меняет унаследованную кость, сетку, цвет или масштаб.","Move changes inherited bone, mesh, color or singular scale.")
		var z=layers.depth(n,{})-target_z
		if z<RenderingServer.CANVAS_ITEM_Z_MIN or z>RenderingServer.CANVAS_ITEM_Z_MAX:return L10n.pair("Достигнут предел Z.","Z limit reached.")
	return ""

func plan(l,selection:Array,dest,make_group=false,ungroup=false,preserve_visual=true)->bool:
	layers=l
	scene=layers.scene
	if selection.is_empty() or not is_instance_valid(scene):return fail("Выберите слои.","Select layers.")
	var scope_reason=layers.whole_layer_reason()
	if scope_reason!="":
		problem=scope_reason
		return false
	var focus=layers.focused_scope()
	if is_instance_valid(focus):
		var target=selection[0].get_parent() if (make_group or ungroup) and is_instance_valid(selection[0]) else dest
		if not is_instance_valid(target) or not layers.host.picking.inside(target) or selection.any(func(n):return not is_instance_valid(n) or n==focus or not layers.host.picking.inside(n)):
			return fail("Выйдите из фокуса перед изменением родительской группы.","Leave focus before changing its parent group.")
	var why=layers.scope_problem()
	if why!="":problem=why;return false
	if not make_group and not ungroup:
		var preflight=direct_reparent_problem(l,selection,dest)
		if preflight!="":
			problem=preflight
			return false
	var first=selection[0]
	if not first is Layer or not is_instance_valid(first.figure):return fail("Выберите слои внутри Figure.","Choose layers inside a Figure.")
	figure=first.figure
	for n in selection:
		if DrawOrderGroup.within(n):return fail("Сначала отключите режим одного слоя.","Turn off single-layer draw order first.")
	if ungroup:
		if selection.size()!=1 or first is Art or first.get_child_count()==0 or first.owner!=scene or first.field or is_instance_valid(first.driver) or not first.svg_source.is_empty() or first.has_meta("atelier_svg_folder"):return fail("Выберите непустую обычную папку без рига.","Choose a nonempty ordinary folder without its own rig.")
		removed=first
		dest=first.get_parent()
		group_parent=dest
		group_index=first.get_index()
		selection=Array(first.get_children())
		if selection.any(func(a):return not a is Layer):return fail("В папке есть не художественные узлы.","The folder contains non-artwork nodes.")
	elif make_group:
		dest=first.get_parent()
		if selection.any(func(a):return a.get_parent()!=dest):return fail("Для группировки выберите слои одной папки.","Group layers from the same folder.")
		group_parent=dest
		group_index=dest.get_child_count()
		var name="Group"
		var i=2
		while dest.has_node(NodePath(name)):
			name="Group"+str(i);i+=1
		created=Layer.new()
		created.name=name
		created.set_meta("artwork",true)
		layers.number_new(created,dest)
		future_parents[created]=dest
		children(dest).insert(group_index,created)
	if DrawOrderGroup.active(dest):return fail("Сначала отключите режим одного слоя в папке назначения.","Turn off single-layer draw order in the destination first.")
	if not folder_in_figure(dest) or layers.protected(dest) or animation_boundary(dest):return fail("Назначение должно быть обычной открытой папкой той же Figure.","Destination must be an ordinary unlocked folder in the same Figure.")
	var next_parent=created if created else dest
	var names={}
	for n in children(next_parent):names[str(n.name)]=true
	for n in selection:
		if not is_instance_valid(n) or not n is Layer or n.figure!=figure or n.owner!=scene or layers.layer_problem(n)!="" or animation_boundary(n):return fail("Слой защищён или находится в другой Figure.","The layer is protected or belongs to another Figure.")
		if not n.z_as_relative or n==dest or n.is_ancestor_of(dest) or (n.get_parent()==dest and not created):return fail("Нельзя перенести слой в себя или ту же папку.","Cannot move a layer into itself or the same folder.")
		if selection.any(func(a):return a!=n and a.is_ancestor_of(n)):return fail("Выберите ветку, а не одновременно её потомка.","Select a branch, not both it and its child.")
		if names.has(str(n.name)):return fail("В папке уже есть это имя.","A layer in the folder already has that name.")
		names[str(n.name)]=true
		var old=n.get_parent()
		for branch in [n]+n.find_children("*","Node2D",true,false):
			if not branch.has_meta("atelier_svg_folder"):continue
			var unit=branch.get_parent()
			while unit is Layer and unit.svg_source.is_empty():unit=unit.get_parent()
			if unit is Layer and not unit.svg_source.is_empty() and not (unit==n or n.is_ancestor_of(unit) or unit==dest or unit.is_ancestor_of(dest)):
				return fail("Папка источника SVG должна оставаться внутри своего импорта.","Keep an SVG source folder within its original import.")
		if influence(old)!=influence(dest) or not color_chain(old).is_equal_approx(color_chain(dest)) or absf(dest.global_transform.determinant())<0.000001:
			return fail("Перенос меняет унаследованную кость, сетку, цвет или масштаб.","Move changes inherited bone, mesh, color or singular scale.")
		for a in layers.descendants(n):
			if not layers.ordinary(a) or layers.depth(a,{})!=layers.host.picking.depth(a):return fail("Особый порядок отрисовки.","Special draw order.")
		moved.append(n)
		original_parents[n]=old
		original_indices[n]=n.get_index()
		original_local[n]=n.transform
		future_local[n]=dest.global_transform.affine_inverse()*n.global_transform
		future_parents[n]=next_parent
		children(old).erase(n)
		children(next_parent).append(n)
		new_z[n]=depth_before(n)-depth_before(dest)
		if new_z[n]<RenderingServer.CANVAS_ITEM_Z_MIN or new_z[n]>RenderingServer.CANVAS_ITEM_Z_MAX:return fail("Достигнут предел Z.","Z limit reached.")
	if removed:children(group_parent).erase(removed)
	if preserve_visual and not preserve_order():return false
	for n in new_z:old_z[n]=n.z_index
	return capture_refs()

func abandon():
	if is_instance_valid(created) and not created.is_inside_tree():created.free()
