@tool
extends RefCounted
const L10n = preload("localization.gd")
const Giz=preload("gizmos.gd")

const LayerStack = preload("layer_stack.gd")
const SceneLink=preload("scene_link.gd")
const Art=preload("../runtime/art.gd")
const Layer=preload("../runtime/layer.gd")
const Multi=preload("multi_frame.gd")
var host
var mode=""
var scissors=preload("scissors.gd").new()
var target_kind=0 # Artwork, curve, fill, stroke, parent
# Explicit contour selection is independent of native node selection. A layer
# may contain several contours; editor-only refs survive document copies and
# index changes, but never become scene resources or UndoRedo actions.
var path_targets:Array=[]
var picked_path={}
var projecting_paths=false
var scope
var levels=[]
var back
var multi=Multi.new()
var roots=[]
# One editor-only selection. Never queue it on the scene's Undo stack.
var last_selection:Dictionary={}
var trace=PackedVector2Array()
var clicked
var click_press:InputEventMouseButton
var area_selection=false
var start=Vector2.ZERO
var changing=false
var canvas_scene
var dragging_frame=false
var pending_frame={}:
	set(value):
		# Cancel, lost release, scene switch and Undo all drop the same preview.
		if pending_frame.has("bend"):
			var art=pending_frame.art
			if is_instance_valid(art) and art.pen_preview==pending_frame.next:
				art.pen_preview=null
				art.queue_redraw()
				host.redraw_atelier()
		pending_frame=value
var swallow_release=false
var watched_drawings=[]
var repaint_queued=false
# Popup data is selection-only; neither hover nor choosing modifies resources.
var overlap_menu:PopupMenu
var overlap_rows=[]
var overlap_position=Vector2.ZERO
var overlap_scene
var overlap_kind=0
var overlap_alt=false
var overlap_hover=-1
const DRAG_THRESHOLD=5.0
const GROUP_COLOR=Color("ffda54")

func is_combined():
	return roots.size()>1 or (roots.size()==1 and not roots[0] is Art)

func selection_color():
	if host.edit_screen.active and host.edit_screen.canvas.paper.get_luminance()>0.45:return Color("a85c00") if is_combined() else Color("1258bd")
	return GROUP_COLOR if is_combined() else Giz.SELECTED

# Coordinates already include the view transform. Keep the highlight in pixels.
func outline(overlay,path,color):
	if path.size()>4:
		draw_ink_outline(overlay,path[4],color)
		return
	var points=path[0]
	if path[1]:points=points+PackedVector2Array([points[0]])
	overlay.draw_polyline(points,color,1.25,true)

func setup(plugin):
	host=plugin
	back=host.button(L10n.t("‹ Назад"),leave)
	back.hide()
	# Nodes owns its one-point editor, not the artwork selection. Subscribe
	# after all plugin controls have been initialized.
	connect_path_picker.call_deferred()

func connect_path_picker():
	if not is_instance_valid(host) or not is_instance_valid(host.nodes.picker):return
	if not host.nodes.picker.item_selected.is_connected(path_picker_changed):
		host.nodes.picker.item_selected.connect(path_picker_changed)

func path_picker_changed(i):
	if projecting_paths or not is_instance_valid(host) or not is_instance_valid(host.nodes.art):return
	var picker=host.nodes.picker
	if i<0 or i>=picker.item_count:return
	var ref=path_ref([host.nodes.art,picker.get_item_metadata(i)])
	if not ref.is_empty():select_path_targets([ref])

func close():
	if is_instance_valid(host) and is_instance_valid(host.nodes.picker) and host.nodes.picker.item_selected.is_connected(path_picker_changed):
		host.nodes.picker.item_selected.disconnect(path_picker_changed)
	path_targets.clear()
	overlap_rows.clear()
	overlap_hover=-1
	watch_drawings([])
	multi.close(host)
	host=null

func area_mode():
	return mode in ["lasso","marquee"]

func clear():
	scissors.cancel()
	area_selection=false
	overlap_rows.clear()
	overlap_hover=-1
	overlap_scene=null
	if is_instance_valid(overlap_menu) and overlap_menu.visible:overlap_menu.hide()
	watch_drawings([])
	mode=""
	trace.clear()
	clicked=null
	dragging_frame=false
	pending_frame={}
	multi.cancel(host)
	host.frame.cancel(host)

func outside():
	scope=null
	levels.clear()
	back.hide()

func valid(n):
	if not is_instance_valid(n) or not n.is_inside_tree():return false
	var linked=SceneLink.root(n,canvas_scene)
	return (n==canvas_scene or n.owner==canvas_scene) and (not linked or linked==n)

func allowed(n):
	if not valid(n) or not n.is_visible_in_tree():return false
	var p=n
	while p:
		if p.get_meta("_edit_lock_",false):return false
		if p==canvas_scene:return true
		p=p.get_parent()
	return false

func inside(n):
	return not is_instance_valid(scope) or scope==n or scope.is_ancestor_of(n)

func sync(selected):
	var scene=EditorInterface.get_edited_scene_root()
	if scene!=canvas_scene or not selected.is_empty():last_selection.clear()
	if scene!=canvas_scene:
		clear()
		drop_path_targets()
		outside()
		canvas_scene=scene
	if not valid(scope) or (not changing and selected.any(func(n):return not inside(n))):outside()
	var targets=[]
	for node in selected:
		if not (node is Layer or node.has_meta("atelier_group")) or not allowed(node):
			targets.clear()
			break
		if not selected.any(func(other):return other!=node and other.is_ancestor_of(node)):
			targets.append(node)
	if targets!=roots:
		if not changing:area_selection=false
		if dragging_frame and not roots.is_empty():active_frame().cancel(host)
		dragging_frame=false
		pending_frame={}
	roots=targets
	# Access can temporarily clear roots without changing native selection.
	# Keep the exact IDs for Undo and resolve them only while accessible.
	if not changing and not path_targets.is_empty():
		var owners=path_owners(path_targets)
		if owners.size()!=selected.size() or not owners.all(func(n):return selected.has(n)):
			drop_path_targets()
	multi.sync(host,roots)
	if scope:
		back.text="‹ "+str(scope.name)
		back.tooltip_text=L10n.t("Выйти на уровень выше · Esc")
		back.show()

func select_nodes(items,keep_paths=false):
	if not keep_paths:drop_path_targets()
	if is_instance_valid(scope) and items.any(func(n):return not inside(n)):outside()
	var sel=EditorInterface.get_selection()
	changing=true
	sel.clear()
	for node in items:
		if valid(node):sel.add_node(node)
	if items.size()==1:EditorInterface.edit_node(items[0])
	host.sync()
	changing=false

