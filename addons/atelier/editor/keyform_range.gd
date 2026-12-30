@tool
extends RefCounted

const L=preload("localization.gd")
const Param=preload("../runtime/parameter.gd")
const Layer=preload("../runtime/layer.gd")
const Controller=preload("../runtime/motion/controller.gd")

# Keep numbers or rescale each signed interval about its own neutral.
# Never merge keys, silently change branches or rewrite linked motion.
static func mapped(x,old,bounds,proportional):
	if not proportional:return x
	if x==old[1]:return bounds[1]
	var side=0 if x<old[1] else 2
	return remap(x,old[1],old[side],bounds[1],bounds[side])

static func plan(g,bounds,proportional):
	var axis=g.bone
	var old=axis.domain
	if not Param.Shared.valid_domain(bounds):return {}
	if not proportional and old[1]!=bounds[1]:return {}
	var step=1.0 if bounds==Param.Shared.DEFAULT else 0.001
	var value=mapped(axis.value,old,bounds,proportional)
	if value<bounds[0] or value>bounds[2]:return {}
	for pair in g.figure.get_meta("atelier_xy_controls",{}).values():
		if g.token in [pair.x,pair.y]:return {}
	for n in g.figure.find_children("*","Node",true,false):
		if n is Layer and n.figure==g.figure and n.field and n.field.key_track and n.field.key_track.id==g.token:return {}
		if n is Controller:
			for clip in n.clips.values():
				for ch in clip.get("channels",[]):
					if ch.kind=="parameter" and str(ch.path)==str(n.get_parent().get_path_to(axis)):return {}
			for motor in n.motors.values():
				if motor.kind=="shared" and motor.id==axis.get_meta(Controller.UID,""):return {}
	var changes={}
	for art in g.host.workspace.desk.shared_targets(axis):
		if g.member(art).is_empty():return {}
		var data=art.parameters.duplicate(true)
		var entry=data[g.token]
		if entry.get("xy_corners",{}):return {}
		for records in art.pose_corrections.values():
			for record in records:
				if record.axes.has(g.token):return {}
		var tables=entry.tracks.values()+entry.get("line_keys",{}).values()+entry.get("bezier",{}).values()+entry.get("cubic_keys",{}).values()+entry.get("bezier_centers",{}).values()
		for channel in entry.get("channels",{}).values():tables.append(channel.samples)
		for table in tables:
			var result={}
			for k in table:
				var x=mapped(axis.display_value(k),old,bounds,proportional)
				var raw=(x-bounds[1])/step
				var key=roundi(raw)
				if x<bounds[0] or x>bounds[2] or absf(raw-key)>0.00001 or result.has(key) or signi(key)!=signi(k):return {}
				result[key]=table[k]
			table.clear()
			table.merge(result)
		changes[art]=data
	return {"changes":changes,"value":value}

static func apply(g):
	if not g.valid() or g.pending() or g.scrubbing or g.drag or not g.bone is Param.Shared:return
	var bounds=g.range_fields.map(func(field):return field.value)
	var plan_data=plan(g,bounds,g.policy.selected==1)
	if not plan_data:
		g.fail(L.pair("Проверьте границы, шаг и нейтраль. Нужны все участники без ключей сетки, поправок позы, XY, клипов и моторов.","Check bounds, precision and neutral. Requires all members without mesh keys, pose corrections, XY, clip or motor links."))
		return
	var h=g.host.get_undo_redo()
	g.mutating=true
	h.create_action(L.pair("Диапазон параметра","Parameter range"),UndoRedo.MERGE_DISABLE,g.scene)
	h.add_do_property(g.bone,"domain",bounds)
	h.add_do_property(g.bone,"value",plan_data.value)
	h.add_undo_property(g.bone,"domain",g.bone.domain)
	h.add_undo_property(g.bone,"value",g.bone.value)
	for art in plan_data.changes:
		h.add_do_property(art,"parameters",plan_data.changes[art])
		h.add_undo_property(art,"parameters",art.parameters)
	h.commit_action()
	g.mutating=false
	g.edit_range.button_pressed=false
	g.notice=""
	g.on_history()
