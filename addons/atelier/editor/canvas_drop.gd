@tool
extends Control

var library
var release=null

func _input(event):
	if visible and event is InputEventMouseButton and event.button_index==1 and not event.pressed:
		release=get_global_transform_with_canvas().affine_inverse()*event.position

func _notification(what):
	if what==NOTIFICATION_DRAG_BEGIN:
		release=null
		visible=accepts(get_viewport().gui_get_drag_data())
	elif what==NOTIFICATION_DRAG_END:hide()

func accepts(data):
	return is_instance_valid(library) and not library.host.edit_screen.active and library.host.legacy_canvas_enabled() and library.accepts_drag(data)

func _can_drop_data(_pos,data):
	return accepts(data)

func _drop_data(pos,data):
	if not accepts(data):return
	if release!=null:pos=release
	if not Rect2(Vector2.ZERO,size).has_point(pos):return
	var viewport=EditorInterface.get_editor_viewport_2d()
	var local=viewport.get_parent().get_global_transform_with_canvas().affine_inverse()*get_global_transform_with_canvas()*pos
	var world=data.scene.get_viewport_transform().affine_inverse()*local
	library.drop_at(data,world)