func _version() -> int:
	var manager=host.get_undo_redo()
	var history=manager.get_history_undo_redo(manager.get_object_history_id(canvas_scene))
	return history.get_version() if history else -1

func deselect():
	if not host.edit_screen.active:return
	var saved:Dictionary={}
	if not roots.is_empty() and is_instance_valid(canvas_scene):
		saved={"scene":canvas_scene.get_instance_id(),"version":_version(),"depth":target_kind,
			"scope":scope,"roots":roots.duplicate(),"paths":path_targets.duplicate(),"area":area_selection}
	if mode!="pick" or host.pen.enabled.button_pressed:host.workspace.run("pick")
	area_selection=false
	select_nodes([])
	last_selection=saved

func can_restore() -> bool:
	if last_selection.is_empty() or not host.edit_screen.active or mode!="pick":return false
	var s=last_selection
	if not is_instance_valid(canvas_scene) or canvas_scene!=EditorInterface.get_edited_scene_root() or s.scene!=canvas_scene.get_instance_id() or s.version!=_version() or s.scope!=scope or s.depth!=target_kind:
		last_selection.clear()
		return false
	if host.edit_screen.locked or host.rig.has_preview() or host.edit_screen.gesture_active():return false
	if not roots.is_empty() or not EditorInterface.get_selection().get_selected_nodes().is_empty():return false
	if not s.roots.all(func(n):return allowed(n) and inside(n)) or not s.paths.all(func(ref):return not resolve_path(ref).is_empty()):
		last_selection.clear()
		return false
	return true

func restore_selection():
	if not can_restore():return
	var saved=last_selection
	last_selection={}
	area_selection=saved.area
	if saved.paths.is_empty():select_nodes(saved.roots)
	else:select_path_targets(saved.paths)
	host.edit_screen.refresh()
	host.edit_screen.canvas.grab_focus()

func path_ref(hit)->Dictionary:
	if hit.size()<2 or not is_instance_valid(hit[0]) or not hit[0] is Art:return {}
	var a=hit[0]
	var shapes=a.document.get("shapes",[])
	if hit[1]<0 or hit[1]>=shapes.size():return {}
	return {"art":a,"id":str(shapes[hit[1]].svg_id)}

func resolve_path(ref)->Dictionary:
	var a=ref.get("art")
	var id=str(ref.get("id",""))
	if not is_instance_valid(a) or not a is Art or id=="" or not allowed(a) or not inside(a):return {}
	if a.has_meta("atelier_image") or SceneLink.root(a,canvas_scene):return {}
	var shapes=a.document.get("shapes",[])
	var index=-1
	for i in shapes.size():
		if shapes[i].svg_id!=id:continue
		if index>=0:return {} # A duplicated ID is ambiguous, not a first match.
		index=i
	if index<0:return {}
	var s=shapes[index]
	if not s.curve or s.curve.point_count<2 or not s.png.is_empty() or not s.ink_visible:return {}
	if a.preview_layer!="" and (s.layers.is_empty() or s.layers[0]!=a.preview_layer):return {}
	return {"art":a,"id":id,"shape":s,"index":index}

func selected_paths()->Array:
	var result=[]
	for ref in path_targets:
		var path=resolve_path(ref)
		if not path.is_empty():result.append(path)
	return result

func path_primary()->Dictionary:
	var paths=selected_paths()
	return paths[-1] if not paths.is_empty() else {}

func path_intent()->bool:
	return not path_targets.is_empty()

func has_selected_path(a,id)->bool:
	for ref in path_targets:
		if ref.art==a and ref.id==id:return not resolve_path(ref).is_empty()
	return false

func has_selected_paths_for(a)->bool:
	return path_targets.any(func(ref):return ref.art==a)

func path_owners(paths)->Array:
	var result=[]
	for ref in paths:
		if not result.has(ref.art):result.append(ref.art)
	return result

func drop_path_targets():
	# Do not leave Pen pointing to the last explicit contour when the user
	# deliberately selects its whole layer. Unrelated brush/last-Pencil state
	# is not part of this selection and must survive.
	if is_instance_valid(host) and path_targets.any(func(p):return p.art==host.pen.path_owner and p.id==host.pen.path_id):
		host.pen.path_owner=null
		host.pen.path_id=""
	path_targets.clear()

func clear_path_targets():
	if path_targets.is_empty():return
	drop_path_targets()
	path_selection_changed()

func path_selection_changed():
	if not is_instance_valid(host):return
	# Moving from a compound fill to a stroke on the same layer does not
	# emit a Godot node selection change. Refresh the tool guards as well.
	if host.edit_screen.active and host.edit_screen.mode in ["pick","erase_path"]:
		host.edit_screen.refresh.call_deferred()
	host.pen.style_sync()
	host.context_inspector.schedule()
	host.workspace.layers.schedule()
	host.update_overlays()

func select_path_targets(targets:Array)->bool:
	if host.edit_screen.active and (host.rig.has_preview() or host.edit_screen.gesture_active()):return false
	var paths=[]
	for ref in targets:
		var resolved=resolve_path(ref)
		if resolved.is_empty():return false
		if not paths.any(func(p):return p.art==resolved.art and p.id==resolved.id):
			paths.append({"art":resolved.art,"id":resolved.id})
	if paths.is_empty():drop_path_targets()
	else:path_targets=paths
	var owners=path_owners(paths)
	var current=EditorInterface.get_selection().get_selected_nodes()
	if current.size()!=owners.size() or not owners.all(func(n):return current.has(n)):
		select_nodes(owners,true)
	project_primary_path()
	path_selection_changed()
	return true

func project_primary_path():
	var ref=path_primary()
	if ref.is_empty() or host.chosen!=ref.art or host.nodes.art!=ref.art:return
	host.pen.path_owner=ref.art
	host.pen.path_id=ref.id
	var picker=host.nodes.picker
	for i in picker.item_count:
		if picker.get_item_metadata(i)!=ref.index:continue
		if host.nodes.active!=ref.index:
			projecting_paths=true
			picker.select(i)
			picker.item_selected.emit(i)
			projecting_paths=false
		return

func path_kind()->bool:
	return target_kind in [1,2,3]

func apply_path_click(refs,e,area=false):
	area_selection=area
	var chosen=selected_paths().map(func(p):return {"art":p.art,"id":p.id}) if e.shift_pressed or e.ctrl_pressed else []
	for ref in refs:
		if ref.is_empty():continue
		var existing=chosen.find_custom(func(p):return p.art==ref.art and p.id==ref.id)
		if e.ctrl_pressed or (existing>=0 and not area and e.shift_pressed):
			if existing>=0:chosen.remove_at(existing)
		elif existing<0:chosen.append(ref)
	if chosen.is_empty() and mode=="pick" and host.edit_screen.active:
		deselect()
		return
	if not select_path_targets(chosen):return
	if not chosen.is_empty():host.workspace.layers.reveal(chosen[-1].art)


