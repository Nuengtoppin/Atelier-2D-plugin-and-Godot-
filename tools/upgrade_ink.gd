extends SceneTree
# Explicit migration of a trusted local scene to a new editable scene.
# Deliberately keep the legacy fields. Old project + old plugin is the rollback.
const Art=preload("res://addons/atelier/runtime/art.gd")
const Shape=preload("res://addons/atelier/runtime/shape.gd")

func _initialize():
	var args=OS.get_cmdline_user_args()
	if args.size()!=2:
		printerr("Usage: godot --headless --script res://tools/upgrade_ink.gd -- res://old.tscn res://new.tscn")
		quit(2)
		return
	var status=upgrade(args[0],args[1])
	if status!="":
		printerr(status)
		quit(1)
	else:
		print("PASS Scene copy verified: ",args[1])
		quit(0)

static func read_value(v,scene):
	if v is Node:return scene.get_path_to(v)
	if v is Script:return v.resource_path
	if v is Resource:
		var props={"@class":v.get_class()}
		for prop in v.get_property_list():
			var key=prop.name
			if not prop.usage&PROPERTY_USAGE_STORAGE or key in ["resource_path","resource_scene_unique_id"]:continue
			props[key]=read_value(v.get(key),scene)
		return props
	if v is Array:return v.map(func(item):return read_value(item,scene))
	if v is Dictionary:
		var result={}
		for key in v:result[key]=read_value(v[key],scene)
		return result
	return v

static func snapshot(scene):
	var result={}
	for node in [scene]+scene.find_children("*","Node",true,false):
		var state={"@class":node.get_class()}
		# Compare authored properties and dependencies, never renderer caches.
		for prop in node.get_property_list():
			var key=prop.name
			if not prop.usage&PROPERTY_USAGE_STORAGE:continue
			if not prop.usage&PROPERTY_USAGE_SCRIPT_VARIABLE and not key.begins_with("metadata/") and key not in ["script","position","rotation","scale","visible","modulate","self_modulate","z_index","rest"]:continue
			state[key]=read_value(node.get(key),scene)
		result[scene.get_path_to(node)]=state
	return result

static func upgrade(source:String,destination:String):
	for path in [source,destination]:
		if not path.begins_with("res://") or path.simplify_path()!=path or not path.ends_with(".tscn"):
			return "Both paths must be project-relative .tscn files"
	if source==destination or FileAccess.file_exists(destination):return "Destination already exists"
	var packed=ResourceLoader.load(source,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
	if not packed:return "Cannot read source"
	var scene=packed.instantiate()
	if not scene:return "Cannot instantiate source"
	var why=upgrade_scene(scene,destination)
	scene.free()
	return why

static func upgrade_scene(scene,destination):
	if scene.get_meta("atelier_ink_schema",0)>Shape.INK_VERSION:return "Newer document version"
	for node in [scene]+scene.find_children("*","Node",true,false):
		if not node is Art:continue
		for s in node.document.get("shapes",[]):
			if s.line_style.get("version",0)>Shape.INK_VERSION:return "Newer stroke version"
			if s.curve and s.point_ids.size()!=s.curve.point_count:return "Inconsistent path IDs"
	scene.set_meta("atelier_ink_schema",Shape.INK_VERSION)
	var expected=snapshot(scene)
	var output=PackedScene.new()
	if output.pack(scene)!=OK:return "Cannot pack document"
	var path=destination.get_basename()+"-check-"+Resource.generate_scene_unique_id()+".tscn"
	if FileAccess.file_exists(path):return "Temporary path already exists"
	var error=ResourceSaver.save(output,path)
	var status="Cannot save temporary document"
	if error==OK:
		var checked=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
		var reopened=checked.instantiate() if checked else null
		status="Round-trip failed, destination left untouched"
		if reopened:
			var actual=snapshot(reopened)
			reopened.free()
			if actual==expected and not FileAccess.file_exists(destination):
				if DirAccess.rename_absolute(path,destination)==OK:return ""
				status="Cannot install verified scene"
			else:
				for key in expected:
					if expected[key]!=actual.get(key):printerr("Round-trip differs at ",key)
	if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	return status
