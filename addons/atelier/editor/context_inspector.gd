@tool
extends EditorInspectorPlugin
const L10n = preload("localization.gd")

const Layer=preload("../runtime/layer.gd")
const Art=preload("../runtime/art.gd")
const Contour=preload("contour.gd")
const Topology=preload("topology.gd")
const ContextPanel=preload("context_inspector_panel.gd")
const Summary = preload("selection_summary.gd")
var summary: WeakRef
var inspected_id: int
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
	_refresh_summary()
	host=null

func _can_handle(object):
	if object is Art or (object is Layer and object.field):
		return true
	# Godot owns MultiNodeEdit. Only contribute a read-only note for a
	# selection made entirely of drawing layers in an active Edit screen.
	return alive and object.get_class() == "MultiNodeEdit" and Summary.layers_only(EditorInterface.get_selection().get_selected_nodes())

func _parse_begin(object):
	if not object is Layer:
		var note := Label.new()
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.hide()
		add_custom_control(note)
		summary = weakref(note)
		inspected_id = object.get_instance_id()
		schedule()
		return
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
	_refresh_summary()

func _refresh_summary():
	var note: Label = summary.get_ref() if summary else null
	if not is_instance_valid(note) or note.is_queued_for_deletion():
		return
	var current = EditorInterface.get_inspector().get_edited_object()
	var nodes = EditorInterface.get_selection().get_selected_nodes()
	if not alive or not host.edit_screen.active or not current or current.get_instance_id() != inspected_id or not Summary.layers_only(nodes):
		note.hide()
		return
	var text := Summary.new().describe(host, nodes)
	note.visible = not text.is_empty()
	note.text = "Atelier · " + Summary.title(host) + "\n" + text

func context(art):
	var c={"reason":L10n.t("Выберите рисунок в Edit."),"style_reason":"","token":[],"shape":null,"point":-1,"values":[],"effects":false}
	if not alive or not is_instance_valid(art) or not host.edit_screen.active:return c
	var scene=EditorInterface.get_edited_scene_root()
	var selected=EditorInterface.get_selection().get_selected_nodes()
	if selected.size()!=1 or selected[0]!=art or EditorInterface.get_inspector().get_edited_object()!=art or not host.picking.valid(art):
		c.reason=L10n.t("Выберите один рисунок. Закреплённый инспектор не меняет другой объект.")
		return c
	if host.pen.selected_path_count()>1:
		c.summary_title = Summary.title(host)
		c.reason = Summary.new().describe(host, selected) + "\n"
		c.reason += L10n.pair("Выберите один контур для правки свойств.","Select one contour to edit its properties.")
		return c
	c.effects=true
	if not art is Art or host.workspace.layers.is_image(art):
		c.summary_title=("Mesh" if not art is Art else "PNG")+" · "+str(art.name)
		c.reason=L10n.pair("Откройте «Влияния», чтобы проверить назначения.","Open Influences to inspect assignments.")
		return c
	if host.keys.panel.is_visible_in_tree() and host.keys.art == art and host.keys.ready():
		c.summary_title = L10n.t("Контур · ") + host.pen.contour_caption(host.keys.shape)
		c.reason = L10n.pair("Дорожка ключа формы. Вернитесь в основу для правки оформления.", "Shape key track. Return to the base to edit its paint.")
		return c
	var w=host.workspace
	var n=host.nodes
	var shape=null
	if host.edit_screen.mode=="nodes" and n.art==art and n.toggle.button_pressed:
		var shapes=art.document.get("shapes",[])
		if n.active>=0 and n.active<shapes.size():shape=shapes[n.active]
		if host.pen.selected_path_count()==1:
			var row=host.picking.path_primary()
			if row.get("art")!=art or not shape or row.get("id","")!=shape.svg_id:
				c.reason=L10n.pair("Выбор контура изменился. Выберите его заново.","Path selection changed. Select it again.")
				return c
	elif host.edit_screen.mode in ["pick","rectangle","ellipse","frame","lasso","marquee"]:
		shape=host.pen.style_target()
	else:
		c.reason=L10n.t("Для редактирования основы выберите Выбор или Узлы.")
		return c
	if not host.pen.vector_style_path(shape):
		c.reason=L10n.pair("Выберите видимую кривую.","Choose a visible curve.")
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
	if shape.compound_owner!="" and shape.compound_owner!=shape.svg_id:
		c.style_reason=L10n.pair("Оформление принадлежит внешнему контуру ","Paint belongs to the enclosing path ")+shape.compound_owner+L10n.pair(". Выберите его.",". Select that path.")
	if n.in_pose():c.reason=L10n.t("В позе правьте узлы и ручки на холсте.")
	elif w.layers.protected(art) or not host.picking.allowed(art) or not host.picking.inside(art):c.reason=L10n.t("Рисунок скрыт или защищён.")
	elif art.symbol and not art.symbol_master:c.reason=L10n.t("Откройте оригинал или отвяжите экземпляр.")
	elif not w.layers.pose_lock_reason().is_empty():c.reason=w.layers.pose_lock_reason()
	elif host.group_keys.active or w.key_held() or host.keys.editing() or host.rig.has_preview() or host.edit_screen.motion_visible():c.reason=L10n.t("Сначала завершите предпросмотр или ключ.")
	elif host.edit_screen.gesture_active():c.reason=L10n.t("Сначала завершите жест на холсте.")
	elif host.pen.creation_kind!="" or (w.layers.primitive_mode!="" and not w.layers.primitive_drawn):c.reason=L10n.t("Сначала завершите создание формы.")
	return c

func commit(art,expected,values,kind):
	var c=context(art)
	if c.reason!="":return c.reason
	if kind!="point" and c.style_reason!="":return c.style_reason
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
		if not is_finite(width) or width<0 or (width>Contour.STROKE_WIDTH_MAX and width!=next.width):
			return L10n.t("Недопустимая ширина.")
		if not next.closed:fill=next.fill
		if [fill,stroke,width]==c.values.slice(0,3):return ""
		if fill.a==0:next.set_meta("_atelier_fill_alpha",clampf(next.fill.a if next.fill.a>0 else float(next.get_meta("_atelier_fill_alpha",1.0)),0.01,1.0))
		if stroke.a==0:next.set_meta("_atelier_stroke_alpha",clampf(next.stroke.a if next.stroke.a>0 else float(next.get_meta("_atelier_stroke_alpha",1.0)),0.01,1.0))
		next.fill=fill
		next.stroke=stroke
		next.width=width
	var error=Topology.new().commit(host,art,next,L10n.t("Узел · Инспектор") if kind=="point" else L10n.t("Оформление · Инспектор"))
	host.pen.style_signature=[]
	host.pen.style_sync()
	host.redraw_atelier()
	schedule()
	return error

func effects(art):
	var c=context(art)
	if not c.effects:return
	host.effect_context.show()