func enter(art,ref={}):
	if not valid(art) or SceneLink.root(art,canvas_scene):return
	var next=art
	if art is Art and art.symbol:
		next=art.original()
		if not allowed(next):return
	if not allowed(next):return
	# Resolve the original hit before switching tools clears the click.
	# An ambiguous or inaccessible path must not turn into its entire layer.
	var exact=next is Art and next==art and not ref.is_empty()
	if exact:
		if ref.art!=next or not select_path_targets([ref]):return
	elif next==scope:return
	if next!=scope:
		levels.append([scope,art])
		scope=next
		select_nodes([scope],exact)
	host.workspace.run("nodes" if scope is Art else "pick")
	if exact:project_primary_path()
	swallow_release=true

func leave():
	if levels.is_empty():return
	var pair=levels.pop_back()
	scope=pair[0] if valid(pair[0]) else null
	back.visible=scope!=null
	select_nodes([pair[1]] if valid(pair[1]) else [])
	host.workspace.run("pick")

func artwork() -> Array:
	return _collect_art(false)

func hit_artwork() -> Array:
	return _collect_art(true)

func _collect_art(include_linked: bool) -> Array:
	var items := []
	if not is_instance_valid(canvas_scene):
		return items
	for node in canvas_scene.find_children("*", "Node2D", true, false):
		if not node is Art:
			continue
		if node.owner == canvas_scene and allowed(node):
			items.append(node)
		elif include_linked and node.is_visible_in_tree():
			# The instance root owns selection. Internal locks do not make
			# a separate selectable host layer out of its private children.
			var linked = SceneLink.root(node, canvas_scene)
			if linked and allowed(linked):
				items.append(node)
	LayerStack.sort_front_first(items, LayerStack.paint_depth)
	return items

func depth(n: Node) -> int:
	return LayerStack.paint_depth(n)

# Mirror the vector renderer, including cut stroke intervals.
func screen_ink(xf,ink):
	return {"points":xf*ink.points,"indices":ink.indices,"outlines":ink.outlines}

func stroke_geometry(art,s,run,marks,xf,index,run_style={}):
	if run.size()<2:return []
	var r=art.stroke_representation(s,run,marks,run_style)
	if r.kind=="none":return []
	if r.kind=="mesh":
		return [xf*run,false,0.0,index,screen_ink(xf,Art.VariableStroke.editor_ink(r.ink))]
	return [xf*run,false,maxf(6.0,s.width*0.5*maxf(xf.x.length(),xf.y.length())+2.0),index]

func art_canvas(art)->Transform2D:
	# The selector also serves standalone renderer/performance consumers.
	return host.canvas_for(art) if is_instance_valid(host) else art.get_global_transform_with_canvas()

func geometry(art,include_unfilled=false):
	var paths=[]
	art.refresh_values()
	if art.has_method("image_outline"):
		var boundary=art.image_outline()
		if boundary.size()>2:paths.append([art_canvas(art)*boundary,true,0.0,-1])
		return paths
	for i in art.document.shapes.size():
		var material=art.document.shapes[i]
		var s=art.styled_shape(material)
		if not s.ink_visible:continue
		if s.compound_owner!="" and s.compound_owner!=s.svg_id:continue
		if not s.curve or (art.preview_layer!="" and (s.layers.is_empty() or s.layers[0]!=art.preview_layer)):continue
		var xf=art_canvas(art)*s.matrix
		var varied=not s.line_style.is_empty() or (not s.closed and not s.width_profile.is_empty())
		var plan=Art.Patch.prepare(art,s) if not art.patch_rule.is_empty() or not art.patch_preview.is_empty() else []
		var widths=[] if varied or plan else null
		var points=art.rendered_contour(material,widths,xf)
		if not s.line_style.get("corners",{}).is_empty():
			points=Art.VariableStroke.fillet(s,points,widths)
		if points.size()<2:continue
		if s.compound_owner!="" or not s.compound_curves.is_empty():
			var more=art.subpaths(s)
			if s.fill.a>0 or (include_unfilled and s.closed):
				var ink=art.compound_ink(s,points,more,art.fill_entry(i,points,more))
				if not ink.is_empty():paths.append([xf*points,true,0.0,i,screen_ink(xf,ink)])
			if s.stroke.a>0 and s.width>0:
				for run in more:
					var item=stroke_geometry(art,s,run,null,xf,i)
					if not item.is_empty():paths.append(item)
		elif (s.fill.a>0 or (include_unfilled and s.closed)) and points.size()>=3:
			var polygon=points.duplicate()
			if polygon[0]==polygon[-1]:polygon.resize(polygon.size()-1)
			var saved=art.fill_entry(i,polygon)
			var triangles=saved.indices if saved else Geometry2D.triangulate_polygon(polygon)
			if art.winding_fill(s,polygon,triangles,saved):
				var ink=art.compound_ink(s,points,[],saved)
				if not ink.is_empty():paths.append([xf*points,true,0.0,i,screen_ink(xf,ink)])
			elif not triangles.is_empty():
				var pieces=art.clip_patches(polygon,plan).pieces
				for piece in pieces:paths.append([xf*piece,true,0.0,i])
		if s.stroke.a<=0 or s.width<=0:continue
		if s.closed and points[0]!=points[-1]:points.append(points[0])
		var runs=[points]
		var run_marks=[widths]
		var styles=[]
		if plan:
			var result=art.cut_patches(s,points,widths,plan)
			if result.removed>0:
				runs=result.runs
				run_marks=result.run_marks
				styles=result.styles
		for ri in runs.size():
			var path=stroke_geometry(art,s,runs[ri],run_marks[ri],xf,i,styles[ri] if styles else {})
			if not path.is_empty():paths.append(path)
	return paths

# Overlay preview uses the same local paths as the latest actual draw.
# Hit testing always recomputes fresh geometry and includes its shape index.
func visible_geometry(art):
	if not art.overlay_ready:return geometry(art)
	var result=[]
	var world=art_canvas(art)
	for item in art.overlay_paths:
		var xf=world*item[0]
		if item.size()>5:result.append([xf*item[1],item[2],0.0,item[4],screen_ink(xf,item[5])])
		else:result.append([xf*item[1],item[2],0.0 if item[2] else maxf(6.0,item[3]*0.5*maxf(xf.x.length(),xf.y.length())+2.0),item[4]])
	return result

