@tool
extends RefCounted

# A projection of the current selection and solver diagnostics. No scene IDs
# or extra effect data are written by selection, inspection, or visibility.
const L=preload("localization.gd")
const Rows=preload("deformer_rows.gd")
const Layer=preload("../runtime/layer.gd")
const Art=preload("../runtime/art.gd")
const Param=preload("../runtime/parameter.gd")
const MODES=["warp","weights","fx","joins","patch","surface","chain","joint","bind","pose"]
var tree=Tree.new()
var hidden_mode=""
var overlay=CheckButton.new()
var edit=Button.new()
var done=Button.new()
var cancel=Button.new()
var remove=Button.new()
var message=Label.new()
var signature=[]
var entries=[]
var owner_ref:WeakRef

func setup(context):
	owner_ref=weakref(context)
	tree.hide_root=true
	tree.custom_minimum_size.y=124
	tree.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tree.item_activated.connect(open)
	tree.item_selected.connect(selected)
	context.box.add_child(tree)
	var row=HFlowContainer.new()
	context.box.add_child(row)
	for spec in [[edit,L.pair("Править","Edit"),open],[remove,L.pair("Снять","Remove"),erase],[done,L.pair("Готово","Done"),finish.bind(false)],[cancel,L.pair("Отмена","Cancel"),finish.bind(true)]]:
		spec[0].text=spec[1]
		spec[0].pressed.connect(spec[2])
		row.add_child(spec[0])
	overlay.text=L.pair("Ручки","Handles")
	overlay.tooltip_text=L.pair("Показать или скрыть ручки на холсте. Назначение и действие эффекта сохраняются.","Show or hide canvas handles. The assignment and effect stay in place.")
	overlay.button_pressed=true
	overlay.toggled.connect(toggle)
	row.add_child(overlay)
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size.x=125
	message.hide()
	context.box.add_child(message)

func report(text):
	message.text=text
	message.visible=text!=""

func toggle(on):
	var h=owner_ref.get_ref().host
	if not on and h.edit_screen.gesture_active():
		overlay.set_pressed_no_signal(true)
		report(L.pair("Завершите жест перед скрытием ручек.","Finish the gesture before hiding handles."))
		return
	hidden_mode="" if on else h.edit_screen.mode
	h.workspace.layers.schedule()
	h.redraw_atelier()

func row(parent,title,info,token,color):
	var item=tree.create_item(parent)
	item.set_text(0,title)
	item.set_tooltip_text(0,info)
	item.set_metadata(0,token)
	item.set_custom_color(0,color)
	item.set_selectable(0,token!=null)
	return item

func is_instance_valid_bone(token):
	return typeof(token)==TYPE_OBJECT and is_instance_valid(token) and token is Bone2D

func current():
	var item=tree.get_selected()
	return item.get_metadata(0) if item else null

func selected():
	var token=current()
	var c=owner_ref.get_ref()
	report("")
	if token is Dictionary and token.epoch==c.row_epoch:
		var i=entries.find(tree.get_selected())
		if i>=0 and i<c.data.size():
			var r=c.data[i]
			report(details(r))
	edit.disabled=token==null or (token is Dictionary and (token.get("block","")!="" or c.reason()!=""))
	var why=refusal(c,token)
	remove.disabled=why!=""
	remove.tooltip_text=why if why else L.pair("Снять это назначение с Undo","Remove this assignment with Undo")
	if token is Dictionary and why!="" and not message.text.contains(why):report((message.text+"\n"+why).strip_edges())

# Warp and Surface commit each completed gesture. Keep both sets of exits
# in sync, even when the Effects dock is hidden. Other tools own their drafts.
var deform_exits=[]

func sync_deform_exits(w):
	var active=w.mode in ["warp","surface"]
	if active==(not deform_exits.is_empty()):return
	if not active:
		for saved in deform_exits:
			saved[0].text=saved[1]
			saved[0].tooltip_text=saved[2]
		deform_exits.clear()
		return
	for button in [done,w.done_button,cancel,w.cancel_button]:
		deform_exits.append([button,button.text,button.tooltip_text])
		if button==done or button==w.done_button:
			button.text=L.pair("Сохранить правки","Keep edits")
			button.tooltip_text=L.pair("Завершите жест и выйдите. Назначение и каждый завершённый жест отменяются отдельно через Ctrl+Z.","Finish the gesture and leave. Ctrl+Z undoes each completed gesture and the assignment separately.")
		else:
			button.text=L.pair("Выйти","Exit")
			button.tooltip_text=L.pair("Отменить только незавершённый жест или просмотр и выйти. Для завершённых правок и назначения используйте Ctrl+Z.","Discard only the current gesture or preview and exit. Use Ctrl+Z for completed edits and the assignment.")

