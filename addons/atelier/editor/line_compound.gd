@tool
extends RefCounted

## Compound outlines keep their original, separately editable contours.
## Only the owner supplies paint while the outlines are grouped.
const C=preload("contour.gd")
const Ops=preload("path_ops.gd")
const L=preload("localization.gd")
const META=&"_atelier_compound_created"
var owner
var picker:OptionButton
var add:Button
var detach:Button
var note:Label

func setup(ui,parent):
	owner=ui
	picker=ui.choices(parent,"",[])
	add=ui.action(parent,L.pair("Добавить границу","Add boundary"),compose)
	detach=ui.action(parent,L.pair("Разделить границы","Separate boundaries"),separate)
	note=ui.text(parent,"",true)

func refresh(art,s):
	var current=picker.get_item_metadata(picker.selected) if picker.selected>=0 else ""
	picker.clear()
	var shapes=art.document.get("shapes",[])
	for other in shapes:
		if other.svg_id==s.svg_id or not other.curve or not other.closed or other.compound_owner!="":continue
		picker.add_item(other.contour_name if other.contour_name!="" else other.svg_id)
		picker.set_item_metadata(picker.item_count-1,other.svg_id)
		if current==other.svg_id:picker.select(picker.item_count-1)
	var editable=not owner.host.line_keys.arm.button_pressed
	var managed=s.has_meta(META)
	var can_compose=editable and s.closed and s.compound_owner in ["",s.svg_id] and picker.item_count>0
	picker.visible=can_compose
	add.visible=can_compose
	detach.visible=managed and editable
	note.visible=s.closed
	note.text=L.pair("Выбери другую замкнутую линию в том же слое. Внешняя форма задаёт цвет и обводку. Вложенная граница вырежет отверстие.","Select another closed path in this layer. The outer path supplies the paint. A nested boundary cuts a hole.")
	if managed:note.text=L.pair("Общая заливка","Shared paint")+" · "+s.compound_owner

func reason(art,s):
	if not s.closed or s.svg_id=="" or not s.curve:
		return L.pair("Выбери замкнутую форму.","Choose a closed path.")
	if s.compound_owner!="" and not s.has_meta(META):
		return L.pair("Сначала отвяжи импортированную форму.","Detach imported artwork first.")
	if s.has_meta(META):
		s=C.copy_shape(s)
		s.compound_owner=""
	return Ops.blocker(art,s)

func compose():
	if not owner.editable_shape() or picker.selected<0 or owner.host.line_keys.arm.button_pressed:return
	var art=owner.host.nodes.art
	var s=owner.source()
	if not s or not s.compound_owner in ["",s.svg_id]:return
	var id=picker.get_item_metadata(picker.selected)
	var other=null
	for item in art.document.shapes:
		if item.svg_id==id:other=item
	if not other or other==s or other.compound_owner!="":return
	for path in [s,other]:
		var error=reason(art,path)
		if error!="":
			owner.feedback(error)
			return
	if not s.matrix.is_equal_approx(other.matrix):
		owner.feedback(L.pair("Границы используют разные трансформации. Выбери линии в одной системе координат.","Choose paths in the same coordinate system."))
		return
	if s.fill.a<=0:
		owner.feedback(L.pair("Сначала включи заливку внешнего контура.","Enable the outer path fill first."))
		return
	var parts=compose_parts(s,other)
	var doc=C.replace(C.replace(art.document,parts[0]),parts[1])
	commit(art,doc,add.text)

static func compose_parts(s,other)->Array:
	var main=C.copy_shape(s)
	if not main.has_meta(META):main.set_meta(META,main.even_odd)
	main.compound_owner=main.svg_id
	main.even_odd=true
	var sub=C.copy_shape(other)
	sub.set_meta(META,sub.even_odd)
	sub.compound_owner=s.svg_id
	return [main,sub]

func separate():
	if not owner.editable_shape() or owner.host.line_keys.arm.button_pressed:return
	var s=owner.source()
	if not s or not s.has_meta(META):return
	var art=owner.host.nodes.art
	var doc=art.document
	for path in art.document.shapes:
		if path.compound_owner!=s.compound_owner:continue
		if not path.has_meta(META):return
		var copy=C.copy_shape(path)
		copy.even_odd=copy.get_meta(META)
		copy.remove_meta(META)
		copy.compound_owner=""
		doc=C.replace(doc,copy)
	commit(art,doc,detach.text)

func commit(art,doc,title):
	owner.host.change(art,"document",art.document,doc,title)
	owner.host.redraw_atelier()
	owner.refresh()
