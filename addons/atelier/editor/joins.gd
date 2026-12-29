@tool
extends VBoxContainer
const L10n = preload("localization.gd")
const Giz=preload("gizmos.gd")

const Art=preload("../runtime/art.gd")
const Heat=preload("../runtime/line_heat.gd")
var host
var art
var sources=OptionButton.new()
var guides=OptionButton.new()
var rules=OptionButton.new()
var flip=CheckBox.new()
var enabled=CheckBox.new()
var priority=SpinBox.new()
var travel=SpinBox.new()
var status=Label.new()
var nums=[]
var pick=Button.new()
var advanced=CheckBox.new()
var edge_pick=Button.new()
var cancel_button=Button.new()
var save_button := Button.new()
enum {SPAN,POINT,SLIDE,ELASTIC,FORK,TRIM}
var modifiers=PopupMenu.new()
var edge_mode=SPAN
var stage=0
var hover={}
var preview=false
var gesture_version=-1
var cursor=0
var consume_release=false

# Open-path junctions are authored independently from a deforming edge seam.
var branch_pick=Button.new()
var branch_list=OptionButton.new()
var branch_merge=CheckBox.new()
var branch_clean=CheckBox.new()
var branch_width=CheckBox.new()
var branch_ratio=CheckBox.new()
var branch_strength=SpinBox.new()
var branch_length=SpinBox.new()
var branch_done=Button.new()
var branch_remove=Button.new()
var branch_bar=HFlowContainer.new()
var branch_from={}
var branch_draft={}
var branch_direct=false
var branch_updating=false

func setup_branches():
	add_child(branch_bar)
	branch_pick.text=L10n.pair("Развилка T/Y","T/Y fork")
	branch_pick.toggle_mode=true
	branch_pick.toggled.connect(func(on):
		if not on:cancel_branch();return
		cancel_preview()
		branch_pick.set_pressed_no_signal(true)
		branch_list.select(0)
		show_branch_hint()
		host.effect_context.effects.overlay.button_pressed=true
		host.redraw_atelier())
	branch_bar.add_child(branch_pick)
	dropdown(branch_bar,branch_list,154)
	branch_list.item_selected.connect(select_branch)
	branch_merge.text=L10n.pair("Силуэт","Unite")
	branch_merge.tooltip_text=L10n.pair("Один силуэт без удвоения прозрачности. При несовместимых стилях остаётся касание.","One silhouette without alpha overlap. Incompatible styles fall back to contact.")
	branch_merge.toggled.connect(func(on):
		if on and not branch_updating:branch_clean.set_pressed_no_signal(false)
		preview_branch())
	branch_bar.add_child(branch_merge)
	branch_clean.text=L10n.pair("Чистый стык","Clean contact")
	branch_clean.tooltip_text=L10n.pair("Убрать перекрытие ветки и опоры около стыка.","Trim overlapping branch ink near the root without changing its original path.")
	branch_clean.toggled.connect(func(on):
		if on and not branch_updating:branch_merge.set_pressed_no_signal(false)
		preview_branch())
	branch_bar.add_child(branch_clean)
	branch_width.text=L10n.pair("Подогнать ширину","Match width")
	branch_width.tooltip_text=L10n.pair("Меняется только толщина у корня ветви.","Only the width at the branch root is matched.")
	branch_width.toggled.connect(func(on):
		if on and not branch_updating:
			branch_ratio.set_pressed_no_signal(false)
			branch_strength.visible=false
		branch_length.visible=on or branch_ratio.button_pressed
		preview_branch())
	branch_bar.add_child(branch_width)
	branch_ratio.text=L10n.pair("По росту","Follow width")
	branch_ratio.tooltip_text=L10n.pair("Ширина ветки меняется пропорционально ширине опоры.","Branch width follows the change of the stem width, rather than matching it.")
	branch_ratio.toggled.connect(func(on):
		branch_strength.visible=on
		if on and not branch_updating:branch_width.set_pressed_no_signal(false)
		branch_length.visible=on or branch_width.button_pressed
		preview_branch())
	branch_bar.add_child(branch_ratio)
	branch_strength.min_value=0
	branch_strength.max_value=100
	branch_strength.step=1
	branch_strength.value=100
	branch_strength.suffix="%"
	branch_strength.custom_minimum_size.x=65
	branch_strength.visible=false
	branch_strength.value_changed.connect(func(_v):preview_branch())
	branch_bar.add_child(branch_strength)
	branch_length.min_value=0.1
	branch_length.max_value=10000
	branch_length.step=0.1
	branch_length.value=25.0
	branch_length.prefix=L10n.pair("Длина","Length")
	branch_length.custom_minimum_size.x=125
	branch_length.visible=false
	branch_length.value_changed.connect(func(_v):preview_branch())
	branch_bar.add_child(branch_length)
	branch_done.text=L10n.pair("Применить","Apply")
	branch_done.pressed.connect(save_branch)
	branch_bar.add_child(branch_done)
	branch_remove.text=L10n.pair("Снять","Detach")
	branch_remove.pressed.connect(remove_branch)
	branch_bar.add_child(branch_remove)
	branch_bar.hide()

func refresh_branches():
	branch_list.clear()
	branch_list.add_item(L10n.pair("+ Новая развилка","+ New fork"))
	branch_pick.disabled = not has_fork_pair(art)
	branch_bar.visible = is_instance_valid(art) and (art.branch_rules or not branch_pick.disabled)
	if not branch_bar.visible:return
	for r in art.branch_rules:
		branch_list.add_item(r.limb+" → "+r.stem)
	branch_list.select(0)
	branch_done.disabled=true
	branch_remove.disabled=true

