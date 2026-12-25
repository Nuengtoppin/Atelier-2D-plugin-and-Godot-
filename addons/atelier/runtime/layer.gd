@tool
extends Node2D

@export_storage var svg_source:Dictionary={}

const WeightedMesh=preload("weighted_mesh.gd")
var field:WeightedMesh
@export_storage var skin_data:Dictionary={}:
	set(value):
		skin_data=value
		field=null
		if not value.is_empty():
			field=WeightedMesh.new()
			field.configure(value)
		if is_inside_tree():
			rebase()
			update_skin(true)

# The saved scene already contains the displayed local pose. Reconstruct the
# binding at instantiation. Bone references resolve inside each scene instance.
@export var driver: Bone2D:
	set(value):
		driver=value
		if is_inside_tree(): rebase()

var figure:Node2D
var last_driver:Transform2D
var last_parent:Transform2D
var last_local:Transform2D
var offset:Transform2D
var parent_driver:Bone2D
var inherited_pose:Transform2D
var valid:=false

func _enter_tree():
	figure=get_parent() as Node2D
	while figure and not figure.has_meta("atelier_group"):
		figure=figure.get_parent() as Node2D
	set_process(false)

func _ready():
	rebase()
	update_skin(true)

func _notification(what):
	if what==NOTIFICATION_POST_ENTER_TREE and is_node_ready():
		rebase()

# Work in figure space. Moving the entire figure never changes a bind offset.
func frame(node:Node2D) -> Transform2D:
	var xf:=Transform2D.IDENTITY
	while node and node!=figure:
		xf=node.transform*xf
		node=node.get_parent() as Node2D
	return xf

func upstream() -> Bone2D:
	var n=get_parent()
	while n and n!=figure:
		if n.has_meta("artwork") and n.has_method("rebase") and is_instance_valid(n.driver):
			return n.driver
		n=n.get_parent()
	return null

func rebase():
	valid=is_instance_valid(driver) and is_instance_valid(figure) and figure.is_ancestor_of(driver)
	set_process(valid or field!=null)
	if not valid:return
	last_driver=frame(driver)
	last_parent=frame(get_parent())
	last_local=transform
	parent_driver=upstream()
	inherited_pose=frame(parent_driver)
	if absf(last_driver.determinant())<0.000001:
		valid=false
		return
	offset=last_driver.affine_inverse()*last_parent*last_local

func solve():
	if not is_instance_valid(driver) or not driver.is_inside_tree() or not is_instance_valid(figure):return
	if not valid:
		rebase()
		return
	var current:=frame(driver)
	var parent_xf:=frame(get_parent())
	var upstream_bone:=upstream()
	var inherited:=frame(upstream_bone)
	var pose_changed:=current!=last_driver or (upstream_bone==parent_driver and inherited!=inherited_pose)
	if pose_changed:
		if absf(parent_xf.determinant())<0.000001:return
		transform=parent_xf.affine_inverse()*current*offset
		last_driver=current
		last_local=transform
		last_parent=parent_xf
		parent_driver=upstream_bone
		inherited_pose=inherited
	elif transform!=last_local or parent_xf!=last_parent or upstream_bone!=parent_driver:
		# W/E/S, parent editing and undo are edits to the drawing, not a pose.
		rebase()

func _process(_delta):
	if is_instance_valid(driver):solve()
	if field:update_skin()

func skin_owner():
	var n=self
	while n!=null and n!=figure:
		if n.has_method("update_skin") and n.field!=null:return n
		n=n.get_parent()
	return null

func update_skin(force:=false):
	if field and not field.update(self,force) and not force:return
	queue_redraw()
	for n in find_children("*","Node2D",true,false):
		if n.has_method("update_skin"):n.queue_redraw()

