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
var divisions=1
var base_owner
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
var cubic_hover := -1
var grip_offset := Vector2.ZERO
var cubic_base := PackedVector2Array()
var bend_planes := PackedVector2Array()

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
	handles.level.item_selected.connect(func(_i):
		if cubic.button_pressed and valid() and not warp.grid.has(Bezier.KEY):toggle_cubic(false)
		update_mode_label())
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
	create=button(L10n.t("Создать Warp"),attach.bind(true))
	create.tooltip_text=L10n.pair("Назначить одну общую решётку выбранным рисункам. Назначение отменяется отдельно через Ctrl+Z.","Assign one shared grid to the selected drawings. Ctrl+Z undoes the assignment separately.")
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
	menu_button.text=(("Bézier" if divisions==1 else "Bézier %d×%d"%[divisions,divisions]) if cubic.button_pressed else handles.level.get_item_text(handles.level.selected))+" ▾"
	menu_button.disabled=not valid()

func refresh_menu():
	mode_menu.clear()
	for n in [2,3,1]:
		mode_menu.add_radio_check_item("Bézier" if n==1 else "Bézier %d × %d"%[n,n],10 if n==1 else 10+n)
		var k=mode_menu.item_count-1
		mode_menu.set_item_checked(k,cubic.button_pressed and divisions==n)
		mode_menu.set_item_disabled(k,not cubic_allowed() or (warp.grid.has(Bezier.KEY) and divisions!=n))
		mode_menu.set_item_tooltip(k,cubic.tooltip_text)
	for i in handles.level.item_count:
		mode_menu.add_radio_check_item(handles.level.get_item_text(i),i)
		mode_menu.set_item_checked(mode_menu.item_count-1,not cubic.button_pressed and handles.level.selected==i)
		mode_menu.set_item_disabled(mode_menu.item_count-1,not valid() or (warp.grid.has(Bezier.KEY) and not warp.grid.has(Bezier.NET)))

func select_mode(id):
	if not valid():return
	if id in [10,12,13]:
		if not cubic_allowed() or (warp.grid.has(Bezier.KEY) and maxi(1,id-10)!=divisions):return
		base_owner=null
		divisions=maxi(1,id-10)
		toggle_cubic(true)
	elif id>=0 and id<handles.level.item_count and (not warp.grid.has(Bezier.KEY) or warp.grid.has(Bezier.NET)):
		base_owner=warp if warp.grid.has(Bezier.NET) else null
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
	if stored:divisions=Bezier.divisions(warp.grid)
	elif draft_owner!=warp:divisions=1
	var allowed=cubic_allowed()
	var on=allowed and (stored or draft_owner==warp) and not (base_owner==warp and warp.grid.has(Bezier.NET))
	cubic.set_pressed_no_signal(on)
	update_mode_label()
	cubic.disabled=not allowed or stored
	cubic.tooltip_text=L10n.pair("Опоры и ручки кривых. Включите плавный Warp и снимите закрепления.","Curve anchors and handles. Enable smooth Warp and remove pins first.")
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
	next.erase(Bezier.NET)
	draft_owner=null
	apply(next,L10n.pair("Снять Bézier","Remove Bézier"))

func cubic_points():
	if divisions==1:return matrix()*Bezier.controls(warp.grid)
	var pts=Bezier.net_controls(warp.grid,divisions)
	# Overlay the additive control net on the existing smooth displacement.
	# Anchor positions coincide exactly with the corresponding field samples.
	if warp.active:
		var parent=Bezier.owners(divisions)
		var correction=PackedVector2Array()
		for i in (divisions+1)*(divisions+1):
			var x=roundi(float(i%(divisions+1))*64/divisions)
			var y=roundi(float(i/(divisions+1))*64/divisions)
			correction.append(warp.field.posed[y*65+x]-pts[i])
		for i in pts.size():pts[i]+=correction[parent[i]]
		# net_controls adds an unposed third of a span to each tangent.
		# Orient that span with the base cage. The authored offset is separate.
		var d: PackedVector2Array = warp.grid.delta
		var cols: int = warp.grid.x.size()
		var along: Vector2 = ((d[cols - 1] - d[0]) + (d[-1] - d[-cols])) / (6.0 * divisions)
		var down: Vector2 = ((d[-cols] - d[0]) + (d[-1] - d[cols - 1])) / (6.0 * divisions)
		for k in range((divisions + 1) * (divisions + 1), pts.size(), 2):
			var shift: Vector2 = along if parent[k + 1] == parent[k] + 1 else down
			pts[k] += shift
			pts[k + 1] -= shift
	return matrix()*pts

