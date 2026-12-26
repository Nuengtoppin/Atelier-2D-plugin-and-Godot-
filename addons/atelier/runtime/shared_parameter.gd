@tool
extends Node
# Values are in the artist's units in the Inspector, script API, motors and clips.
# Only the shape solver uses integer key positions relative to the rest pose.
const DEFAULT = [-100.0, 0.0, 100.0]
@export var parameter_title: String = "Параметр"
@export_storage var domain: Array = DEFAULT.duplicate():
	set(bounds):
		if not valid_domain(bounds):return
		domain=bounds.duplicate()
		value=clampf(value,domain[0],domain[2])
		notify_property_list_changed()
@export var value:float=0.0:
	set(next):
		if is_finite(next):value=clampf(next,domain[0],domain[2])

static func valid_domain(d:Array)->bool:
	if d.size()!=3:return false
	for x in d:
		if not (x is int or x is float) or not is_finite(x):return false
	return d[0]<d[2] and d[0]<=d[1] and d[1]<=d[2]

func _validate_property(property:Dictionary):
	if property.name=="value":
		property.hint=PROPERTY_HINT_RANGE
		property.hint_string="%s,%s,%s"%[domain[0],domain[2],increment()]

func increment():
	return 1.0 if domain==DEFAULT else 0.001

func unit():
	return "%" if domain==DEFAULT else ""

func key_position():
	var key=(value-domain[1])/increment()
	return roundf(key) if absf(key-roundf(key))<0.000001 else key

func display_value(key):
	return snappedf(domain[1]+key*increment(),0.001)

func caption():
	return String.num(value,3).trim_suffix(".0")+unit()
