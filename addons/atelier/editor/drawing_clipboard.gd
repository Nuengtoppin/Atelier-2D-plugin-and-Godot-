@tool
extends RefCounted

# Private editor clipboard. A detached snapshot survives edits to the source.
# Pasting creates another independent copy, never reuses a scene node.
const Art=preload("../runtime/art.gd")
const Layer=preload("../runtime/layer.gd")
const Contour=preload("contour.gd")
const Copier=preload("template_copy.gd")
const L=preload("localization.gd")
var branch:Node2D
var path
var world:Transform2D

func clear():
	if is_instance_valid(branch):branch.free()
	branch=null
	path=null

func capture(layers,source,from_layers):
	var h=layers.host
	var pick=h.picking
	if not is_instance_valid(source) or not pick.allowed(source) or not pick.inside(source) or layers.protected(source,true):
		return L.pair("Выберите один доступный слой или контур.","Choose one editable layer or path.")
	var ref=pick.path_primary()
	if pick.path_intent() and (pick.path_targets.size()!=1 or ref.is_empty() or ref.art!=source):
		return L.pair("Выберите один доступный контур.","Choose one editable path.")
	if not from_layers and not pick.path_intent() and h.edit_screen.mode=="nodes" and h.nodes.art==source:
		if not h.nodes.usable():return L.pair("Выберите контур.","Select a path.")
		ref=pick.resolve_path({"art":source,"id":source.document.shapes[h.nodes.active].svg_id})
		if ref.is_empty():return L.pair("Выберите контур.","Select a path.")
	if not ref.is_empty():
		if ref.shape.compound_owner!="" or source.document.shapes.any(func(s):return s.compound_owner==ref.id):
			return L.pair("Скопируйте слой с составным контуром целиком.","Copy the entire compound path layer.")
		clear()
		path=ref.shape.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
		world=source.global_transform*path.matrix
		return ""
	if source is Layer and preload("layer_tree_transaction.gd").new().animation_boundary(source):
		return L.pair("Скопируйте Figure с анимацией целиком.","Copy the entire animated Figure.")
	var copier=Copier.new()
	var snapshot=copier.make(source,layers.scene,false,{},source is Layer)
	if not snapshot:return copier.error
	clear()
	branch=snapshot
	for child in branch.get_children():h.own(child,branch)
	world=source.global_transform
	return ""

func paste(layers,target,duplicate_sibling=false):
	var h=layers.host
	var pick=h.picking
	var parent=h.destination()
	if duplicate_sibling and is_instance_valid(target):parent=target.get_parent()
	if branch and branch.has_meta("atelier_group"):parent=layers.scene
	var append=path and target is Art
	if append:parent=target
	if parent is Art and not append:return L.pair("Выберите папку назначения.","Choose a destination folder.")
	if is_instance_valid(parent) and preload("layer_tree_transaction.gd").new().animation_boundary(parent):
		return L.pair("Выберите папку вне анимации.","Choose a folder outside the animation.")
	if not is_instance_valid(parent) or not parent is Node2D or not pick.inside(parent) or layers.protected(parent) or absf(parent.global_transform.determinant())<0.000001:
		return L.pair("Выберите доступную папку или Figure.","Select an editable folder or Figure.")
	var xf=world
	xf.origin+=Vector2(16,16)
	xf=parent.global_transform.affine_inverse()*xf
	var title=L.pair("Вставить копию","Paste copy")
	var node
	if path:
		var shape=path.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
		shape.matrix=xf
		if append:
			if layers.primitive_candidate()!=target:return L.pair("Выберите независимый векторный слой.","Choose an independent vector layer.")
			shape.svg_id=Contour.fresh(target.document).svg_id
			var why=preload("topology.gd").new().commit(h,target,shape,title)
			if why!="":return why
			h.workspace.run("pick")
			pick.select_path_targets([{"art":target,"id":shape.svg_id}])
			layers.reveal(target)
			return ""
		node=h.item("Ink",null,true)
		node.document=Contour.replace({},shape)
	elif branch:
		var copier=Copier.new()
		node=copier.make(branch,branch,false,{},branch is Layer)
		if not node:return copier.error
		node.transform=xf
	else:return L.pair("Сначала скопируйте рисунок.","Copy artwork first.")
	h.workspace.run("pick")
	h.insert_layer(parent,node,title)
	h.focus(node)
	layers.reveal(node)
	return ""
