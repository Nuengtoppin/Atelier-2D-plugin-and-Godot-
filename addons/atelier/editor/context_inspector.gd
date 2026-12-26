@tool
extends EditorInspectorPlugin
const L10n = preload("localization.gd")

const Art=preload("../runtime/art.gd")
const Contour=preload("contour.gd")
const Topology=preload("topology.gd")
const ContextPanel=preload("context_inspector_panel.gd")
var host:EditorPlugin
var panels:Array[WeakRef]=[]
var pending=false
var alive=false

func setup(plugin):
	host=plugin
	alive=true
	EditorInterface.get_inspector().edited_object_changed.connect(schedule)

func close():
	alive=false
	if EditorInterface.get_inspector().edited_object_changed.is_connected(schedule):
		EditorInterface.get_inspector().edited_object_changed.disconnect(schedule)
	for r in panels:
		var panel=r.get_ref()
		if is_instance_valid(panel):
			panel.disable()
			panel.controller=null
			panel.art=null
	panels.clear()
	host=null

func _can_handle(object):return object is Art

func _parse_begin(object):
	var panel=ContextPanel.new()
	panel.setup(self,object)
	add_custom_control(panel)
	panels.append(weakref(panel))
	schedule()

func schedule():
	if not alive or pending:return
	pending=true
	refresh.call_deferred()

func refresh():
	pending=false
	if not alive:return
	var survivors:Array[WeakRef]=[]
	for r in panels:
		var panel=r.get_ref()
		if is_instance_valid(panel) and not panel.is_queued_for_deletion():
			survivors.append(r)
			panel.refresh(context(panel.art))
	panels=survivors

func context(art):
	var c={"reason":L10n.t("Выберите рисунок в Edit."),"token":[],"shape":null,"point":-1,"values":[],"effects":false}
	if not alive or not is_instance_valid(art) or not host.edit_screen.active:return c
	var scene=EditorInterface.get_edited_scene_root()
	var selected=EditorInterface.get_selection().get_selected_nodes()
	if selected.size()!=1 or selected[0]!=art or EditorInterface.get_inspector().get_edited_object()!=art or not host.picking.valid(art):
		c.reason=L10n.t("Выберите один рисунок. Закреплённый инспектор не меняет другой объект.")
		return c
	c.effects=true
	var w=host.workspace
	var n=host.nodes
	var shape=null
	if host.edit_screen.mode=="nodes" and n.art==art and n.toggle.button_pressed:
		var shapes=art.document.get("shapes",[])
		if n.active>=0 and n.active<shapes.size():shape=shapes[n.active]
	elif host.edit_screen.mode=="pick":
		shape=host.pen.style_target()
	else:
		c.reason=L10n.t("Для редактирования основы выберите Выбор или Узлы.")
		return c
	if shape==null or shape.curve==null or not shape.png.is_empty():
		c.reason=L10n.t("Выберите конкретную кривую в режиме Узлы.")
		return c
	var occurrences=0
	for s in art.document.get("shapes",[]):
		if s.svg_id==shape.svg_id:occurrences+=1
	if shape.svg_id.is_empty() or occurrences!=1 or shape.point_ids.size()!=shape.curve.point_count:
		c.reason=L10n.t("Нет однозначных ID пути или узлов.")
		return c
	var count=Contour.count(shape)
	var unique={}
	for i in count:
		var id=shape.point_ids[i]
		if id.is_empty() or unique.has(id):
			c.reason=L10n.t("Нет однозначных ID узлов.")
			return c
		unique[id]=true
	var index=-1
	var part=-1
	if host.edit_screen.mode=="nodes" and n.selection.size()==2:
		index=n.selection[0]
		part=n.selection[1]
		if index==count and Contour.joined(shape) and part==n.Part.IN:index=0
		if index<0 or index>=count:index=-1
	var point_id=shape.point_ids[index] if index>=0 else ""
	c.shape=shape
	c.point=index
	c.token=[scene.get_instance_id(),art.get_instance_id(),shape.svg_id,point_id,part]
	c.values=[shape.fill,shape.stroke,shape.width,shape.closed]
	if index>=0:
		c.values.append_array([shape.curve.get_point_position(index),shape.curve.get_point_in(Contour.incoming_index(shape,index)),shape.curve.get_point_out(index)])
	c.reason=""
	if n.in_pose():c.reason=L10n.t("В позе правьте узлы и ручки на холсте.")
	elif w.layers.protected(art) or not host.picking.allowed(art):c.reason=L10n.t("Рисунок скрыт или защищён.")
	elif art.symbol and not art.symbol_master:c.reason=L10n.t("Откройте оригинал или отвяжите экземпляр.")
	elif not w.layers.pose_lock_reason().is_empty():c.reason=w.layers.pose_lock_reason()
	elif host.group_keys.active or w.key_held() or host.keys.editing() or host.rig.has_preview() or host.edit_screen.motion_visible():c.reason=L10n.t("Сначала завершите предпросмотр или ключ.")
	elif host.edit_screen.gesture_active():c.reason=L10n.t("Сначала завершите жест на холсте.")
	elif host.pen.creation_kind!="" or w.layers.primitive_mode!="":c.reason=L10n.t("Сначала завершите создание формы.")
	return c

func commit(art,expected,values,kind):
	var c=context(art)
	if c.reason!="":return c.reason
	if c.token!=expected.token or c.values!=expected.values or c.shape!=expected.shape:
		return L10n.t("Выбор или данные изменились. Проверьте новые значения.")
	if not host.workspace.layers.guard("nodes" if kind=="point" else "fill"):return L10n.t("Правка основы заблокирована.")
	var next=Contour.copy_shape(c.shape)
	if kind=="point":
		var i=c.point
		if i<0:return L10n.t("Выберите узел.")
		var p:Vector2=values[0]
		var incoming:Vector2=values[1]
		var outgoing:Vector2=values[2]
		if not p.is_finite() or not incoming.is_finite() or not outgoing.is_finite():return L10n.t("Недопустимые координаты.")
		if values==c.values.slice(4):return ""
		Contour.change(next,i,"anchor",p,false)
		next.curve.set_point_in(Contour.incoming_index(next,i),incoming)
		next.curve.set_point_out(i,outgoing)
	else:
		var fill:Color=values[0]
		var stroke:Color=values[1]
		var width:float=values[2]
		if not is_finite(width) or width<0 or width>256:return L10n.t("Недопустимая ширина.")
		if not next.closed:fill=next.fill
		if [fill,stroke,width]==c.values.slice(0,3):return ""
		if fill.a==0:next.set_meta("_atelier_fill_alpha",clampf(float(next.get_meta("_atelier_fill_alpha",next.fill.a)),0.01,1.0))
		if stroke.a==0:next.set_meta("_atelier_stroke_alpha",clampf(float(next.get_meta("_atelier_stroke_alpha",next.stroke.a)),0.01,1.0))
		next.fill=fill
		next.stroke=stroke
		next.width=width
	var error=Topology.new().commit(host,art,next,L10n.t("Узел · Инспектор") if kind=="point" else L10n.t("Оформление · Инспектор"))
	if kind=="style" and error=="":host.pen.remember_edits(c.values, [next.fill,next.stroke,next.width])
	host.pen.style_signature=[]
	host.pen.style_sync()
	host.redraw_atelier()
	schedule()
	return error

func effects(art):
	var c=context(art)
	if not c.effects:return
	host.effect_context.show()
