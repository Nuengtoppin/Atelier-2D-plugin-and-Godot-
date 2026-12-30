@tool
extends RefCounted

const L=preload("localization.gd")
const Topology=preload("topology.gd")
const Contour=preload("contour.gd")
var paths={}
var last_id=""
var last_owner
var last_scene

func reset():
	paths.clear()

func add(layers,a,item,initial):
	var rows={}
	for s in a.document.get("shapes",[]):
		if not s.curve or s.point_ids.is_empty() or (s.compound_owner!="" and s.compound_owner!=s.svg_id):continue
		var row=layers.list.create_item(item)
		row.set_metadata(0,a)
		row.set_metadata(1,s.svg_id)
		row.set_selectable(1,false)
		row.set_icon(0,layers.layer_icons.icon(layers.layer_icons.shape_kind(s)))
		row.add_button(1,layers.host.workspace.icon("GuiVisibilityVisible"),10)
		row.add_button(1,preload("tabler_icons.gd").icon("link",16,Color.WHITE,EditorInterface.get_editor_scale()),11,false,L.pair("Назначения контура","Path assignments"))
		rows[s.svg_id]=row
	if rows:
		paths[a]=rows
		if initial:item.collapsed=true

func selected(a,row):
	return paths.has(a) and row!=null and row in paths[a].values()

func selected_targets(layers)->Array:
	var found=[]
	var active=layers.list.get_selected()
	var primary={}
	for a in paths:
		for id in paths[a]:
			var row=paths[a][id]
			if not row.is_selected(0):continue
			var ref={"art":a,"id":id}
			if row==active:primary=ref
			else:found.append(ref)
	if not primary.is_empty():found.append(primary)
	return found

func caption(s,i):
	return s.contour_name if s.contour_name!="" else L.pair("Контур %d","Path %d")%(i+1)

# Tree translates row labels using its editor domain. The TreeItem itself
# keeps the authored text for F2 and has no editor translation domain.
func matches_label(item:TreeItem,query:String)->bool:
	var label=item.get_text(0)
	return label.to_lower().contains(query) or item.get_tree().tr(label).to_lower().contains(query)

func matches(a,query):
	var shapes=a.document.get("shapes",[])
	for i in shapes.size():
		var s=shapes[i]
		if (caption(s,i)+" "+s.svg_id).to_lower().contains(query):return true
		var row=paths.get(a,{}).get(s.svg_id)
		if row and matches_label(row,query):return true
	return false

func update(layers,a):
	if not paths.has(a):return
	var h=layers.host
	var active=h.nodes.active if h.nodes.art==a and h.chosen==a else -1
	var list=a.document.shapes
	for i in list.size():
		var s=list[i]
		var id=s.svg_id
		if not paths[a].has(id):continue
		var row=paths[a][id]
		var assigned=[]
		if a.soft_settings.has(id):assigned.append("Soft" if a.soft_settings[id].get("enabled",true) else "Soft ○")
		if a.effects.get("slide",{}).get("source")==id or a.seam_rules.any(func(r):return r.get("source")==id):assigned.append(L.pair("Шов","Seam"))
		if a.branch_rules.any(func(r):return id in [r.stem,r.limb]):assigned.append("T/Y")
		if a.patch_entries(s):assigned.append("AutoPatch")
		if a.parameters.values().any(func(p):return p.get("line_keys",{}).get(id,{}) or p.get("tracks",{}).get(id,{})):assigned.append("◆")
		if a.warp:assigned.append("Warp")
		if a.relief or a.surface_target:assigned.append("Surface")
		var n=a
		while n and n!=a.figure:
			if n.has_method("rebase") and is_instance_valid(n.get("driver")):
				assigned.append("↳ "+str(n.driver.name))
				break
			n=n.get_parent()
		var skin=a.skin_owner()
		if skin:assigned.append("Mesh · "+str(skin.name))
		for pair in [["line_bones","Weights"],["line_physics","Soft %"],["line_warp","Warp %"],["line_maps",L.pair("Шов %","Seam %")]]:
			if a.effects.get(pair[0],{}).has(id):assigned.append(pair[1])
		var label=caption(s,i)
		row.set_text(0,label+("  ·  "+"  ".join(assigned) if assigned else ""))
		var kind=layers.layer_icons.shape_kind(s)
		var icon=layers.layer_icons.icon(kind)
		if icon and row.get_icon(0)!=icon:row.set_icon(0,icon)
		row.set_tooltip_text(0,label+"  ["+id+"]\n"+layers.layer_icons.description(kind)+"\n"+L.pair("F2 — имя · двойной щелчок — узлы","F2 to rename · double-click for Nodes")+"\n"+("\n".join(assigned) if assigned else L.pair("Без назначений","No assignments")))
		var chosen=h.picking.has_selected_path(a,id)
		if chosen and not row.is_selected(0):row.select(0)
		elif not chosen and row.is_selected(0):row.deselect(0)
		row.set_custom_color(0,Color("8593a6") if not s.ink_visible else (Color("72e4c9") if i==active or chosen else Color("c2cedb")))
		row.set_button(1,0,h.workspace.icon("GuiVisibilityVisible" if s.ink_visible else "GuiVisibilityHidden"))
		row.set_button_tooltip_text(1,0,L.pair("Видимость контура","Path visibility"))
		row.set_button_color(1,1,Color("72e4c9") if assigned else Color("8593a6"))
		row.set_button_tooltip_text(1,1,L.pair("Назначения контура: ","Path assignments: ")+(" · ".join(assigned) if assigned else L.pair("нет назначений","none"))+"\n"+L.pair("Щёлкните, чтобы открыть воздействия","Click to open effects"))
		if i==active and h.nodes.toggle.button_pressed and (a!=last_owner or last_id!=id or last_scene!=layers.scene):
			last_owner=a
			last_id=id
			last_scene=layers.scene
			row.get_parent().collapsed=false