# Read membership and protection through the same rules as the Layers dock.
# Keep references on the ephemeral rows only. Never author a binding here.
func drawing_layers(c) -> Array:
	var root=c.art.figure if is_instance_valid(c.art) else c.host.rig.root
	if not is_instance_valid(root) or not root.is_inside_tree():return []
	return root.find_children("*","Node2D",true,false).filter(func(n):return n is Layer and n.figure==root)

func describe_assignments(c) -> Array:
	var layers=drawing_layers(c)
	if not c.data.any(func(r):return r.action in ["mesh","warp","surface"]):return layers
	var panel=c.host.workspace.layers
	var bindings=Rows.describe(layers.map(func(n):return [n]))
	for r in c.data:
		if r.action not in ["mesh","warp","surface"]:continue
		var mode="weights" if r.action=="mesh" else r.action
		for binding in bindings:
			if binding.mode!=mode or (c.art!=binding.owner and c.art not in binding.members):continue
			if mode=="warp" and c.art.warp!=binding.key:continue
			if mode=="weights" and c.art.skin_owner()!=binding.owner:continue
			var owner_name=panel.layer_caption(binding.owner) if is_instance_valid(binding.owner) else "?"
			var names=binding.members.map(func(n):return panel.layer_caption(n))
			r.extra.binding={"mode":mode,"owner":binding.owner,"key":binding.key}
			r.block=Rows._reason(panel,binding)
			r.members=names
			r.owner_name=owner_name
			if mode=="surface":r.detail+="\n"+L.pair("Опора · ","Owner · ")+owner_name
			if names:r.detail+="\n"+L.pair("Участники · ","Members · ")+", ".join(names)
			break
	return layers

func sync(c,layers=null):
	if layers==null:layers=drawing_layers(c)
	var h=c.host
	var rig=h.rig
	var active=h.edit_screen.active and h.edit_screen.mode in MODES
	for b in [done,cancel]:b.disabled=not active
	var root=rig.root
	var bones=rig.bones() if not c.image_ready() and is_instance_valid(root) and root.is_inside_tree() else []
	var descriptions=[]
	for r in c.data:
		var title=r.get("owner_name",str(c.art.name))
		descriptions.append([r.name,r.action,r.extra,r.state,title,r.get("members",[str(c.art.name)]),r.why,r.get("block","")])
	var skeleton=[]
	var assignments = _bone_assignments(root, layers, h.workspace.layers) if bones else {}
	for bone in bones:
		var owned = assignments.get(bone, {"links": [], "drawings": []})
		var angle=rad_to_deg(angle_difference(bone.rest.get_rotation(),bone.rotation))
		skeleton.append([bone,bone.get_parent(),str(bone.name),snappedf(angle,0.1),owned.links,owned.drawings])
	var key=[c.art,c.shape,descriptions,skeleton,rig.numeric_bone,c.row_epoch]
	if key==signature:
		for i in entries.size():entries[i].set_tooltip_text(0,details(c.data[i]))
		if current() is Dictionary:selected()
		return
	signature=key
	var old=current()
	var closed={}
	var base=tree.get_root()
	if base:
		for item in base.get_children():closed[item.get_text(0)]=item.collapsed
	tree.clear()
	entries.clear()
	base=tree.create_item()
	var stages={}
	for i in c.data.size():
		var r=c.data[i]
		var d=descriptions[i]
		if not stages.has(r.stage):
			var heading=c.STAGES[r.stage]
			var group=row(base,heading,heading,null,c.MINT)
			group.collapsed=closed.get(heading,false)
			stages[r.stage]=group
		var token={"block":d[7],"action":r.action,"extra":r.extra,"epoch":c.row_epoch,"art":c.art,"shape":c.shape}
		var title="%s · %s × %d · %s"%[r.name.trim_prefix(str(r.stage)+" · "),d[4],d[5].size(),r.state]
		if r.state in [c.LIMITED,c.WARN] and r.why!="":title+=" · "+r.why.get_slice("\n",0)
		var item=row(stages[r.stage],title,details(r),token,c.state_color(r.state))
		entries.append(item)
		if old is Dictionary and token==old:item.select(0)
	if bones:
		var title=L.pair("Кости · связи → рисунки","Bones · links → drawings")
		var legend=L.pair("Прямые назначения → рисунки · угол от основы", "Direct assignments → drawings · angle from rest")
		var group=row(base,title,legend,null,c.MINT)
		group.collapsed=closed.get(title,false)
		var nodes={}
		for d in skeleton:
			var caption = "%s · %d → %d · %+.1f°" % [d[2], d[4].size(), d[5].size(), d[3]]
			var tip = ("%s  %+.1f° · " % [d[2], d[3]]) + L.pair(
					"связей %d · рисунков %d", "links %d · drawings %d") % [d[4].size(), d[5].size()]
			if d[4]: tip += "\n" + "\n".join(d[4])
			if d[5]: tip += "\n" + ", ".join(d[5])
			var item=row(nodes.get(d[1],group),caption,tip,d[0],c.GOLD if rig.numeric_bone==d[0] else c.MINT)
			nodes[d[0]]=item
			if is_instance_valid_bone(old) and old==d[0]:item.select(0)
	if not bones and not c.data:
		row(base,L.pair("Нет назначений","No assignments"),"",null,c.DIM)
	selected()