func watch_drawings(next):
	for n in watched_drawings:
		if is_instance_valid(n) and not next.has(n) and n.draw.is_connected(on_art_draw):n.draw.disconnect(on_art_draw)
	for n in next:
		if is_instance_valid(n) and not n.draw.is_connected(on_art_draw):n.draw.connect(on_art_draw)
	watched_drawings=next

func on_art_draw():
	if repaint_queued:return
	repaint_queued=true
	finish_repaint.call_deferred()

func finish_repaint():
	repaint_queued=false
	if is_instance_valid(host):host.update_overlays()

func touches_ink(ink,p,poly):
	var v=ink.points
	# Use the actual screen mesh, including moved holes and stroke tips.
	# A point outside cannot hit a triangle. Marquee keeps its full tests.
	if poly.is_empty() and v.size()>=12:
		var box=Rect2(v[0],Vector2.ZERO)
		for point in v:box=box.expand(point)
		if not box.grow(1.0).has_point(p):return false
	for i in range(0,ink.indices.size(),3):
		var tri=PackedVector2Array([v[ink.indices[i]],v[ink.indices[i+1]],v[ink.indices[i+2]]])
		if poly.is_empty():
			if Geometry2D.is_point_in_polygon(p,tri):return true
		else:
			for q in tri:
				if Geometry2D.is_point_in_polygon(q,poly):return true
			if Geometry2D.is_point_in_polygon(poly[0],tri):return true
			for a in 3:
				for j in poly.size():
					if Geometry2D.segment_intersects_segment(tri[a-1],tri[a],poly[j-1],poly[j])!=null:return true
	return false

func draw_ink_fill(overlay,ink,color):
	for i in range(0,ink.indices.size(),3):
		overlay.draw_colored_polygon(PackedVector2Array([ink.points[ink.indices[i]],ink.points[ink.indices[i+1]],ink.points[ink.indices[i+2]]]),color)

func draw_ink_outline(overlay,ink,color):
	for ids in ink.outlines:
		var line=PackedVector2Array()
		for i in ids:line.append(ink.points[i])
		if line.size()>1:overlay.draw_polyline(line,color,1.25,true)

func touches(path,p,poly):
	if path.size()>4:return touches_ink(path[4],p,poly)
	var pts=path[0]
	var fill=path[1]
	if fill and Geometry2D.is_point_in_polygon(p,pts):return true
	if poly.is_empty():
		if not fill:
			for i in range(1,pts.size()):
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p,pts[i-1],pts[i]))<=path[2]:return true
		return false
	if Geometry2D.is_point_in_polygon(pts[0],poly):return true
	for i in range(0 if fill else 1,pts.size()):
		for j in poly.size():
			if Geometry2D.segment_intersects_segment(pts[i-1],pts[i],poly[j-1],poly[j])!=null:return true
			if not fill and poly[j].distance_to(Geometry2D.get_closest_point_to_segment(poly[j],pts[i-1],pts[i]))<=path[2]:return true
	return false

# Only the Edit canvas may supply freshly rendered geometry for passive
# hover. The token is local to one synchronous draw pass; never retain it
# across input, a different camera/scene, or a later pose update.
func hover_stamp(art)->Array:
	if not art.overlay_ready:return []
	return [canvas_scene,art.motion_version,art_canvas(art),art.overlay_paths,art.document,art.preview_layer,art.pen_preview]

func hover_ready(art,rendered:Dictionary)->bool:
	var stamp=rendered.get(art,[])
	return not stamp.is_empty() and art.overlay_ready and stamp[0]==canvas_scene \
		and stamp[1]==art.motion_version and stamp[2]==art_canvas(art) \
		and is_same(stamp[3],art.overlay_paths) and is_same(stamp[4],art.document) \
		and stamp[5]==art.preview_layer and stamp[6]==art.pen_preview

func detail(p,kind=0):
	# Clicks, drags and overlap selection always resolve current geometry.
	return _detail(p,kind,{})

func hover_detail(p,kind,rendered:Dictionary):
	return _detail(p,kind,rendered)

# Round caps use a mesh with an exact outline. Give a plain two-point stroke
# the same six-pixel reach as regular lines only when no paint was hit.
func near_line(art,path,p)->bool:
	if path.size()<5 or path[1] or path[3]<0 or not art is Art:return false
	var s=art.document.shapes[path[3]]
	if s.closed or not s.curve or s.curve.point_count!=2 or not s.compound_curves.is_empty():return false
	if not s.width_profile.is_empty() or s.line_style.has("preset") or not s.line_style.get("profile",[]).is_empty():return false
	return touches([path[0],false,6.0],p,[])

func _detail(p,kind,rendered:Dictionary,allow_line=false):
	var nearby=[]
	for art in hit_artwork():
		var linked=SceneLink.root(art,canvas_scene)
		if not inside(linked if linked else art):continue
		var paths=visible_geometry(art) if hover_ready(art,rendered) else geometry(art)
		paths.reverse()
		for path in paths:
			if path[3]<0 and kind in [1,2,3]:continue
			if kind==2 and not path[1] or kind==3 and path[1]:continue
			if touches(path,p,[]):return [linked if linked else art,path[3],path[1]]
			if allow_line and nearby.is_empty() and not linked and near_line(art,path,p):
				var candidate=[art,path[3],false]
				if not _line_hit(candidate,p).is_empty():nearby=candidate
	return nearby

# Same fresh deformed paths and visual ordering as detail(). Art/folder
# choices collapse duplicate hits from fill+stroke and multiple contours.
# Path modes retain distinct curve indices; masks remain part of geometry().
func overlap_candidates(p,kind=0,alt=false):
	var result=[]
	var seen={}
	var folder=kind==4 or alt
	for art in hit_artwork():
		var linked=SceneLink.root(art,canvas_scene)
		if not inside(linked if linked else art):continue
		var paths=geometry(art)
		paths.reverse()
		for path in paths:
			if path[3]<0 and kind in [1,2,3]:continue
			if kind==2 and not path[1] or kind==3 and path[1]:continue
			if not touches(path,p,[]):continue
			var node=linked if linked else art
			if folder and not linked:
				var parents=ancestry(art)
				if not parents.is_empty() and allowed(parents[0]) and inside(parents[0]):node=parents[0]
			var shape_mode=not linked and not folder and kind in [1,2,3]
			var token=str(node.get_instance_id())+":"+str(path[3]) if shape_mode else str(node.get_instance_id())
			if seen.has(token):continue
			seen[token]=true
			result.append({"node":node,"hit":[art,path[3],path[1]],"shape":art.document.shapes[path[3]] if path[3]>=0 else null,"shape_mode":shape_mode,"kind":kind})
			if not shape_mode:break
	return result