func cubic_owners() -> PackedInt32Array:
	return Bezier.owners(divisions) if divisions>1 else PackedInt32Array([0,0,3,3,3,6,6,6,9,9,9,0])

# A tangent can legally coincide with its anchor. Fan out the screen grips,
# never the stored control net. Use the same locations for drawing and input.
func cubic_grips(points:PackedVector2Array, owners:PackedInt32Array) -> PackedVector2Array:
	var grips:=points.duplicate()
	var scale:float=Giz.scale_ui()
	for k in points.size():
		var owner:=owners[k]
		if k==owner:continue
		if k==index:
			grips[k]+=grip_offset
			continue
		if points[k].distance_to(points[owner])>=14*scale:continue
		# Tangents are stored in pairs. The opposite end identifies the
		# edge even when the tangent has shrunk all the way to zero.
		var first:bool=k%3==1 if divisions==1 else (k-(divisions+1)*(divisions+1))%2==0
		var other:=owners[k+1 if first else k-1]
		var ray:=points[other]-points[owner]
		if ray.is_zero_approx():ray=Vector2.RIGHT
		var offset:=ray.normalized()*19*scale
		for turn in [0,1,-1,2,-2,3,-3,4]:
			var candidate:=points[owner]+offset.rotated(turn*PI/4.0)
			var free:=true
			for j in points.size():
				if j!=k and candidate.distance_to(grips[j])<14*scale:
					free=false
					break
			if free:
				grips[k]=candidate
				break
	return grips

func cubic_hit(pos:Vector2, grips:PackedVector2Array, owners:PackedInt32Array) -> int:
	var best:float=11.0*Giz.scale_ui()
	var hit:=-1
	for i in grips.size():
		var d:=grips[i].distance_to(pos)
		if d<best or (hit>=0 and is_equal_approx(d,best) and owners[i]==i and owners[hit]!=hit):
			best=d
			hit=i
	return hit

func draw_cubic(overlay):
	var xf=matrix()
	var box=warp.grid.box
	for j in ([0,21,43,64] if divisions==3 else [0,16,32,48,64]):
		for vertical in [true,false]:
			var path=PackedVector2Array()
			for i in 65:
				var v=Vector2(j,i) if vertical else Vector2(i,j)
				var point=warp.field.posed[int(v.y)*65+int(v.x)] if warp.active else box.position+box.size*v/64.0
				path.append(xf*point)
			Giz.path(overlay,path,Color("53e5de") if j in [0,64] else Color("53e5de77"),1.5)
	var pts=cubic_points()
	var size=Giz.scale_ui()
	var owners=cubic_owners()
	var grips=cubic_grips(pts,owners)
	if index<0 and cubic_hover>=0 and cubic_hover<grips.size():
		Giz.ring(overlay,grips[cubic_hover],Color.WHITE,10)
	for k in pts.size():
		if owners[k]==k:continue
		overlay.draw_line(pts[owners[k]],pts[k],Color("ffce83"),1.8*size,true)
		if grips[k]!=pts[k]:
			overlay.draw_dashed_line(pts[k],grips[k],Color("ffce83"),1.5*size,3*size)
			overlay.draw_circle(pts[k],2*size,Color.WHITE)
		overlay.draw_circle(grips[k],6*size,Color("17263b"),true,-1,true)
		overlay.draw_circle(grips[k],4*size,Color.WHITE if index==k else Color("ffce83"),true,-1,true)
	for j in pts.size():
		if owners[j]!=j:continue
		overlay.draw_rect(Rect2(pts[j]-Vector2.ONE*7*size,Vector2.ONE*14*size),Color("17263b"))
		overlay.draw_rect(Rect2(pts[j]-Vector2.ONE*5*size,Vector2.ONE*10*size),Color.WHITE if index==j else Color("53e5de"))

