@tool
extends RefCounted
const L10n = preload("localization.gd")

const Layer=preload("../runtime/layer.gd")
const Art=preload("../runtime/art.gd")
var host
var panel=VBoxContainer.new()
var parents=OptionButton.new()
var move=Button.new()
var state=Label.new()
var hint=Label.new()
var stacking=CheckBox.new()
var report=TextEdit.new()
var points=Button.new()

func setup(plugin):
	host=plugin
	panel.add_child(state)
	var bar=HBoxContainer.new()
	panel.add_child(bar)
	parents.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parents.fit_to_longest_item=false
	bar.add_child(parents)
	stacking.text=L10n.t("Разрешить смену порядка слоёв")
	bar.add_child(stacking)
	move.text=L10n.t("Перенести")
	move.pressed.connect(func():
		if parents.selected>=0:relocate(host.chosen,parents.get_item_metadata(parents.selected)))
	bar.add_child(move)
	points.text=L10n.t("Узлы контура")
	points.pressed.connect(func():
		host.workspace.show_page(host.pen.panel)
		host.nodes.toggle.button_pressed=true)
	bar.add_child(points)
	var check=Button.new()
	check.text=L10n.t("Проверить связи")
	check.pressed.connect(func():
		if not is_instance_valid(host.rig.root):return
		var issues=audit(host.rig.root)
		report.text=L10n.t("Ошибок связей не найдено.") if issues.is_empty() else "\n".join(issues)
		report.show())
	bar.add_child(check)
	panel.add_child(hint)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	report.editable=false
	report.custom_minimum_size.y=74
	panel.add_child(report)
	report.hide()
	state.clip_text=true
	plugin.workspace.add_page(panel,L10n.t("Документ"))
	panel.visibility_changed.connect(sync)

func close():
	host.workspace.pages.remove_child(panel)
	panel.queue_free()

func sync():
	if not panel.is_visible_in_tree():return
	parents.clear()
	report.hide()
	points.disabled=true
	move.disabled=true
	stacking.button_pressed=false
	var root=host.rig.root
	var n=host.chosen
	hint.text=L10n.t("Выберите рисунок или папку внутри Figure.")
	state.text=""
	if not is_instance_valid(root) or not is_instance_valid(n) or not n is Layer:return
	var options=[root]+root.find_children("*","Node2D",true,false)
	for item in options:
		if item!=root and (not item is Layer or item is Art):continue
		if item==n or item==n.get_parent() or n.is_ancestor_of(item):continue
		parents.add_item(str(root.name)+"/"+str(root.get_path_to(item)))
		parents.set_item_metadata(parents.item_count-1,item)
	move.disabled=parents.item_count==0
	state.text=str(root.get_path_to(n))
	var mesh=n.skin_owner()
	if mesh:state.text+=L10n.t("  ·  Сетка ")+str(mesh.name)+" · "+str(mesh.field.maps.size())+L10n.t(" костей")
	if is_instance_valid(n.driver):state.text+=L10n.t("  ·  Кость ")+str(n.driver.name)
	if n is Art:
		points.disabled=false
		if n.symbol:state.text+="  ·  "+(L10n.t("Оригинал") if n.symbol_master else L10n.t("Экземпляр"))
		state.text+=L10n.t("  ·  Параметры ")+str(n.parameters.size())
		if n.effects.has("slide"):state.text+=L10n.t("  ·  Шов ")+(str(n.slide_guide.name) if is_instance_valid(n.slide_guide) else L10n.t("без пути"))
		if not n.patch_rule.is_empty():state.text+=L10n.t("  ·  Автопатч ")+str(n.patch_entries().size())
	state.tooltip_text=state.text
	hint.text=L10n.t("Создайте папку для переноса.") if move.disabled else L10n.t("Сохраняются мировое положение и связи. Для смены сетки или кости сначала измените привязку.")

static func has_shape(node,id):
	if not is_instance_valid(node) or not node is Art:return false
	for s in node.document.get("shapes",[]):
		if s.svg_id==id:return true
	return false

static func audit_ink(style,s,prefix,issues):
	if not style:return
	if style.get("version",0)>s.INK_VERSION:
		issues.append(prefix+L10n.pair("новая версия стиля ","newer ink version ")+s.svg_id)
	var seen={}
	for m in style.get("profile",[]):
		var id=m.get("id","")
		if id=="" or seen.has(id) or not s.point_ids.has(m.get("anchor","")):
			issues.append(prefix+L10n.pair("проверьте опору ширины ","check width anchor ")+s.svg_id)
		seen[id]=true