func select_branch(i):
	cancel_branch()
	branch_list.select(i)
	if not writable() or i<1 or i>art.branch_rules.size():return
	branch_updating=true
	branch_draft=art.branch_rules[i-1].duplicate(true)
	branch_merge.button_pressed=branch_draft.get("merge",false)
	branch_clean.button_pressed=branch_draft.get("clean_contact",false)
	branch_width.button_pressed=branch_draft.get("match_width",false)
	branch_ratio.button_pressed=branch_draft.get("proportional",false)
	branch_strength.set_value_no_signal(branch_draft.get("width_strength",1.0)*100.0)
	branch_strength.visible=branch_ratio.button_pressed
	branch_length.visible=branch_width.button_pressed or branch_ratio.button_pressed
	branch_length.set_value_no_signal(branch_draft.get("length",25.0))
	branch_updating=false
	branch_remove.disabled=false
	branch_done.disabled=false
	show_branch_hint()

func cancel_branch():
	if is_instance_valid(art) and not art.branch_preview.is_empty():art.branch_preview=[]
	branch_pick.set_pressed_no_signal(false)
	branch_done.disabled=true
	branch_remove.disabled=true
	branch_from={}
	branch_draft={}
	branch_direct=false
	if branch_list.item_count>0:branch_list.select(0)

func show_branch_hint():
	if branch_draft:
		var reason=Art.Branch.reason(art,branch_draft,art.branch_rules)
		status.text=reason if reason!="" else art.branch_warning if art.branch_warning!="" else L10n.pair("Проверьте стык. Применить сохраняет, Esc отменяет.","Check the fork. Apply to save, Esc to cancel.")
	elif branch_from:
		status.text=L10n.pair("2/2 · Щёлкните узел ствола на другом контуре.","2/2 · Click anywhere on another open path.")
	else:status.text=L10n.pair("1/2 · Щёлкните конец ветки. Esc отменяет.","1/2 · Click a branch endpoint. Esc cancels.")

func preview_branch():
	if branch_updating or not writable() or not branch_draft:return
	branch_draft["merge"]=branch_merge.button_pressed
	if branch_clean.button_pressed:branch_draft.clean_contact=true
	else:branch_draft.erase("clean_contact")
	branch_draft.match_width=branch_width.button_pressed and not branch_ratio.button_pressed
	if branch_ratio.button_pressed:
		branch_draft.proportional=true
		branch_draft.width_strength=branch_strength.value/100.0
	else:
		branch_draft.erase("proportional")
		branch_draft.erase("width_strength")
	branch_draft.length=branch_length.value
	var why=Art.Branch.reason(art,branch_draft,art.branch_rules)
	if why!="":
		status.text=why
		branch_done.disabled=true
		art.branch_preview=[]
		return
	var next=art.branch_rules.duplicate(true)
	var i=next.find_custom(func(r):return r.id==branch_draft.id)
	if i<0:next.append(branch_draft)
	else:next[i]=branch_draft
	branch_done.disabled=false
	art.branch_preview=next
	show_branch_hint()
	host.redraw_atelier()

func save_branch():
	if not writable() or not branch_draft:return
	preview_branch()
	if not art.branch_preview:return
	var next=art.branch_preview.duplicate(true)
	cancel_branch()
	host.change(art,"branch_rules",art.branch_rules,next,L10n.pair("Развилка T/Y","T/Y fork"))
	sync()

func remove_branch():
	if not writable() or not branch_draft:return
	var next=art.branch_rules.duplicate(true)
	var i=next.find_custom(func(r):return r.id==branch_draft.id)
	if i<0:return
	next.remove_at(i)
	cancel_branch()
	host.change(art,"branch_rules",art.branch_rules,next,L10n.pair("Снять развилку","Detach fork"))
	sync()

# Line keys can animate ink_visible. Branch.style only adjusts contact,
# cap and width, which are irrelevant when looking for two visible paths.
func _fork_path(subject: Art, shape) -> bool:
	return (Art.Branch.eligible(shape)
		and (subject.preview_layer.is_empty() or subject.preview_layer in shape.layers)
		and subject.line_material(shape).ink_visible)


func has_fork_pair(subject) -> bool:
	if not subject is Art:
		return false
	var count := 0
	for shape in subject.document.get("shapes", []):
		if _fork_path(subject, shape):
			count += 1
			if count == 2:
				return true
	return false


func candidates_for_branch():
	var options=[]
	if not writable():return options
	for s in art.document.get("shapes",[]):
		if s.svg_id == branch_from.get("id", "") or not _fork_path(art, s):
			continue
		var data=Art.Branch.pose(art,s)
		var xf=host.canvas_for(art)*s.matrix
		for i in s.point_ids.size():
			if not branch_from and i not in [0,s.point_ids.size()-1]:continue
			var point=Art.Branch.anchor_at(data,i)
			if point.is_finite():options.append({"id":s.svg_id,"point":s.point_ids[i],"pos":xf*point})
	return options

# Direct context action shares the exact same target picker as the Stitches panel.
func begin_branch_from(shape,point_id):
	if not writable() or not Art.Branch.eligible(shape) or not shape.point_ids.find(point_id) in [0,shape.curve.point_count-1]:return false
	cancel_preview()
	branch_pick.set_pressed_no_signal(true)
	branch_from={"id":shape.svg_id,"point":point_id}
	branch_merge.set_pressed_no_signal(false)
	branch_clean.set_pressed_no_signal(true)
	branch_width.set_pressed_no_signal(false)
	branch_ratio.set_pressed_no_signal(false)
	branch_length.visible=false
	branch_strength.visible=false
	branch_direct=true
	show_branch_hint()
	host.effect_context.effects.overlay.button_pressed=true
	host.redraw_atelier()
	return true

func branch_source_position():
	var source=Art.Branch.find(art,branch_from.get("id",""))
	if not Art.Branch.eligible(source):return Vector2.INF
	var index=source.point_ids.find(branch_from.get("point",""))
	if index<0:return Vector2.INF
	var pos=Art.Branch.anchor_at(Art.Branch.pose(art,source),index)
	return host.canvas_for(art)*source.matrix*pos if pos.is_finite() else Vector2.INF

