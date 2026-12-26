@tool
extends RefCounted
const L10n=preload("localization.gd")
const Art=preload("../runtime/art.gd")

# EditorUndoRedoManager's name property does not invoke the Scene dock's
# path rewrite. Resolve in the old tree, then commit all edits together.
var target:Node
var replacement:String
var edits=[]
var tracks=[]
var problem=""

func rewrite(base:Node,path:NodePath)->NodePath:
	if path.is_empty() or not is_instance_valid(base):return path
	var parts=String(path).get_slice(":",0).split("/")
	var node=base
	var changed=false
	for i in parts.size():
		var part=parts[i]
		if part.is_empty():continue
		if path.is_absolute() and i==1:
			node=base.get_tree().root
			if part!=str(node.name):return path
			continue
		node=node.get_node_or_null(NodePath(part))
		if not node:return path
		if node==target and part in [str(target.name),"%"+str(target.name)]:
			parts[i]=("%" if part.begins_with("%") else "")+replacement
			changed=true
	if not changed:return path
	var suffix=":"+String(path.get_concatenated_subnames()) if path.get_subname_count() else ""
	return NodePath("/".join(parts)+suffix)

# Copy only changed containers. Mesh anchor paths are Figure-relative.
# AtelierMotion already watches node_renamed and retargets its string IDs.
func remap_paths(base,value,level=0):
	if problem!="":return value
	if level>32:
		problem=L10n.pair("Слишком глубокая структура ссылок.","References nested too deeply.")
		return value
	if value is NodePath:return rewrite(base,value)
	if not (value is Array or value is Dictionary):return value
	var result=value
	var dict=value is Dictionary
	for key in (value.keys() if dict else range(value.size())):
		if dict and key is NodePath and rewrite(base,key)!=key:
			problem=L10n.pair("Путь служит ключом словаря. Проверьте ссылки вручную.","A path is a dictionary key. Review references first.")
			return value
		var before=value[key]
		if not (before is NodePath or before is Array or before is Dictionary):continue
		var origin=base.figure if base is Art and dict and key is String and key=="mesh_anchor" else base
		var after=remap_paths(origin,before,level+1)
		if is_same(before,after):continue
		if is_same(result,value):result=value.duplicate()
		result[key]=after
	return result

func plan(scene,n,new_name):
	target=n
	replacement=new_name.strip_edges()
	if replacement.is_empty() or replacement.validate_node_name()!=replacement or replacement.contains("\n") or replacement.contains("\t") or replacement.contains("\r"):
		return L10n.pair("Введите допустимое имя узла Godot без . : @ / % и кавычек.","Enter a valid Godot name without . : @ / % or quotes.")
	if replacement==str(n.name):return ""
	for sibling in n.get_parent().get_children(true):
		if sibling!=n and str(sibling.name)==replacement:
			return L10n.pair("В этой папке уже есть такое имя.","That name already exists in this folder.")
	if n.unique_name_in_owner and scene.has_node(NodePath("%"+replacement)):
		return L10n.pair("Уникальное имя уже занято.","Unique name already in use.")
	var seen={}
	for owner in [scene]+scene.find_children("*","",true,false):
		if owner!=scene and owner.owner==null:continue
		for prop in owner.get_property_list():
			if not (prop.usage & PROPERTY_USAGE_STORAGE) or prop.type not in [TYPE_NODE_PATH,TYPE_ARRAY,TYPE_DICTIONARY,TYPE_NIL]:continue
			var before=owner.get(prop.name)
			var after=remap_paths(owner,before)
			if problem!="":return problem
			if not is_same(before,after):
				if (owner!=scene and (owner.owner!=scene or owner.scene_file_path!="")) or (prop.usage & PROPERTY_USAGE_READ_ONLY):
					return L10n.pair("Ссылка в экземпляре или доступна только для чтения.","A reference belongs to an instance or is read-only.")
				edits.append([owner,prop.name,before,after])
		if not owner is AnimationMixer:continue
		var root=owner.get_node_or_null(owner.root_node)
		for key in owner.get_animation_list():
			var anim=owner.get_animation(key)
			for i in anim.get_track_count():
				var old=anim.track_get_path(i)
				var next=rewrite(root,old)
				if next==old:continue
				if (owner!=scene and (owner.owner!=scene or owner.scene_file_path!="")) or not anim.is_built_in() or (anim.resource_path!="" and not anim.resource_path.begins_with(scene.scene_file_path+"::")):
					return L10n.pair("Внешняя анимация использует этот путь.","An external animation uses this path.")
				tracks.append([anim,i,old,next])
			seen[anim]=seen.get(anim,0)+1
	for row in tracks:
		if seen[row[0]]>1:return L10n.pair("Путь используется общей анимацией.","The path is used by a shared animation.")
	return ""

func commit(history,scene):
	if replacement==str(target.name):return
	history.create_action(L10n.pair("Переименовать слой","Rename layer"),UndoRedo.MERGE_DISABLE,scene)
	history.add_do_property(target,"name",replacement)
	history.add_undo_property(target,"name",target.name)
	for row in edits:
		history.add_do_property(row[0],row[1],row[3])
		history.add_undo_property(row[0],row[1],row[2])
	for row in tracks:
		history.add_do_method(row[0],"track_set_path",row[1],row[3])
		history.add_undo_method(row[0],"track_set_path",row[1],row[2])
	history.commit_action()
