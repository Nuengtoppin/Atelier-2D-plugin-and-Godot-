@tool
extends RefCounted
const L10n=preload("localization.gd")
const Actor=preload("../runtime/actor.gd")
const Param=preload("../runtime/parameter.gd")

const Channels=preload("../runtime/motion/channels.gd")

static func published(figure,id):
	var source=figure.scene_file_path
	var path=source.get_basename()+"Animations.tres"
	if source=="" or not FileAccess.file_exists(path):return false
	var lib=ResourceLoader.load(path,"",ResourceLoader.CACHE_MODE_IGNORE)
	return lib is AnimationLibrary and lib.get_meta("atelier_source","")==source and lib.has_animation(id)

# Subdivide each curve span independently of the playback FPS. Check the
# quarters as well as the centre, which can miss an S curve completely.
static func refine(anim,index,channel,left,right,tolerance,depth=0):
	if depth>=14 or right-left<0.00004:return
	var a=float(Channels.sample(channel,left))
	var b=float(Channels.sample(channel,right))
	for u in [0.25,0.5,0.75]:
		var t=lerpf(left,right,u)
		if absf(float(Channels.sample(channel,t))-lerpf(a,b,u))<=tolerance:continue
		var mid=(left+right)*0.5
		refine(anim,index,channel,left,mid,tolerance,depth+1)
		anim.track_insert_key(index,mid,float(Channels.sample(channel,mid)))
		refine(anim,index,channel,mid,right,tolerance,depth+1)
		return

static func bake(anim,index,channel,node):
	var times=channel["keys"].keys()
	times.sort()
	# A zero key transition holds the prior value until the next key.
	if times[0]>0:anim.track_insert_key(index,0,node.value,0.0)
	for i in times.size():
		var t=times[i]
		var mode=channel.get("transitions",{}).get(t,"linear")
		anim.track_insert_key(index,t,float(Channels.sample(channel,t)),0.0 if mode is String and mode=="hold" else 1.0)
		if i+1==times.size() or (mode is String and mode in ["linear","hold"]):continue
		var end=times[i+1]
		var tolerance=maxf(0.000001,absf(channel["keys"][end]-channel["keys"][t])*0.00005)
		var left=t
		if mode is Curve:
			for j in mode.point_count:
				var x=mode.get_point_position(j).x
				if x<=0 or x>=1:continue
				var knot=lerpf(t,end,x)
				refine(anim,index,channel,left,knot,tolerance)
				anim.track_insert_key(index,knot,float(Channels.sample(channel,knot)))
				left=knot
		refine(anim,index,channel,left,end,tolerance)
	return true

# The companion scene is created once. Only the selected animation and RESET
# change on subsequent exports, so game-side scene edits remain intact.
static func publish(figure,bank,clip):
	var source=figure.scene_file_path
	var library_path=source.get_basename()+"Animations.tres"
	var scene_path=source.get_basename()+"Native.tscn"
	if ["/",":",",","[","]"].any(func(c):return c in bank) or bank=="RESET" or bank.is_empty():
		return L10n.pair("Выберите другое имя клипа (без / : , [ ] и RESET).","Rename the clip (avoid / : , [ ] and RESET).")
	var lib=AnimationLibrary.new()
	if FileAccess.file_exists(library_path):
		var old=ResourceLoader.load(library_path,"",ResourceLoader.CACHE_MODE_IGNORE)
		if not old is AnimationLibrary or old.get_meta("atelier_source","")!=source:
			return L10n.pair("Файл занят: ","File already in use: ")+library_path
		lib=old
	elif FileAccess.file_exists(scene_path):
		return L10n.pair("Файл занят: ","File already in use: ")+scene_path
	lib.set_meta("atelier_source",source)
	var animation=Animation.new()
	animation.length=clip.duration
	animation.step=1.0/clip.get("fps",24.0)
	animation.resource_name=bank
	var sources=Param.source_map(figure)
	var skipped=clip.get("tracks",{}).size()
	for channel in clip.get("channels",[]):
		if channel.kind!="parameter":
			skipped+=1
			continue
		if channel["keys"].is_empty():continue
		var node=figure.get_node_or_null(channel.path)
		var id=str(node.get_meta(Param.ID,"")) if node is Param.Shared else ""
		var path=NodePath(".:parameters/"+id)
		if id=="" or sources.get(id)!=node or "/" in id or ":" in id or animation.find_track(path,Animation.TYPE_VALUE)!=-1:
			return L10n.pair("Проверьте источник параметра: ","Check parameter source: ")+str(channel.path)
		var track=animation.add_track(Animation.TYPE_VALUE)
		animation.track_set_path(track,path)
		if not bake(animation,track,channel,node):return error_string(ERR_INVALID_DATA)
	if not animation.get_track_count():
		return L10n.pair("Нужны ключи общих параметров на временной шкале.","Add time keys for shared parameters first.")
	if lib.has_animation(bank):lib.remove_animation(bank)
	if lib.has_animation("RESET"):lib.remove_animation("RESET")
	if lib.add_animation(bank,animation)!=OK:return error_string(ERR_INVALID_DATA)
	# Native AnimationTree uses RESET when a branch lacks a channel.
	var reset=Animation.new()
	for name in lib.get_animation_list():
		var a=lib.get_animation(name)
		for i in a.get_track_count():
			var path=a.track_get_path(i)
			var node=sources.get(str(path).trim_prefix(".:parameters/"))
			if not node is Param.Shared or reset.find_track(path,Animation.TYPE_VALUE)!=-1:continue
			var index=reset.add_track(Animation.TYPE_VALUE)
			reset.track_set_path(index,path)
			reset.track_insert_key(index,0,float(node.domain[1]))
	lib.add_animation("RESET",reset)
	var err=ResourceSaver.save(lib,library_path)
	if err!=OK:return error_string(err)
	EditorInterface.get_resource_filesystem().update_file(library_path)
	var saved=ResourceLoader.load(library_path,"",ResourceLoader.CACHE_MODE_REPLACE)
	if not saved:return error_string(ERR_FILE_CORRUPT)
	if not FileAccess.file_exists(scene_path):
		var actor=Actor.new()
		actor.name="Actor"
		actor.native_parameters=true
		var linked=load(source).instantiate()
		linked.name="Figure"
		actor.add_child(linked)
		linked.owner=actor
		var player=AnimationPlayer.new()
		player.name="AnimationPlayer"
		player.add_animation_library("",saved)
		actor.add_child(player)
		player.owner=actor
		var packed=PackedScene.new()
		err=packed.pack(actor)
		if err==OK:err=ResourceSaver.save(packed,scene_path)
		actor.free()
		if err!=OK:return error_string(err)
		EditorInterface.get_resource_filesystem().update_file(scene_path)
	var note=L10n.pair(" · пропущены другие дорожки: "," · other tracks skipped: ")+str(skipped) if skipped else ""
	return L10n.pair("Опубликовано · ","Published · ")+bank+note+"\n"+scene_path+"\n"+library_path
