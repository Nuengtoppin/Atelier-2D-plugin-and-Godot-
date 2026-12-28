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
var target_kind=0 # Artwork, curve, fill, stroke, parent
var picked_detail=[]
var scope
var levels=[]
var back
var multi=Multi.new()
var roots=[]
var trace=PackedVector2Array()
var clicked
var click_press:InputEventMouseButton
var area_selection=false
var start=Vector2.ZERO
var changing=false
var canvas_scene
var dragging_frame=false
var pending_frame={}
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

func close():
	overlap_rows.clear()
	overlap_hover=-1
	watch_drawings([])
	multi.close(host)
	host=null

func area_mode():
	return mode in ["lasso","marquee"]

func clear():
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
	if scene!=canvas_scene:
		clear()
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
	multi.sync(host,roots)
	if scope:
		back.text="‹ "+str(scope.name)
		back.tooltip_text=L10n.t("Выйти на уровень выше · Esc")
		back.show()

func select_nodes(items):
	var sel=EditorInterface.get_selection()
	changing=true
	sel.clear()
	for node in items:
		if valid(node):sel.add_node(node)
	if items.size()==1:EditorInterface.edit_node(items[0])
	host.sync()
	changing=false

func enter(art):
	if not valid(art) or SceneLink.root(art,canvas_scene):return
	var next=art
	if art is Art and art.symbol:
		next=art.original()
		if not allowed(next):return
	if not allowed(next) or next==scope:return
	levels.append([scope,art])
	scope=next
	select_nodes([scope])
	host.workspace.run("nodes" if scope is Art else "pick")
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
				var ink=art.compound_ink(s,points,more)
				if not ink.is_empty():paths.append([xf*points,true,0.0,i,screen_ink(xf,ink)])
			if s.stroke.a>0 and s.width>0:
				for run in more:
					var item=stroke_geometry(art,s,run,null,xf,i)
					if not item.is_empty():paths.append(item)
		elif (s.fill.a>0 or (include_unfilled and s.closed)) and points.size()>=3:
			var polygon=points.duplicate()
			if polygon[0]==polygon[-1]:polygon.resize(polygon.size()-1)
			if polygon.size()>=3 and not Geometry2D.triangulate_polygon(polygon).is_empty():
				var pieces=art.clip_patches(polygon,plan).pieces
				for piece in pieces:paths.append([xf*piece,true,0.0,i])
			elif s.has_meta("svg_fill_rule"):
				var ink=art.compound_ink(s,points,[])
				if not ink.is_empty():paths.append([xf*points,true,0.0,i,screen_ink(xf,ink)])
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

func detail(p,kind=0):
	for art in hit_artwork():
		var linked=SceneLink.root(art,canvas_scene)
		if not inside(linked if linked else art):continue
		var paths=geometry(art)
		paths.reverse()
		for path in paths:
			if path[3]<0 and kind in [1,2,3]:continue
			if kind==2 and not path[1] or kind==3 and path[1]:continue
			if touches(path,p,[]):return [linked if linked else art,path[3],path[1]]
	return []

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
		select_nodes([row.node])
		if row.shape_mode:select_shape(row.hit)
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

func select_shape(hit):
	if hit.is_empty() or host.chosen!=hit[0] or host.nodes.art!=hit[0]:return
	var picker=host.nodes.picker
	for i in picker.item_count:
		if picker.get_item_metadata(i)==hit[1]:
			host.pen.path_owner=hit[0]
			host.pen.path_id=hit[0].document.shapes[hit[1]].svg_id
			if host.nodes.active!=hit[1]:
				picker.select(i)
				picker.item_selected.emit(i)
			host.workspace.refresh()
			return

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
	apply_click([n],e)
	if keep_nodes and host.chosen is Art and not host.chosen.has_meta("atelier_image") and allowed(host.chosen):
		host.workspace.show_page(host.pen.panel)
		host.nodes.toggle.button_pressed=true
	select_shape(hit)
	# Clicking a visible anchor on another path in the current Ink should
	# select the point as well as the path. Do not start a drag on hidden
	# handles or reinterpret multi-selection and group gestures.
	if switch_path and host.chosen==n and nodes.art==n and nodes.active==hit[1] and nodes.usable() and not nodes.in_pose():
		var shape=n.document.shapes[nodes.active]
		var point=Giz.nearest(nodes.Gesture.handles(shape,nodes.matrix()),e.position)
		if point and point[1]==nodes.Part.ANCHOR:nodes.select_detail(true,point[0],e)
	swallow_release=true
	return true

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