func activate(layers,row,command=0):
	var a=row.get_metadata(0)
	if not is_instance_valid(a) or not selected(a,row):return
	var id=row.get_metadata(1)
	var h=layers.host
	var keep_fx=h.edit_screen.active and h.edit_screen.mode=="fx" and h.influences.panel.is_visible_in_tree()
	var i=a.document.shapes.find_custom(func(s):return s.svg_id==id)
	if i<0:return
	var s=a.document.shapes[i]
	if keep_fx and command!=10:
		if layers.protected(a) or not s.ink_visible or not s.curve or s.curve.point_count<2:
			layers.schedule()
			return
		# A soft pull is transient. Release its OLD body before choosing the
		# new path, but never bypass locks or cancel another tool's gesture.
		if layers.pose_lock_reason()=="" and not h.rig.has_preview() and is_instance_valid(h.influences.soft.held_art):
			h.influences.soft.stop()
	if layers.pose_lock_reason()!="" or h.rig.has_preview() or h.edit_screen.gesture_active():
		layers.status.text=L.pair("Заверши текущий жест или предпросмотр","Finish the current gesture or preview")
		layers.schedule()
		return
	if command==10:
		if layers.protected(a):return
		var copy=Contour.copy_shape(s)
		copy.ink_visible=not s.ink_visible
		layers.status.text=Topology.new().commit(h,a,copy,L.pair("Видимость контура","Path visibility"))
		h.edit_screen.refresh()
		layers.schedule()
		return
	if layers.protected(a):return
	# A plain tree click selects a path, not a tool. An explicit double click
	# (command 12) can enter Nodes; active Influences retains its own context.
	if not h.picking.select_path_targets([{"art":a,"id":id}]):return
	if command==12 and not keep_fx:
		h.workspace.run("nodes")
		h.picking.project_primary_path()
	if keep_fx and h.nodes.art==a and h.nodes.active==i:
		h.influences.sync(true)
	h.edit_screen.refresh()
	focus_effects(h,a,s,command==11)
	layers.schedule()

func focus_effects(h,a,s,show):
	var c=h.effect_context
	if show:c.show()
	if not c.alive or not c.dock.is_visible_in_tree() or c.busy:return
	if c.art!=a:c.refresh()
	if c.art!=a or c.shape==s:return
	for i in c.shape_pick.item_count:
		if c.shape_pick.get_item_metadata(i)==s:
			c.shape_pick.select(i)
			c.choose_shape()
			break