# Find closest point on evaluated, rounded/deformed stem centreline. Retain the
# corresponding material mark; the target follows the authored pose thereafter.
func nearest_branch_target(pos):
	var nearest={}
	var radius=15.0*Giz.scale_ui()
	for option in candidates_for_branch():
		var d=option.pos.distance_to(pos)
		if d<=radius:nearest=option;radius=d
	if not branch_from:return nearest
	for shape in art.document.get("shapes",[]):
		if not Art.Branch.eligible(shape) or shape.svg_id==branch_from.get("id","") or not art.styled_shape(shape).ink_visible:continue
		if art.preview_layer!="" and not art.preview_layer in shape.layers:continue
		var data=Art.Branch.pose(art,shape)
		var xf=host.canvas_for(art)*shape.matrix
		for i in range(1,data.path.size()):
			if data.path.size()!=data.marks.size():break
			var a=xf*data.path[i-1]
			var b=xf*data.path[i]
			var ab=b-a
			if ab.length_squared()<0.000001:continue
			var u=clampf((pos-a).dot(ab)/ab.length_squared(),0.0,1.0)
			var point=a+ab*u
			var d=point.distance_to(pos)
			if d+0.001>=radius:continue
			var mark=clampf(lerpf(data.marks[i-1],data.marks[i],u),0,shape.curve.point_count-1)
			if absf(roundf(mark)-mark)<0.00001:mark=roundf(mark)
			var index=floori(mark)
			nearest={"id":shape.svg_id,"point":shape.point_ids[index],"fraction":mark-index,"pos":point}
			radius=d
	return nearest

func branch_input(e):
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE or e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_RIGHT:
		cancel_preview()
		return true
	if e is InputEventMouseMotion and branch_from and not branch_draft:
		host.redraw_atelier()
		return true
	if not e is InputEventMouseButton or e.button_index!=MOUSE_BUTTON_LEFT:return false
	if not e.pressed or branch_draft:return true
	var closest=nearest_branch_target(e.position)
	if not closest:return true
	if not branch_from:
		branch_from=closest
		show_branch_hint()
	else:
		branch_draft={"id":Resource.generate_scene_unique_id(),"stem":closest.id,"anchor":closest.point,"limb":branch_from.id,"end":branch_from.point}
		if closest.has("fraction") and closest.fraction>0.0:branch_draft.anchor_fraction=closest.fraction
		preview_branch()
		if branch_direct:
			if not branch_done.disabled:
				save_branch()
				status.text=L10n.pair("Развилка закреплена.","Fork attached.")
			else:
				# Keep the selected endpoint and picker when a target is rejected.
				# Another click can choose a valid target instead of restarting.
				branch_draft={}
	host.redraw_atelier()
	return true

func draw_branch(overlay):
	if not writable():return
	if branch_draft:
		show_branch_hint()
		return
	for p in candidates_for_branch():
		Giz.ring(overlay,p.pos,Giz.B if branch_from else Giz.A,7)
	if branch_from:
		var source=branch_source_position()
		if not source.is_finite():return
		Giz.ring(overlay,source,Giz.A,8)
		var target=nearest_branch_target(overlay.get_local_mouse_position())
		var endpoint=target.get("pos",overlay.get_local_mouse_position())
		overlay.draw_dashed_line(source,endpoint,Giz.LINK,1.5,5)
		if target:Giz.ring(overlay,endpoint,Giz.B,9)

func row():
	var r=HBoxContainer.new()
	add_child(r)
	return r

func dropdown(r,p,w):
	p.fit_to_longest_item=false
	p.custom_minimum_size.x=w
	r.add_child(p)

func spin(r,p,text,limit):
	p.prefix=text
	p.max_value=limit
	p.custom_minimum_size.x=140 if p==priority or p==travel else 105
	r.add_child(p)
	p.value_changed.connect(draft_changed)

func show_modifiers():
	if not writable() or pick.button_pressed or edge_pick.button_pressed or preview:return
	modifiers.clear()
	for caption in [L10n.pair("Участок → участок","Span → span"),L10n.pair("Точка → участок","Point → span"),L10n.pair("Скольжение · узел → путь","Slide · node → path"),L10n.pair("Упругость · мягкий контур","Elastic · soft path"),L10n.pair("Развилка T/Y","T/Y fork"),L10n.pair("T/Y · подрезать перекрытие","T/Y · trim overlap")]:
		modifiers.add_item(caption)
	for i in [SPAN,POINT]:modifiers.set_item_disabled(i,edge_pick.disabled or branch_draft or branch_pick.button_pressed)
	for i in [SLIDE,ELASTIC]:modifiers.set_item_disabled(i,not host.edit_screen.active or branch_draft or branch_pick.button_pressed)
	modifiers.set_item_disabled(FORK,branch_pick.disabled or branch_draft or branch_pick.button_pressed)
	modifiers.set_item_disabled(TRIM,branch_pick.disabled and not branch_draft)
	if branch_draft:
		modifiers.set_item_as_checkable(TRIM,true)
		modifiers.set_item_checked(TRIM,branch_clean.button_pressed)
	modifiers.position=DisplayServer.mouse_get_position()
	modifiers.popup()