static func audit(root):
	var issues=[]
	var bones={}
	var sources=Art.Param.source_map(root)
	for b in root.find_children("*","Bone2D",true,false):
		var key=b.get_meta("atelier_bone_id","")
		if key=="":continue
		if bones.has(key):issues.append(str(root.get_path_to(b))+L10n.t(" — повтор ID кости ")+str(bones[key]))
		bones[key]=b.name
	for n in root.find_children("*","Node2D",true,false):
		if not n is Layer:continue
		var prefix=str(root.get_path_to(n))+" — "
		if is_instance_valid(n.driver) and not root.is_ancestor_of(n.driver):issues.append(prefix+L10n.t("кость в другой фигуре"))
		if n.field:
			for key in n.field.maps:
				if not bones.has(key):issues.append(prefix+L10n.t("для весов не найдена кость ")+str(key))
				if n.field.maps[key].size()!=n.field.rest.size():issues.append(prefix+L10n.t("число весов не совпадает с сеткой"))
		if not n is Art:continue
		if n.symbol:
			var masters=n.symbol_members().filter(func(m):return m.symbol_master)
			if masters.size()!=1:issues.append(prefix+L10n.t("нужен один оригинал символа"))
		var shapes={}
		for s in n.document.get("shapes",[]):
			if not s.curve:continue
			if shapes.has(s.svg_id):issues.append(prefix+L10n.t("повтор ID контура ")+s.svg_id)
			shapes[s.svg_id]=s
			audit_ink(s.line_style,s,prefix,issues)
			var unique={}
			for point in s.point_ids:unique[point]=true
			if unique.size()!=s.curve.point_count or s.point_ids.size()!=unique.size():issues.append(prefix+L10n.t("нарушены ID узлов ")+s.svg_id)
		var ink_drivers={}
		for key in n.parameters:
			var param=n.parameters[key]
			for id in param.get("line_keys",{}):
				if not shapes.has(id) or ink_drivers.has(id):
					issues.append(prefix+L10n.pair("проверьте владельца ключей стиля ","check ink key owner ")+id)
					continue
				ink_drivers[id]=key
				for sample in param.line_keys[id].values():audit_ink(sample.get("line_style",{}),shapes[id],prefix,issues)
			if key!=Art.Param.MANUAL and not is_instance_valid(sources.get(str(key))):issues.append(prefix+L10n.t("нет однозначного источника параметра ")+param.title)
			for id in param.tracks:
				for angle in param.tracks[id]:
					if not shapes.has(id) or param.tracks[id][angle].size()!=shapes[id].curve.point_count:
						issues.append(prefix+L10n.t("несовместимый ключ ")+param.title+" · "+str(angle))
		var slide=n.effects.get("slide",{})
		if slide:
			if Art.FX.paired_rule(slide):
				var pair=Art.FX.contact_plan(n)
				if pair.get("warning",L10n.t("Парная зона: связь недоступна."))!="":issues.append(prefix+pair.get("warning",L10n.t("Парная зона: связь недоступна.")))
			if not has_shape(n.slide_guide,slide.guide) or not Art.FX.safe(n,n.slide_guide):issues.append(prefix+L10n.t("проверьте направляющую шва"))
			if not shapes.has(slide.source) or shapes[slide.source].curve.point_count!=slide.count or slide.index<0 or slide.index>=slide.count or (slide.has("anchor_id") and (shapes[slide.source].point_ids.size()!=slide.count or shapes[slide.source].point_ids[slide.index]!=slide.anchor_id)):
				issues.append(prefix+L10n.t("потеряна точка шва"))
			if slide.get("mode")==Art.FX.MESH and slide.enabled and Art.FX.guide_data(n).is_empty():issues.append(prefix+L10n.t("Проверьте крепление к сетке: нужна новая привязка. "))
		if slide.get("mode") in [Art.FX.POINT,Art.FX.ZONE] and is_instance_valid(n.slide_guide) and n.slide_guide is Art:
				var match_shape=null
				for s in n.slide_guide.document.get("shapes",[]):
					if s.svg_id==slide.guide:match_shape=s
				if match_shape and slide.mode==Art.FX.POINT:
					if match_shape.point_ids.count(slide.get("target_id",""))!=1:issues.append(prefix+L10n.t("потерян целевой узел шва"))
				elif match_shape and slide.mode==Art.FX.ZONE and slide.enabled:
					if not match_shape.closed or Art.FX.zone_polygon(Art.FX.guide_path(n)).is_empty():issues.append(prefix+L10n.t("зона шва должна оставаться выпуклой"))
		for channel in ["seam","physics","warp","bones"]:
			for id in n.effects.get(Art.FX.Heat.storage(channel),{}):
				if not shapes.has(id) or Art.FX.Heat.get_map(n,shapes[id],channel).is_empty():
					issues.append(prefix+L10n.t("проверьте температуру линии ")+id+" · "+channel)
				elif channel=="bones" and not Art.LineSkin.available(n,shapes[id]):
					issues.append(prefix+L10n.t("проверьте состав костей линии ")+id)
		if n.seam_rules:
			for s in n.document.get("shapes",[]):
				if not s.curve:continue
				n.contour(s)
				if n.seam_warning!="":issues.append(prefix+n.seam_warning)
		for branch in n.branch_rules:
			var stem=shapes.get(branch.get("stem",""))
			var limb=shapes.get(branch.get("limb",""))
			if not stem or not limb or not stem.point_ids.has(branch.get("anchor","")) or not limb.point_ids.has(branch.get("end","")):
				issues.append(prefix+L10n.pair("проверьте узлы развилки","check fork anchors"))
		if n.clip_warning!="":issues.append(prefix+n.clip_warning)
		for entry in n.patch_entries():
			var patch=entry.rule
			if not patch.get("fixed",false) and (not has_shape(entry.mask,patch.mask) or entry.mask.figure!=root):issues.append(prefix+L10n.t("проверьте маску автопатча"))
			if not shapes.has(patch.source) or shapes[patch.source].curve.point_count!=patch.count or shapes[patch.source].closed!=patch.closed:issues.append(prefix+L10n.t("разметка не совпадает с контуром"))
	return issues

