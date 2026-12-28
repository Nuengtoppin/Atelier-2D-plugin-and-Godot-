@tool
extends RefCounted
const L10n = preload("localization.gd")

const Diff=preload("source_diff.gd")
const Reader=preload("importer.gd")
const SceneLink=preload("scene_link.gd")
const Art=preload("../runtime/art.gd")
const Layer=preload("../runtime/layer.gd")
const Contour=preload("contour.gd")
static var Names={"fill":L10n.t("заливка"),"stroke":L10n.t("штрих"),"width":L10n.t("толщина"),"geometry":L10n.t("форма"),"matrix":L10n.t("трансформация"),
	"fill_gradient":L10n.pair("градиент заливки","fill gradient"),"stroke_gradient":L10n.pair("градиент штриха","stroke gradient"),
	"even_odd":L10n.pair("правило заливки","fill rule"),"line_style":L10n.pair("стиль штриха","stroke style")}
var host
var panel=VBoxContainer.new()
var bar=HBoxContainer.new()
var sources=OptionButton.new()
var report=TextEdit.new()
var dialog=EditorFileDialog.new()
var accept=Button.new()
var candidate=""
var stamp=""
const Matcher=preload("correspondence.gd")
var matcher=Matcher.new()
var window=ConfirmationDialog.new()
var choices=MenuButton.new()
var tasks={}
var links={}
var active_id=""
var current_hash=""
var status=Label.new()

func edit_match(index):
	active_id=tasks.keys()[index]
	var pair=tasks[active_id]
	matcher.begin(pair[0],pair[1])
	if links.has(active_id):matcher.pairs=links[active_id].duplicate()
	window.title=L10n.t("Точки · ")+active_id+L10n.t("     Слева — сцена, справа — SVG")
	window.popup_centered(Vector2i(760,480))
	show_count()

func show_count():
	status.text=L10n.t("Пар %d    ·    Без пары слева %d    ·    Новых справа %d")%[matcher.pairs.size(),Contour.count(matcher.old)-matcher.pairs.size(),Contour.count(matcher.fresh)-matcher.pairs.size()]

func confirm_pairs():
	if not tasks.has(active_id):return
	links[active_id]=matcher.pairs.duplicate()
	preview(candidate,true)

func setup(plugin):
	host=plugin
	panel.add_child(bar)
	sources.fit_to_longest_item=false
	sources.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sources.custom_minimum_size.x=150
	sources.item_selected.connect(func(_i):invalidate())
	bar.add_child(sources)
	for title in [L10n.t("Обновить SVG"),L10n.t("Другой SVG…")]:
		var btn=Button.new()
		btn.text=title
		bar.add_child(btn)
		if title==L10n.t("Обновить SVG"):btn.pressed.connect(read_current)
		else:btn.pressed.connect(func():dialog.popup_centered_ratio(0.7))
	choices.text=L10n.t("Точки…")
	choices.disabled=true
	bar.add_child(choices)
	choices.get_popup().id_pressed.connect(edit_match)
	panel.add_child(window)
	window.ok_button_text=L10n.t("Проверить пары")
	var box=VBoxContainer.new()
	window.add_child(box)
	var info=Label.new()
	info.text=L10n.t("ЛКМ по старой точке, затем по новой. ПКМ снимает пару. Сохраняйте порядок обхода.")
	box.add_child(info)
	matcher.size_flags_vertical=Control.SIZE_EXPAND_FILL
	box.add_child(matcher)
	box.add_child(status)
	matcher.edited.connect(show_count)
	window.confirmed.connect(confirm_pairs)
	accept.text=L10n.t("Применить")
	accept.disabled=true
	bar.add_child(accept)
	accept.pressed.connect(apply)
	var cancel=Button.new()
	cancel.text=L10n.t("Отмена")
	cancel.pressed.connect(invalidate)
	bar.add_child(cancel)
	report.editable=false
	report.custom_minimum_size.y=116
	report.size_flags_vertical=Control.SIZE_EXPAND_FILL
	panel.add_child(report)
	dialog.file_mode=EditorFileDialog.FILE_MODE_OPEN_FILE
	dialog.access=EditorFileDialog.ACCESS_FILESYSTEM
	dialog.filters=PackedStringArray(["*.svg ; SVG"])
	dialog.file_selected.connect(preview)
	panel.add_child(dialog)
	host.workspace.add_page(panel,L10n.t("Импорт"))
	panel.visibility_changed.connect(func():
		if panel.is_visible_in_tree():
			host.workspace.stop()
			refresh()
		else:invalidate())
	plugin.scene_changed.connect(func(_n):
		if panel.is_visible_in_tree():refresh.call_deferred())