# Count direct owners and the drawings they drive separately. A child
# with its own rigid driver overrides the inherited driver of its folder.
static func _bone_assignments(root, layers, captions):
	var result := {}
	var sources = null
	var owners := {}
	for node in layers:
		if node.field:
			if sources == null:
				sources = Param.source_map(root)
			owners[node] = []
			for id in node.field.order:
				var bone = sources.get(str(id))
				if bone is Bone2D:
					owners[node].append(bone)
		elif is_instance_valid(node.driver):
			owners[node] = [node.driver]
		else:
			continue
		for bone in owners[node]:
			if not result.has(bone):
				result[bone] = {"links": [], "drawings": []}
			var kind = L.pair("Веса", "Weights") if node.field else L.pair("Жёстко", "Rigid")
			result[bone].links.append("%s · %s" % [kind, captions.layer_caption(node)])
	for node in layers:
		if not node is Art:
			continue
		var owner = node
		while owner and owner != root and not owners.has(owner):
			owner = owner.get_parent()
		for bone in owners.get(owner, []):
			result[bone].drawings.append(captions.layer_caption(node))
	return result


func details(r):
	return "\n".join([r.name,r.detail,r.why,r.get("block","")]).strip_edges()

func open():
	var c=owner_ref.get_ref()
	var token=current()
	if c.host.edit_screen.gesture_active() or c.host.rig.has_preview():return
	if token is Dictionary and token.get("block",""):return
	overlay.button_pressed=true
	if is_instance_valid_bone(token):
		if is_instance_valid(token):c.host.rig.inspect_bone(token)
	elif token is Dictionary and token.art==c.art and token.shape==c.shape:
		c.open_tool(token.action,token.extra,token.epoch)

func patch_index(a,token):
	var entries=a.patch_entries()
	for i in entries.size():
		var entry=entries[i]
		if entry.rule.source!=token.shape.svg_id:continue
		if token.extra.has("rule") and (token.extra.rule!=entry.rule or token.extra.mask!=entry.mask):continue
		return i
	return -1

func refusal(c,token):
	if not token is Dictionary or token.action not in ["soft","warp","slide","surface","joins","patch"]:
		return L.pair("Откройте инструмент для изменения назначения.","Open the tool to edit this assignment.")
	if token.epoch!=c.row_epoch or token.art!=c.art or token.shape!=c.shape or not is_instance_valid(c.art):
		return L.pair("Выберите назначение заново.","Select the assignment again.")
	if c.reason()!="":return c.reason()
	if token.get("block",""):return token.block
	var a=c.art
	if not is_instance_valid(a.figure) or a.owner!=EditorInterface.get_edited_scene_root():
		return L.pair("Выберите рисунок текущей сцены.","Select art in this scene.")
	var channels=[]
	match token.action:
		"joins":
			if token.extra.has("branch"):
				if a.branch_rules.any(func(r):return r.id==token.extra.branch and c.shape.svg_id in [r.stem,r.limb]):return ""
				return L.pair("Развилка изменена","Fork changed")
			var i=token.extra.get("join_index",-1)
			if i<0 or i>=a.seam_rules.size() or c.join_signature(a.seam_rules[i])!=token.extra.get("join_sig",[]):
				return L.pair("Стык изменён. Выберите его заново.","Stitch changed. Select it again.")
		"patch":
			if patch_index(a,token)<0:
				return L.pair("Выберите контур маскирования.","Select the masked path.")
		"warp":
			if not a.warp or a.figure.find_children("*","Node2D",true,false).any(func(n):return n!=a and n is Art and n.warp==a.warp):
				return L.pair("Общий Warp. Снять со всех участников можно в Warp.","Shared Warp. Open Warp to remove it from all members.")
			channels=["warp"]
		"slide":
			if a.effects.get("slide",{}).get("source")!=c.shape.svg_id:
				return L.pair("Выберите связанный контур.","Select the linked path.")
			return c.host.influences.travel_lock_reason(a)
		"surface":
			if a.relief:
				if a.surface_target or a.figure.find_children("*","Node2D",true,false).any(func(n):return n is Art and n.surface_target==a):
					return L.pair("Сначала отвяжите наложения в Surface.","Detach decals in Surface first.")
				channels=["view","pitch"]
			else:
				if not a.surface_target:return L.pair("Нет опоры.","No surface.")
				if a.document.get("surface_local",false):return L.pair("Штрих задан на опоре. Откройте Surface.","Ink uses surface coordinates. Open Surface.")
				channels=["offset_x","offset_y"]
	for channel in channels:
		if c.channel_owner(channel)!="":
			return L.pair("Сначала снимите ключи канала ","First remove keys on channel ")+channel
	return ""

