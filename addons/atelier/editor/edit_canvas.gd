@tool
extends Control
const L10n = preload("localization.gd")

const Giz=preload("gizmos.gd")
const SceneLink=preload("scene_link.gd")
## Editor-only viewport. It draws the actual scene's Art through render_to();
## no copy of an editable document, bone, shape, or solver lives here.
const Art=preload("../runtime/art.gd")

# CanvasItem draw commands accept shape-local coordinates. This adapter adds
# the independent view and actual Art world transform to the existing renderer.
const Sink=preload("../runtime/screen_renderer.gd")

var host
var screen
var scene:Node
var zoom=1.0
var offset=Vector2.ZERO
var panning=false
var last_pan=Vector2.ZERO
var last_stamp=[]
var poll=0.0
var draw_pass=0
var rendered_ids=[]
var observed=[]

func setup(plugin,owner_screen):
	host=plugin
	screen=owner_screen
	mouse_exited.connect(func():
		if is_instance_valid(host):host.nodes.clear_hover()
		queue_redraw())
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	focus_mode=Control.FOCUS_ALL
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	custom_minimum_size=Vector2(260,220)
	resized.connect(queue_redraw)
	focus_exited.connect(cancel_interaction)
	set_process(false)

func camera()->Transform2D:
	return Transform2D(Vector2(zoom,0),Vector2(0,zoom),offset)

func visible_art():
	var list=[]
	if not is_instance_valid(scene):return list
	var all=scene.find_children("*","Node2D",true,false)
	all.push_front(scene)
	for n in all:
		if n is Art and n.is_visible_in_tree() and (n==scene or n.owner==scene or SceneLink.root(n,scene)!=null):list.append(n)
	# Reverse painter's order of the existing hit test, but also draw locked
	# layers. Locks are authoring restrictions, not a visibility operation.
	list.sort_custom(func(a,b):
		var x=host.picking.depth(a)
		var y=host.picking.depth(b)
		return x<y if x!=y else b.is_greater_than(a))
	return list

func tint_for(art):
	var result=art.self_modulate
	var n=art
	while n is CanvasItem:
		result*=n.modulate
		if n==scene:break
		n=n.get_parent()
	return result

func sync_scene(next):
	if scene==next:
		queue_redraw()
		return
	cancel_interaction()
	scene=next
	last_stamp=[]
	queue_redraw()
	# First fit waits for scene and canvas readiness in EditScreen.

func set_active(on):
	set_process(on)
	if not on:
		cancel_interaction()
		observe([])
	else:
		last_stamp=[]
		queue_redraw()

func observe(items):
	for a in observed:
		if is_instance_valid(a) and not items.has(a) and a.draw.is_connected(source_drawn):a.draw.disconnect(source_drawn)
	for a in items:
		if not observed.has(a) and not a.draw.is_connected(source_drawn):a.draw.connect(source_drawn)
	observed=items

func source_drawn():
	if screen.active:queue_redraw()

# The editor may not render the native canvas while this tab is active.
# Independently notice real document/pose revisions and transforms, without
# repeatedly tessellating a static unchanged scene.
func _process(delta):
	if not screen.active:return
	if screen.mode=="fx" and host.influences.soft.grab.button_pressed:
		var subject=host.influences.art
		if is_instance_valid(subject) and subject.bodies.values().any(func(body):return not body.sleeping):queue_redraw()
	poll+=delta
	if poll<0.08:return
	poll=0.0
	host.workspace.desk.refresh_pins()
	var items=visible_art()
	var stamp=[]
	for a in items:stamp.append([a.get_instance_id(),a.motion_version,a.global_transform,tint_for(a),a.preview_layer,a.smoothing_enabled()])
	if stamp!=last_stamp:
		last_stamp=stamp
		if screen.mode=="nodes" and not host.nodes.drag:host.context_inspector.schedule()
		queue_redraw()
	observe(items)

func fit():
	if not screen.active or not is_instance_valid(scene) or not scene is Node2D:return
	fit_rect(host.frame.bounds(scene,true))