func close():
	host.workspace.pages.remove_child(panel)
	panel.queue_free()

const Manifest=preload("svg_manifest.gd")

func manifest(path,doc={}):
	return Manifest.create(path,doc)

func register_shape(meta,art,s):
	Manifest.register_shape(meta,art,s)

func invalidate():
	window.hide()
	tasks.clear()
	links.clear()
	choices.disabled=true
	choices.get_popup().clear()
	stamp=""
	candidate=""
	accept.disabled=true
	report.text=L10n.t("Выберите источник и нажмите «Обновить SVG» или укажите другую версию файла.")

func current():
	if sources.selected<0:return null
	var n=sources.get_item_metadata(sources.selected)
	var scene=EditorInterface.get_edited_scene_root()
	return n if scene and is_instance_valid(n) and scene.is_ancestor_of(n) else null

# Resolve the exact source ID for an Art, including an artist-moved layer.
# For a source folder choose its nearest ancestor, never the outermost SVG.
func source_for(chosen):
	var scene=EditorInterface.get_edited_scene_root()
	if not is_instance_valid(chosen) or not is_instance_valid(scene) or (chosen!=scene and chosen.owner!=scene) or SceneLink.root(chosen,scene):return null
	if chosen is Art:
		var id=chosen.document.get("source_id","")
		if id=="":return null
		var matches=scene.find_children("*","Node2D",true,false).filter(func(n):return n is Layer and n.owner==scene and not SceneLink.root(n,scene) and n.svg_source.get("id","")==id)
		return matches[0] if matches.size()==1 else null
	var n=chosen
	while is_instance_valid(n) and n!=scene:
		if n is Layer and not n.svg_source.is_empty():return n
		n=n.get_parent()
	return null

func refresh():
	var preferred=source_for(host.chosen)
	var previous=current()
	if not is_instance_valid(preferred):preferred=previous
	invalidate()
	sources.clear()
	var scene=EditorInterface.get_edited_scene_root()
	if not scene:return
	for n in scene.find_children("*","Node2D",true,false):
		if n is Layer and not n.svg_source.is_empty() and n.owner==scene and not SceneLink.root(n,scene):
			var i=sources.item_count
			sources.add_item(str(scene.get_path_to(n))+" · "+n.svg_source.file.get_file())
			sources.set_item_metadata(i,n)
			sources.set_item_tooltip(i,Manifest.resolve(n.svg_source))
			if n==preferred:sources.select(i)
	if sources.item_count==0:report.text=L10n.t("Нет источника. Импортируйте SVG через «Создать» или библиотеку. Старые сцены без снимка исходника не перезаписываются.")

	var unit=current()
	if unit and not unit.svg_source.get("warnings",PackedStringArray()).is_empty():
		report.text+=L10n.t("\n\nПредупреждения при импорте:\n")+"\n".join(unit.svg_source.warnings)

func read_current():
	var unit=current()
	if not unit:
		refresh()
		return
	var file=Manifest.resolve(unit.svg_source)
	if file=="" or not FileAccess.file_exists(file):
		invalidate()
		report.text=L10n.pair("Источник недоступен. Выберите «Другой SVG…» для привязки файла · ","Source unavailable. Use Other SVG… to relink the file · ")+str(unit.svg_source.file)
		return
	preview(file)

func preview(file,keep=false):
	var saved=links.duplicate(true) if keep and current_hash==FileAccess.get_sha256(file) else {}
	invalidate()
	links=saved
	current_hash=FileAccess.get_sha256(file)
	candidate=ProjectSettings.localize_path(file)
	var unit=current()
	if not unit:return
	var p=plan(unit,ProjectSettings.localize_path(file))
	report.text=p.message
	for id in tasks:choices.get_popup().add_item(id,choices.get_popup().item_count)
	choices.disabled=tasks.is_empty()
	if not p.get("ok",false):return
	candidate=ProjectSettings.localize_path(file)
	stamp=p.stamp
	accept.disabled=false

