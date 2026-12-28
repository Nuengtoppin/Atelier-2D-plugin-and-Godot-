@tool
extends RefCounted
const L10n = preload("localization.gd")
const Giz=preload("gizmos.gd")

const SceneLink=preload("scene_link.gd")
const Art=preload("../runtime/art.gd")
const Warp=preload("../runtime/warp.gd")
const Cage=Warp.Cage
const Bezier=Warp.Bezier
var cubic=Button.new()
var mode_menu:PopupMenu
var menu_button=MenuButton.new()
var clear_cubic=Button.new()
var draft_owner
var host
var panel=VBoxContainer.new()
var bar=HBoxContainer.new()
var hint=Label.new()
var lock=CheckBox.new()
var smooth=CheckBox.new()
var create
var pick_button: Button
var controls=[]
var active=false
var warp
var space
var members=[]
var index=-1
var prior={}
var handles=preload("deform_handles.gd").new()
var last_safe=Vector2.ZERO
var last_motion=Vector2.ZERO
var from_rest=false
var limited_dir=Vector2.ZERO
var blocked=[]

func button(title,callback):
	var b=Button.new()
	b.text=title
	b.pressed.connect(callback)
	bar.add_child(b)
	return b

func setup(plugin):
	host=plugin
	panel.add_child(bar)
	handles.setup(panel,host)
	bar.add_child(menu_button)
	menu_button.text=L10n.pair("Режим ▾","Mode ▾")
	menu_button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	menu_button.tooltip_text = handles.level.tooltip_text
	mode_menu=menu_button.get_popup()
	mode_menu.about_to_popup.connect(refresh_menu)
	mode_menu.id_pressed.connect(select_mode)
	handles.level.item_selected.connect(func(_i):update_mode_label())
	cubic.text="Bézier"
	cubic.toggle_mode=true
	cubic.toggled.connect(toggle_cubic)
	clear_cubic.text=L10n.pair("Снять Bézier","Remove Bézier")
	clear_cubic.pressed.connect(remove_cubic)
	handles.bar.add_child(cubic)
	handles.bar.move_child(cubic,0)
	handles.bar.add_child(clear_cubic)
	handles.bar.move_child(clear_cubic,1)
	handles.move_button.pressed.connect(numeric_move)
	create=button(L10n.t("Создать Warp"),attach)
	for n in [3,5,9]:
		var density_button=button("%d × %d"%[n,n],density.bind(n))
		density_button.tooltip_text=L10n.pair("Пересчитать решётку. Для сохранения узлов меняйте только уровень правки.","Resample grid. To keep nodes, change only the edit level.")
		controls.append(density_button)
	smooth.text=L10n.t("Плавно")
	smooth.tooltip_text=L10n.t("Плавный изгиб между узлами. Снимите флажок для линейной решётки 0.17.")
	smooth.toggled.connect(set_smooth)
	bar.add_child(smooth)
	lock.text=L10n.t("Закрепить края")
	lock.toggled.connect(func(_v):host.redraw_atelier())
	bar.add_child(lock)
	controls.append(button(L10n.t("Сбросить изгиб"),reset))
	controls.append(button(L10n.t("Снять Warp"),remove))
	pick_button = button(L10n.t("К выделению"), func(): host.workspace.run("pick"))
	hint.clip_text=true
	panel.add_child(hint)
	plugin.workspace.add_page(panel,"Warp")
	panel.visibility_changed.connect(func():
		if panel.is_visible_in_tree():
			host.workspace.stop(panel)
			active=true
			sync()
		else:stop())

func update_mode_label():
	menu_button.text=("Bézier" if cubic.button_pressed else handles.level.get_item_text(handles.level.selected))+" ▾"
	menu_button.disabled=not valid()

func refresh_menu():
	mode_menu.clear()
	for i in handles.level.item_count:
		mode_menu.add_radio_check_item(handles.level.get_item_text(i),i)
		mode_menu.set_item_checked(i,not cubic.button_pressed and handles.level.selected==i)
		mode_menu.set_item_disabled(i,not valid() or (warp.grid.has(Bezier.KEY) if valid() else false))
	mode_menu.add_radio_check_item("Bézier",10)
	mode_menu.set_item_checked(mode_menu.item_count-1,cubic.button_pressed)
	mode_menu.set_item_disabled(mode_menu.item_count-1,not cubic_allowed())
	mode_menu.set_item_tooltip(mode_menu.item_count - 1, cubic.tooltip_text)