func press_cubic(pos):
	if not cubic_allowed() or absf(matrix().determinant())<0.000001:return
	var pts=cubic_points()
	var owners=cubic_owners()
	var grips=cubic_grips(pts,owners)
	index=cubic_hit(pos,grips,owners)
	if index<0:return
	grip_offset=grips[index]-pts[index]
	if warp.active:cubic_base=warp.field.posed
	prior=warp.grid
	handles.start=pos
	handles.mode=handles.MOVE
	last_safe=Vector2.ZERO
	limited_dir=Vector2.ZERO
	from_rest=false

func stop():
	base_owner=null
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
	if not create.disabled:attach(host.edit_screen.active)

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

func members_for(grid):
	var scene=EditorInterface.get_edited_scene_root()
	if not grid or not scene:return []
	return scene.find_children("*","Node2D",true,false).filter(func(n):return n is Art and n.warp==grid)

# The channel lives on the drawing, not on the shared grid. Check every
# member and every source, including missing drivers in old scenes.
func channel_lock(targets) -> String:
	for art in targets:
		if art.parameters.values().any(func(p):return p.get("channels",{}).has("warp")):
			return L10n.pair("%s · В параметрах выберите «Сила Warp» и нажмите «Снять свойство».","%s · In Parameters, select Warp strength and click Remove property.")%art.name
	return ""

func removal_reason(targets,all_members:bool) -> String:
	if targets.is_empty():return L10n.pair("Выберите Warp заново.","Select Warp again.")
	var reason=channel_lock(targets)
	if reason!="":return reason
	if not all_members and targets.size()>1:
		return L10n.pair("Общий Warp. Снять со всех участников можно в Warp.","Shared Warp. Open Warp to remove it from all members.")
	return ""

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
	# Opening the tool must not silently reactivate an orphaned channel.
	var orphan=channel_lock(members) if not warp else ""
	create.disabled=members.is_empty() or warp!=null or orphan!=""
	if conflict:warp=null
	if warp:
		warp.changed.connect(grid_changed)
		members=members_for(warp)
	for b in controls:b.disabled=not warp
	var reason=removal_reason(members,true) if warp else ""
	controls[4].disabled=not warp or reason!=""
	controls[4].tooltip_text=reason if reason!="" else L10n.pair("Снять общий Warp со всех слоёв (%d). Ctrl+Z вернёт назначение.","Remove the shared Warp from all %d layers. Ctrl+Z restores the assignment.")%members.size()
	lock.disabled=not warp
	refresh_cubic()
	smooth.set_pressed_no_signal(valid() and warp.grid.get("smooth",false))
	if conflict:hint.text=L10n.t("Выделены разные решётки или свободные рисунки. Выберите один рисунок нужной решётки.")
	elif members.is_empty():hint.text=L10n.t("Выберите рисунки или папку в дереве.")
	elif orphan!="":hint.text=orphan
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
		hint.text=L10n.pair("□ опора · ○ изгиб · Esc или ПКМ отменяет жест · Shift по оси · отпустите для записи · бирюзовая сетка при силе 100%.","□ anchor · ○ bend · Esc or right-click cancels the gesture · Shift locks the axis · release to commit · cyan shows 100% strength.")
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

func attach(primary=false):
	if not active or create.disabled or channel_lock(members)!="":return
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
	if primary and warp==data:select_mode(12)

func remove():
	if not active or not warp or index>=0 or handles.boxing:return
	var current=members_for(warp)
	if current!=members:
		sync()
		return
	var reason=removal_reason(current,true)
	if reason!="":
		hint.text=reason
		return
	assign(current,null,null,L10n.t("Снять Warp со всех участников"))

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
	if cubic.button_pressed:toggle_cubic(false)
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
	if cubic.button_pressed:toggle_cubic(false)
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
	for i in warp.grid.delta.size():
		var rest=Cage.rest(warp.grid,i)
		out.append(xf*(warp.map(rest) if warp.grid.has(Bezier.NET) else rest+warp.grid.delta[i]))
	return out