func influence(parent):
	var result=[]
	while parent is Layer:
		if parent.field or is_instance_valid(parent.driver):result.append(parent)
		parent=parent.get_parent()
	return result

const LayerTree=preload("layer_tree_transaction.gd")

func reparent_problem(selection:Array,dest)->String:
	return LayerTree.new().direct_reparent_problem(host.workspace.layers,selection,dest)

func relocate(n,dest):
	return relocate_layers([n],dest,false,false,not stacking.button_pressed)

func relocate_layers(selection:Array,dest,group=false,ungroup=false,preserve_visual=true):
	var e=host.workspace.layers
	e.apply_selection()
	e.refresh()
	var transaction=LayerTree.new()
	if not transaction.plan(e,selection,dest,group,ungroup,preserve_visual):
		hint.text=transaction.problem
		e.status.text=transaction.problem
		transaction.abandon()
		return false
	var h=host.get_undo_redo()
	var title=L10n.pair("Сгруппировать слои","Group layers") if group else (L10n.pair("Разгруппировать слои","Ungroup layers") if ungroup else L10n.pair("Перенести слои","Move layers"))
	h.create_action(title,UndoRedo.MERGE_DISABLE,transaction.scene)
	if transaction.created:h.add_do_reference(transaction.created)
	if transaction.removed:h.add_undo_reference(transaction.removed)
	h.add_do_method(self,"apply_layer_transaction",transaction,true)
	h.add_undo_method(self,"apply_layer_transaction",transaction,false)
	h.commit_action()
	return true

func apply_layer_transaction(t,forward):
	var e=host.workspace.layers
	var add_group=t.created if forward else t.removed
	var del_group=t.removed if forward else t.created
	if add_group:
		t.group_parent.add_child(add_group)
		add_group.owner=t.scene
		t.group_parent.move_child(add_group,t.group_index)
	for n in t.moved:
		var dest=t.future_parents[n] if forward else t.original_parents[n]
		if n.get_parent()!=dest:n.reparent(dest,false)
		n.owner=t.scene
		n.transform=t.future_local[n] if forward else t.original_local[n]
	if not forward:
		var ordered=t.moved.duplicate()
		ordered.sort_custom(func(a,b):
			return t.original_indices[a]<t.original_indices[b] if t.original_parents[a]==t.original_parents[b] else t.original_parents[a].is_greater_than(t.original_parents[b]))
		for n in ordered:n.get_parent().move_child(n,t.original_indices[n])
	if del_group:del_group.get_parent().remove_child(del_group)
	for n in t.new_z:n.z_index=t.new_z[n] if forward else t.old_z[n]
	for row in t.edits:row[0].set(row[1],row[3] if forward else row[2])
	for row in t.tracks:row[0].track_set_path(row[1],row[3] if forward else row[2])
	for n in t.moved:
		for child in [n]+n.find_children("*","Node2D",true,false):
			if child is Layer:
				child.rebase()
				child.update_skin(true)
	host.picking.select_nodes([add_group] if add_group else t.moved)
	host.sync()
	host.update_overlays()
	e.reveal(add_group if add_group else t.moved[0])
	e.status.text=L10n.pair("Слои перенесены. Контуры и мировые координаты сохранены.","Layers moved. Curves and world coordinates preserved.")