func select_mode(id):
	if not valid():return
	if id==10:
		if cubic_allowed() and not cubic.button_pressed:toggle_cubic(true)
	elif id>=0 and id<handles.level.item_count and not warp.grid.has(Bezier.KEY):
		if cubic.button_pressed:toggle_cubic(false)
		handles.level.select(id)
		handles.level.item_selected.emit(id)
	update_mode_label()

func cubic_allowed():
	return valid() and not warp.limited and warp.grid.get("smooth",false) and not warp.grid.get("pins",[])

func toggle_cubic(on):
	cancel()
	draft_owner=warp if on and cubic_allowed() else null
	refresh_cubic()
	if valid():status()
	host.redraw_atelier()

func refresh_cubic():
	var stored=valid() and warp.grid.has(Bezier.KEY)
	var allowed=cubic_allowed()
	var on=allowed and (stored or draft_owner==warp)
	cubic.set_pressed_no_signal(on)
	update_mode_label()
	cubic.disabled=not allowed or stored
	cubic.tooltip_text=L10n.pair("Четыре опоры и восемь ручек. Включите плавный Warp и снимите закрепления.","Four anchors and eight handles. Enable smooth Warp and remove pins first.")
	clear_cubic.visible=stored
	for child in handles.bar.get_children():
		if child!=cubic and child!=clear_cubic:child.visible=not on
	for i in 3:controls[i].disabled=not valid() or on or stored
	smooth.disabled=not valid() or on or stored
	lock.visible=not on
	lock.disabled=not valid() or on
	controls[3].disabled=not valid() or stored
	arrange_controls()


# The shared menu already selects every handle level and Bézier. Keep the
# native panel's original shortcuts only when the menu returns to its bar.
func arrange_controls():
	var native: bool = menu_button.get_parent() == bar
	var numeric: bool = not cubic.button_pressed
	cubic.visible = native
	pick_button.visible = native
	handles.bar.visible = native or numeric
	handles.level.visible = native and numeric
	for item in [handles.radius, handles.strength, handles.falloff]:
		item.visible = numeric


func remove_cubic():
	if not active or not valid() or index>=0 or not warp.grid.has(Bezier.KEY):return
	var next=warp.grid.duplicate(true)
	next.erase(Bezier.KEY)
	draft_owner=null
	apply(next,L10n.pair("Снять Bézier","Remove Bézier"))

func cubic_points():
	return matrix()*Bezier.controls(warp.grid)

func draw_cubic(overlay):
	var xf=matrix()
	var box=warp.grid.box
	for j in [0,16,32,48,64]:
		for vertical in [true,false]:
			var path=PackedVector2Array()
			for i in 65:
				var v=Vector2(j,i) if vertical else Vector2(i,j)
				path.append(xf*warp.map(box.position+box.size*v/64.0))
			Giz.path(overlay,path,Color("53e5de") if j in [0,64] else Color("53e5de77"),1.5)
	var pts=cubic_points()
	var size=Giz.scale_ui()
	for j in [0,3,6,9]:
		for k in [j-1,j+1]:
			overlay.draw_line(pts[j],pts[k],Color("ffce83"),1.8*size,true)
			overlay.draw_circle(pts[k],6*size,Color("17263b"),true,-1,true)
			overlay.draw_circle(pts[k],4*size,Color.WHITE if index==posmod(k,12) else Color("ffce83"),true,-1,true)
		overlay.draw_rect(Rect2(pts[j]-Vector2.ONE*7*size,Vector2.ONE*14*size),Color("17263b"))
		overlay.draw_rect(Rect2(pts[j]-Vector2.ONE*5*size,Vector2.ONE*10*size),Color.WHITE if index==j else Color("53e5de"))