func prepare_handles():
	blocked=warp.grid.get("pins",[]).duplicate()
	var rest=PackedVector2Array()
	for i in warp.grid.delta.size():
		if lock.button_pressed and edge(i) and i not in blocked:blocked.append(i)
		rest.append(Cage.rest(warp.grid,i))
	handles.frame_columns = warp.grid.x.size()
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
	cubic_hover=-1
	grip_offset=Vector2.ZERO
	cubic_base=PackedVector2Array()
	bend_planes=PackedVector2Array()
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
			if index>=0:cancel()
			last_motion=Vector2.ZERO
			if e.ctrl_pressed and cubic.button_pressed and not warp.grid.has(Bezier.KEY):toggle_cubic(false)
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
				if warp.grid.has(Bezier.NET):
					index=-1
					hint.text=L10n.pair("Перед закреплением снимите Bézier.","Remove Bézier before pinning.")
					return true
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
	if e is InputEventMouseMotion and index<0:
		if cubic.button_pressed:
			var owners=cubic_owners()
			cubic_hover=cubic_hit(e.position,cubic_grips(cubic_points(),owners),owners)
		return (e.button_mask&MOUSE_BUTTON_MASK_LEFT)!=0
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

func moves_base_node() -> bool:
	if divisions != 2 or index < 0 or index >= 9 or prior.x.size() != 3 or prior.y.size() != 3:
		return false
	# A tangent must not change how the matching 3x3 knot interpolates.
	# Keep an authored legacy anchor in its own channel until it reaches zero.
	return not prior.has(Bezier.NET) or prior[Bezier.NET][index] == Vector2.ZERO

func trial(change:PackedVector2Array,amount:float,frame:=Transform2D.IDENTITY):
	var g=prior.duplicate()
	if cubic.button_pressed:
		if divisions>1:
			if moves_base_node():
				g.delta=prior.delta.duplicate()
				g.delta[index]+=change[0]*amount
				return warp.try_grid(g)
			if change[0].is_zero_approx():return warp.try_grid(g)
			var net=prior.get(Bezier.NET,PackedVector2Array()).duplicate()
			net.resize(Bezier.net_size(divisions))
			net[index]+=change[0]*amount
			g[Bezier.NET]=net
			g[Bezier.KEY]=Bezier.offsets(prior)
			return warp.try_grid(g)
		var d=Bezier.offsets(prior)
		d[index]+=change[0]*amount
		if change[0].is_zero_approx() and not prior.has(Bezier.KEY):g.erase(Bezier.KEY)
		else:g[Bezier.KEY]=d
		return warp.try_grid(g)
	var offsets:PackedVector2Array=prior.delta.duplicate()
	for i in offsets.size():offsets[i]+=change[i]*amount
	g.delta=offsets
	if frame != Transform2D.IDENTITY:
		# The fold guard can accept a fraction of the proposed point motion.
		# Use that same fraction for the interpolation axes.
		var accepted := Transform2D(Vector2.RIGHT.lerp(frame.x, amount), Vector2.DOWN.lerp(frame.y, amount), Vector2.ZERO)
		g[Warp.Smooth.FRAME_BASIS] = accepted * prior.get(Warp.Smooth.FRAME_BASIS, Transform2D.IDENTITY)
	if change.size() > offsets.size():
		var net: PackedVector2Array = prior[Bezier.NET].duplicate()
		for i in net.size(): net[i] += change[offsets.size() + i] * amount
		g[Bezier.NET] = net
	return warp.try_grid(g)

# A single additive Bézier grip moves every sample parallel to the pointer
# by a fixed scalar weight. Each face area is therefore affine in the drag.
# Build the resulting constraints once, only on the first rejected motion.
# The full validation (including rim crossings) still decides every edit.
func prepare_bend_limit():
	var original:PackedVector2Array=cubic_base if not cubic_base.is_empty() else warp.field.rest
	var basis:=PackedVector2Array()
	basis.resize(12 if divisions==1 else Bezier.net_size(divisions))
	basis[index]=Vector2.RIGHT
	var weights:=PackedVector2Array()
	weights.resize(original.size())
	if divisions==1:Bezier.add_patch(weights,basis,warp.field.cells.x)
	else:Bezier.add_net(weights,basis,warp.field.cells.x,divisions)
	var faces:PackedInt32Array=warp.field.triangles
	for i in range(0,faces.size(),3):
		var a:=faces[i]
		var b:=faces[i+1]
		var c:=faces[i+2]
		var u:=weights[b].x-weights[a].x
		var v:=weights[c].x-weights[a].x
		if u==0 and v==0:continue
		var x:=original[b]-original[a]
		var y:=original[c]-original[a]
		var area:=x.cross(y)-0.000001
		if area<=0:
			bend_planes.clear()
			return
		bend_planes.append((x*v-y*u).orthogonal()/area)
	# Only extreme planes can maximize the dot product.
	if bend_planes.size()>3:bend_planes=Geometry2D.convex_hull(bend_planes)

