@tool
extends RefCounted
## Source identity and local shape data shared by initial import and reimport.
const Shape=preload("../runtime/shape.gd")
const Diff=preload("source_diff.gd")

const PATHS="atelier_svg_sources"

# Keep a new token per relink so a native Undo can resolve the previous
# source. External filenames are labels only, never relative file lookups.
static func set_source(meta:Dictionary,path:String):
	var local=ProjectSettings.localize_path(path)
	if local.begins_with("res://"):
		meta.file=local
		meta.erase("source_key")
		return
	meta.file=local.get_file()
	if meta.has("source_key") and resolve(meta)==local:return
	var key=ResourceUID.id_to_text(ResourceUID.create_id()).trim_prefix("uid://")
	meta.source_key=key
	if Engine.is_editor_hint():
		EditorInterface.get_editor_settings().set_project_metadata(PATHS,key,local)

static func resolve(meta:Dictionary)->String:
	if not meta.has("source_key"):return meta.get("file","")
	if not Engine.is_editor_hint():return ""
	return EditorInterface.get_editor_settings().get_project_metadata(PATHS,meta.source_key,"")

static func create(path,doc={}):
	var meta={"version":2,"id":Resource.generate_scene_unique_id(),"items":{},
		"group_labels":doc.get("group_labels",{}).duplicate(true),
		"shape_labels":doc.get("shape_labels",{}).duplicate(true),
		"hidden_groups":doc.get("hidden_groups",{}).duplicate(true),
		"hidden_shapes":doc.get("hidden_shapes",{}).duplicate(true),
		"opacity":doc.get("opacity",1.0),"partial":doc.get("partial",false),
		"group_opacity":doc.get("group_opacity",{}).duplicate(),
		"shape_opacity":doc.get("shape_opacity",{}).duplicate(),
		"order":doc.get("shapes",[]).map(func(a):return a.svg_id),
		"warnings":doc.get("warnings",PackedStringArray()).duplicate()}
	set_source(meta,path)
	return meta

static func register_shape(meta,art,s):
	s.ensure_ids()
	var uid=Resource.generate_scene_unique_id()
	meta.items[s.svg_id]={"id":uid,"base":Diff.signature(s),"points":s.point_ids.duplicate(),"auto":s.has_meta("generated_svg_id"),"split":s.has_meta("generated_split_id")}
	art.modulate.a=meta.get("shape_opacity",{}).get(s.svg_id,1.0)
	var shapes=[s]
	# The normal node picker, pose tracks and deformation tools can now
	# address each subpath. The first path owns the shared SVG paint.
	if not s.compound_curves.is_empty():
		var main=s.duplicate()
		var empty:Array[Curve2D]=[]
		main.compound_curves=empty
		main.compound_closed=PackedByteArray()
		main.compound_owner=main.svg_id
		shapes[0]=main
		for i in s.compound_curves.size():
			var part=Shape.new()
			part.svg_id=s.svg_id+" · "+str(i+2)
			part.compound_owner=s.svg_id
			part.curve=s.compound_curves[i]
			part.closed=bool(s.compound_closed[i])
			part.matrix=s.matrix
			part.layers=s.layers
			part.fill=Color.TRANSPARENT
			part.stroke=Color.TRANSPARENT
			part.ensure_ids()
			shapes.append(part)
	art.document={"shapes":shapes,"source_id":meta.id,"item_id":uid}