func paint(overlay,include_area_trace=true):
	var watched=[]
	if scope and valid(scope):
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
	if host.edit_screen.active and mode=="pick" and not combined and not dragging_frame and not trace:
		var mouse=overlay.get_local_mouse_position()
		if Rect2(Vector2.ZERO,overlay.size).has_point(mouse):
			var hover=detail(mouse,target_kind)
			if hover and hover[0] is Art and not roots.has(hover[0]):
				for run in visible_geometry(hover[0]):
					if run[3]==hover[1] and run[1]==hover[2]:outline(overlay,run,Giz.HOT)
	if not roots.is_empty() and roots.all(func(n):return valid(n)):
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
		var handles=not area_mode() and frame_allowed()
		if handles or combined:active_frame().paint(overlay,subject(),handles,selection_color())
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
	return host.workspace.layers.pose_lock_reason().is_empty() and not roots.is_empty() and roots.all(func(n):return allowed(n) and not host.workspace.layers.protected(n,true))

func apply_click(items,e,area=false):
	area_selection=area
	var chosen=roots.duplicate() if e.shift_pressed or e.ctrl_pressed else []
	for n in items:
		if e.ctrl_pressed or (chosen.has(n) and not area):chosen.erase(n)
		elif not chosen.has(n):chosen.append(n)
	# Edit receives input directly. Only native 2D needs a forwarding anchor.
	if chosen.is_empty() and host.edit_screen.active and mode=="pick" and not host.workspace.key_held():
		select_nodes([])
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

func explicit_frame(e):
	# Same Frame/MultiFrame math as Pick; deliberate transform never retargets.
	if not frame_allowed():
		if dragging_frame:clear_drag()
		return false
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		if dragging_frame:clear_drag()
		else:host.workspace.run("pick")
		return true
	var f=active_frame()
	if not dragging_frame and f.bounds(subject())==null:return false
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
			if e.position.distance_to(start)>=DRAG_THRESHOLD:start_pending_frame(e)
			return true
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
			# A fast drag may arrive as press + release with no intermediate motion.
			if e.position.distance_to(start)>=DRAG_THRESHOLD:
				start_pending_frame(e)
				return true
			pending_frame={}
			# Click-through on visible leaf; a stationary frame handle outside
			# artwork simply retains the selection.
			if valid(clicked):apply_click([clicked],click_press)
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
		picked_detail=detail(start,target_kind)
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
			elif clicked:
				enter(clicked)
				select_shape(picked_detail)
			elif scope:leave()
			return true
		if mode=="pick" and target_kind in [0,4] and frame_allowed() and not e.ctrl_pressed:
			var f=active_frame()
			var data=f.layout(subject())
			var kind=f.hit(data,start)
			# Shift may already be down when the rotation handle is grabbed.
			if kind in range(9):return hold_frame()
			if not e.alt_pressed and not e.shift_pressed and (kind!=f.MOVE or (clicked and roots.any(func(n):return n==clicked or n.is_ancestor_of(clicked)))):
				return hold_frame()
		trace.append(start)
	elif not trace.is_empty():
		trace.append(e.position)
		# Rectangle can be evaluated solely from its start and release.
		# Freeform lasso requires three sampled points and a real gesture.
		var area=(trace.size()>=3 and (start.distance_to(e.position)>4 or trace.size()>4)) if mode=="lasso" else (start.distance_to(e.position)>=DRAG_THRESHOLD)
		var result=hits(start,region(),e.alt_pressed or target_kind==4,target_kind) if area else ([clicked] if valid(clicked) else [])
		trace.clear()
		if area:result=result.filter(func(n):return not result.any(func(other):return n!=other and other.is_ancestor_of(n)))
		# Click modifiers belong to mouse-down. Keep live modifiers for drags.
		apply_click(result,e if area else click_press,area)
		if not area and target_kind in [1,2,3]:select_shape(picked_detail)
		# Selection target and gesture are independent. Repeat lasso or
		# rectangle until the user explicitly chooses a different tool.
		host.workspace.refresh()
	return true

func gesture_active() -> bool:
	return dragging_frame or not pending_frame.is_empty() or not trace.is_empty()

func cancel_interaction():
	if dragging_frame:
		clear_drag()
	pending_frame = {}
	trace.clear()
	swallow_release = false

func clear_drag():
	active_frame().cancel(host)
	dragging_frame=false