func press_cubic(pos):
	if not cubic_allowed() or absf(matrix().determinant())<0.000001:return
	var pts=cubic_points()
	var best=11.0*Giz.scale_ui()
	index=-1
	for i in pts.size():
		var d=pts[i].distance_to(pos)
		if d<best:
			best=d
			index=i
	if index<0:return
	prior=warp.grid
	handles.start=pos
	handles.mode=handles.MOVE
	last_safe=Vector2.ZERO
	limited_dir=Vector2.ZERO
	from_rest=false

func stop():
	draft_owner=null
	cancel()
	unwatch()
	active=false
	host.redraw_atelier()

func close():
	stop()
	host.workspace.pages.remove_child(panel)
	panel.queue_free()

func open():
	if host.group_keys.active:return
	host.workspace.show_page(panel)
	active=true
	sync()
	if not create.disabled:attach()

func drawings():
	var found=[]
	var scene=EditorInterface.get_edited_scene_root()
	for root in host.picking.roots:
		if not is_instance_valid(root) or not root.is_inside_tree():continue
		var nodes=[root] if root is Art else root.find_children("*","Node2D",true,false)
		for n in nodes:
			if n is Art and n.owner==scene and not SceneLink.root(n,scene) and (n.has_method("image_outline") or n.document.get("shapes",[]).any(func(s):return s.curve and s.curve.point_count>1)):
				found.append(n)
	return found

func sync():
	if not active:return
	cancel()
	unwatch()
	warp=null
	space=null
	members=drawings()
	var conflict=false
	for n in members:
		if n.warp:
			if warp and warp!=n.warp:conflict=true
			warp=n.warp
			space=n.warp_space
	if warp and members.any(func(n):return n.warp!=warp):conflict=true
	create.disabled=members.is_empty() or warp!=null
	if conflict:warp=null
	if warp:
		warp.changed.connect(grid_changed)
		members=EditorInterface.get_edited_scene_root().find_children("*","Node2D",true,false).filter(func(n):return n is Art and n.warp==warp)
	for b in controls:b.disabled=not warp
	lock.disabled=not warp
	refresh_cubic()
	smooth.set_pressed_no_signal(valid() and warp.grid.get("smooth",false))
	if conflict:hint.text=L10n.t("Выделены разные решётки или свободные рисунки. Выберите один рисунок нужной решётки.")
	elif members.is_empty():hint.text=L10n.t("Выберите рисунки или папку в дереве.")
	elif not warp:hint.text=L10n.t("Рисунков: %d. Нажмите «Создать Warp» для общей решётки.")%members.size()
	elif not valid():hint.text=L10n.t("Потеряна опора. Снимите Warp и назначьте заново.")
	else:status()
	host.redraw_atelier()

func valid():
	return not host.group_keys.active and host.workspace.layers.pose_lock_reason().is_empty() and warp and is_instance_valid(space) and space.is_inside_tree() and not warp.grid.is_empty() and not members.is_empty() and members.all(func(n):return is_instance_valid(n) and n.is_inside_tree() and n.warp==warp and n.warp_space==space and not host.workspace.layers.protected(n))

func unwatch():
	if warp and warp.changed.is_connected(grid_changed):warp.changed.disconnect(grid_changed)

func grid_changed():
	if not active or not valid() or index>=0:return
	refresh_cubic()
	smooth.set_pressed_no_signal(warp.grid.get("smooth",false))
	status()
	host.redraw_atelier()

func status():
	if cubic.button_pressed:
		hint.text=L10n.pair("Bézier · квадрат двигает опору с ручками, круг меняет изгиб. Бирюзовая сетка при силе 100%.","Bézier · drag a square to move its anchor and handles, a circle to bend. Cyan shows the field at 100%.")
		return
	if warp.limited:
		hint.text=L10n.t("Плавный изгиб складывает поверхность. Временно используется линейный режим.")
		return
	hint.text=L10n.t("%d × %d   ·   Ctrl + щелчок — закрепить / освободить узел   ·   Закреплено: %d   ·   Shift — по оси   ·   Esc — отменить")%[warp.grid.x.size(),warp.grid.y.size(),warp.grid.get("pins",[]).size()]