func choose_modifier(id):
	if not writable() or preview or edge_pick.button_pressed or pick.button_pressed:return
	if id==TRIM and branch_draft:
		branch_clean.button_pressed=not branch_clean.button_pressed
		return
	if branch_draft:return
	if id in [FORK,TRIM]:
		if branch_pick.disabled:return
		branch_pick.button_pressed=true
		branch_clean.button_pressed=id==TRIM
		if id==TRIM:branch_merge.button_pressed=false
		return
	if id in [SLIDE,ELASTIC]:
		# Continue in the native link or material tool on the explicitly
		# selected path. Neither action writes a second seam or starts physics.
		var subject=art
		var options=subject.document.shapes.filter(func(s):return _side_path(s))
		var selected=host.picking.selected_paths()
		var shape=selected[0].shape if selected.size()==1 and selected[0].art==subject else null
		if not shape and options.size()==1:shape=options[0]
		if not shape and sources.selected>=0 and rules.selected>0:shape=pair(0)[1]
		if not shape or shape not in options:
			status.text=L10n.pair("Сначала выберите один контур.","Select one path first.")
			return
		var f=host.influences
		if not f.inspect_member(subject):return
		host.workspace.desk.activate("slide" if id==SLIDE else "fx")
		if not f.panel.is_visible_in_tree() or host.effect_context.match_pair(f.shapes,subject,shape.svg_id)<0:return
		f.select_shape()
		if id==SLIDE:
			if f.has_slide():f.focus_travel()
			else:f.mode.select(1)
		else:host.workspace.desk.change_part(3)
		f.inspect()
		return
	if id not in [SPAN,POINT] or edge_pick.disabled:return
	rules.select(0)
	choose(0)
	edge_mode=id
	edge_pick.button_pressed=true

func setup(plugin):
	host=plugin
	setup_branches()
	var a=row()
	dropdown(a,rules,190)
	dropdown(a,sources,174)
	dropdown(a,guides,194)
	enabled.text=L10n.t("Включён")
	a.add_child(enabled)
	flip.text=L10n.t("Развернуть")
	flip.toggled.connect(draft_changed)
	a.add_child(flip)
	var b=row()
	for text in [L10n.t("От"),L10n.t("До"),L10n.t("Путь от"),L10n.t("До")]:
		var p=SpinBox.new()
		spin(b,p,text,2)
		p.min_value=1
		nums.append(p)
	spin(b,priority,L10n.t("Приоритет"),100)
	spin(b,travel,L10n.t("Ход %"),100)
	var c=row()
	advanced.text=L10n.pair("Номера узлов","Point indices")
	advanced.toggled.connect(func(on):
		for field in nums:field.visible=on)
	for field in nums:field.hide()
	b.add_child(advanced)
	edge_pick.text=L10n.pair("Выбрать два края","Pick two edges")
	edge_pick.toggle_mode=true
	edge_pick.toggled.connect(begin_edges)
	c.add_child(edge_pick)
	edge_pick.add_child(modifiers)
	modifiers.id_pressed.connect(choose_modifier)
	edge_pick.tooltip_text=L10n.pair("ЛКМ — два края. ПКМ — точка, участок, скольжение, упругость или T/Y. Автопатч меняет видимость штриха отдельно.","Left-click for two edges. Right-click for point, span, slide, elasticity or T/Y. AutoPatch separately controls stroke visibility.")
	edge_pick.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_RIGHT:show_modifiers())
	var modes=Button.new()
	modes.text=L10n.pair("Режим шва ▾","Stitch mode ▾")
	modes.pressed.connect(show_modifiers)
	c.add_child(modes)
	cancel_button.text=L10n.pair("Отмена","Cancel")
	cancel_button.pressed.connect(cancel_preview)
	c.add_child(cancel_button)
	enabled.toggled.connect(draft_changed)
	pick.text=L10n.t("Выбрать 4 точки")
	pick.toggle_mode=true
	pick.toggled.connect(func(on):
		if on:
			clear_edges()
			gesture_version=scene_version()
			advanced.button_pressed=true
			status.text=L10n.pair("Начало участка формы · Esc для выхода","Start of shape span · Esc cancels")
		cursor=0
		host.redraw_atelier())
	c.add_child(pick)
	save_button.text = L10n.t("Сохранить стык")
	save_button.pressed.connect(save)
	c.add_child(save_button)
	var detach := Button.new()
	detach.text = L10n.t("Удалить стык")
	detach.pressed.connect(remove)
	c.add_child(detach)
	status.clip_text=true
	add_child(status)
	rules.item_selected.connect(func(idx):
		if host.edit_screen.active and idx==0:guides.select(-1)
		choose(idx))
	sources.item_selected.connect(_side_changed)
	guides.item_selected.connect(_side_changed)
	# A picker can be toggled directly in the context row as well as by
	# its palette shortcut. Let the original handler finish before syncing.
	for button in [pick, edge_pick, branch_pick]:
		button.toggled.connect(func(_value):
			if host.edit_screen.active:
				host.edit_screen.refresh.call_deferred())
	host.workspace.add_page(self,L10n.t("Стыки"))
	visibility_changed.connect(func():
		if is_visible_in_tree():
			host.workspace.stop(self)
			sync()
		else:
			clear_edges()
			pick.button_pressed=false
			consume_release=false
		host.redraw_atelier())

func close():
	host.workspace.pages.remove_child(self)
	queue_free()

func valid():
	if not is_instance_valid(art) or not art.is_inside_tree() or art.owner!=EditorInterface.get_edited_scene_root() or sources.selected<0 or guides.selected<0:return false
	var source=pair(0)
	var guide=pair(1)
	if not is_instance_valid(guide[0]):return false
	return (not host.edit_screen.active or not host.workspace.layers.protected(guide[0])) and source[0]==art and source[1] in art.document.get("shapes",[]) and source[1].closed and source[1].curve and source[1].point_ids.size()==source[1].curve.point_count and is_instance_valid(guide[0]) and guide[0].is_inside_tree() and guide[0].figure==art.figure and guide[1] in guide[0].document.get("shapes",[]) and guide[1].curve and guide[1].point_ids.size()==guide[1].curve.point_count

func writable():
	return is_instance_valid(art) and art.is_inside_tree() and art.owner==EditorInterface.get_edited_scene_root() and is_visible_in_tree() and art==host.chosen and not host.workspace.layers.protected(art) and host.workspace.layers.pose_lock_reason().is_empty()