func overlap_title(row):
	var n=row.node
	var folder=str(canvas_scene.get_path_to(n.get_parent())) if n!=canvas_scene else ""
	if folder==".":folder=""
	var caption=str(n.name)
	if row.shape_mode:
		var label=str(row.shape.svg_id)
		if label.is_empty():label=L10n.t("Кривая")
		caption+=" / "+label+" #"+str(row.hit[1]+1)
	if not folder.is_empty():caption+=" · "+folder
	return caption

func add_overlap_menu(parent,rows,p,alt=false):
	clear_overlap_hover()
	overlap_rows=rows.duplicate()
	overlap_position=p
	overlap_scene=canvas_scene
	overlap_kind=target_kind
	overlap_alt=alt
	if is_instance_valid(overlap_menu):overlap_menu.clear()
	if rows.size()<2:return
	if not is_instance_valid(overlap_menu):
		overlap_menu=PopupMenu.new()
		overlap_menu.name="AtelierUnderCursor"
		parent.add_child(overlap_menu)
		overlap_menu.id_focused.connect(preview_overlap)
		overlap_menu.id_pressed.connect(choose_overlap)
		overlap_menu.popup_hide.connect(clear_overlap_hover)
		parent.popup_hide.connect(clear_overlap_hover)
	for i in rows.size():
		var title=overlap_title(rows[i])
		var caption=title if title.length()<=64 else title.left(38)+"…"+title.right(23)
		overlap_menu.add_item(caption,i)
		overlap_menu.set_item_tooltip(i,title)
	parent.add_submenu_item(L10n.t("Под курсором · ")+str(rows.size()),str(overlap_menu.name))
	parent.set_item_tooltip(parent.item_count-1,L10n.t("Выбрать другой видимый рисунок под этой точкой; верхние в списке ближе к зрителю."))

func clear_overlap_hover():
	if overlap_hover<0:return
	overlap_hover=-1
	if is_instance_valid(host):host.update_overlays()

func preview_overlap(id):
	overlap_hover=id if id>=0 and id<overlap_rows.size() else -1
	if is_instance_valid(host):host.update_overlays()

func choose_overlap(id):
	clear_overlap_hover()
	if not is_instance_valid(host) or id<0 or id>=overlap_rows.size() or overlap_scene!=canvas_scene or overlap_scene!=EditorInterface.get_edited_scene_root():return
	if mode=="" or host.workspace.native_selection or target_kind!=overlap_kind or host.group_keys.active or host.workspace.layers.pose_drag():return
	var old=overlap_rows[id]
	# A pose, lock, scope, topology, or scene may have changed while the
	# submenu was open. Revalidate against fresh candidates, never a stale index.
	for row in overlap_candidates(overlap_position,overlap_kind,overlap_alt):
		if row.node!=old.node or row.shape_mode!=old.shape_mode:continue
		if row.shape_mode and row.shape!=old.shape:continue
		area_selection=false
		if row.shape_mode:
			var ref=path_ref(row.hit)
			if not ref.is_empty():select_path_targets([ref])
		else:select_nodes([row.node])
		host.workspace.refresh()
		host.update_overlays()
		return
	host.workspace.layers.status.text=L10n.t("Рисунок больше не находится под курсором или защищён. Повторите выбор.")

func paint_overlap(overlay,watched):
	if overlap_hover<0 or overlap_hover>=overlap_rows.size() or overlap_scene!=canvas_scene:return
	var row=overlap_rows[overlap_hover]
	var node=row.node
	if not allowed(node) or not inside(node):return
	if not node is Art:
		host.frame.paint(overlay,node,false,GROUP_COLOR)
		return
	if not watched.has(node):watched.append(node)
	for path in visible_geometry(node):
		if row.shape_mode and (path[3]!=row.hit[1] or path[3]>=node.document.shapes.size() or node.document.shapes[path[3]]!=row.shape):continue
		if row.kind==2 and not path[1] or row.kind==3 and path[1]:continue
		outline(overlay,path,Giz.SELECTED)

func ancestry(n):
	var parents=[]
	if not valid(n):return parents
	var p=n.get_parent()
	while valid(p):
		if (p is Layer and not p is Art) or p.has_meta("atelier_group"):parents.append(p)
		if p==canvas_scene:break
		p=p.get_parent()
	return parents

func parent_choice(outer=false):
	var selected=EditorInterface.get_selection().get_selected_nodes()
	if selected.size()!=1:return
	var parents=ancestry(selected[0])
	if parents.is_empty():return
	var next=parents[-1] if outer else parents[0]
	if not allowed(next):return
	outside()
	select_nodes([next])
	host.workspace.run("pick")

# Passive panels retain their page; no transform and no interception of native nodes.
func passive(e,keep_nodes=false):
	if not e is InputEventMouseButton or e.button_index!=MOUSE_BUTTON_LEFT or not e.pressed:return false
	var hit=detail(e.position,target_kind)
	if hit.is_empty():
		# In inactive Atelier panels, clicking empty canvas must not drop the
		# native selection and with it Godot's canvas forwarding. Preserve panel.
		if not host.workspace.native_selection and not roots.is_empty() and roots.all(func(n):return valid(n)):
			swallow_release=true
			return true
		return false
	var n=hit[0]
	if e.alt_pressed or target_kind==4:
		var parents=ancestry(n)
		if not parents.is_empty():n=parents[0]
	var nodes=host.nodes
	var switch_path=keep_nodes and host.edit_screen.active and e.get_modifiers_mask()==0 and n==nodes.art and hit[1]>=0 and hit[1]!=nodes.active
	var ref=path_ref(hit)
	if not ref.is_empty() and not e.alt_pressed and target_kind!=4 and (path_kind() or keep_nodes):
		apply_path_click([ref],e)
	else:apply_click([n],e)
	if keep_nodes and host.chosen is Art and not host.chosen.has_meta("atelier_image") and allowed(host.chosen):
		host.workspace.show_page(host.pen.panel)
		host.nodes.toggle.button_pressed=true
		project_primary_path()

	# Clicking a visible anchor on another path in the current Ink should
	# select the point as well as the path. Do not start a drag on hidden
	# handles or reinterpret multi-selection and group gestures.
	if switch_path and host.chosen==n and nodes.art==n and nodes.active==hit[1] and nodes.usable() and not nodes.in_pose():
		var shape=n.document.shapes[nodes.active]
		var point=Giz.nearest(nodes.Gesture.handles(shape,nodes.matrix()),e.position)
		if point and point[1]==nodes.Part.ANCHOR:nodes.select_detail(true,point[0],e)
	swallow_release=true
	return true