func assign(targets,grid,anchor,title):
	if not active or not panel.is_visible_in_tree() or not host.workspace.layers.pose_lock_reason().is_empty() or targets.is_empty():return
	if targets.any(func(n):return host.workspace.layers.protected(n)):return
	var h=host.get_undo_redo()
	h.create_action(title,UndoRedo.MERGE_DISABLE,targets[0])
	for n in targets:
		h.add_do_property(n,"warp_space",anchor)
		h.add_do_property(n,"warp",grid)
		h.add_undo_property(n,"warp_space",n.warp_space)
		h.add_undo_property(n,"warp",n.warp)
	h.commit_action()
	sync()

func attach():
	if not active or create.disabled:return
	var roots=host.picking.roots
	if roots.is_empty() or members.is_empty():return
	var anchor=roots[0]
	for n in roots:
		while anchor and anchor!=n and not anchor.is_ancestor_of(n):anchor=anchor.get_parent()
	if not anchor is Node2D or absf(anchor.global_transform.determinant())<0.000001:
		hint.text=L10n.t("Нужна общая папка или сцена Node2D с ненулевым масштабом.")
		return
	var box=null
	for n in members:
		n.refresh_values()
		var base=anchor.global_transform.affine_inverse()*n.global_transform
		if n.has_method("image_outline"):
			for p in base*n.image_outline():
				box=Rect2(p,Vector2.ZERO) if box==null else box.expand(p)
			continue
		for s in n.document.shapes:
			if not s.curve:continue
			for p in (base*s.matrix)*n.contour(s):
				box=Rect2(p,Vector2.ZERO) if box==null else box.expand(p)
	if box==null:return
	var data=Warp.new()
	data.resource_local_to_scene=true
	var g=Cage.grid(box.grow(10.0))
	g.smooth=true
	data.grid=g
	assign(members,data,anchor,L10n.t("Общая решётка Warp"))

func remove():
	if warp:assign(members,null,null,L10n.t("Снять Warp со всех участников"))

func apply(grid,title):
	if not active or not valid() or grid==warp.grid:return
	if Cage.failure(grid)>=0:
		hint.text=L10n.t("Эта правка сложит ячейки. Оставлена последняя допустимая форма.")
		return
	var h=host.get_undo_redo()
	h.create_action(title,UndoRedo.MERGE_DISABLE,members[0])
	h.add_do_property(warp,"grid",grid)
	h.add_undo_property(warp,"grid",warp.grid)
	h.commit_action()
	sync()

func density(n):
	if not valid() or warp.grid.has(Bezier.KEY):return
	var g=Cage.density(warp.grid,n)
	var old=warp.grid.x.size()
	var pins=[]
	for i in warp.grid.get("pins",[]):
		var x=(i%old)*(n-1)
		var y=int(i/old)*(n-1)
		if x%(old-1) or y%(old-1):
			hint.text=L10n.t("Новая решётка потеряет закреплённые узлы. Освободите их перед уменьшением плотности.")
			return
		pins.append(int(x/(old-1))+n*int(y/(old-1)))
	if pins:g.pins=pins
	if warp.grid.get("smooth",false):
		g.smooth=true
		for i in g.delta.size():
			var p=Cage.rest(g,i)
			g.delta[i]=warp.map(p)-p
	apply(g,L10n.t("Плотность Warp"))

func set_smooth(on):
	if not valid() or warp.grid.has(Bezier.KEY):return
	var g=warp.grid.duplicate(true)
	g.smooth=on
	apply(g,L10n.t("Плавность Warp"))

func reset():
	if not valid() or warp.grid.has(Bezier.KEY):return
	var g=Cage.grid(warp.grid.box,warp.grid.x.size())
	g.smooth=warp.grid.get("smooth",false)
	if warp.grid.has("pins"):g.pins=warp.grid.pins.duplicate()
	apply(g,L10n.t("Сбросить изгиб Warp"))

func matrix():
	return host.canvas_for(space)*warp.basis

func edge(i):
	var n=warp.grid.x.size()
	return i<n or i>=warp.grid.delta.size()-n or i%n==0 or i%n==n-1

func points():
	var out=PackedVector2Array()
	var xf=matrix()
	for i in warp.grid.delta.size():out.append(xf*(Cage.rest(warp.grid,i)+warp.grid.delta[i]))
	return out

