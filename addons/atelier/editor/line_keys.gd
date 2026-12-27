@tool
extends RefCounted

const L=preload("localization.gd")
const Param=preload("../runtime/parameter.gd")
const Motion=preload("../runtime/line_motion.gd")
var host
var picker
var value
var arm
var note
var erase
var art
var path=""
var ready=false
var signature=[]
var updating=false

func setup(plugin):
	host=plugin

func add_controls(parent):
	picker=OptionButton.new()
	value=SpinBox.new()
	arm=CheckBox.new()
	note=Label.new()
	erase=Button.new()
	var row=HBoxContainer.new()
	parent.add_child(row)
	picker.fit_to_longest_item=false
	picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	picker.custom_minimum_size.x=65
	picker.tooltip_text=L.pair("Управляющий параметр линии","Line style driver")
	row.add_child(picker)
	value.custom_minimum_size.x=88
	value.update_on_text_changed=false
	row.add_child(value)
	arm.text=L.pair("Править ключ","Edit key")
	arm.tooltip_text=L.pair("На ненулевой позиции правки обводки записываются как ключ. Основа сохраняется.","Edit stroke keys at nonzero positions. Rest paint stays intact.")
	erase.text="−◆"
	erase.tooltip_text=L.pair("Удалить только ключ стиля","Remove only this style key")
	var actions=HBoxContainer.new()
	actions.add_child(arm)
	actions.add_child(erase)
	parent.add_child(actions)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size",12)
	parent.add_child(note)
	picker.item_selected.connect(func(_i): arm.button_pressed=false; refresh_value())
	arm.toggled.connect(func(_on):refresh_value())
	value.value_changed.connect(move)
	erase.pressed.connect(remove)
	ready=true

func token():
	return picker.get_item_metadata(picker.selected) if picker.selected>=0 else ""

func source():
	if not is_instance_valid(art) or token() in ["",Param.MANUAL]:return null
	return Param.find_source(art.figure,token())

func refresh():
	if not ready or updating or not is_instance_valid(host.nodes.art):return
	var n=host.nodes.art
	var i=host.nodes.active
	if i<0 or i>=n.document.shapes.size():return
	var s=n.document.shapes[i]
	var ids=Param.source_map(n.figure)
	var sig=[n,s.svg_id,ids.keys(),ids.values(),Motion.owner(n,s.svg_id)]
	if signature!=sig:
		var old=token() if art==n and path==s.svg_id else ""
		if art!=n or path!=s.svg_id:arm.set_pressed_no_signal(false)
		art=n
		path=s.svg_id
		signature=sig
		picker.clear()
		picker.add_item(L.pair("Вручную","Manual"))
		picker.set_item_metadata(0,Param.MANUAL)
		var primary=Motion.owner(n,path)
		for id in ids:
			var src=ids[id]
			if not is_instance_valid(src):continue
			picker.add_item(src.parameter_title if src is Param.Shared else "∠ "+str(src.name))
			picker.set_item_metadata(picker.item_count-1,id)
			if id==(primary if primary!="" else old):picker.select(picker.item_count-1)
	refresh_value()

func refresh_value():
	if not is_instance_valid(art) or not ready:return
	updating=true
	var src=source()
	var shared=src is Param.Shared
	var limit=180 if src is Bone2D else 100
	value.min_value=src.domain[0] if shared else -limit
	value.max_value=src.domain[2] if shared else limit
	value.step=src.increment() if shared else 1.0
	if not value.get_line_edit().has_focus():value.set_value_no_signal(src.value if shared else (Param.angle(src) if src else art.manual_value))
	value.editable=not (src is Bone2D) and not host.workspace.layers.protected(art)
	var keys=art.parameters.get(token(),{}).get("line_keys",{}).get(path,{})
	var marks=keys.keys()
	marks.sort()
	var captions=PackedStringArray()
	for x in marks:captions.append(str(src.display_value(x) if shared else x))
	var pos=position()
	erase.disabled=not keys.has(roundi(pos)) or not is_equal_approx(pos,roundf(pos))
	var desc=L.pair("Основа","Rest") if not arm.button_pressed else L.pair("Ключ","Key")
	if is_zero_approx(pos) and arm.button_pressed:desc=L.pair("Выбери ненулевую позу","Pick a nonzero pose")
	note.text=desc+("  ◆ "+", ".join(captions) if captions else "")
	updating=false

func position():
	var src=source()
	return Param.source_value(src) if src else art.manual_value

func move(v):
	if updating or not is_instance_valid(art) or host.workspace.layers.protected(art):return
	var src=source()
	if src is Bone2D or (not src and token()!=Param.MANUAL):return
	var node=src if src else art
	var prop="value" if src else "manual_value"
	if is_equal_approx(float(node.get(prop)),float(v)):return
	host.change(node,prop,node.get(prop),v,L.pair("Положение параметра","Parameter value"))
	art.refresh_values()
	host.redraw_atelier()
	refresh_value()

func display(a,s):
	if not ready or not arm.button_pressed:return s
	return sampled(a,s)

func sampled(a,s):
	var channel=a.parameters.get(token(),{})
	var keys=channel.get("line_keys",{}).get(s.svg_id,{})
	return Motion.sample(s,keys,position(),channel.get("hold",false))

func capture(a,s,edited_shape):
	if not ready or not arm.button_pressed:return false
	var error=store(a,s,edited_shape,false)
	if error!="":note.text=error
	return true

func record(a,s):
	refresh()
	# Re-arming a saved key must not overwrite it with the rest paint.
	var error=store(a,s,sampled(a,s),false,true)
	if error=="":arm.button_pressed=true
	else:note.text=error
	return error

func remove():
	if not is_instance_valid(art):return
	for s in art.document.shapes:
		if s.svg_id==path:
			var err=store(art,s,s,true)
			if err!="":note.text=err
			return

func store(a,s,paint,deleting,arm_only=false):
	if not ready or a!=art or path!=s.svg_id or not a.document.shapes.has(s) or host.workspace.layers.protected(a) or host.group_keys.active or host.rig.has_preview() or host.edit_screen.motion_visible():
		return L.pair("Вернись к доступному контуру в Узлах","Select an editable path in Nodes")
	var id=token()
	if id=="" or (id!=Param.MANUAL and not is_instance_valid(source())):return L.pair("Выбери параметр","Choose a driver")
	var x=position()
	var k=roundi(x)
	if k==0 or absf(x-k)>0.001:return L.pair("Основа защищена. Выбери ненулевую позу на делении шкалы.","Rest is protected. Pick a nonzero step.")
	var owner=Motion.owner(a,path)
	if owner!="" and owner!=id:return L.pair("Стилем уже управляет другой параметр","Style already has another driver")
	var data=a.parameters.duplicate(true)
	if not data.has(id):data[id]={"tracks":{},"title":picker.get_item_text(picker.selected)}
	var p=data[id]
	if not p.has("line_keys"):p.line_keys={}
	if not p.line_keys.has(path):p.line_keys[path]={}
	var keys=p.line_keys[path]
	if deleting:
		if not keys.erase(k):return L.pair("Здесь нет ключа","No key here")
		if not keys:p.line_keys.erase(path)
		if not p.line_keys:p.erase("line_keys")
	elif arm_only and keys.has(k):return ""
	else:keys[k]=Motion.snapshot(paint)
	var src=source()
	var caption=src.display_value(k) if src is Param.Shared else k
	host.change(a,"parameters",a.parameters,data,L.pair("Ключ стиля","Style key")+" · "+str(caption))
	refresh_value()
	host.effect_context.schedule()
	host.redraw_atelier()
	return ""