func pair(i):
	return sources.get_item_metadata(sources.selected) if i==0 else guides.get_item_metadata(guides.selected)

func scene_version():
	var manager=host.get_undo_redo()
	var id=manager.get_object_history_id(EditorInterface.get_edited_scene_root())
	return manager.get_history_undo_redo(id).get_version() if id>=0 else -1

# The four-point and edge pickers use the same sides. A fork has its own
# open-path contract and never needs a second layer.
func _side_path(shape) -> bool:
	return shape.curve and shape.curve.point_count >= 2 and shape.point_ids.size() == shape.curve.point_count


func _member(node, subject: Art) -> bool:
	if not node is Art or node.figure != subject.figure:
		return false
	if not host.edit_screen.active:
		return true
	return node.owner == EditorInterface.get_edited_scene_root() and not host.workspace.layers.protected(node)


func has_stitch_sides(subject) -> bool:
	if not subject is Art or not is_instance_valid(subject.figure):
		return false
	if art == subject and is_visible_in_tree():
		return sources.item_count > 0 and guides.item_count > 0
	if not subject.document.get("shapes", []).any(func(s): return s.closed and _side_path(s)):
		return false
	for node in subject.figure.find_children("*", "Node2D", true, false):
		if node != subject and _member(node, subject) and node.document.get("shapes", []).any(_side_path):
			return true
	return false


func selected_source(subject):
	var paths: Array = host.picking.selected_paths()
	if paths.size() == 1 and paths[0].art == subject:
		var shape = paths[0].shape
		if shape.closed and _side_path(shape):
			return shape
	return null


func _initial_rule() -> int:
	if not host.edit_screen.active:
		return 0
	guides.select(-1)
	if not host.picking.path_intent():
		return 0 if art.seam_rules.is_empty() else 1
	# A stale, open or multiple-path selection must not retarget a saved
	# seam or silently choose the first closed contour on the layer.
	sources.select(-1)
	var selected = selected_source(art)
	if not selected:
		return 0
	for index in sources.item_count:
		if sources.get_item_metadata(index)[1] == selected:
			sources.select(index)
			return art.seam_rules.find_custom(func(rule): return rule.source == selected.svg_id) + 1
	return 0


func sync():
	if not is_visible_in_tree():return
	# EditorSelection can deliver a deferred second notification after focus().
	# Never clear a live edge pick or preview on that same selection. A history
	# change, lock, detached guide or another selection still invalidates it.
	if (edge_pick.button_pressed or pick.button_pressed or preview) and writable() and gesture_version>=0 and scene_version()==gesture_version:
		if edge_pick.button_pressed or valid():return
	clear_edges()
	edge_pick.disabled=true
	pick.button_pressed=false
	for p in [sources,guides,rules]:p.clear()
	art=host.chosen if host.chosen is Art else null
	refresh_branches()
	if not art or not is_instance_valid(art.figure):
		status.text=L10n.t("Выберите замкнутый рисунок в дереве.")
		return
	for node in art.figure.find_children("*","Node2D",true,false):
		if not _member(node, art):
			continue
		for s in node.document.get("shapes",[]):
			if not _side_path(s) or (node == art and not s.closed):
				continue
			var p=sources if node==art else guides
			p.add_item((L10n.t("Форма · ") if node==art else L10n.t("Путь · "))+str(node.name)+" / "+s.svg_id)
			p.set_item_metadata(p.item_count-1,[node,s])
			p.set_item_tooltip(p.item_count-1,str(art.figure.get_path_to(node)))
	edge_pick.disabled=sources.item_count==0 or guides.item_count==0
	rules.add_item(L10n.t("+ Новый стык"))
	for r in art.seam_rules:rules.add_item(str(rules.item_count)+" · "+r.source+" → "+r.shape)
	var initial := _initial_rule()
	rules.select(initial)
	choose(initial)

func _side_changed(_index: int):
	clear_edges()
	pick.button_pressed = false
	limits()
	if host.edit_screen.active:
		host.edit_screen.refresh()


func _label_sides():
	if sources.selected < 0:
		sources.text = L10n.pair("Выберите форму", "Choose shape") if sources.item_count else L10n.pair("Нет формы", "No shape")
	if guides.selected < 0:
		guides.text = L10n.pair("Выберите путь", "Choose guide") if guides.item_count else L10n.pair("Нет пути", "No guide")


func limits():
	_label_sides()
	pick.disabled=not valid()
	if not valid():return
	status.text=L10n.t("Выберите четыре точки: форма (бирюзовая), затем направляющая (золотая).")

	for i in 4:
		nums[i].max_value=Heat.count(pair(i/2)[1])+1
		nums[i].value=1 if i%2==0 else nums[i].max_value
	nums[1].value=2
	cursor=0
	host.redraw_atelier()

func choose(idx):
	clear_edges()
	pick.button_pressed=false
	enabled.button_pressed=true
	priority.value=50
	travel.value=50
	flip.button_pressed=false
	if idx==0:
		_label_sides()
		pick.disabled=not valid()
		if not valid():
			status.text=L10n.pair("Shift+щелчок по краю → цель. Ctrl — точка. ПКМ — режимы.","Shift-click an edge → target. Ctrl for a point. Right-click for modes.")
			return
		limits()
		status.text=L10n.t("Сначала начало и конец участка формы, затем начало и конец пути. Одинаковые номера формы дают точечный шов.")
		return
	var r=art.seam_rules[idx-1]
	var g=art.seam_guides[idx-1] if idx<=art.seam_guides.size() else null
	for p in [sources,guides]:
		p.select(-1)
		for j in p.item_count:
			var item=p.get_item_metadata(j)
			if (p==sources and item[1].svg_id==r.source) or (p==guides and item[0]==g and item[1].svg_id==r.shape):p.select(j)
	if not valid():
		_label_sides()
		pick.disabled=true
		status.text=L10n.t("Направляющая потеряна. Удалите стык или выберите путь.")
		return
	limits()
	var s=pair(0)[1]
	var t=pair(1)[1]
	nums[0].value=s.point_ids.find(r.a)+1
	nums[1].value=nums[1].max_value if r.end_wrap else s.point_ids.find(r.b)+1
	nums[2].value=t.point_ids.find(r.c)+1
	nums[3].value=nums[3].max_value if r.guide_wrap else t.point_ids.find(r.d)+1
	priority.value=r.priority
	travel.value=r.travel*100
	flip.button_pressed=r.reverse
	enabled.button_pressed=r.enabled
	art.contour(s)
	status.text=art.seam_warning if art.seam_warning!="" else L10n.t("Общая граница после Warp. При пересечении участков выигрывает больший приоритет.")