func prepare_handles():
	blocked=warp.grid.get("pins",[]).duplicate()
	var rest=PackedVector2Array()
	for i in warp.grid.delta.size():
		if lock.button_pressed and edge(i) and i not in blocked:blocked.append(i)
		rest.append(Cage.rest(warp.grid,i))
	handles.prepare(warp,rest,blocked)

func paint(overlay):
	if not host.effect_context.overlay_visible():return
	if not active or not valid():return
	if cubic.button_pressed:
		draw_cubic(overlay)
		return
	var pts=points()
	prepare_handles()
	var xf=matrix()
	var n=warp.grid.x.size()
	for i in pts.size():
		for j in [i+1 if i%n<n-1 else -1,i+n]:
			if j<0 or j>=pts.size():continue
			var line=PackedVector2Array([pts[i]])
			if warp.active and warp.grid.get("smooth",false) and not warp.limited:
				# Grid lines coincide with the validated dense material rows.
				var stride=warp.field.cells.x+1
				var steps=int(warp.field.cells.x/(n-1))
				var first=(i%n+int(i/n)*stride)*steps
				var step=1 if j==i+1 else stride
				for k in range(1,steps):line.append(xf*warp.field.posed[first+k*step])
			line.append(pts[j])
			var row=int(i/n) if j==i+1 else i%n
			var major=handles.level.selected==handles.DETAIL or row in [0,n-1] or (handles.level.selected==handles.BROAD and row==int(n/2))
			Giz.path(overlay,line,Color(Giz.HOT,0.72 if major else 0.20),1.0)
	for i in pts.size():
		if i not in handles.available and i not in blocked:continue
		var color=Color("8793a7") if lock.button_pressed and edge(i) else (Color.WHITE if i==index else Giz.IDLE)
		var pinned=i in warp.grid.get("pins",[])
		if pinned:color=Color("8ad3ff")
		Giz.knob(overlay,pts[i],color,true,false,i==index)
		if pinned:Giz.ring(overlay,pts[i],Giz.LINK,7.5)
		if pinned:overlay.draw_circle(pts[i],1.6,Color("132235"),true,-1,true)

	handles.draw(overlay,pts)

func cancel():
	handles.cancel()
	if index>=0 and warp:warp.grid=prior
	index=-1
	prior={}

