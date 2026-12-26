@tool
extends RefCounted
## A document is an ordinary editable PackedScene. Stage the complete set of
## scenes before publishing a new directory. No loaded scene is ever repacked.
const Adapter=preload("file_adapter.gd")
const Catalog=preload("animate/catalog.gd")
const L10n=preload("localization.gd")
const HOME="res://Atelier/Documents"
const ADDON="res://addons/atelier"
const SOURCE="source/Artwork.svg"
const STARTUP="--atelier-open-artwork"
var staging:String
var written:Array[String]=[]

static func name_for(path:String)->String:
	var value:=path.get_file().get_basename().validate_filename().strip_edges().left(54)
	if value.to_lower()=="domdocument":value=path.get_base_dir().get_file().validate_filename().left(54)
	var safe:=""
	for c in value:
		if c.unicode_at(0)>=32 and c not in [".","%","#",";","@","[","]","$"]:safe+=c
	safe=safe.strip_edges()
	if safe=="" or safe.begins_with("-") or not safe.is_valid_filename():return "Artwork"
	if safe.to_upper() in ["CON","PRN","AUX","NUL"] or safe.to_upper().begins_with("COM") or safe.to_upper().begins_with("LPT"):safe="Art_"+safe
	return safe

static func project_parent_ok(folder:String)->bool:
	if not folder.is_absolute_path() or folder.contains("://") or not DirAccess.dir_exists_absolute(folder):return false
	var check:=folder.simplify_path()
	while true:
		if FileAccess.file_exists(check.path_join("project.godot")):return false
		var up:=check.get_base_dir()
		if up==check or up.is_empty():break
		check=up
	return true

static func vector_area(doc:Dictionary)->Rect2:
	var box=null
	for s in doc.shapes:
		if doc.get("use_markers",false) and doc.anchors.has(s.svg_id):continue
		if doc.hidden_shapes.get(s.svg_id,false):continue
		var key:=""
		var hidden:=false
		for layer in s.layers:
			key+="/"+layer
			if doc.hidden_groups.get(key,false):hidden=true
		if hidden:continue
		var xf:Transform2D=s.matrix
		var extent=null
		for curve in [s.curve]+s.compound_curves:
			for p in curve.tessellate(6,2.0):
				var point:Vector2=xf*p
				extent=Rect2(point,Vector2.ZERO) if extent==null else extent.expand(point)
		if extent==null:continue
		if s.stroke.a>0 and s.width>0:
			var pad:Vector2=Vector2(Vector2(xf.x.x,xf.y.x).length(),Vector2(xf.x.y,xf.y.y).length())*s.width*0.5
			extent=Rect2(extent.position-pad,extent.size+2*pad)
		box=extent if box==null else box.merge(extent)
	var page:=Rect2(Vector2.ZERO,doc.page_size)
	if box==null or page.encloses(box):return page
	return Rect2(box.position.floor(),(box.end.ceil()-box.position.floor()).max(Vector2.ONE))

func build(plan:Dictionary,portable:bool)->Dictionary:
	if plan.mode=="animate":
		var size:=Vector2.ZERO
		for packed in plan.scenes:
			var state=packed.get_state()
			for i in state.get_node_property_count(0):
				if state.get_node_property_name(0,i)==&"metadata/animate_stage":size=state.get_node_property_value(0,i)
		return {"scenes":plan.scenes,"size":size}
	var area:Rect2
	var node
	if plan.mode=="vector":
		area=vector_area(plan.doc)
		node=Adapter.svg_tree(plan.path,plan.doc)
		if portable:
			node.svg_source.file="res://"+SOURCE
			node.svg_source.erase("source_key")
	else:
		var built=Adapter.build(plan)
		if built.is_empty():return {}
		node=built[0]
		area=Rect2(plan.pixels.get("origin",Vector2.ZERO),plan.pixels.size)
	var root:=Node2D.new()
	root.name="Figure"
	root.set_meta("atelier_group",true)
	root.set_meta("atelier_document_size",area.size)
	root.position=-area.position
	var skeleton:=Skeleton2D.new()
	skeleton.name="Skeleton2D"
	root.add_child(skeleton)
	root.add_child(node)
	for child in root.find_children("*","",true,false):child.owner=root
	var scene:=PackedScene.new()
	var result:=scene.pack(root)
	root.free()
	return {"scenes":[scene],"size":area.size} if result==OK else {}

func target(relative:String)->String:
	var path:=staging.path_join(relative)
	var dir:=path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		if DirAccess.make_dir_recursive_absolute(dir)!=OK:return ""
		var chain:Array[String]=[]
		while dir.begins_with(staging+"/") and not written.has(dir):
			chain.push_front(dir)
			dir=dir.get_base_dir()
		written.append_array(chain)
	written.append(path)
	return path

func copy(source:String,relative:String)->bool:
	var dest:=target(relative)
	return dest!="" and DirAccess.copy_absolute(ProjectSettings.globalize_path(source),dest)==OK

func write_file(relative:String,data:String)->bool:
	var dest:=target(relative)
	if dest=="":return false
	var out:=FileAccess.open(dest,FileAccess.WRITE)
	if not out:return false
	var ok:=out.store_string(data)
	out.close()
	return ok