func draft():
	if not writable() or not valid():return {}
	var s=pair(0)[1]
	var t=pair(1)[1]
	var guide=pair(1)[0]
	if guide.has_meta(Art.JOIN_ID):
		var tag=guide.get_meta(Art.JOIN_ID)
		var duplicates=art.figure.find_children("*","Node2D",true,false).filter(func(n):return n is Art and n.figure==art.figure and n.get_meta(Art.JOIN_ID,null)==tag)
		if duplicates.size()!=1:
			status.text=L10n.t("Идентификатор направляющей дублируется. Удалите повреждённую связь или выберите другую.")
			return {}
	var a=int(nums[0].value)-1
	var b=int(nums[1].value)-1
	var c=int(nums[2].value)-1
	var d=int(nums[3].value)-1
	if a>b or c>=d or a==Heat.count(s) or (a==0 and b==Heat.count(s)):
		status.text=L10n.t("Укажите участок по порядку узлов. Для встречного направления включите «Развернуть».")
		return {}
	var next=art.seam_rules.duplicate(true)
	var nodes=art.seam_guides.duplicate()
	var rule={"source":s.svg_id,"shape":t.svg_id,"a":s.point_ids[a],"b":s.point_ids[b%s.point_ids.size()],
		"c":t.point_ids[c],"d":t.point_ids[d%t.point_ids.size()],"end_wrap":s.closed and b==Heat.count(s),
		"guide_wrap":t.closed and d==Heat.count(t),"enabled":enabled.button_pressed,"priority":priority.value,
		"travel":travel.value/100.0,"reverse":flip.button_pressed}
	var idx=rules.selected-1
	if idx<0:
		idx=next.size()
		next.append(rule)
		nodes.append(pair(1)[0])
	else:
		next[idx]=rule
		nodes[idx]=pair(1)[0]
	return {"rules":next,"guides":nodes,"index":idx}

# Never commit the solver's fallback as a successful stitch. Recheck
# the draft here because Reverse and Done can arrive in the same frame.
static func signed_area(path:PackedVector2Array)->float:
	var sum:=0.0
	for i in range(2,path.size()):
		sum+=(path[i-1]-path[0]).cross(path[i]-path[0])
	return sum*0.5

func preview_error(data):
	if not data or not valid():return L10n.pair("Укажите обе стороны стыка.","Choose both sides of the stitch.")
	var old=art.seam_preview
	var previous=art.seam_warning
	art.seam_preview=data
	art.seam_warning=""
	var result=art.contour(pair(0)[1])
	var failed=art.seam_warning!=""
	art.seam_preview=old
	art.seam_warning=previous
	if not failed:
		var before=signed_area(art.free_contour(pair(0)[1]))
		if absf(before)>0.000001 and signed_area(result)/before<0.05:
			return L10n.pair("Форма схлопнется или вывернется. Сократите участок или выберите точку Ctrl+щелчком.","This would collapse or invert the shape. Shorten the span or Ctrl-click a point.")
	if failed:return L10n.pair("Края не совмещаются. Проверьте направление и выбранные участки.","The edges do not match. Check Reverse and the selected spans.")
	return ""

# The last rendered contour can be unrelated to the selected stitch.
# Validate just its source on a UI change, not during every canvas draw.
func draft_changed(_value=null):
	if preview_ready():
		var data=draft()
		if data:
			var problem=preview_error(data) if enabled.button_pressed else ""
			if problem!="":status.text=problem
			elif host.edit_screen.active:status.text=L10n.pair("Проверьте направление · Готово применяет стык, Отмена снимает предпросмотр.","Check direction · Done applies the stitch, Cancel discards the preview.")
			else:status.text=L10n.t("Проверьте направление и нажмите «Сохранить стык».")
	host.redraw_atelier()

func save()->bool:
	if edge_pick.button_pressed or pick.button_pressed:return false
	var data=draft()
	if not data:return false
	if data.rules[data.index].enabled:
		var problem=preview_error(data)
		if problem!="":
			status.text=problem
			return false
	var idx=data.index
	if not commit(data.rules,data.guides):return false
	rules.select(idx+1)
	choose(idx+1)
	return true

func remove():
	if not writable() or rules.selected<1:return
	var next=art.seam_rules.duplicate(true)
	var nodes=art.seam_guides.duplicate()
	next.remove_at(rules.selected-1)
	nodes.remove_at(rules.selected-1)
	commit(next,nodes)