func fit_rect(box):
	if box==null:
		zoom=1.0
		offset=size*0.5
	else:
		var available=(size-Vector2(90,90)).max(Vector2(80,80))
		zoom=clampf(minf(available.x/maxf(1,box.size.x),available.y/maxf(1,box.size.y)),0.001,8.0)
		offset=size*0.5-box.get_center()*zoom
	screen.update_view_label()
	queue_redraw()

func zoom_at(pos:Vector2,factor:float):
	if screen.gesture_active():return
	var world=camera().affine_inverse()*pos
	zoom=clampf(zoom*factor,0.001,8.0)
	offset=pos-world*zoom
	screen.update_view_label()
	queue_redraw()

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("232a35"))
	var step=32.0*zoom
	while step<22:step*=2
	while step>100:step*=0.5
	var grid_color=Color("343d4a")
	for x in range(int(fposmod(offset.x,step)),int(size.x),maxi(1,int(step))):draw_line(Vector2(x,0),Vector2(x,size.y),grid_color,1)
	for y in range(int(fposmod(offset.y,step)),int(size.y),maxi(1,int(step))):draw_line(Vector2(0,y),Vector2(size.x,y),grid_color,1)
	if not screen.active:return
	rendered_ids=[]
	var has_reference=screen.reference.paint(self)
	for a in visible_art():
		var sink=Sink.new(self,camera()*a.global_transform,tint_for(a),a.smoothing_enabled())
		var preview=screen.mode=="joins" and a==host.joins.art and host.joins.preview_ready()
		if preview:a.seam_preview=host.joins.draft()
		a.render_to(sink,true)
		if preview:a.seam_preview={}
		rendered_ids.append(a.get_instance_id())
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_pass+=1
	if rendered_ids.is_empty() and not has_reference:draw_string(get_theme_default_font(),Vector2(22,38),L10n.pair("Файл → Открыть файл… или перетащите файл сюда","File → Open File… or drop a file here"),HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("b8c5d3"))
	if host.picking.canvas_scene==scene and is_instance_valid(scene):
		var issue=selected_fill_issue()
		if issue and issue.preview.size()>1:Giz.path(self,issue.preview,Giz.BAD)
		if host.group_keys.active:host.group_keys.draw(self)
		elif host.keys.editing():host.keys.draw(self)
		elif screen.motion_visible():pass
		elif host.workspace.layers.draw_primitive(self):pass
		elif host.warp_tool.active:host.warp_tool.paint(self)
		elif screen.mode=="weights":host.weights.draw(self)
		elif screen.mode=="fx":host.influences.draw(self)
		elif screen.mode=="joins":host.joins.draw(self)
		elif screen.mode=="patch":host.patch_tool.draw(self)
		elif screen.mode=="surface":host.surface.draw(self)
		elif host.rig.mode.selected>0:host.rig.draw_tools(self)
		elif host.pen.enabled.button_pressed and screen.mode=="pen":host.pen._forward_canvas_draw_over_viewport(self)
		elif host.nodes.toggle.button_pressed and screen.mode=="nodes":host.nodes._forward_canvas_draw_over_viewport(self)
		else:
			host.picking.paint(self)
			if screen.bones_visible and screen.mode in ["pick","marquee","lasso","frame"]:host.rig.draw_tools(self,true)
		host.snap.paint(self)
		host.effect_context.draw(self)
		if screen.motion_visible():host.clips.pad.draw(self)
		draw_fill_issue(issue)

# Inspect only the selected, rejected fill, using the renderer's posed samples.
# Edge i ends at vertex i (including the closing edge at zero).
static func first_crossing(p:PackedVector2Array):
	var edges=Art.Patch.EdgeBins.new(p)
	for i in p.size():
		var lo=edges.lows[i]
		var hi=edges.highs[i]
		for j in edges.candidates(lo,hi):
			if j<=i+1 or (i==0 and j==p.size()-1) or not edges.overlaps(j,lo,hi):continue
			var hit=Geometry2D.segment_intersects_segment(p[i-1],p[i],p[j-1],p[j])
			if hit!=null:return hit
	return null