func copy_plugin()->bool:
	# Restrict the portable project to the installed Atelier code and license.
	# Never copy the host project's addons, editor cache, scripts or settings.
	for file in ["plugin.cfg","plugin.gd","LICENSE.txt"]:
		if not copy(ADDON.path_join(file),"addons/atelier/"+file):return false
	if FileAccess.file_exists(ADDON+"/plugin.gd.uid") and not copy(ADDON+"/plugin.gd.uid","addons/atelier/plugin.gd.uid"):return false
	for sub in ["editor","editor/animate","runtime","runtime/motion","runtime/playback"]:
		var base:=ADDON.path_join(sub)
		for file in DirAccess.get_files_at(base):
			if not (file.ends_with(".gd") or file.ends_with(".gd.uid") or file in ["blink.tres","hold.tres"]):continue
			if not copy(base.path_join(file),"addons/atelier/"+sub+"/"+file):return false
	return true

func save_project(title:String,main:String,dimensions:Vector2,plan:Dictionary)->bool:
	if not copy_plugin():return false
	if plan.mode=="vector" and (not write_file("source/.gdignore","") or not copy(plan.path,SOURCE)):return false
	var cfg:=ConfigFile.new()
	cfg.set_value("application","config/name","Atelier · "+title)
	cfg.set_value("application","run/main_scene","res://"+main)
	cfg.set_value("application","config/features",PackedStringArray(["4.7"]))
	cfg.set_value("editor_plugins","enabled",PackedStringArray(["res://addons/atelier/plugin.cfg"]))
	cfg.set_value("rendering","renderer/rendering_method","gl_compatibility")
	cfg.set_value("display","window/stretch/mode","canvas_items")
	var scale:=minf(1.0,minf(1100.0/dimensions.x,760.0/dimensions.y))
	cfg.set_value("display","window/size/viewport_width",ceili(dimensions.x))
	cfg.set_value("display","window/size/viewport_height",ceili(dimensions.y))
	cfg.set_value("display","window/size/window_width_override",maxi(1,roundi(dimensions.x*scale)))
	cfg.set_value("display","window/size/window_height_override",maxi(1,roundi(dimensions.y*scale)))
	return write_file(".gitignore",".godot/\n") and write_file("project.godot","config_version=5\n\n"+cfg.encode_to_text())

func failed()->Dictionary:
	var last=written.back() if written else staging
	# Roll back only paths this invocation created under its staging directory.
	written.reverse()
	for path in written:
		if path.begins_with(staging+"/"):DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(staging)
	return {"error":L10n.pair("Не удалось записать документ. Проверьте папку и свободное место.","Could not save the document. Check the folder and available space.")+" · "+last.get_file()}

func create(plan:Dictionary,folder:String="")->Dictionary:
	written.clear()
	var portable:=folder!=""
	if portable and not project_parent_ok(folder):
		return {"error":L10n.pair("Выберите папку вне других проектов Godot.","Choose a folder outside other Godot projects.")}
	var data:=build(plan,portable)
	var size:Vector2=data.get("size",Vector2.ZERO)
	if data.is_empty() or not size.is_finite() or size.x<=0 or size.y<=0 or (portable and maxf(size.x,size.y)>65536):
		return {"error":L10n.pair("Не удалось определить размер рисунка.","Unable to determine artwork dimensions.")}
	var dir:=folder.simplify_path() if portable else HOME
	var base:=name_for(plan.path)
	var title:=base
	var suffix:=1
	while DirAccess.dir_exists_absolute(dir.path_join(title)) or FileAccess.file_exists(dir.path_join(title)) or dir.path_join(title).path_join(title+".tscn") in EditorInterface.get_open_scenes():
		suffix+=1
		title=base+"_"+str(suffix)
	var dest:=dir.path_join(title)
	staging=dir.path_join(".atelier-"+Resource.generate_scene_unique_id()+"-"+str(Time.get_ticks_usec()))
	if DirAccess.make_dir_recursive_absolute(dir)!=OK or DirAccess.make_dir_absolute(staging)!=OK:
		return {"error":L10n.pair("Нет доступа к папке.","Cannot create the document folder.")}
	var names:=PackedStringArray()
	for i in data.scenes.size():
		var filename:=title+("_%02d"%(i+1) if i else "")+".tscn"
		names.append(filename)
	if plan.mode=="animate" and not plan.get("library",{}).is_empty():
		if not Catalog.save(self,plan.library,"res://" if portable else dest,data.scenes,names,plan.get("symbol","")):return failed()
	else:
		for i in data.scenes.size():
			if ResourceSaver.save(data.scenes[i],target(names[i]))!=OK:return failed()
	if portable and not save_project(title,names[0],size,plan):return failed()
	# Indexers can briefly hold a new Windows project open after the last
	# file closes. Retry the directory rename, never an existing destination.
	for delay in [0,30,80,160,320]:
		if delay:OS.delay_msec(delay)
		if DirAccess.dir_exists_absolute(dest) or FileAccess.file_exists(dest):break
		if DirAccess.rename_absolute(staging,dest)==OK:
			return {"path":dest.path_join(names[0]),"folder":dest,"names":names,"size":size}
		if OS.get_name()!="Windows":break
	return failed()
