@tool
extends Node2D
const L10n = preload("localization.gd")
## Public interface for a linked Atelier Figure. One Actor drives one clip bank.
signal action_finished(id)
signal marker_reached(label)
@export var clip_name:String="":
	set(value):
		clip_name=value
		if is_inside_tree():notify_property_list_changed()
@export var play_base:bool=false
@export var repeat_base:bool=true
@export_storage var initial:Dictionary={}
const Param=preload("parameter.gd")
@export_storage var native_parameters=false
var motion
var last_error=""

func _enter_tree():
	motion=get_node_or_null("Figure/AtelierMotion")
	if motion and not Engine.is_editor_hint():motion.managed=true

func _ready():
	notify_property_list_changed()
	if Engine.is_editor_hint() or native_parameters:return
	if not motion or not motion.clips.has(clip_name):
		last_error=L10n.t("Проверьте Figure/AtelierMotion и имя клипа")
		push_warning(last_error)
		return
	motion.action_finished.connect(func(id):action_finished.emit(id))
	motion.marker_reached.connect(func(label):marker_reached.emit(label))
	if not motion.open(clip_name):
		last_error=motion.message
		push_warning(last_error)
		return
	last_error=motion.message
	if last_error!="":push_warning(last_error)
	for id in initial:
		if initial[id].get("play_on_start",false):play_action(id)
		elif initial[id].enabled:set_parameter(id,initial[id].value)
	if play_base:motion.play_clip(clip_name,1.0,repeat_base)

func controls():
	var source=get_node_or_null("Figure/AtelierMotion")
	if not source or not source.clips.has(clip_name):return {}
	return source.clips[clip_name].get("actions",{}).duplicate(true)

func set_parameter(id:String,value:float)->bool:
	return is_instance_valid(motion) and motion.set_parameter(id,value)

func get_parameter(id:String):
	return motion.actions.value(id) if is_instance_valid(motion) else null

func release_parameter(id:String)->bool:
	return is_instance_valid(motion) and motion.release_parameter(id)

func play_action(id:String,rate:float=1.0,loop:bool=false)->bool:
	return is_instance_valid(motion) and motion.play_action(id,rate,loop)

func _get_property_list() -> Array[Dictionary]:
	var props:Array[Dictionary]=[]
	if not is_inside_tree():return props
	if native_parameters:
		var sources=Param.source_map(get_node_or_null("Figure"))
		for id in sources:
			var node=sources[id]
			if node is Param.Shared:
				props.append({"name":"parameters/"+id,"type":TYPE_FLOAT,"hint":PROPERTY_HINT_RANGE,
					"hint_string":"%s,%s,%s"%[node.domain[0],node.domain[2],node.increment()],"usage":PROPERTY_USAGE_EDITOR})
		return props
	var defs=controls()
	for id in defs:
		var p=defs[id]
		var prefix="game/"+id+"/"
		props.append({"name":prefix+"hold","type":TYPE_BOOL,"usage":PROPERTY_USAGE_EDITOR})
		props.append({"name":prefix+"value","type":TYPE_FLOAT,"hint":PROPERTY_HINT_RANGE,
			"hint_string":str(p.lo)+","+str(p.hi)+",0.01","usage":PROPERTY_USAGE_EDITOR})
		props.append({"name":prefix+"play_on_start","type":TYPE_BOOL,"usage":PROPERTY_USAGE_EDITOR})
	return props

# In the inspector these properties edit serialized defaults. During playback
# value tracks drive the live cursor without changing those defaults.
func _definition(id):
	if not Engine.is_editor_hint() and is_node_ready():
		return motion.actions.definitions.get(id) if is_instance_valid(motion) else null
	return controls().get(id)

func _get(property):
	var key=str(property)
	if native_parameters and key.begins_with("parameters/"):
		var node=Param.find_source(get_node_or_null("Figure"),key.trim_prefix("parameters/"))
		return node.value if node is Param.Shared else null
	if not key.begins_with("game/") or key.get_slice_count("/")!=3:return null
	var id=key.get_slice("/",1)
	var p=_definition(id)
	if p==null:return null
	var item=initial.get(id,{})
	var live=not Engine.is_editor_hint() and is_node_ready()
	match key.get_slice("/",2):
		"hold":return get_parameter(id)!=null if live else item.get("enabled",false)
		"value":
			var current=get_parameter(id) if live else null
			return current if current!=null else item.get("value",p.lo)
		"play_on_start":return item.get("play_on_start",false)
	return null

func _set(property,v):
	var key=str(property)
	if native_parameters and key.begins_with("parameters/"):
		var node=Param.find_source(get_node_or_null("Figure"),key.trim_prefix("parameters/"))
		if not node is Param.Shared or not (v is float or v is int) or not is_finite(v):return false
		node.value=v
		return true
	if not key.begins_with("game/") or key.get_slice_count("/")!=3:return false
	var id=key.get_slice("/",1)
	var p=_definition(id)
	if p==null:return false
	var field=key.get_slice("/",2)
	if not Engine.is_editor_hint() and is_node_ready():
		match field:
			"value":return set_parameter(id,v)
			"hold":
				if v==(get_parameter(id)!=null):return true
				return set_parameter(id,initial.get(id,{}).get("value",p.lo)) if v else release_parameter(id)
			_:return false
	var item=initial.get(id,{"enabled":false,"value":p.lo}).duplicate()
	match field:
		"hold":item.enabled=v
		"value":
			if not is_finite(v):return false
			item.value=clampf(v,p.lo,p.hi)
		"play_on_start":item.play_on_start=v
		_:return false
	var next=initial.duplicate()
	next[id]=item
	initial=next
	return true
