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
var motion
var last_error=""

func _enter_tree():
	motion=get_node_or_null("Figure/AtelierMotion")
	if motion and not Engine.is_editor_hint():motion.managed=true

func _ready():
	notify_property_list_changed()
	if Engine.is_editor_hint():return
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
		if initial[id].enabled:set_parameter(id,initial[id].value)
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
	if not Engine.is_editor_hint() or not is_inside_tree():return props
	var defs=controls()
	for id in defs:
		var p=defs[id]
		var prefix="game/"+id+"/"
		props.append({"name":prefix+"hold","type":TYPE_BOOL,"usage":PROPERTY_USAGE_EDITOR})
		props.append({"name":prefix+"value","type":TYPE_FLOAT,"hint":PROPERTY_HINT_RANGE,
			"hint_string":str(p.lo)+","+str(p.hi)+",0.01","usage":PROPERTY_USAGE_EDITOR})
	return props

func _get(property):
	var key=str(property)
	if not key.begins_with("game/"):return null
	var id=key.get_slice("/",1)
	if key.ends_with("/hold"):return initial.get(id,{}).get("enabled",false)
	return initial.get(id,{}).get("value",controls().get(id,{}).get("lo",0.0))

func _set(property,v):
	var key=str(property)
	if not key.begins_with("game/"):return false
	var id=key.get_slice("/",1)
	var next=initial.duplicate(true)
	var item=next.get(id,{"enabled":false,"value":controls().get(id,{}).get("lo",0.0)})
	if key.ends_with("/hold"):item.enabled=v
	else:item.value=v
	next[id]=item
	initial=next
	return true
