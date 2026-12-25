@tool
extends RefCounted
var host
func bootstrap(plugin):
	host=plugin
func ready():
	if "--portable-check" in OS.get_cmdline_user_args():load("res://editor_check.gd").check(host)
func late():pass
func input_before(_e):return false
func has_after_input():return false
func input_after(_e):return false
