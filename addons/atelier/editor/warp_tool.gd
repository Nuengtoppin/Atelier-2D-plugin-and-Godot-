@tool
extends RefCounted
const L10n = preload("localization.gd")
const Giz=preload("gizmos.gd")

const SceneLink=preload("scene_link.gd")
const Art=preload("../runtime/art.gd")
const Warp=preload("../runtime/warp.gd")
const Cage=Warp.Cage
var host
var panel=VBoxContainer.new()
var bar=HBoxContainer.new()
var hint=Label.new()
var lock=CheckBox.new()
var smooth=CheckBox.new()
var create
var controls=[]
var active=false
var warp
var space
var members=[]
var index=-1
var prior={}
var offset=Vector2.ZERO

func button(title,callback):
	var b=Button.new()
	b.text=title
	b.pressed.connect(callback)
	bar.add_child(b)
	return b

func setup(plugin):
	host=plugin
	panel.add_child(bar)
	create=button(L10n.t("Создать Warp"),attach)
	for n in [3,5,9]:controls.append(button("%d × %d"%[n,n],density.bind(n)))
	smooth.text=L10n.t("Плавно")
	smooth.tooltip_text=L10n.t("Плавный изгиб между узлами. Снимите флажок для линейной решётки 0.17.")
	smooth.toggled.connect(set_smooth)
	bar.add_child(smooth)
	lock.text=L10n.t("Закрепить края")
	bar.add_child(lock)
	controls.append(button(L10n.t("Сбросить изгиб"),reset))
	controls.append(button(L10n.t("Снять Warp"),remove))
	button(L10n.t("К выделению"),func():host.workspace.run("pick"))
	hint.clip_text=true
	panel.add_child(hint)
	plugin.workspace.add_page(panel,"Warp")
	panel.visibility_changed.connect(func():
		if panel.is_visible_in_tree():
			host.workspace.stop()
			active=true
			sync()
		else:stop())

func stop():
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
	smooth.disabled=not valid()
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
	smooth.set_pressed_no_signal(warp.grid.get("smooth",false))
	status()
	host.redraw_atelier()

func status():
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
	if not valid():return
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
	if not valid():return
	var g=warp.grid.duplicate(true)
	g.smooth=on
	apply(g,L10n.t("Плавность Warp"))

func reset():
	if not valid():return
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

func paint(overlay):
	if not active or not valid():return
	var pts=points()
	var n=warp.grid.x.size()
	for i in pts.size():
		for j in [i+1 if i%n<n-1 else -1,i+n]:
			if j<0 or j>=pts.size():continue
			var line=PackedVector2Array([pts[i]])
			if warp.active and warp.grid.get("smooth",false) and not warp.limited:
				var a=Cage.rest(warp.grid,i)
				var b=Cage.rest(warp.grid,j)
				var steps=int(warp.field.cells.x/(n-1))
				for k in range(1,steps):line.append(matrix()*warp.map(a.lerp(b,float(k)/steps)))
			line.append(pts[j])
			Giz.path(overlay,line,Color(Giz.HOT,0.72),1.0)
	for i in pts.size():
		var color=Color("8793a7") if lock.button_pressed and edge(i) else (Color.WHITE if i==index else Giz.IDLE)
		var pinned=i in warp.grid.get("pins",[])
		if pinned:color=Color("8ad3ff")
		Giz.knob(overlay,pts[i],color,true,false,i==index)
		if pinned:Giz.ring(overlay,pts[i],Giz.LINK,7.5)
		if pinned:overlay.draw_circle(pts[i],1.6,Color("132235"),true,-1,true)

func cancel():
	if index>=0 and warp:warp.grid=prior
	index=-1
	prior={}

func input(e):
	if host.group_keys.active:return false
	if not active or not valid():
		cancel()
		return false
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE:
			if index>=0:cancel()
			else:host.workspace.run("pick")
			return true
		if e.ctrl_pressed and e.keycode==KEY_Z:cancel()
	if e is InputEventMouseButton and e.button_index==2 and e.pressed:
		cancel()
		return true
	if e is InputEventMouseButton and e.button_index==1:
		if e.pressed:
			var pts=points()
			var best=11.0*Giz.scale_ui()
			for i in pts.size():
				var d=pts[i].distance_to(e.position)
				if d<best:
					index=i
					best=d
			if index<0:return true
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
			offset=pts[index]-e.position
		elif index>=0:
			var next=warp.grid
			cancel()
			apply(next,L10n.t("Изгиб общей решётки"))
		return true
	if e is InputEventMouseMotion and index<0:return (e.button_mask&MOUSE_BUTTON_MASK_LEFT)!=0
	if e is InputEventMouseMotion and index>=0:
		if (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:
			cancel()
			return true
		var next=prior.duplicate(true)
		var d=matrix().affine_inverse()*(e.position+offset)-Cage.rest(next,index)-prior.delta[index]
		if e.shift_pressed:d[0 if absf(d.x)<absf(d.y) else 1]=0
		next.delta[index]+=d
		if Cage.failure(next)<0:
			warp.grid=next
			status()
		else:hint.text=L10n.t("Ячейка перевернулась. Оставлена последняя допустимая форма.")
		return true
	return false

