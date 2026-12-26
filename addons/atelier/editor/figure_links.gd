@tool
extends RefCounted
# Derived navigation only. No scene nodes or z indices are changed here.
const Param=preload("../runtime/parameter.gd")
const Art=preload("../runtime/art.gd")
const Layer=preload("../runtime/layer.gd")
const Controller=preload("../runtime/motion/controller.gd")
const L=preload("localization.gd")

var links={}
var clips={}
var sources={}

func index_figure(root):
	if sources.has(root):return
	sources[root]=Param.source_map(root)
	var by_id={}
	var motor
	for n in root.find_children("*","",true,false):
		if n is Controller and n.get_parent()==root:motor=n
		if n.has_meta(Controller.UID):by_id[str(n.get_meta(Controller.UID))]=n
	if not motor:return
	for name in motor.clips:
		var clip=motor.clips[name]
		for channel in clip.get("channels",[]):
			add_clip(root,channel.get("path",""),name)
		for action in clip.get("actions",{}).values():
			for link in action.get("links",[]):
				if link.begins_with("node:"):add_clip(root,link.get_slice(":",1),name)
		for track in clip.get("tracks",{}).values():
			var node=by_id.get(str(track.get("id","")))
			if node:add_clip(root,root.get_path_to(node),name)

func add_clip(root,path,name):
	if str(path)=="" or str(path).begins_with("/"):return
	var target=root.get_node_or_null(path)
	if not target or (target!=root and not root.is_ancestor_of(target)):return
	if not clips.has(target):clips[target]=[]
	if not clips[target].has(name):clips[target].append(name)

func collect(rows):
	links.clear()
	clips.clear()
	sources.clear()
	for row in rows:
		var n=row[0]
		var result={}
		links[n]=result
		var root=Param.figure_for(n)
		if not root:continue
		index_figure(root)
		if n is Layer:
			if is_instance_valid(n.driver):result[n.driver]=str(n.driver.name)
			if n.field:
				result["weights"]=L.pair("Сетка и веса","Mesh weights")
				for id in n.field.maps:
					var bone=sources[root].get(id)
					if bone is Bone2D:result[bone]=str(bone.name)
		# Inherit bindings before aggregating siblings. A folder's own rig
		# affects its children, while a sibling's controller does not.
		if row[1]:
			for key in links[row[1]]:
				if key is Bone2D or (key is String and key=="weights"):
					result[key]=links[row[1]][key]
		if n is Art:
			if n.warp:result["warp"]="Warp"
			if n.effects:result["fx"]=L.pair("Влияния","Influences")
			if n.surface_target:result["surface"]=L.pair("Поверхность","Surface")
			if n.slide_guide:result["slide"]=L.pair("Шов","Slide")
			for token in n.parameters:
				var source=sources[root].get(token)
				var p=n.parameters[token]
				var title=source.parameter_title if source is Param.Shared else (str(source.name) if source else str(token))
				var marks={}
				for track in p.get("tracks",{}).values():
					for k in track:marks[k]=true
				for channel in p.get("channels",{}).values():
					for k in channel.get("samples",{}):marks[k]=true
				result[source if source else "keys"]=title+"  ◆ "+str(marks.size())
		for target in result.keys()+[n]:
			for name in clips.get(target,[]):result["clip:"+name]="▶ "+name
	# Parent rows are a union of their children, never another draw list.
	for i in range(rows.size()-1,-1,-1):
		var row=rows[i]
		if row[1]:links[row[1]].merge(links[row[0]])

func matches(n,query):
	for title in links.get(n,{}).values():
		if title.to_lower().contains(query):return true
	return false