func path_hits(p,poly,kind):
	var found=[]
	for a in artwork():
		if not inside(a):continue
		for path in geometry(a):
			if path[3]<0 or (kind==2 and not path[1]) or (kind==3 and path[1]):continue
			if not touches(path,p,poly):continue
			var ref=path_ref([a,path[3]])
			if ref.is_empty() or resolve_path(ref).is_empty():continue
			if not found.any(func(old):return old.art==a and old.id==ref.id):
				found.append(ref)
	return found

func hits(p,poly,folders,kind=0):
	var found=[]
	for art in hit_artwork():
		var linked=SceneLink.root(art,canvas_scene)
		if not inside(linked if linked else art):continue
		for path in geometry(art):
			if path[3]<0 and kind in [1,2,3]:continue
			if kind==2 and not path[1] or kind==3 and path[1]:continue
			if touches(path,p,poly):
				var n=linked if linked else art
				if not linked and folders and art!=scope and (art.get_parent() is Layer or art.get_parent().has_meta("atelier_group")):n=art.get_parent()
				if not found.has(n):found.append(n)
				if poly.is_empty():return found
				break
	return found

func region():
	if mode=="lasso":return trace
	var a=trace[0]
	var b=trace[-1]
	return PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)])

func active_frame():
	return multi if roots.size()>1 else host.frame

func subject():
	return multi.proxy if roots.size()>1 else roots[0]

func paint(overlay,include_area_trace=true,rendered_hover:Dictionary={}):
	var watched=[]
	if scope and valid(scope) and not host.edit_screen.active:
		for n in artwork():
			if inside(n):continue
			watched.append(n)
			for path in visible_geometry(n):
				if path.size()>4:draw_ink_fill(overlay,path[4],Color(0.1,0.13,0.18,0.65))
				elif path[1]:overlay.draw_colored_polygon(path[0],Color(0.1,0.13,0.18,0.59))
				else:overlay.draw_polyline(path[0],Color(0.1,0.13,0.18,0.65),path[2]*2)
	if mode=="":
		watch_drawings(watched)
		return
	var combined=is_combined()
	var bend_hint=Vector2.INF
	var paths=selected_paths()
	if host.edit_screen.active and mode=="pick" and (not combined or not paths.is_empty()) and not dragging_frame and not trace:
		var mouse=overlay.get_local_mouse_position()
		if Rect2(Vector2.ZERO,overlay.size).has_point(mouse):
			var hover=_detail(mouse,target_kind,rendered_hover,true)
			var ref=path_ref(hover)
			if pending_frame.is_empty() and host.edit_screen.color_tools.active=="" and not host.edit_screen.color_tools.sampling and not host.edit_screen.hand_tool.button_pressed and not _line_hit(hover,mouse).is_empty():
				bend_hint=mouse
			if hover and hover[0] is Art and (not roots.has(hover[0]) or (path_kind() and not ref.is_empty() and not has_selected_path(ref.art,ref.id))):
				for run in visible_geometry(hover[0]):
					if run[3]==hover[1] and run[1]==hover[2]:outline(overlay,run,Giz.HOT)
	if not paths.is_empty():
		# Do not draw a bounding transform for whole Art when the selected
		# participants are contours. Each painted path has its own identity.
		for ref in paths:
			if not watched.has(ref.art):watched.append(ref.art)
			var visual_index=ref.index
			if ref.shape.compound_owner!="" and ref.shape.compound_owner!=ref.id:
				visual_index=ref.art.document.shapes.find_custom(func(s):return s.svg_id==ref.shape.compound_owner)
			for run in visible_geometry(ref.art):
				if run[3]!=visual_index:continue
				if target_kind==2 and not run[1] or target_kind==3 and run[1]:continue
				outline(overlay,run,Giz.SELECTED)
	elif not path_intent() and not roots.is_empty() and roots.all(func(n):return valid(n)):
		for root in roots:
			var drawings=[root] if root is Art else root.find_children("*","Node2D",true,false)
			for drawing in drawings:
				if not drawing is Art or not drawing.is_visible_in_tree():continue
				if not watched.has(drawing):watched.append(drawing)
				# Watch children for bounds changes, never reveal occluded paths.
				if combined:continue
				var previous=null
				for path in visible_geometry(drawing):
					if not area_selection and target_kind in [1,2,3] and host.nodes.art==root and host.nodes.active>=0 and path[3]!=host.nodes.active:continue
					if target_kind==2 and not path[1] or target_kind==3 and path[1]:continue
					# A closed fill and its uncut stroke often share a boundary.
					if path.size()==4 and path[0]==previous:continue
					outline(overlay,path,Color(Giz.SELECTED,0.5) if drawing.overlay_failed_fills.has(path[3]) else Giz.SELECTED)
					previous=path[0]+PackedVector2Array([path[0][0]]) if path[1] else null
		var pointer_available=not host.edit_screen.active or (host.edit_screen.color_tools.active=="" and not host.edit_screen.color_tools.sampling and not host.edit_screen.hand_tool.button_pressed)
		var handles=mode!="scissors" and not area_mode() and frame_allowed() and pointer_available
		if handles or combined:active_frame().paint(overlay,subject(),handles,selection_color())
	if mode=="scissors" and host.edit_screen.active:scissors.paint(host,overlay)
	if bend_hint.is_finite():
		var unit=Giz.scale_ui()
		var center=bend_hint+Vector2(14,8)*unit
		overlay.draw_arc(center,9*unit,0.15*PI,0.85*PI,16,Giz.INK,4*unit,true)
		overlay.draw_arc(center,9*unit,0.15*PI,0.85*PI,16,Giz.ACTIVE,2*unit,true)
	paint_overlap(overlay,watched)
	watch_drawings(watched)
	if include_area_trace or not area_mode():
		var view=overlay.gesture_view() if overlay.has_method("gesture_view") else Transform2D.IDENTITY
		paint_trace(overlay,view)

func paint_trace(overlay,view:Transform2D):
	if trace.size()<2:return
	var poly=view*region()
	poly.append(poly[0])
	Giz.path(overlay,poly,Color("78f5df"),1.25)

func frame_allowed():
	return not path_intent() and host.workspace.layers.pose_lock_reason().is_empty() and not roots.is_empty() and roots.all(func(n):return allowed(n) and not host.workspace.layers.protected(n,true))

