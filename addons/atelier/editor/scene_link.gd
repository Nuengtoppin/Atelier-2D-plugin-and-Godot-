@tool
extends RefCounted

# A real native instance, not a local symbol. The host owns the instance
# root only, and the original PackedScene owns its internal nodes.
static func root(n,scene):
	if not is_instance_valid(n) or not is_instance_valid(scene):return null
	while is_instance_valid(n) and n!=scene:
		if n is Node2D and n.owner==scene and n.has_meta("atelier_group") and not n.scene_file_path.is_empty():return n
		n=n.get_parent()
	return null

static func selected(scene):
	# Editor selection can refresh between freeing the old scene and opening its replacement.
	if not is_instance_valid(scene):return false
	for node in EditorInterface.get_selection().get_selected_nodes():
		if root(node,scene)!=null:return true
	return false
