@tool
extends Node
# A scene-local, animatable, single scalar source. Art never duplicates its value.
@export var parameter_title: String = "Параметр"
@export_range(-100,100,1) var value:float=0.0:
	set(next):
		value=clampf(next,-100.0,100.0)
