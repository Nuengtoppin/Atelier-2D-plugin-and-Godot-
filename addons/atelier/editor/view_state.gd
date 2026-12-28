@tool
extends RefCounted

# Per-scene view memory only. Godot owns its native 2D editor camera; we only
# read the last visible native view, never write its private zoom/offset state.
const LIMIT=24
var views:Dictionary={}

func entry(scene)->Dictionary:
	if not is_instance_valid(scene):return {}
	var id=scene.get_instance_id()
	var e=views.get(id,{})
	if e.is_empty() or e.owner.get_ref()!=scene:
		if views.size()>=LIMIT:views.erase(views.keys()[0])
		e={"owner":weakref(scene),"edit":{},"native":{},"consumed":{},"native_intent":false}
		views[id]=e
	return e

func valid_frame(z,center)->bool:
	return is_finite(z) and z>=0.001 and z<=8.0 and center.is_finite()

func remember_edit(scene,z:float,center:Vector2):
	if not valid_frame(z,center):return
	var e=entry(scene)
	if not e.is_empty():e.edit={"zoom":z,"center":center}

func remember_native(scene,transform:Transform2D,view_size:Vector2):
	if view_size.x<120.0 or view_size.y<120.0 or not transform.is_finite():return
	var z=transform.x.length()
	if not is_finite(z) or z<0.000001 or absf(transform.determinant())<0.00000001:return
	# The native editor is an axis-aligned 2D camera. Ignore unexpected skew,
	# scale sign or nonuniform transform rather than inventing a view.
	if not transform.x.is_equal_approx(Vector2(z,0)) or not transform.y.is_equal_approx(Vector2(0,z)):return
	var center=transform.affine_inverse()*(view_size*0.5)
	z=clampf(z,0.001,8.0)
	if not valid_frame(z,center):return
	var e=entry(scene)
	if not e.is_empty():
		var state={"zoom":z,"center":center}
		# The first observed native view is a baseline, not a change. This
		# also matters if the project initially opened directly into Edit.
		if e.native.is_empty() and e.consumed.is_empty() and not e.native_intent:e.consumed=state.duplicate()
		e.native=state

# Native startup may centre or resize its own viewport without any user
# navigation. On the first Edit entry retain the deliberate default fit unless
# a native navigation gesture was actually observed. Later entries compare the
# real native camera against the last consumed snapshot.
func note_navigation(scene):
	var e=entry(scene)
	if not e.is_empty():e.native_intent=true

func changed_native(new:Dictionary,old:Dictionary)->bool:
	if new.is_empty():return false
	if old.is_empty():return true
	return absf(new.zoom-old.zoom)>0.0001 or new.center.distance_to(old.center)*new.zoom>1.0

func resolve(scene)->Dictionary:
	var e=entry(scene)
	if e.is_empty():return {}
	# An actual native camera move wins on the next entry to Edit, otherwise
	# restore the artist's previous Edit viewport instead of fitting all art.
	var result=e.edit
	if not e.native.is_empty() and (e.native_intent or (not e.edit.is_empty() and changed_native(e.native,e.consumed))):result=e.native
	e.consumed=e.native.duplicate()
	e.native_intent=false
	return result.duplicate()