func commit(next,nodes):
	if not writable() or next.size()!=nodes.size():return false
	if nodes.any(func(n):return is_instance_valid(n) and (not n is Art or n==art or n.figure!=art.figure or n.owner!=EditorInterface.get_edited_scene_root() or host.workspace.layers.protected(n))):return false
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Стыки контура"),UndoRedo.MERGE_DISABLE,art)
	var ids={}
	for i in nodes.size():
		var node=nodes[i]
		if not is_instance_valid(node):continue
		if not ids.has(node):
			if node.has_meta(Art.JOIN_ID):ids[node]=node.get_meta(Art.JOIN_ID)
			else:
				ids[node]=Resource.generate_scene_unique_id()
				h.add_do_method(node,"set_meta",Art.JOIN_ID,ids[node])
				h.add_undo_method(node,"remove_meta",Art.JOIN_ID)
		next[i].guide_id=ids[node]
	for p in [["seam_rules",next]]:
		h.add_do_property(art,p[0],p[1])
		h.add_undo_property(art,p[0],art.get(p[0]))
	clear_edges()
	h.commit_action()
	sync()
	return true

func points(side):
	var item=pair(side)
	var marks=[]
	var path=host.canvas_for(item[0])*item[1].matrix*item[0].free_contour(item[1],marks)
	var result={}
	for i in marks.size():
		if absf(marks[i]-roundf(marks[i]))<0.00001:result[roundi(marks[i])]=path[i]
	return result

func draw(overlay):
	if not host.effect_context.overlay_visible():return
	if not is_visible_in_tree():return
	if branch_pick.button_pressed or branch_draft:
		draw_branch(overlay)
		return
	if edge_pick.button_pressed:
		if stage==1:
			var anchor=int(nums[0].value)-1
			if edge_mode==POINT:
				var pts=points(0)
				if pts.has(anchor):Giz.ring(overlay,pts[anchor],Giz.A,8)
			else:Giz.path(overlay,edge_path(pair(0),anchor),Giz.A,3.0)
		if hover:Giz.path(overlay,hover.path,Giz.A if stage==0 else Giz.B,4.0)
		return
	if not valid():return
	if host.edit_screen.active and not preview and not pick.button_pressed and rules.selected==0:return
	var spans=[]
	var u=Giz.scale_ui()
	for side in 2:
		var item=pair(side)
		var marks=[]
		var path=host.canvas_for(item[0])*item[1].matrix*item[0].free_contour(item[1],marks)
		var color=Giz.A if side==0 else Giz.B
		var lo=int(nums[side*2].value)-1
		var hi=int(nums[side*2+1].value)-1
		var region=PackedVector2Array()
		var invalid=lo>hi or (side==1 and lo==hi) or (side==0 and lo==0 and hi==Heat.count(item[1]))
		if invalid:color=Giz.BAD
		Giz.path(overlay,path,Color(color,0.65),1.2)
		for k in mini(marks.size(),path.size()):
			if marks[k]>=lo and marks[k]<=hi:region.append(path[k])
		if side==1 and flip.button_pressed:region.reverse()
		spans.append(region)
		Giz.path(overlay,region,color,3.0)
		if region.size()>1:
			var length=0.0
			for i in range(1,region.size()):length+=region[i-1].distance_to(region[i])
			if length>25*u:
				var pos=sample_at(region,0.5)
				var axis=(sample_at(region,0.56)-sample_at(region,0.44)).normalized()*u
				Giz.path(overlay,PackedVector2Array([pos-axis*5+axis.orthogonal()*5,pos+axis*2,pos-axis*5-axis.orthogonal()*5]),color,2)
		var pts=points(side)
		# Keep both material indices for picking. Draw the closing node once,
		# with the label of the selected end if it wraps around.
		var end=Heat.count(item[1])
		if item[1].closed and pts.has(0) and pts.has(end) and pts[0].is_equal_approx(pts[end]):
			pts.erase(0 if hi==end and lo!=0 else end)
		for i in pts:
			var chosen=i in [lo,hi]
			var near=pts[i].distance_to(overlay.get_local_mouse_position())<12*u
			Giz.knob(overlay,pts[i],Color.WHITE if near else color,side==0,not chosen,chosen)
			if not pick.button_pressed or (not chosen and not near):continue
			var label=Vector2(12,24) if side==0 else Vector2(-26,-13)
			var text=("A" if side==0 else "B")+str(i+1)
			overlay.draw_string_outline(get_theme_default_font(),pts[i]+label*u,text,HORIZONTAL_ALIGNMENT_LEFT,-1,int(14*u),4,Giz.INK)
			overlay.draw_string(get_theme_default_font(),pts[i]+label*u,text,HORIZONTAL_ALIGNMENT_LEFT,-1,int(14*u),color)
	if (preview or not host.edit_screen.active) and spans[0].size() and spans[1].size():
		for f in [0.0,0.5,1.0]:
			var a=sample_at(spans[0],f)
			var b=sample_at(spans[1],f)
			if a.distance_to(b)>5*u:overlay.draw_dashed_line(a,b,Giz.LINK,1.5*u,6*u)

	if host.edit_screen.active:
		Giz.legend(overlay,[[Giz.A,L10n.pair("Край · ","Edge · ")+str(pair(0)[0].name),true],[Giz.B,L10n.pair("Путь · ","Guide · ")+str(pair(1)[0].name),false],[Giz.LINK,L10n.t("Встречный") if flip.button_pressed else L10n.t("Прямой"),false]])

static func sample_at(path,f):
	if path.size()<2:return path[0]
	var total=0.0
	for i in range(1,path.size()):total+=path[i-1].distance_to(path[i])
	var remaining=total*f
	for i in range(1,path.size()):
		var d=path[i-1].distance_to(path[i])
		if d>0 and remaining<=d:return path[i-1].lerp(path[i],remaining/d)
		remaining-=d
	return path[-1]