func bend_fraction(delta:Vector2,distance:float) -> float:
	var peak:=0.0
	for plane in bend_planes:peak=maxf(peak,plane.dot(delta))
	# Leave a small sub-pixel margin for packed float coordinates.
	return maxf(0.0,1.0/peak-0.04/maxf(1.0,distance)) if peak>1.0 else 1.0

# Frame handles are picked on the *posed* knots. For a full transform,
# rotate/scale each base knot exactly once and each additive Bézier vector
# without pivot translation. Partial selections and locked edges stay local.
func frame_changes(frame: Transform2D) -> PackedVector2Array:
	var pivot: Vector2 = matrix().affine_inverse() * handles.pivot
	var result := PackedVector2Array()
	for i in prior.delta.size():
		var ray: Vector2 = Cage.rest(prior, i) + prior.delta[i] - pivot
		result.append(frame * ray - ray)
	if prior.has(Bezier.NET):
		for offset in prior[Bezier.NET]:
			result.append(frame * offset - offset)
	return result


func drag(motion:Vector2):
	# A saturated translation need not recompute an identical surface for
	# every event. A change of direction or inward movement resumes at once.
	var translation=handles.mode==handles.MOVE
	var direction=motion.normalized()
	if translation and limited_dir!=Vector2.ZERO and motion.length()>=last_safe.length() and absf(motion.cross(limited_dir))<0.35 and motion.dot(limited_dir)>0:return
	var change: PackedVector2Array
	var frame := Transform2D.IDENTITY
	if cubic.button_pressed:
		change = PackedVector2Array([matrix().affine_inverse().basis_xform(motion)])
	elif not translation and handles.level.selected == handles.FRAME and blocked.is_empty() and prior.get("smooth", false):
		var xf: Transform2D = matrix()
		xf.origin = Vector2.ZERO
		frame = xf.affine_inverse() * handles.linear_at(handles.start + motion) * xf
		change = frame_changes(frame)
	else:
		change = handles.changes(handles.start + motion, matrix())
	var proposed:=bend_fraction(change[0],motion.length()) if not bend_planes.is_empty() else 1.0
	if proposed==1.0 and trial(change,1.0,frame):
		last_safe=motion
		limited_dir=Vector2.ZERO
		status()
		return
	var lo=0.0
	var hi=1.0
	if translation and motion.dot(last_safe)>0 and absf(last_safe.cross(direction))<0.001:
		lo=minf(1.0,last_safe.length()/maxf(motion.length(),0.001))
	if cubic.button_pressed and not moves_base_node():
		if bend_planes.is_empty():
			prepare_bend_limit()
			proposed=bend_fraction(change[0],motion.length())
		if proposed>lo and proposed<1.0 and trial(change,proposed):
			lo=proposed
			hi=lo
	if from_rest and translation:
		var estimate=Warp.Smooth.translation_limit(prior,change,64)
		if estimate>lo and estimate<1.0 and trial(change,estimate):
			lo=estimate
			hi=lo
	for j in 12:
		if hi==lo:break
		var mid=(lo+hi)*0.5
		if trial(change,mid,frame):lo=mid
		else:hi=mid
		if (hi-lo)*maxf(1.0,motion.length())<0.25:break
	if lo>0:
		last_safe=motion*lo
		limited_dir=direction
	var reason=L10n.pair("Предел изгиба · измените направление или сдвиньте опору.","Bend limit · change direction or move the anchor.") if cubic.button_pressed else L10n.pair("Предел изгиба · увеличьте радиус или выберите соседние узлы.","Bend limit · increase radius or select adjacent nodes.")
	hint.text=("%d%% · "%floori(100*lo))+reason