func input(e):
	if e is InputEventMouse and not host.effect_context.overlay_visible():return false
	if host.group_keys.active:return false
	if not active or not valid():
		cancel()
		return false
	if handles.box_event(e):
		host.redraw_atelier()
		return true
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE:
			if index>=0 or handles.boxing:cancel()
			else:host.workspace.run("pick")
			return true
		if e.ctrl_pressed and e.keycode==KEY_Z:cancel()
	if e is InputEventMouseButton and e.button_index==2 and e.pressed:
		if index>=0 or handles.boxing:
			cancel()
		else:
			refresh_menu()
			mode_menu.position=DisplayServer.mouse_get_position()
			mode_menu.popup()
		return true
	if e is InputEventMouseButton and e.button_index==1:
		if e.pressed:
			last_motion=Vector2.ZERO
			if cubic.button_pressed:
				press_cubic(e.position)
				return true
			var pts=points()
			prepare_handles()
			var best=11.0*Giz.scale_ui()
			for i in pts.size():
				if i not in handles.available and i not in blocked and not e.ctrl_pressed:continue
				var d=pts[i].distance_to(e.position)
				if d<best:
					index=i
					best=d
			if not e.ctrl_pressed and index not in blocked:index=handles.press(e,pts,blocked,index)
			if index<0:
				host.redraw_atelier()
				return true
			if e.ctrl_pressed:
				var g=warp.grid.duplicate(true)
				var pins=g.get("pins",[])
				if index in pins:pins.erase(index)
				else:pins.append(index)
				g.pins=pins
				index=-1
				apply(g,L10n.t("Закрепление узла Warp"))
				return true
			if index in warp.grid.get("pins",[]):
				index=-1
				hint.text=L10n.t("Узел закреплён. Ctrl + щелчок освободит его.")
				return true
			if lock.button_pressed and edge(index):
				index=-1
				hint.text=L10n.t("Край закреплён. Отключите «Закрепить края» для его правки.")
				return true
			prior=warp.grid
			from_rest=not warp.active and prior.get("smooth",false)
			last_safe=Vector2.ZERO
			limited_dir=Vector2.ZERO
		elif index>=0:
			# A final pointer sample can arrive only on button-up.
			pointer_drag(e)
			var next=warp.grid
			cancel()
			apply(next,L10n.t("Изгиб общей решётки"))
		return true
	if e is InputEventMouseMotion and index<0:return (e.button_mask&MOUSE_BUTTON_MASK_LEFT)!=0
	if e is InputEventMouseMotion and index>=0:
		if (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:
			cancel()
			return true
		pointer_drag(e)
		return true
	return false

func pointer_drag(e):
	var motion=e.position-handles.start
	if e.shift_pressed and handles.mode==handles.MOVE:motion[0 if absf(motion.x)<absf(motion.y) else 1]=0
	if motion==last_motion:return
	last_motion=motion
	drag(motion)

func numeric_move():
	if cubic.button_pressed:return
	if not active or not valid() or index>=0 or not host.effect_context.overlay_visible() or not panel.is_visible_in_tree():return
	prepare_handles()
	if not handles.numeric(points(),blocked):
		hint.text=L10n.pair("Выберите узлы и задайте смещение ΔX или ΔY.","Select nodes and enter a ΔX or ΔY offset.")
		return
	index=handles.selected[0]
	prior=warp.grid
	from_rest=not warp.active and prior.get("smooth",false)
	last_safe=Vector2.ZERO
	limited_dir=Vector2.ZERO
	drag(matrix().basis_xform(Vector2(handles.dx.value,handles.dy.value)))
	var next=warp.grid
	cancel()
	if next!=warp.grid:apply(next,L10n.t("Изгиб общей решётки"))

func trial(change:PackedVector2Array,amount:float):
	var g=prior.duplicate()
	if cubic.button_pressed:
		var d=Bezier.offsets(prior)
		d[index]+=change[0]*amount
		if change[0].is_zero_approx() and not prior.has(Bezier.KEY):g.erase(Bezier.KEY)
		else:g[Bezier.KEY]=d
		return warp.try_grid(g)
	var offsets:PackedVector2Array=prior.delta.duplicate()
	for i in offsets.size():offsets[i]+=change[i]*amount
	g.delta=offsets
	return warp.try_grid(g)

func drag(motion:Vector2):
	# A saturated translation need not recompute an identical surface for
	# every event. A change of direction or inward movement resumes at once.
	var translation=handles.mode==handles.MOVE
	var direction=motion.normalized()
	if translation and limited_dir!=Vector2.ZERO and motion.length()>=last_safe.length() and absf(motion.cross(limited_dir))<0.35 and motion.dot(limited_dir)>0:return
	var change=PackedVector2Array([matrix().affine_inverse().basis_xform(motion)]) if cubic.button_pressed else handles.changes(handles.start+motion,matrix())
	if trial(change,1.0):
		last_safe=motion
		limited_dir=Vector2.ZERO
		status()
		return
	var lo=0.0
	var hi=1.0
	if translation and motion.dot(last_safe)>0 and absf(last_safe.cross(direction))<0.001:
		lo=minf(1.0,last_safe.length()/maxf(motion.length(),0.001))
	if from_rest and translation:
		var estimate=Warp.Smooth.translation_limit(prior,change,64)
		if estimate>lo and estimate<1.0 and trial(change,estimate):
			lo=estimate
			hi=lo
	for j in 12:
		if hi==lo:break
		var mid=(lo+hi)*0.5
		if trial(change,mid):lo=mid
		else:hi=mid
		if (hi-lo)*maxf(1.0,motion.length())<0.25:break
	if lo>0:
		last_safe=motion*lo
		limited_dir=direction
	hint.text=("%d%% · "%floori(100*lo))+L10n.pair("Предел изгиба · увеличьте радиус или выберите соседние узлы.","Bend limit · increase radius or select adjacent nodes.")