func input(e):
	if e is InputEventMouse and not host.effect_context.overlay_visible():return false
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_RIGHT and not (edge_pick.button_pressed or preview or pick.button_pressed or branch_pick.button_pressed or branch_draft) and writable():
		show_modifiers()
		return true
	if branch_pick.button_pressed or branch_draft:return branch_input(e)
	if consume_release and e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
		consume_release=false
		return true
	if edge_pick.button_pressed or preview or pick.button_pressed:
		if (e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE) or (e is InputEventMouseButton and e.pressed and e.button_index==2):
			cancel_preview()
			return true
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed and e.shift_pressed and not edge_pick.button_pressed and not preview and not pick.button_pressed and not edge_pick.disabled and writable():
		# Start a new seam without replacing an inspected saved rule.
		if not closest_edge(e.position):return false
		rules.select(0)
		choose(0)
		edge_pick.button_pressed=true
	if edge_pick.button_pressed:return edge_input(e)
	if not writable() or not valid() or not pick.button_pressed:return false
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		pick.button_pressed=false
		return true
	if not e is InputEventMouseButton or e.button_index!=1:return false
	if e.pressed:
		var pts=points(cursor/2)
		var best=16.0*Giz.scale_ui()
		var idx=-1
		for i in pts:
			var dist=pts[i].distance_to(e.position)
			if dist<best or (dist==best and cursor%2 and nums[cursor-1].value>1):
				best=dist
				idx=i
		if idx>=0:
			nums[cursor].value=idx+1
			cursor+=1
			if cursor==4:
				preview=true
				consume_release=true
				pick.button_pressed=false
				draft_changed()
			else:status.text=["",L10n.t("Конец формы"),L10n.t("Начало направляющей"),L10n.t("Конец направляющей")][cursor]
	return true

func clear_edges():
	if preview and is_instance_valid(art) and art.seam_rules.is_empty():art.seam_warning=""
	gesture_version=-1
	edge_mode=SPAN
	cancel_branch()
	edge_pick.set_pressed_no_signal(false)
	hover={}
	stage=0
	preview=false

func cancel_preview():
	clear_edges()
	pick.button_pressed=false
	consume_release=false
	if rules.selected>=0:
		if rules.selected==0:guides.select(-1)
		choose(rules.selected)
	host.redraw_atelier()

func begin_edges(on):
	cancel_branch()
	if not on or not writable():
		cancel_preview()
		return
	pick.button_pressed=false
	gesture_version=scene_version()
	preview=false
	stage=0
	hover={}
	status.text=L10n.pair("1/2 · Выберите узел формы. Esc — отмена.","1/2 · Pick a shape node. Esc cancels.") if edge_mode==POINT else L10n.pair("1/2 · Нажмите на край выбранной формы. Esc — отмена.","1/2 · Click an edge of the selected shape. Esc cancels.")
	host.redraw_atelier()

func has_preview() -> bool:
	# Selecting a saved fork populates branch_draft for inspection. Only
	# a live change should intercept the next scene Undo.
	return preview or (is_instance_valid(art) and not art.branch_preview.is_empty())


func preview_ready():
	return preview and valid() and writable()

func edge_path(item,index):
	var marks=[]
	var path=host.canvas_for(item[0])*item[1].matrix*item[0].free_contour(item[1],marks)
	var result=PackedVector2Array()
	for k in mini(marks.size(),path.size()):
		if marks[k]>=index-0.00001 and marks[k]<=index+1.00001:result.append(path[k])
	return result

func closest_edge(pos):
	var options=sources if stage==0 else guides
	var distance=14.0*Giz.scale_ui()
	var hit={}
	for i in options.item_count:
		var item=options.get_item_metadata(i)
		if not is_instance_valid(item[0]) or host.workspace.layers.protected(item[0]) or item[1] not in item[0].document.get("shapes",[]):continue
		var marks=[]
		var path=host.canvas_for(item[0])*item[1].matrix*item[0].free_contour(item[1],marks)
		for k in range(1,mini(path.size(),marks.size())):
			var d=Geometry2D.get_closest_point_to_segment(pos,path[k-1],path[k]).distance_to(pos)
			if d>=distance:continue
			distance=d
			hit={"i":i,"segment":floori((marks[k-1]+marks[k])*0.5)}
	if hit:hit.path=edge_path(options.get_item_metadata(hit.i),hit.segment)
	return hit

func edge_input(e):
	if not writable():
		clear_edges()
		return false
	if not e is InputEventMouse:return false
	if e is InputEventMouseMotion:
		hover=closest_edge(e.position)
		host.redraw_atelier()
		return true
	if not e is InputEventMouseButton or e.button_index!=1:return false
	if not e.pressed:return true
	var hit=closest_edge(e.position)
	if not hit:return true
	var options=sources if stage==0 else guides
	options.select(hit.i)
	for j in 2:
		var field=nums[stage*2+j]
		field.max_value=Heat.count(pair(stage)[1])+1
		field.value=hit.segment+j+1
	hover={}
	if stage==0:
		if (edge_mode==POINT or e.ctrl_pressed) and hit.path.size()>1:
			edge_mode=POINT
			var anchor=hit.segment+int(hit.path[-1].distance_squared_to(e.position)<hit.path[0].distance_squared_to(e.position))
			for j in 2:nums[j].value=1+anchor%Heat.count(pair(0)[1])
		stage=1
		status.text=L10n.pair("2/2 · Нажмите на край другого рисунка. Esc — отмена.","2/2 · Click an edge on another drawing. Esc cancels.")
	else:
		var first=edge_path(pair(0),int(nums[0].value)-1)
		if edge_mode==POINT and hit.path.size()>1:
			flip.button_pressed=false
			var xf=host.canvas_for(art)*pair(0)[1].matrix
			if absf(xf.determinant())>0.000001:
				var inv=xf.affine_inverse()
				travel.value=100.0*Art.FX.project(inv*hit.path,inv*e.position,-1.0).fraction
		elif first.size()>1 and hit.path.size()>1:
			flip.button_pressed=(first[-1]-first[0]).dot(hit.path[-1]-hit.path[0])<0
		consume_release=true
		edge_pick.set_pressed_no_signal(false)
		pick.disabled=not valid()
		preview=true
		draft_changed()
		return true
	host.redraw_atelier()
	return true
