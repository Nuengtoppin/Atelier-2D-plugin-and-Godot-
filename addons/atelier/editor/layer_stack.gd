@tool
extends RefCounted
const L10n=preload("localization.gd")
const Art=preload("../runtime/art.gd")

# Edit painting and picking mirror each other. Keep this depth separate
# from proposed tree moves, which also model top-level and clamped Z values.
static func paint_depth(node: Node) -> int:
	var z := 0
	while node is Node2D:
		z += node.z_index
		if not node.z_as_relative:
			break
		node = node.get_parent()
	return z

# Snapshot depth once per traversal. A later scene edit, even from the
# native Inspector, must not reuse Z values from a previous draw or pick.
static func sort_front_first(items: Array, depth: Callable):
	if items.size() < 2:
		return
	var z := {}
	for item in items:
		z[item] = depth.call(item)
	items.sort_custom(func(a, b):
		return z[a] > z[b] if z[a] != z[b] else a.is_greater_than(b))

static func refuse(ru,en):
	return {"why":L10n.pair(ru,en)}

static func root_under(node,parent):
	while is_instance_valid(node) and node.get_parent()!=parent:
		node=node.get_parent()
	return node

# Reorder complete, local sibling branches as a block. All other leaves retain
# their exact draw order; the hierarchy, geometry and binding IDs never move.
static func plan(layers, selected:Array, target, after:bool)->Dictionary:
	var problem=layers.scope_problem()
	if not problem.is_empty():return {"why":problem}
	if selected.is_empty() or not is_instance_valid(target) or target in selected:
		return refuse("Выберите другой слой назначения.","Choose another destination layer.")
	var parent=target.get_parent()
	var moving=[]
	for n in selected:
		if not is_instance_valid(n) or n.get_parent()!=parent:
			return refuse("Для перестановки выберите слои одной папки.","Reorder layers in a single folder.")
		if n not in moving:moving.append(n)
	var first=layers.order.size()
	var last=-1
	for branch in moving+[target]:
		var leaves=layers.descendants(branch)
		if leaves.is_empty():return refuse("В этой группе нет рисунков.","This group has no artwork.")
		first=mini(first,layers.order.find(leaves[0]))
		last=maxi(last,layers.order.find(leaves[-1]))
	if first<0 or last<first:return {}
	# Flat artwork commonly shares Z=0. Extend only through complete local
	# sibling branches in that tie band, leaving other branches untouched.
	while first>0 and layers.depth(layers.order[first-1],{})==layers.depth(layers.order[first],{}):
		var sibling=root_under(layers.order[first-1],parent)
		if not is_instance_valid(sibling) or not (sibling is Art or layers.is_folder(sibling)):break
		var leaf=layers.descendants(sibling)
		first=layers.order.find(leaf[0])
	while last<layers.order.size()-1 and layers.depth(layers.order[last+1],{})==layers.depth(layers.order[last],{}):
		var sibling=root_under(layers.order[last+1],parent)
		if not is_instance_valid(sibling) or not (sibling is Art or layers.is_folder(sibling)):break
		var leaf=layers.descendants(sibling)
		last=layers.order.find(leaf[-1])
	var branches=[]
	for i in range(first,last+1):
		var branch=root_under(layers.order[i],parent)
		if not is_instance_valid(branch) or not (branch is Art or layers.is_folder(branch)):
			return refuse("Другие папки перемежаются по Z. Не меняем их скрыто.","Other folders interleave by Z. Their depth will not be changed silently.")
		if branch not in branches:branches.append(branch)
	var details={}
	for branch in branches:
		if layers.protected(branch,true) or not branch.z_as_relative:
			return refuse("В диапазоне есть скрытый или защищённый слой.","The range contains a hidden or locked layer.")
		var leaf=layers.descendants(branch)
		var start=layers.order.find(leaf[0])
		var finish=layers.order.find(leaf[-1])
		if start<first or finish>last or finish-start+1!=leaf.size():
			return refuse("Ветви перемежаются. Сначала поправьте их порядок.","Branches interleave. Adjust their order first.")
		for art in leaf:
			if not layers.ordinary(art) or layers.protected(art) or not art.z_as_relative or layers.depth(art,{})!=layers.host.picking.depth(art):
				return refuse("Особый Z, маска или защищённый рисунок.","Special Z, mask or protected drawing.")
		var top=layers.depth(leaf[0],{})
		var bottom=layers.depth(leaf[-1],{})
		details[branch]={"leaf":leaf,"top":top,"height":top-bottom}
	var block=branches.filter(func(n):return n in moving)
	var arranged=branches.filter(func(n):return n not in moving)
	var index=arranged.find(target)
	if index<0 or block.size()!=moving.size():return {}
	for n in block:
		arranged.insert(index+(1 if after else 0),n)
		index+=1
	if arranged==branches:return refuse("Слои уже в этом порядке.","Layers are already in this order.")
	var wanted=layers.order.duplicate()
	var cursor=first
	var span=0
	for branch in arranged:
		for art in details[branch].leaf:
			wanted[cursor]=art
			cursor+=1
		span+=details[branch].height+1
	span-=1
	var hi=RenderingServer.CANVAS_ITEM_Z_MAX if first==0 else layers.depth(layers.order[first-1],{})-1
	var lo=RenderingServer.CANVAS_ITEM_Z_MIN if last==layers.order.size()-1 else layers.depth(layers.order[last+1],{})+1
	lo+=span
	# Bound every branch-local z too (parents can be translated in Z).
	var consumed=0
	for branch in arranged:
		var d=details[branch]
		lo=maxi(lo,RenderingServer.CANVAS_ITEM_Z_MIN-branch.z_index+d.top+consumed)
		hi=mini(hi,RenderingServer.CANVAS_ITEM_Z_MAX-branch.z_index+d.top+consumed)
		consumed+=d.height+1
	if lo>hi:return refuse("Нет свободного диапазона Z без изменения других слоёв.","No free Z range without changing other layers.")
	var top=clampi(layers.depth(layers.order[first],{}),lo,hi)
	var changes={}
	for branch in arranged:
		var delta=top-details[branch].top
		if delta!=0:changes[branch]=branch.z_index+delta
		top-=details[branch].height+1
	for branch in changes:
		var shift=changes[branch]-branch.z_index
		for art in details[branch].leaf:
			if layers.depth(art,changes)!=layers.depth(art,{})+shift:return refuse("Ограничение Z не сохраняет порядок.","Z clamping prevents the requested order.")
	if not layers.plan_matches(wanted,changes):return refuse("Порядок не удалось сохранить точно.","Exact draw order could not be preserved.")
	return {"changes":changes,"selection":moving}
