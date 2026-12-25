@tool
extends RefCounted
const L10n = preload("localization.gd")

const Art=preload("../runtime/art.gd")
const Layer=preload("../runtime/layer.gd")
const Controller=preload("../runtime/motion/controller.gd")
const Playback=preload("../runtime/playback/player.gd")
var error=""
var output
var reused={}
var frame=PackedInt32Array()
var local=Transform2D.IDENTITY
var transform=Transform2D.IDENTITY

func add(cmd):
	var digest=hash(cmd)
	if not reused.has(digest):reused[digest]=[]
	for i in reused[digest]:
		if output.commands[i]==cmd:
			frame.append(i)
			return
	var idx=output.commands.size()
	frame.append(idx)
	reused[digest].append(idx)
	output.commands.append(cmd)

func draw_set_transform_matrix(xf):
	transform=local*xf

func draw_colored_polygon(points,color):
	add([0,transform,points,color])

func draw_polyline(points,color,width,aa):
	add([1,transform,points,color,width,aa])

func shade_triangles(indices,points,colors):
	add([2,transform,points,colors,indices])

func draw_texture(_texture,_p):
	error=L10n.t("Растровые вставки пока не запекаются.")

func validate(group):
	if not is_instance_valid(group) or not group.is_inside_tree():return L10n.t("Выберите Figure.")
	if group.get_script()!=null:return L10n.t("Для экспорта нужна обычная группа без пользовательского скрипта.")
	for n in group.find_children("*","",true,false):
		if n is Controller:continue
		if n is Art.Param.Shared:return L10n.t("В сцене есть общий параметр: экспорт временного клипа с ним пока не поддержан. Используйте игровой ресурс Atelier.")
		if not n is Node2D or (n.get_script()!=null and not (n is Layer)):return L10n.t("Сторонний узел · ")+str(n.name)
		if not n is Layer and not n is Skeleton2D and not n is Bone2D and n.get_class()!="Node2D":return L10n.t("Неподдерживаемый тип · ")+n.get_class()
		if n.y_sort_enabled or n.show_behind_parent or n.material or n.modulate!=Color.WHITE or n.self_modulate!=Color.WHITE or n.clip_children!=CanvasItem.CLIP_CHILDREN_DISABLED:return L10n.t("Проверьте материал или сортировку · ")+str(n.name)
		if not n is Art:continue
		if n.line_preview or n.preview_key or n.relief_preview:return L10n.t("Сначала завершите жест.")
		for s in n.document.get("shapes",[]):
			if n.dynamic(s):return L10n.t("Живой мягкий контур требует отдельного расчёта · ")+str(n.name)
			if not s.png.is_empty():return L10n.t("Растровые вставки пока не запекаются.")
	return ""

func bake(group,ids,fps,progress=Callable()):
	error=validate(group)
	if error!="":return null
	if fps<=0 or ids.is_empty():
		error=L10n.t("Выберите временной клип.")
		return null
	var viewport=SubViewport.new()
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	group.get_tree().root.add_child(viewport)
	var copy=group.duplicate(Node.DUPLICATE_SCRIPTS|Node.DUPLICATE_GROUPS)
	copy.transform=Transform2D.IDENTITY
	viewport.add_child(copy)
	copy.process_mode=Node.PROCESS_MODE_DISABLED
	var motor=null
	var arts=[]
	var layers=[]
	var order=0
	for n in copy.find_children("*","",true,false):
		if n is Controller:motor=n
		if n is Layer:layers.append(n)
		if not n is Art or not n.is_visible_in_tree():continue
		var z=n.z_index
		var parent=n
		while parent.z_as_relative and parent.get_parent()!=copy:
			parent=parent.get_parent()
			z+=parent.z_index
		arts.append([z,order,n])
		order+=1
	arts.sort_custom(func(a,b):return a[0]<b[0] if a[0]!=b[0] else a[1]<b[1])
	if arts.is_empty() or not motor:error=L10n.t("В группе нет рисунков или AtelierMotion.")
	output=Playback.new()
	output.name="AtelierPlayback"
	reused.clear()
	for id in ids:
		if error!="":break
		if not motor.clips.has(id):
			error=L10n.t("Нет клипа ")+id
			break
		var clip=motor.clips[id]
		if clip.tracks.is_empty() or clip.tracks.values().any(func(t):return t.source!="time"):
			error=L10n.t("Выберите клип с ключами времени. Для XY оставьте живой контроллер.")
			break
		var steps=maxi(1,ceili(clip.duration*fps))
		var frames=[]
		for i in steps+1:
			if not motor.seek(id,clip.duration*i/steps) or motor.message!="":
				error=motor.message if motor.message!="" else L10n.t("Ошибка клипа.")
				break
			for n in layers:
				if n.field:n.update_skin()
				if n is Art:n.refresh_values()
			frame=PackedInt32Array()
			for entry in arts:
				var art=entry[2]
				local=art.global_transform
				art.render_to(self)
				if art.seam_warning!="" or art.clip_warning!="":
					error=str(art.name)+" · "+art.seam_warning+art.clip_warning
					break
			if error!="":break
			frames.append(frame)
			if progress.is_valid() and i%8==0:
				if not progress.call(i,steps):
					error=L10n.t("Запекание отменено.")
					break
				await viewport.get_tree().process_frame
		output.sequences[id]={"duration":clip.duration,"frames":frames}
	if error=="":
		output.autoplay=ids[0]
		output.speed=motor.speed
		output.repeat=motor.repeat
	var packed=PackedScene.new()
	if error=="" and packed.pack(output)!=OK:error=L10n.t("Не удалось собрать сцену.")
	output.free()
	viewport.free()
	return packed if error=="" else null