func apply_click(items,e,area=false):
	area_selection=area
	var chosen=roots.duplicate() if e.shift_pressed or e.ctrl_pressed else []
	for n in items:
		if e.ctrl_pressed or (chosen.has(n) and not area):chosen.erase(n)
		elif not chosen.has(n):chosen.append(n)
	# Edit receives input directly. Only native 2D needs a forwarding anchor.
	if chosen.is_empty() and host.edit_screen.active and mode=="pick" and not host.workspace.key_held():
		deselect()
		return
	if chosen.is_empty() and not host.workspace.native_selection:
		var anchor=host.pick_anchor(canvas_scene) if not host.workspace.key_held() else null
		if anchor:chosen=[anchor]
		elif not host.workspace.key_held() and allowed(host.rig.root):chosen=[host.rig.root]
		else:chosen=roots.filter(func(n):return valid(n))
		if chosen==EditorInterface.get_selection().get_selected_nodes():return
	select_nodes(chosen)
	if not area and items.size()==1 and items[0] in chosen:
		host.workspace.layers.reveal(items[0])

# Only an unmodified press on the visible interior of an independent Line
# can bend. Endpoints, groups, gaps and explicit Transform keep their gizmos.
func _line_hit(hit,p)->Dictionary:
	if not host.edit_screen.active or mode!="pick" or target_kind not in [0,1,3] or hit.is_empty() or hit[2]:return {}
	if is_combined() or path_targets.size()>1:return {}
	var row=resolve_path(path_ref(hit))
	if row.is_empty() or row.shape.closed or row.shape.curve.point_count!=2:return {}
	if row.art.pen_preview or host.workspace.layers.protected(row.art) or not host.workspace.layers.pose_lock_reason().is_empty():return {}
	if not roots.is_empty() and roots[0]!=row.art and frame_allowed():return {}
	if path_intent() and not has_selected_path(row.art,row.id):return {}
	var xf=art_canvas(row.art)*row.shape.matrix
	if not xf.is_finite() or is_zero_approx(xf.determinant()):return {}
	var controls=Giz.segment_controls(row.shape,xf,0)
	if minf(p.distance_to(controls[0]),p.distance_to(controls[3]))<=10*Giz.scale_ui():return {}
	if Giz.edge_at(row.shape,xf,p)!=0:return {}
	row.xf=xf
	row.controls=controls
	return row

func _hold_line(hit)->bool:
	var row=_line_hit(hit,start)
	if row.is_empty():return false
	if frame_allowed() and active_frame().move_handle(active_frame().layout(subject()),start):return hold_frame()
	if preload("path_ops.gd").blocker(row.art,row.shape)!="":return false
	var bend=Giz.Gesture.new()
	bend.begin_segment(row.art.document,row.index,row.xf,0,start,Giz.nearest_parameter(row.controls,start))
	pending_frame={"art":row.art,"bend":bend,"next":bend.preview.shapes[row.index],"index":row.index,"controls":row.controls}
	return true

func _bend_line(e,release):
	var held=pending_frame
	var row=resolve_path(picked_path)
	if row.is_empty() or not is_same(row.art.document,held.bend.original) or row.shape.curve!=held.bend.source or (row.art.pen_preview and row.art.pen_preview!=held.next):
		pending_frame={}
		return
	held.bend.bend_line(e.position,held.index,held.controls)
	if not release:
		row.art.pen_preview=held.next if held.bend.changed else null
		row.art.queue_redraw()
		host.redraw_atelier()
		return
	pending_frame={}
	if not held.bend.changed:
		if path_kind():apply_path_click([picked_path],click_press)
		else:apply_click([clicked],click_press)
		return
	if not host.workspace.layers.guard("nodes"):return
	var problem=preload("path_ops.gd").blocker(row.art,row.shape)
	if problem=="":problem=preload("topology.gd").new().commit(host,row.art,held.next,L10n.pair("Изгиб линии","Bend line"))
	if problem!="":host.workspace.layers.status.text=problem

func hold_frame():
	pending_frame={"press":click_press,"roots":roots.duplicate()}
	return true

func start_pending_frame(e):
	var pending=pending_frame
	pending_frame={}
	if pending.roots!=roots or not frame_allowed():return
	var f=active_frame()
	f.begin(host,subject(),pending.press)
	if not f.drag.is_empty():f.input(host,subject(),e)
	dragging_frame=not f.drag.is_empty()

func flip(horizontal:bool):
	if not frame_allowed() or gesture_active() or host.edit_screen.gesture_active():return
	var f=active_frame()
	var n=subject()
	var data=f.layout(n)
	if data.is_empty():return
	var center:Vector2=data.anchor if roots.size()>1 else n.global_transform*data.anchor
	var reflection=Transform2D.FLIP_X if horizontal else Transform2D.FLIP_Y
	reflection.origin=center-reflection*center
	if roots.size()>1:
		multi.numeric(host,reflection)
	else:
		var parent=f.parent_world(n)
		if absf(parent.determinant())<0.000001:return
		host.change(n,"transform",n.transform,parent.affine_inverse()*reflection*n.global_transform,L10n.pair("Отразить","Flip"))
	host.redraw_atelier()

# A completed drawing still shows the selection frame. Only a handle or
# unpainted interior can move it. The active tool owns the painted area.
func created_frame_press(e: InputEventMouseButton, owner_node=null):
	if not e.pressed or roots.size()!=1 or (owner_node and roots[0]!=owner_node) or not frame_allowed():return false
	var f=active_frame()
	var data=f.layout(subject())
	if e.button_index==MOUSE_BUTTON_RIGHT:
		return f.contains(data,e.position) and explicit_frame(e)
	if e.button_index!=MOUSE_BUTTON_LEFT:return false
	if f.move_handle(data,e.position) or f.hit(data,e.position)!=f.MOVE:
		return explicit_frame(e)
	if not e.alt_pressed and not e.shift_pressed and f.contains(data,e.position) and detail(e.position).is_empty():
		return explicit_frame(e)
	return false

func explicit_frame(e):
	# Same Frame/MultiFrame math as Pick; deliberate transform never retargets.
	if not frame_allowed():
		if dragging_frame:clear_drag()
		return false
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		if dragging_frame:clear_drag()
		elif host.edit_screen.active:deselect()
		else:host.workspace.run("pick")
		return true
	var f=active_frame()
	if not dragging_frame:
		var data=f.layout(subject())
		if data.is_empty():return false
		if host.edit_screen.active and e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT and not e.ctrl_pressed and f.hit(data,e.position)==f.MOVE and not f.contains(data,e.position):
			deselect()
			swallow_release=true
			return true
	if not dragging_frame and e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_RIGHT:
		host.workspace.layers.show_context()
		return true
	var handled=f.input(host,subject(),e)
	dragging_frame=not f.drag.is_empty()
	return handled

