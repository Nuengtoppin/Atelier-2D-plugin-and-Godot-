@tool
extends RefCounted
const L10n=preload("localization.gd")
const Actor=preload("../runtime/actor.gd")
const Param=preload("../runtime/parameter.gd")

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
		var times=channel["keys"].keys()
		times.sort()
		# Atelier holds the saved pose until the first authored key.
		if times[0]>0:
			animation.track_insert_key(track,0,node.value,0.0)
		for t in times:
			animation.track_insert_key(track,t,float(channel["keys"][t]))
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
