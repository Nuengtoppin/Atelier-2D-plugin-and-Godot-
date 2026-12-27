@tool
extends RefCounted
const Preset=preload("behavior_preset.gd")
const Scheduler=preload("behavior_bank.gd")
const Param=preload("../parameter.gd")
const L10n=preload("../localization.gd")

var scheduler=Scheduler.new()
var rest: Dictionary = {}
var written: Dictionary = {}
var owned: Dictionary = {}
var returns: Dictionary = {}

static func parameter_key(node) -> String:
	return "parameter:"+str(node.get_meta(Param.ID,""))

static func action_claims(figure, definition) -> Array:
	var keys=[]
	for link in definition.get("links",[]):
		var key=link
		if link.begins_with("node:") and link.ends_with(":parameter"):
			var path=link.trim_prefix("node:").trim_suffix(":parameter")
			var node=figure.get_node_or_null(NodePath(path))
			if node is Param.Shared:
				key=parameter_key(node)
		keys.append(key)
	return keys

func configure(figure, specs, definitions, seed_offset: int, channel_rest: Dictionary):
	var reserved={}
	var sources=Param.source_map(figure)
	for spec in specs:
		if not spec is Preset or not spec.enabled:
			continue
		if not spec.valid_settings() or scheduler.slots.has(spec.id):
			scheduler.errors.append(L10n.pair("Проверьте пресет · ","Check preset · ")+spec.id)
			continue
		var targets=[]
		var claims=[]
		if spec.target==Preset.Target.ACTION:
			if definitions.has(spec.target_id):
				claims=action_claims(figure,definitions[spec.target_id])
		else:
			var ids=[spec.target_id,spec.y_id] if spec.target==Preset.Target.XY else [spec.target_id]
			for id in ids:
				var node=sources.get(id)
				if node is Param.Shared and node not in targets:
					targets.append(node)
					claims.append(parameter_key(node))
			if targets.size()!=ids.size():
				claims.clear()
		if claims.is_empty():
			scheduler.errors.append(L10n.pair("Нет цели · ","Missing target · ")+spec.id+" / "+spec.target_id)
			continue
		var blocker=claims.filter(func(key):return reserved.has(key))
		if blocker:
			scheduler.errors.append("%s · %s / %s"%[blocker[0],reserved[blocker[0]],spec.id])
			continue
		for key in claims:
			reserved[key]=spec.id
		for node in targets:
			rest[node]=channel_rest[node][0] if channel_rest.has(node) else node.value
		scheduler.add(spec,targets,claims,seed_offset)
		if spec.trigger==Preset.Trigger.AUTO:
			scheduler.start(spec.id)

func tick(figure, actions, manual: Dictionary, motor_values: Dictionary) -> Dictionary:
	var times={}
	var values=motor_values.duplicate()
	owned.clear()
	for n in motor_values:
		owned[parameter_key(n)]="motor"
	for id in actions.active:
		for key in action_claims(figure,actions.definitions[id]):
			owned[key]="action:"+id
	for n in manual:
		if is_instance_valid(n):
			owned[parameter_key(n)]="manual"
	for item in scheduler.slots.values():
		if item.state not in ["play","hold"]:
			continue
		if item.claims.any(func(key):return str(owned.get(key,"")).begins_with("action:") or owned.get(key)=="manual"):
			continue
		var spec=item.preset
		var u=scheduler.fraction(item)
		if spec.target==Preset.Target.ACTION:
			var port=actions.definitions.get(spec.target_id)
			if port==null:
				continue
			var t=lerpf(port.start,port.end,lerpf(spec.from_value.x,spec.to_value.x,u))
			for key in port.links:
				times[key]=t
			for n in motor_values:
				if parameter_key(n) in item.claims:
					values.erase(n)
		else:
			if item.targets.any(func(node):return not is_instance_valid(node) or not node.is_inside_tree()):
				continue
			var v=spec.from_value.lerp(spec.to_value,u)
			for i in item.targets.size():
				values[item.targets[i]]=v[i]
		for key in item.claims:
			owned[key]="behavior:"+spec.id
	# A direct parameter write must never mask a named manual Action.
	for n in motor_values:
		if str(owned.get(parameter_key(n),"")).begins_with("action:"):
			values.erase(n)
	for n in manual:
		if is_instance_valid(n):
			values[n]=manual[n]
	times.merge(actions.times,true)
	return {"times":times,"parameters":values}

# Interpolate the resolved value before the existing channel or unbound writer.
func begin_return(subject, from, seconds: float, elapsed: float=0.0):
	if seconds>elapsed:
		returns[subject]={"from":from,"length":seconds,"elapsed":elapsed,"owner":null}

func advance_returns(delta: float) -> bool:
	var changed=not returns.is_empty()
	for node in returns.keys():
		var state=returns[node]
		state.elapsed+=delta
		if state.elapsed>=state.length:
			returns.erase(node)
	return changed

func resolve_returns(channels, time: float, times: Dictionary, values: Dictionary) -> Dictionary:
	var channel_returns={}
	for subject in returns.keys():
		var channel=subject is String
		if not channel and not is_instance_valid(subject):
			returns.erase(subject)
			continue
		var state=returns[subject]
		var key=subject if channel else parameter_key(subject)
		var owner=owned.get(key,"")
		if state.owner!=null and state.owner!=owner:
			# A newly selected owner takes over immediately.
			returns.erase(subject)
			continue
		state.owner=owner
		var weight=smoothstep(0.0,state.length,state.elapsed)
		if channel:
			channel_returns[subject]=[state.from,weight]
			continue
		var value=values.get(subject)
		if value==null:
			value=channels.parameter_sample(subject,time,times)
		if value==null:
			value=rest.get(subject,subject.value)
		value=clampf(value,subject.domain[0],subject.domain[2])
		values[subject]=lerpf(state.from,value,weight)
	return channel_returns

func apply_unbound(values, channel_rest):
	for node in written:
		if is_instance_valid(node) and not values.has(node) and not channel_rest.has(node):
			node.value=rest.get(node,node.value)
	written.clear()
	for node in values:
		if not is_instance_valid(node) or channel_rest.has(node):
			continue
		if not rest.has(node):
			rest[node]=node.value
		node.value=values[node]
		written[node]=true

func clear():
	apply_unbound({}, {})
	rest.clear()
	owned.clear()
	returns.clear()
	scheduler=Scheduler.new()