func selected_fill_issue():
	var art=host.chosen
	if not is_instance_valid(art) or not art is Art or not rendered_ids.has(art.get_instance_id()):return {}
	if art.overlay_failed_fills.is_empty() or host.nodes.art!=art:return {}
	var index=host.nodes.active
	if screen.mode=="pen" and host.pen.target==art:
		index=art.document.shapes.find(host.pen._shape())
	if not art.overlay_failed_fills.has(index):return {}
	var s=art.document.shapes[index]
	var polygon=art.overlay_failed_fills[index]
	var xf=camera()*art.global_transform*s.matrix
	var hit=first_crossing(polygon)
	var message=L10n.pair("Нет заливки · не удалось выполнить триангуляцию. В «Узлах» проверьте точки и ручки.",
		"No fill · triangulation failed. Check points and handles in Nodes.")
	if hit!=null:
		message=L10n.pair("Нет заливки · самопересечение. В «Узлах» укоротите ручки или сдвиньте узел у отметки.",
			"No fill · self-intersection. In Nodes, shorten handles or move a node near the marker.")
	var preview=PackedVector2Array()
	if polygon.size()>1 and (s.stroke.a<=0 or s.width<=0):
		preview=xf*polygon
		preview.append(preview[0])
	return {"message":message,"marker":xf*hit if hit!=null else null,"preview":preview}

func draw_fill_issue(issue):
	if issue.is_empty():return
	if issue.marker!=null:Giz.ring(self,issue.marker,Giz.BAD,12)
	var u=Giz.scale_ui()
	var font=get_theme_default_font()
	var px=int(13*u)
	var width=clampf(size.x-32*u,1,420*u)
	var extent=font.get_multiline_string_size(issue.message,HORIZONTAL_ALIGNMENT_LEFT,width,px)
	var pos=Vector2(16*u,size.y-16*u-extent.y)
	if issue.marker!=null and Rect2(pos,extent).grow(20*u).has_point(issue.marker):pos.y=52*u
	draw_rect(Rect2(pos,extent).grow(6*u),Color(Giz.INK,0.94))
	draw_multiline_string(font,pos+Vector2(0,font.get_ascent(px)),issue.message,HORIZONTAL_ALIGNMENT_LEFT,width,px,-1,Giz.ACTIVE)

func cancel_interaction():
	panning=false
	if is_instance_valid(host) and is_instance_valid(screen) and screen.active:screen.cancel_gestures()

# FileSystem and OS drops share the same transaction. Keep existing library
# payloads for linked scenes and saved templates.
func _can_drop_data(pos,data):
	if not screen.active or not Rect2(Vector2.ZERO,size).has_point(pos):return false
	return host.workspace.layers.accepts_files(data) or host.workspace.library.accepts_drag(data)

func _drop_data(pos,data):
	if not _can_drop_data(pos,data):return
	if host.workspace.layers.accepts_files(data):
		screen.add_file.drop(PackedStringArray(data.files),null,camera().affine_inverse()*pos)
		return
	if host.workspace.library.drop_at(data,camera().affine_inverse()*pos):
		screen.refresh()
		queue_redraw()

func _gui_input(event):
	if not screen.active:return
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			zoom_at(event.position,1.15 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.15)
			accept_event()
			return
		if event.button_index==MOUSE_BUTTON_MIDDLE:
			if event.pressed:
				if screen.gesture_active():screen.cancel_gestures()
				panning=true
				last_pan=event.position
				grab_focus()
			else:panning=false
			accept_event()
			return
		if event.pressed:grab_focus()
	if event is InputEventMouseMotion and panning:
		if (event.button_mask&MOUSE_BUTTON_MASK_MIDDLE)==0:panning=false
		else:
			offset+=event.position-last_pan
			last_pan=event.position
			queue_redraw()
		accept_event()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F and not event.is_command_or_control_pressed():
		if not screen.gesture_active():
			if event.shift_pressed:screen.add_file.fit_selection()
			else:fit()
		accept_event()
		return
	if screen.route(event):accept_event()
	queue_redraw()