func apply():
	var unit=current()
	if not unit or stamp.is_empty():return
	if not host.workspace.layers.guard("import") or host.workspace.layers.protected(unit,true):
		report.text=L10n.t("Источник или его слой защищён либо открыт черновик. Сначала завершите правку и снимите замок.")
		return
	var p=plan(unit,candidate)
	if p.get("stamp","")!=stamp:
		var file=candidate
		preview(file)
		report.text=L10n.t("Файл или сцена изменились. Проверьте новую сводку.\n")+report.text
		return
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Обновить SVG · ")+str(unit.name),UndoRedo.MERGE_DISABLE,unit)
	for row in p.updates:
		for prop in row[1]:
			h.add_do_property(row[0],prop,row[1][prop])
			h.add_undo_property(row[0],prop,row[0].get(prop))
	var folder_nodes=p.folders.duplicate()
	for row in p.new_folders:
		var group=host.item(p.meta.group_labels.get(row[0],row[0].get_file()),null)
		group.set_meta("atelier_svg_folder",row[0])
		group.modulate.a=p.meta.group_opacity.get(row[0],1.0)
		group.visible=not p.meta.hidden_groups.get(row[0],false)
		var parent=folder_nodes[row[1]]
		folder_nodes[row[0]]=group
		h.add_do_method(host,"attach",parent,group,EditorInterface.get_edited_scene_root())
		h.add_do_reference(group)
		h.add_undo_method(parent,"remove_child",group)
	for row in p.additions:
		var shape=row[1]
		var art=host.item(p.meta.shape_labels.get(shape.svg_id,shape.svg_id),null,true)
		art.visible=not p.meta.hidden_shapes.get(shape.svg_id,false)
		register_shape(p.meta,art,shape)
		var parent=folder_nodes[row[0]]
		h.add_do_method(host,"attach",parent,art,EditorInterface.get_edited_scene_root())
		h.add_do_reference(art)
		h.add_undo_method(parent,"remove_child",art)
	Manifest.set_source(p.meta,candidate)
	h.add_do_property(unit,"svg_source",p.meta)
	h.add_undo_property(unit,"svg_source",unit.svg_source)
	h.commit_action()
	refresh()
	report.text=L10n.t("Применено. Ctrl+Z отменяет всё обновление.\n")+p.message

# SVG paths have no per-anchor identifiers. Only carry point IDs across
# unambiguous edits with matching topology and unchanged anchor order.
func compatible(base,s,points):
	if s.closed!=base[0] or s.curve.point_count!=points.size() or base.size()!=1+points.size()*3:return false
	for i in points.size():
		var p=s.curve.get_point_position(i)
		var prev=base[1+i*3]
		if p.is_equal_approx(prev):continue
		var distance=p.distance_squared_to(prev)
		for j in points.size():
			if i==j:continue
			var other=base[1+j*3]
			if prev.is_equal_approx(other):continue
			if p.distance_squared_to(other)<=distance or prev.distance_squared_to(s.curve.get_point_position(j))<=distance:return false
	return true