func handle(e):
	if mode=="frame":return explicit_frame(e)
	# A double-click can switch to Nodes before its release. Eat only the
	# corresponding release, never the next click in the node editor.
	if swallow_release and e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		swallow_release=false
		if not e.pressed:return true
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		if not pending_frame.is_empty():pending_frame={}
		elif dragging_frame:clear_drag()
		elif not trace.is_empty():trace.clear()
		elif scope and not host.nodes.drag and not host.pen.draft and host.frame.drag.is_empty():leave()
		elif host.edit_screen.active and mode=="pick" and not roots.is_empty():deselect()
		else:return false
		return true
	if mode=="":return false
	if not pending_frame.is_empty():
		if e is InputEventKey and e.pressed and e.ctrl_pressed and e.keycode==KEY_Z:
			pending_frame={}
			return false
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:
			pending_frame={}
			return true
		if e is InputEventMouseMotion:
			if (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:
				pending_frame={}
				return false
			if pending_frame.has("bend"):_bend_line(e,false)
			elif e.position.distance_to(start)>=DRAG_THRESHOLD:start_pending_frame(e)
			return true
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
			if pending_frame.has("bend"):
				_bend_line(e,true)
				return true
			# A fast drag may arrive as press + release with no intermediate motion.
			if e.position.distance_to(start)>=DRAG_THRESHOLD:
				start_pending_frame(e)
				return true
			pending_frame={}
			# Click-through on visible leaf; a stationary frame handle outside
			# artwork simply retains the selection.
			if valid(clicked):
				if path_kind() and not click_press.alt_pressed and not picked_path.is_empty():apply_path_click([picked_path],click_press)
				else:apply_click([clicked],click_press)
			return true
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
			# Recover if release was lost outside the canvas.
			pending_frame={}
		else:return false
	if dragging_frame:
		if roots.is_empty():return false
		if e is InputEventMouseMotion and (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:
			clear_drag()
			return false
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
			clear_drag()
		else:
			var f=active_frame()
			f.input(host,subject(),e)
			dragging_frame=not f.drag.is_empty()
			return true
	if e is InputEventMouseMotion and not trace.is_empty():
		# A lost release (e.g. outside the viewport) cancels the gesture,
		# rather than leaving a lasso attached to an unrelated next click.
		if (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:
			trace.clear()
			return true
		if e.position.distance_to(trace[-1])>=2:trace.append(e.position)
		return true
	if not e is InputEventMouseButton:return false
	if e.button_index==2 and e.pressed:
		if not trace.is_empty():trace.clear()
		elif scope:leave()
		else:return false
		return true
	if e.button_index!=1:return false
	if e.pressed:
		start=e.position
		click_press=e.duplicate()
		trace.clear()
		var unmodified=not e.double_click and e.get_modifiers_mask()==0
		var picked_detail=_detail(start,target_kind,{},unmodified and mode=="pick" and host.edit_screen.active)
		picked_path=path_ref(picked_detail)
		clicked=picked_detail[0] if not picked_detail.is_empty() else null
		if clicked and (e.alt_pressed or target_kind==4):
			var parents=ancestry(clicked)
			if not parents.is_empty() and inside(parents[0]):clicked=parents[0]
		if e.double_click and area_mode() and frame_allowed() and clicked and roots.any(func(n):return n==clicked or n.is_ancestor_of(clicked)) and not (e.shift_pressed or e.ctrl_pressed or e.alt_pressed):
			# Explicit frame mode retains the marquee's entire selection.
			host.edit_screen.choose("frame")
			return true
		if e.double_click and not area_mode():
			if not host.workspace.layers.pose_lock_reason().is_empty():
				if clicked:apply_click([clicked],e)
				swallow_release=true
			elif clicked:enter(clicked,picked_path)
			elif scope:leave()
			return true
		# A flat line's midpoint can coincide with the default frame pivot.
		# Direct ink wins there. The dedicated move handle still always wins.
		if unmodified and _hold_line(picked_detail):return true
		# The pick-depth preset is independent of the actual selection. A layer
		# selected in the tree can show a frame even while depth is Curve/Fill/Stroke.
		# Once a path is selected, frame_allowed() rejects layer transforms.
		if mode=="pick" and frame_allowed() and not e.ctrl_pressed:
			var f=active_frame()
			var data=f.layout(subject())
			var kind=f.hit(data,start)
			# Shift may already be down when the rotation handle is grabbed.
			if kind in range(9) or f.move_handle(data,start):return hold_frame()
			if not e.alt_pressed and not e.shift_pressed and (not clicked or roots.size()>1) and f.contains(data,start):
				return hold_frame()
			if not e.alt_pressed and not e.shift_pressed and (kind!=f.MOVE or (clicked and roots.any(func(n):return n==clicked or n.is_ancestor_of(clicked)))):
				return hold_frame()
		trace.append(start)
	elif not trace.is_empty():
		trace.append(e.position)
		# Rectangle can be evaluated solely from its start and release.
		# Freeform lasso requires three sampled points and a real gesture.
		var area=(trace.size()>=3 and (start.distance_to(e.position)>4 or trace.size()>4)) if mode=="lasso" else (start.distance_to(e.position)>=DRAG_THRESHOLD)
		var modifiers=e if area else click_press
		if path_kind() and not modifiers.alt_pressed:
			var refs=path_hits(start,region(),target_kind) if area else ([] if picked_path.is_empty() else [picked_path])
			trace.clear()
			if not area and not picked_path.is_empty() and resolve_path(picked_path).is_empty():
				return true
			apply_path_click(refs,modifiers,area)
		else:
			var result=hits(start,region(),modifiers.alt_pressed or target_kind==4,target_kind) if area else ([clicked] if valid(clicked) else [])
			trace.clear()
			if area:result=result.filter(func(n):return not result.any(func(other):return n!=other and other.is_ancestor_of(n)))
			# Click modifiers belong to mouse-down. Keep live modifiers for drags.
			apply_click(result,modifiers,area)
		# Selection target and gesture are independent. Repeat lasso or
		# rectangle until the user explicitly chooses a different tool.
		host.workspace.refresh()
	return true

func gesture_active() -> bool:
	return dragging_frame or not pending_frame.is_empty() or not trace.is_empty() or not scissors.drag.is_empty()

func cancel_interaction():
	scissors.cancel()
	if dragging_frame:
		clear_drag()
	pending_frame = {}
	trace.clear()
	swallow_release = false

func clear_drag():
	active_frame().cancel(host)
	dragging_frame=false