func erase():
	var c=owner_ref.get_ref()
	var token=current()
	var why=refusal(c,token)
	if why!="":report(why);return
	var w=c.host.edit_screen
	if w.gesture_active() or c.host.rig.has_preview() or c.host.joins.has_preview():
		report(L.pair("Завершите жест или предпросмотр.","Finish the gesture or preview first."))
		return
	var a=c.art
	var changes={}
	match token.action:
		"joins":
			if token.extra.has("branch"):
				changes={"branch_rules":a.branch_rules.filter(func(r):return r.id!=token.extra.branch)}
			else:
				var rules=a.seam_rules.duplicate(true)
				rules.remove_at(token.extra.join_index)
				changes={"seam_rules":rules}
		"patch":
			var entries=a.patch_entries()
			entries.remove_at(patch_index(a,token))
			changes=Art.Patch.properties(entries)
		"soft":
			var next=a.soft_settings.duplicate(true)
			if not next.erase(c.shape.svg_id):return
			c.host.influences.soft.stop()
			changes={"soft_settings":next}
		"slide":
			var next=a.effects.duplicate(true)
			next.erase("slide")
			changes={"slide_guide":null,"effects":next}
		"warp":changes={"warp_space":null,"warp":null}
		"surface":changes={"relief":{}} if a.relief else {"surface_target":null}
	if w.active and w.mode in MODES and not finish(false):return
	var h=c.host.get_undo_redo()
	h.create_action(L.pair("Снять назначение","Remove assignment")+" · "+token.action,UndoRedo.MERGE_DISABLE,a)
	for key in changes:
		h.add_do_property(a,key,changes[key])
		h.add_undo_property(a,key,a.get(key))
	h.commit_action()
	c.schedule()

func finish(discard:bool)->bool:
	var c=owner_ref.get_ref()
	var h=c.host
	var w=h.edit_screen
	if not w.active or w.mode not in MODES:return false
	if not discard and w.mode == "weights" and h.weights.draft_button.button_pressed:
		if not h.weights.finish_draft():
			report(h.weights.hint.text)
			return false
	if not discard and w.mode in ["warp","surface"] and w.gesture_active():
		report(L.pair("Завершите текущий жест или нажмите Esc для его отмены.","Finish the current gesture or press Esc to cancel it."))
		return false
	if not discard and (h.surface.drag or h.influences.scrub):
		report(L.pair("Завершите правку или нажмите «Отмена».","Finish editing or press Cancel."))
		return false
	if not discard and w.mode=="joins" and (h.joins.preview or h.joins.has_ready_link()) and not w.gesture_active() and not h.rig.has_preview():
		if not h.joins.save():
			report(h.joins.status.text)
			return false
	if not discard and (h.rig.has_preview() or (w.mode=="joins" and h.joins.preview) or (w.gesture_active() and w.mode!="chain")):
		report(L.pair("Сначала примените позу или стык, либо отмените текущий жест.","Apply the pose or stitch first, or cancel the current gesture."))
		return false
	if discard:
		w.cancel_gestures(false)
		h.rig.cancel(true)
		if w.mode=="joins":h.joins.cancel_preview()
	report("")
	overlay.button_pressed=true
	w.choose("pick")
	c.schedule()
	return w.mode=="pick"