func plan(unit,file):
	var reader=Reader.new()
	var incoming=reader.read(file)
	if incoming.is_empty() and unit.svg_source.get("partial",false):incoming=reader.read_partial(file)
	if incoming.is_empty():return {"message":reader.error}
	var scene=EditorInterface.get_edited_scene_root()
	if SceneLink.root(unit,scene) or unit.owner!=scene:return {"message":L10n.t("Связанный экземпляр: откройте исходную сцену.")}
	var meta=unit.svg_source.duplicate(true)
	var nodes={}
	var folders={"":unit}
	var notes=PackedStringArray(incoming.warnings)
	var updates=[]
	var additions=[]
	var new_folders=[]
	var snapshot=[unit.get_instance_id(),unit.svg_source,FileAccess.get_sha256(file)]
	var found=0
	var missing=false
	var weighted=false
	for n in scene.find_children("*","Node2D",true,false):
		if not n is Layer or n.owner!=scene or SceneLink.root(n,scene):continue
		if n!=unit and n.svg_source.get("id","")==meta.id:return {"message":L10n.t("Дублируется ID источника. Обновление запрещено.")}
		if unit.is_ancestor_of(n) and n.has_meta("atelier_svg_folder"):
			var key=n.get_meta("atelier_svg_folder")
			if folders.has(key):return {"message":L10n.t("Повтор ID папки ")+key}
			folders[key]=n
		if not n is Art or n.document.get("source_id","")!=meta.id:continue
		var token=n.document.get("item_id","")
		if token=="" or nodes.has(token) or n.owner!=scene:return {"message":L10n.t("Повтор ID рисунка или вложенная сцена. Обновление запрещено.")}
		nodes[token]=n
	var fresh={}
	for s in incoming.shapes:fresh[s.svg_id]=s
	var blocked_parts={}
	# A derived ordinal is only meaningful while the complete path matches.
	# A reordered, resized or explicitly renamed set must not transfer rig IDs.
	for id in meta.items:
		var prior=meta.items[id]
		if not prior.get("split",false):continue
		var part=fresh.get(id)
		if not part or not part.has_meta("generated_split_id") or not Diff.equal(Diff.signature(part).geometry,prior.base.geometry):
			blocked_parts[id.rsplit("__",true,1)[0]]=true
	for id in fresh:
		if fresh[id].has_meta("generated_split_id") and not meta.items.get(id,{}).get("split",false):
			blocked_parts[id.rsplit("__",true,1)[0]]=true
	var order=incoming.shapes.map(func(a):return a.svg_id)
	# Keep local artist stacking order. Source order is a diagnostic only,
	# not permission to move nodes or change z-index.
	var prior_order=meta.get("order",meta.items.keys())
	var common_before=prior_order.filter(func(k):return fresh.has(k))
	var common_after=order.filter(func(k):return meta.items.has(k))
	if common_before!=common_after:notes.append(L10n.t("Порядок SVG изменился. Локальный порядок рисунков сохранён."))
	for key in ["group_labels","hidden_groups"]:
		for item in incoming[key]:
			if meta.get(key,{}).has(item) and meta[key][item]!=incoming[key][item]:
				notes.append(L10n.t("Изменились имя или видимость SVG-папки ")+item+L10n.t(". Локальная настройка сохранена."))
	for key in folders:
		var old_opacity=float(meta.get("opacity",1.0) if key=="" else meta.get("group_opacity",{}).get(key,1.0))
		var next_opacity=float(incoming.opacity if key=="" else incoming.group_opacity.get(key,old_opacity))
		if is_equal_approx(old_opacity,next_opacity):continue
		var folder=folders[key]
		snapshot.append(folder.modulate)
		if not is_equal_approx(folder.modulate.a,old_opacity):
			notes.append(L10n.pair("Локальная непрозрачность сохранена · ","Kept local opacity · ")+str(folder.name))
		else:
			var tint=folder.modulate
			tint.a=next_opacity
			updates.append([folder,{"modulate":tint}])
			notes.append(L10n.pair("Обновить непрозрачность · ","Update opacity · ")+str(folder.name))
	for id in meta.items:
		var record=meta.items[id]
		var art=nodes.get(record.id)
		if not art:
			notes.append(L10n.t("Оставлен удалённым в сцене · ")+id)
			continue
		if not fresh.has(id):
			missing=true
			notes.append(L10n.t("Нет в SVG, оставлен в сцене · ")+id)
			continue
		var s=fresh[id]
		if record.auto or s.has_meta("generated_svg_id"):
			notes.append(L10n.t("Пропуск · нет явного SVG id · ")+id)
			continue
		found+=1
		if s.layers!=record.base.layers:
			notes.append(L10n.t("Контур ")+id+L10n.t(" перемещён в другую SVG-папку. Пропущен, чтобы сохранить привязки и локальную иерархию."))
			continue
		if (record.get("split",false) or s.has_meta("generated_split_id")) and blocked_parts.has(id.rsplit("__",true,1)[0]):
			notes.append(L10n.t("Пропуск ")+id+L10n.pair(" · изменился составной путь. Задайте отдельные ID в SVG.", " · compound path changed. Use separate IDs in the SVG."))
			continue
		for field in ["shape_labels","hidden_shapes"]:
			if meta.get(field,{}).has(id) and meta[field][id]!=incoming[field].get(id):
				notes.append(L10n.t("Изменились имя или видимость SVG-рисунка ")+id+L10n.t(". Локальная настройка сохранена."))
		var matches=art.document.shapes.filter(func(q):return q.svg_id==id)
		if matches.size()!=1:return {"message":L10n.t("Нарушена связь контура · ")+id}
		var old=matches[0]
		var local=Diff.signature(old)
		var src=Diff.signature(s)
		snapshot.append([art.get_instance_id(),local,old.point_ids,art.symbol_master])
		if art.symbol and not art.symbol_master:
			notes.append(L10n.t("Пропуск · связанный экземпляр ")+id)
			continue
		var topo=null
		var merged=old.duplicate()
		merged.curve=old.curve
		merged.point_ids=old.point_ids.duplicate()
		var changed=PackedStringArray()
		# Subpaths may now have their own pose and anchors. Their SVG ordinals
		# cannot be used to overwrite that rig after an external path edit.
		if not Diff.equal(src.compound_curves,record.base.get("compound_curves",[])) or not Diff.equal(src.compound_closed,record.base.get("compound_closed",[])):
			notes.append(L10n.pair("Подконтуры изменились · сохранены локальные кривые · ","Subpaths changed · local curves preserved · ")+id)
			continue
		var old_opacity=float(meta.get("shape_opacity",{}).get(id,1.0))
		var next_opacity=float(incoming.shape_opacity.get(id,1.0))
		if not is_equal_approx(old_opacity,next_opacity):
			snapshot.append(art.modulate)
			if not is_equal_approx(art.modulate.a,old_opacity):
				notes.append(L10n.pair("Локальная непрозрачность сохранена · ","Kept local opacity · ")+id)
			else:
				var tint=art.modulate
				tint.a=next_opacity
				updates.append([art,{"modulate":tint}])
				notes.append(L10n.pair("Обновить непрозрачность · ","Update opacity · ")+id)
		for field in Names:
			var prior=record.base.get(field,false if field=="even_odd" else ({} if field=="line_style" else []))
			if Diff.equal(src[field],prior):continue
			if Diff.equal(local[field],src[field]):
				record.base[field]=src[field]
				continue
			if not Diff.equal(local[field],prior):
				notes.append(L10n.t("Конфликт · ")+id+L10n.t(" · сохранена местная правка: ")+Names[field])
				continue
			if field=="geometry":
				if old.point_ids!=record.points or not compatible(record.base.geometry,s,old.point_ids):
					tasks[id]=[old,s]
					if not links.has(id):
						notes.append(L10n.t("Пропуск формы · ")+id+L10n.t(" · нажмите «Точки…» для ручного сопоставления"))
						continue
					merged.curve=s.curve
					topo=Matcher.map_points(old,merged,links[id])
					if topo is String:return {"message":id+" · "+topo}
					record.points=merged.point_ids.duplicate()
					snapshot.append(links[id])
					notes.append(L10n.t("Сопоставлено пар · ")+id+" · "+str(links[id].size()))
				merged.curve=s.curve
			else:merged.set(field,s.get(field))
			changed.append(Names[field])
			record.base[field]=src[field]
		if changed.is_empty():continue
		var targets=art.symbol_members() if art.symbol else [art]
		for target in targets:
			if target.owner!=scene or (target!=art and target.symbol_master):return {"message":L10n.t("Конфликт оригиналов · ")+id}
			if target!=art and host.workspace.layers.protected(target):return {"message":L10n.t("Связанный экземпляр защищён или скрыт · ")+id}
			var peer=target.document.shapes.filter(func(q):return q.svg_id==id)
			if peer.size()!=1 or peer[0].point_ids!=old.point_ids or not Diff.equal(Diff.signature(peer[0]),local):return {"message":L10n.t("Проверьте связанный экземпляр · ")+id}
			if not target.preview_key.is_empty() or not target.line_preview.is_empty():return {"message":L10n.t("Сначала завершите жест · ")+id}
			snapshot.append(target.get_instance_id())
			var changes=topo.prepare(target,merged) if topo else {"document":Contour.replace(target.document,merged)}
			if changes is String:return {"message":str(target.name)+" · "+changes+L10n.t(" Измените пары или исходный SVG.")}
			if old.compound_owner!="" and merged.matrix!=old.matrix and changes.has("document"):
				var siblings=changes.document.shapes.duplicate()
				for index in siblings.size():
					var part=siblings[index]
					if part.svg_id==id or part.compound_owner!=id:continue
					siblings[index]=part.duplicate()
					siblings[index].matrix=merged.matrix
				changes.document.shapes=siblings
			updates.append([target,changes])
			if target.skin_owner():weighted=true
		notes.append(L10n.t("Обновить · ")+id+" · "+", ".join(changed))
	if found==0:return {"message":L10n.t("Нет совпадающих явных ID. Изменений не будет.\n")+"\n".join(notes)}
	for s in incoming.shapes:
		if meta.items.has(s.svg_id):continue
		var key="" if s.layers.is_empty() else "/"+"/".join(s.layers)
		if missing:
			notes.append(L10n.t("Новый ID при исчезновении старого · проверьте переименование · ")+s.svg_id)
			continue
		if s.has_meta("generated_svg_id") or s.has_meta("generated_split_id"):
			notes.append(L10n.t("Пропуск новой детали · задайте явный самостоятельный ID · ")+s.svg_id)
			continue
		# Explicit SVG paths are independent from display names. Build only
		# genuinely new folders; never reparent an existing Art node.
		var parent_key=""
		var blocked=false
		for id in s.layers:
			parent_key+="/"+id
			if not folders.has(parent_key) and unit.svg_source.get("group_labels",{}).has(parent_key):
				notes.append(L10n.t("Пропуск нового элемента · исходная папка удалена или перемещена в сцене · ")+s.svg_id)
				blocked=true
				break
		if blocked:continue
		parent_key=""
		for id in s.layers:
			var child_key=parent_key+"/"+id
			if not folders.has(child_key):
				folders[child_key]=null
				new_folders.append([child_key,parent_key])
				notes.append(L10n.t("Добавление SVG-папки · ")+child_key)
			elif is_instance_valid(folders[child_key]):
				snapshot.append(folders[child_key].get_instance_id())
			parent_key=child_key
		additions.append([key,s])
		notes.append(L10n.t("Добавление в SVG-папку · ")+s.svg_id)

	if weighted:notes.append(L10n.t("Веса сохранены. Проверьте покрытие изменённой формы сеткой."))
	# Only the importer warnings may precede a path-only change. Never
	# discount a planner note, even when its text resembles a warning.
	var previous_file=Manifest.resolve(meta)
	var path_only=file!=previous_file and notes.size()==incoming.warnings.size() and reader.same_relink_warnings(meta.get("warnings",PackedStringArray()))
	if file!=previous_file:notes.append(L10n.t("Сменить источник на ")+file)
	meta.version=2
	meta.group_labels=incoming.group_labels.duplicate(true)
	meta.shape_labels=incoming.shape_labels.duplicate(true)
	meta.hidden_groups=incoming.hidden_groups.duplicate(true)
	meta.hidden_shapes=incoming.hidden_shapes.duplicate(true)
	meta.opacity=incoming.opacity
	meta.partial=incoming.partial
	meta.group_opacity=incoming.group_opacity.duplicate()
	meta.shape_opacity=incoming.shape_opacity.duplicate()
	meta.order=order
	meta.warnings=incoming.warnings.duplicate()
	if not updates and not additions and Diff.equal(meta.items,unit.svg_source.items) and not path_only:
		notes.append(L10n.t("Нет безопасных изменений для применения."))
		return {"message":"\n".join(notes)}
	return {"ok":true,"stamp":str(hash(snapshot)),"meta":meta,"updates":updates,"additions":additions,"folders":folders,"new_folders":new_folders,"message":file+"\n"+"\n".join(notes)}
