@tool
extends "layer.gd"
const L10n = preload("localization.gd")

const ScreenRenderer=preload("screen_renderer.gd")
const RenderCurve=preload("render_curve.gd")
const Shape = preload("shape.gd")
## Off retains the original affine stroke of existing artwork.
@export var preserve_stroke_width:=false:
	set(value):
		preserve_stroke_width=value
		motion_version+=1
		queue_redraw()
@export_enum("Auto","Off") var edge_smoothing:int=0:
	set(value):
		edge_smoothing=value
		motion_version+=1
		queue_redraw()
func smoothing_enabled()->bool:
	return edge_smoothing==0 and bool(ProjectSettings.get_setting(ScreenRenderer.QUALITY_SETTING,true))
var render_metric:=Vector3(-1,-1,-1)
var render_aa:=false
const Param=preload("parameter.gd")
const FX=preload("effects.gd")
const SoftBodySolver=preload("soft_body.gd")
const Warp=preload("warp.gd")
var warp_relative=Transform2D.IDENTITY
@export var warp_space:Node2D:
	set(value):
		warp_space=value
		warp_changed()
@export_storage var warp:Warp:
	set(value):
		if warp and warp.changed.is_connected(warp_changed):warp.changed.disconnect(warp_changed)
		warp=value
		if warp:warp.changed.connect(warp_changed)
		if is_inside_tree():rebase()
		warp_changed()

func warp_changed():
	motion_version+=1
	queue_redraw()

func has_warp():
	return warp and warp.active and is_instance_valid(warp_space) and warp_space.is_inside_tree() and warp.basis.is_finite() and absf((warp_space.global_transform*warp.basis).determinant())>0.000001
var bodies={}
var motion_version=0
@export_storage var soft_settings:Dictionary={}:
	set(value):
		soft_settings=value
		bodies.clear()
		motion_version+=1
		if is_inside_tree():rebase()
		queue_redraw()

func dynamic(s):
	return soft_settings.get(s.svg_id,{}).get("enabled",false) and s.curve and s.curve.point_count>=2 and not (effects.get("slide",{}).get("source")==s.svg_id and effects.slide.enabled and effects.slide.mode==2)

func body_for(s):
	if not dynamic(s):return null
	contour(s)
	return bodies.get(s.svg_id)

func pull(s,e,canvas=null):
	if not dynamic(s) or not is_visible_in_tree():return false
	var body=bodies.get(s.svg_id)
	if body==null or (e is InputEventMouseButton and e.pressed and e.button_index==1):body=body_for(s)
	if body==null:return false
	# Runtime events are already in viewport coordinates, with window stretch removed.
	var screen=canvas if canvas!=null else get_global_transform_with_canvas()
	if not body.pointer(e,screen*s.matrix):return false
	motion_version+=1
	queue_redraw()
	return true

func _unhandled_input(event):
	if Engine.is_editor_hint():return
	for s in document.get("shapes",[]):
		if pull(s,event):
			get_viewport().set_input_as_handled()
			return

func _notification(what):
	if what==NOTIFICATION_EXIT_TREE:FX.contact_unregister(self)
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT or what==NOTIFICATION_EXIT_TREE:
		for body in bodies.values():body.release()
@export var slide_guide:Node2D:
	set(value):
		slide_guide=value
		if is_inside_tree():FX.contact_sync(self)
		queue_redraw()
@export_range(0,100,0.1) var slide_position:=50.0:
	set(value):
		if slide_position==clampf(value,0,100):return
		slide_position=clampf(value,0,100)
		motion_version+=1
		queue_redraw()
@export_storage var effects:Dictionary={}:
	set(value):
		effects=value
		if is_inside_tree():rebase()
		queue_redraw()
var guide_warp_stamp=[]
var guide_cache=PackedVector2Array()
@export_storage var parameters:Dictionary={}:
	set(value):
		parameters=value
		sources.clear()
		values.clear()
		if is_inside_tree():
			rebase()
			refresh_values()
		queue_redraw()
@export_range(-100,100,0.1) var manual_value:=0.0:
	set(value):
		manual_value=value
		if is_inside_tree():refresh_values()
var sources={}
var values={}
var preview_key={}
const PoseTangents=preload("pose_tangents.gd")
const Corrections=preload("pose_corrections.gd")
@export_storage var pose_corrections:Dictionary={}:
	set(next):
		pose_corrections=next
		motion_version+=1
		queue_redraw()

# Not exported. Neither a drag nor saving mid-drag changes the resource.
var pose_draft={}

func pose_curve(s):
	if pose_draft.get("shape")==s:return pose_draft.curve
	var curve=PoseTangents.effective(self,s)
	return Corrections.handles(self,s,curve) if pose_corrections.has(s.svg_id) else curve
# Transactional preview of effect-property keys; never serialized.
var preview_channels={}
var parameter_outputs={}
var line_preview={}
var textures := {}
const Patch=preload("autopatch.gd")
var _mask_pending := false

func _patch_changed():
	_mask_pending = true
	mask_stamp = null
	queue_redraw()

@export var patch_mask:Node2D:
	set(value):
		patch_mask = value
		_patch_changed()
@export var patch_masks:Array[Node2D]=[]:
	set(value):
		patch_masks = value
		_patch_changed()

# Active brush gestures never update serialized properties.
var patch_preview:Dictionary={}:
	set(value):
		patch_preview=value
		queue_redraw()

func patch_entries(shape=null)->Array:
	return Patch.entries(patch_rule,patch_mask,patch_masks,shape)

@export_storage var patch_rule:Dictionary={}:
	set(value):
		patch_rule = value
		_patch_changed()
# Retain the single-mask inspection API. Drawing already samples every
# enabled mask in Patch.prepare, including drafts and additional masks.
# Do not evaluate a second posed contour unless a diagnostic asks for it.
var mask_cache: PackedVector2Array:
	get:
		if _mask_pending:
			_mask_pending = false
			mask_cache = _inspection_mask()
		return mask_cache
	set(value):
		_mask_pending = false
		mask_cache = value
var mask_stamp = null

func _inspection_mask() -> PackedVector2Array:
	if not patch_rule.is_empty() and not patch_rule.get("fixed", false):
		for shape in document.get("shapes", []):
			if Patch.applies(patch_rule, shape):
				return mask_for(shape)
	return PackedVector2Array()

func active_patches(s)->Array:
	var entries=patch_entries(s) if patch_preview.is_empty() else Patch.entries(patch_preview.patch_rule,patch_preview.patch_mask,patch_preview.patch_masks,s)
	entries=entries.filter(func(entry):return Patch.applies(entry.rule,s))
	entries.sort_custom(func(a,b):return a.rule.get("order",0)<b.rule.get("order",0))
	return entries

func masked(s):
	return not active_patches(s).is_empty()

func mask_for(s):
	# Legacy inspection API follows the most recently edited pair.
	for e in patch_entries(s):
		if not e.rule.get("fixed",false):return Patch.mask_path(self,s,e.mask,e.rule.mask)
	return PackedVector2Array()

# A bad mask (e.g. unsupported hole) cannot restore a previous valid cut.
func clip_patches(polygon,plan):
	var result={"pieces":[polygon],"error":"","clipped":false}
	for entry in plan:
		if not entry.rule.get("band",false) or entry.poly.size()<3:continue
		var next=[]
		var failed=false
		for p in result.pieces:
			var cut=Seams.clip_band(p,entry.poly)
			if not cut.error.is_empty():
				result.error=cut.error
				failed=true
				break
			next.append_array(cut.pieces)
		if not failed:
			result.pieces=next
			result.clipped=true
	return result

func cut_patches(shape,points,widths,plan):
	var metric=global_transform*shape.matrix if preserve_stroke_width else Transform2D.IDENTITY
	return Patch.cut_many(points,widths,plan,metric)

func mask_state():
	var state=[global_transform]
	for entry in patch_entries():
		var other=entry.mask
		if not entry.rule.get("enabled",false) or entry.rule.get("fixed",false):continue
		if not is_instance_valid(other) or not other.is_inside_tree() or not other.has_method("contour"):
			state.append(null)
			continue
		other.refresh_values()
		var skin=other.skin_owner()
		state.append([other.get_instance_id(),other.global_transform,other.is_visible_in_tree(),other.preview_layer,
			other.document,other.motion_version,other.values,other.preview_key,other.line_preview,other.effects,other.slide_position,other.guide_cache,skin.field.posed if skin else null,
			skin.global_transform if skin else null])
	return hash(state)

const Relief=preload("relief.gd")
var relief_field
var relief_preview:Dictionary={}:
	set(v):
		relief_preview=v
		motion_version+=1
		queue_redraw()
@export_storage var relief:Dictionary={}:
	set(v):
		relief=v
		relief_preview={}
		relief_field=null
		if is_inside_tree():rebase()
@export var surface_target:Node2D:
	set(v):
		surface_target=v
		if is_inside_tree():rebase()
		queue_redraw()
@export_range(-100,100,0.1) var surface_x=0.0:
	set(v):
		surface_x=v
		queue_redraw()
@export_range(-100,100,0.1) var surface_y=0.0:
	set(v):
		surface_y=v
		queue_redraw()
var surface_stamp=null

func has_surface():
	return is_instance_valid(surface_target) and surface_target!=self and surface_target.is_inside_tree() and surface_target.has_method("surface_field") and not surface_target.relief.is_empty() and not is_instance_valid(surface_target.surface_target) and surface_target.figure==figure

func surface_field():
	if not relief_field:relief_field=Relief.new()
	return relief_field

const Seams=preload("seams.gd")
const JOIN_ID=&"atelier_guide_id"
var seam_guides:Array[Node2D]:
	get:
		var result:Array[Node2D]=[]
		if seam_rules.is_empty() or not is_instance_valid(figure):return result
		var ids={}
		for child in figure.find_children("*","Node2D",true,false):
			if child.has_meta(JOIN_ID) and child.has_method("seam_signature") and child.figure==figure:
				var token=child.get_meta(JOIN_ID)
				ids[token]=null if ids.has(token) else child
		for r in seam_rules:result.append(ids.get(r.guide_id))
		return result
@export_storage var seam_rules:Array=[]:
	set(v):
		seam_rules=v
		seam_stamp=null
		if is_inside_tree():rebase()
		queue_redraw()
var seam_preview={} # Only set for the duration of an Edit canvas draw.
var seam_stamp=null
var seam_warning=""
var clip_warning=""

func seam_signature():
	var states=[global_transform]
	for g in seam_guides:
		if not is_instance_valid(g) or not g.is_inside_tree():
			states.append(null)
			continue
		var field_owner=g.skin_owner()
		states.append([g.global_transform,g.motion_version,g.values,g.effects,g.preview_key,g.line_preview,g.slide_position,g.guide_cache,field_owner.field.posed if field_owner else null])
	return hash(states)

func paired_target(s):
	if not is_instance_valid(figure):return false
	var record=FX.contact_record(self)
	if record.is_empty() or record.target.get_ref()!=self:return false
	var source=record.source.get_ref()
	return is_instance_valid(source) and FX.paired_rule(source.effects.get("slide",{})) and source.effects.slide.guide==s.svg_id

func references_anchor(s,id):
	for branch in branch_rules:
		if (branch.stem==s.svg_id and branch.anchor==id) or (branch.limb==s.svg_id and branch.end==id):return true
	if not is_instance_valid(figure):return false
	for node in figure.find_children("*","Node2D",true,false):
		if not node.has_method("seam_signature") or node.figure!=figure:continue
		var point_rule=node.effects.get("slide",{})
		if node.slide_guide==self and point_rule.get("guide")==s.svg_id:
			if point_rule.get("mode")==FX.POINT and point_rule.get("target_id")==id:return true
			if FX.paired_rule(point_rule) and point_rule.get("target_points",PackedStringArray()).has(id):return true
		for i in node.seam_rules.size():
			var r=node.seam_rules[i]
			if node==self and r.source==s.svg_id and id in [r.a,r.b]:return true
			if i<node.seam_guides.size() and node.seam_guides[i]==self and r.shape==s.svg_id and id in [r.c,r.d]:return true
	return false

func rebase():
	super.rebase()
	FX.contact_sync(self)
	set_process_unhandled_input(not Engine.is_editor_hint() and not soft_settings.is_empty())
	set_process(true) # Also track camera scale and the shared render quality setting.

func _process(delta):
	super._process(delta)
	var metric:=RenderCurve.metric(get_global_transform_with_canvas())
	var smoothing:=smoothing_enabled()
	if not metric.is_equal_approx(render_metric) or smoothing!=render_aa:
		render_metric=metric
		render_aa=smoothing
		queue_redraw()
	if has_warp():
		var relative=warp_space.global_transform.affine_inverse()*global_transform
		if not relative.is_equal_approx(warp_relative):
			warp_relative=relative
			warp_changed()
	if not parameters.is_empty():refresh_values()
	if has_surface():
		var surf=surface_target.surface_field()
		var active=surf.prepare(surface_target)
		var check=[active,surf.stamp,surface_target.motion_version,surface_target.global_transform,global_transform]
		if check!=surface_stamp:
			surface_stamp=check
			motion_version+=1
			queue_redraw()
	elif surface_stamp!=null:
		surface_stamp=null
		queue_redraw()
	if seam_rules:
		var sig=seam_signature()
		if sig!=seam_stamp:
			seam_stamp=sig
			motion_version+=1
			queue_redraw()
	if FX.paired_rule(effects.get("slide",{})):FX.contact_plan(self)
	if effects.has("slide"):
		var path=FX.guide_path(self)
		var state=[]
		if not path.is_empty() and is_instance_valid(slide_guide) and slide_guide.has_warp():
			state=[slide_guide.motion_version,slide_guide.warp_space.global_transform,slide_guide.parameter_value("warp",100.0),global_transform]
		if path!=guide_cache or state!=guide_warp_stamp:
			guide_warp_stamp=state
			guide_cache=path
			motion_version+=1
			queue_redraw()
	for body in bodies.values():
		if not body.sleeping:
			body.advance(delta)
			motion_version+=1
			queue_redraw()
	if not patch_rule.is_empty():
		var stamp=mask_state()
		if stamp!=mask_stamp:
			mask_stamp=stamp
			_mask_pending = true
			queue_redraw()

# Transient motion never overwrites the artist's saved rest values.
var driven={}
func drive(state):
	if driven==state:return
	driven=state
	motion_version+=1
	refresh_values()
	queue_redraw()

# Existing clips/motors (explicit transient overrides) win over a named driver.
func parameter_name(id):
	var source=Param.find_source(figure,str(id)) if id!=Param.MANUAL and is_instance_valid(figure) else null
	return source.parameter_title if source is Param.Shared else parameters.get(id,{}).get("title",str(id))

func parameter_value(kind:String,base:float)->float:
	return float(driven.get(kind,preview_channels.get(kind,parameter_outputs.get(kind,base))))

func refresh_values():
	if not is_instance_valid(figure):return
	var changed=false
	var output={}
	var tokens=parameters.keys()
	tokens.sort() # deterministic for externally authored ambiguous channels
	if tokens.any(func(id):return id!=Param.MANUAL):sources=Param.source_map(figure)
	for id in tokens:
		var x=driven.get("manual",manual_value)
		var b=null
		if id!=Param.MANUAL:
			b=sources.get(str(id))
			x=0.0 if not is_instance_valid(b) else (Param.source_value(b) if b is Param.Shared else driven.get("angle/"+str(id),Param.source_value(b)))
		if values.get(id)!=x:
			values[id]=x
			changed=true
		# No source => no property override, and shape keys stay at neutral.
		if id!=Param.MANUAL and not is_instance_valid(b):continue
		for kind in parameters[id].get("channels",{}):
			if output.has(kind):continue
			var channel=parameters[id].channels[kind]
			output[kind]=Param.scalar(channel.get("samples",{}),x,channel.get("base",0.0))
	if output!=parameter_outputs:
		parameter_outputs=output
		changed=true
	if changed:
		motion_version+=1
		queue_redraw()

func offsets(shape):
	if not effects.is_empty() or FX.has_contact(self):return FX.solve(self,shape).delta
	var sum=PackedVector2Array()
	sum.resize(shape.curve.point_count)
	for id in parameters:
		var keys=parameters[id].tracks.get(shape.svg_id,{})
		if keys.is_empty() and not parameters[id].has("xy_corners"):continue
		var delta=Param.shape_sample(self,shape,id)
		for j in sum.size():sum[j]+=delta[j]
	if preview_key.get("shape")==shape.svg_id:
		for j in preview_key.delta:sum[j]+=preview_key.delta[j]
	if pose_corrections.has(shape.svg_id):Corrections.displace(self,shape,sum)
	return sum

func project_path(shape,path,indices=null):
	var skin=skin_owner()
	if skin and skin.field:
		var xf:Transform2D=skin.global_transform.affine_inverse()*global_transform*shape.matrix
		if absf(xf.determinant())>0.000001:return xf.affine_inverse()*skin.field.deform(xf*path,indices)
	return path

func anchors(shape):
	var result=base_anchors(shape)
	var delta=offsets(shape)
	var body=body_for(shape)
	for i in result.size():
		result[i]+=delta[i]
		if body:result[i]+=body.offset(float(i))
	return result

const LineSkin=preload("line_skin.gd")

# Drawing channels use the same signed scalar sampling as Warp and relief.
# The bind frame maps shape coordinates to axes centered on the shared pivot.
# Never write the Node2D transform (owned by the rig) or source Curve2D.
const DRAWING = {"drawing_x":0.0,"drawing_y":0.0,"drawing_rotation":0.0,"drawing_scale_x":1.0,"drawing_scale_y":1.0}

func drawing_frame():
	if preview_channels.has("drawing_frame"):return preview_channels.drawing_frame
	if not parameter_outputs.has("drawing_x"):return null
	for entry in parameters.values():
		var channel=entry.get("channels",{}).get("drawing_x",{})
		if channel.has("frame"):return channel.frame
	return null

func drawing_transform():
	var frame=drawing_frame()
	if frame==null:return Transform2D.IDENTITY
	var pos=Vector2(parameter_value("drawing_x",0),parameter_value("drawing_y",0))
	var angle=parameter_value("drawing_rotation",0)
	var size=Vector2(parameter_value("drawing_scale_x",1),parameter_value("drawing_scale_y",1))
	if pos==Vector2.ZERO and angle==0 and size==Vector2.ONE:return Transform2D.IDENTITY
	return frame.affine_inverse()*Transform2D(angle,size,0,pos)*frame

func drawing_curve(curve):
	var xf=drawing_transform()
	if xf==Transform2D.IDENTITY:return curve
	var result=curve.duplicate()
	for i in curve.point_count:
		result.set_point_position(i,xf*curve.get_point_position(i))
		result.set_point_in(i,xf.basis_xform(curve.get_point_in(i)))
		result.set_point_out(i,xf.basis_xform(curve.get_point_out(i)))
	return result

func base_anchors(shape):
	var bones=LineSkin.available(self,shape)
	var result=PackedVector2Array()
	result.resize(shape.curve.point_count)
	var skin=skin_owner()
	var xf=Transform2D.IDENTITY
	if skin:xf=skin.global_transform.affine_inverse()*global_transform*shape.matrix
	var drawing=drawing_transform()
	# Cubic keys belong to the drawing. Independent post-pose offsets
	# (e.g. Look's Head and Gaze) stay in the surrounding coordinate frame.
	var cubic=PackedVector2Array()
	if drawing!=Transform2D.IDENTITY and not skin and not effects and not FX.has_contact(self):
		cubic=PoseTangents.cubic_offsets(self,shape)
	var split_offsets=PoseTangents.centers(self,shape)
	for i in result.size():
		var p=drawing*(shape.curve.get_point_position(i)+(split_offsets[i] if split_offsets.size() else Vector2.ZERO))
		if not cubic.is_empty():p+=drawing.basis_xform(cubic[i])-cubic[i]
		if skin and skin.field.valid and absf(xf.determinant())>0.000001:
			var projected=xf.affine_inverse()*skin.field.map(xf*p)
			p=LineSkin.position(bones,skin.field,xf,p,projected,i) if bones else projected
		result[i]+=p
	return result

const Branch=preload("branch_join.gd")
@export_storage var branch_rules:Array=[]:
	set(value):
		branch_rules=value
		motion_version+=1
		queue_redraw()
var branch_preview:Array=[]:
	set(value):
		branch_preview=value
		queue_redraw()
var branch_warning=""

func live_branches():
	return branch_preview if not branch_preview.is_empty() else branch_rules

func contour(shape,marks=null,override_delta=null):
	if live_branches().is_empty() or override_delta!=null:return before_junction(shape,marks,override_delta)
	var rule=Branch.limb_rule(self,shape.svg_id)
	if rule.is_empty():return before_junction(shape,marks)
	var coords=[]
	var path=before_junction(shape,coords)
	if marks!=null:marks.append_array(coords)
	return Branch.attach(self,shape,path,coords,rule)

func before_junction(shape,marks=null,override_delta=null):
	var bindings=seam_preview.get("rules",seam_rules)
	if override_delta!=null or bindings.is_empty():return free_contour(shape,marks,override_delta)
	var material=[]
	var path=free_contour(shape,material)
	var rules=[]
	var guides={}
	seam_warning=""
	var refs=seam_preview.guides if seam_preview else seam_guides
	for i in bindings.size():
		var r=bindings[i]
		if not r.enabled or r.source!=shape.svg_id:continue
		var g=refs[i] if i<refs.size() else null
		var xf=global_transform*shape.matrix
		if not is_instance_valid(g) or not g.is_inside_tree() or g.figure!=figure or absf(xf.determinant())<0.000001:
			seam_warning=L10n.t("Проверьте направляющую стыка.")
			continue
		var s=null
		for item in g.document.get("shapes",[]):
			if item.svg_id==r.shape:s=item
		if not s or not s.curve:
			seam_warning=L10n.t("Контур направляющей отсутствует.")
			continue
		var a=shape.point_ids.find(r.a)
		var b=FX.Heat.count(shape) if r.end_wrap else shape.point_ids.find(r.b)
		var c=s.point_ids.find(r.c)
		var d=FX.Heat.count(s) if r.guide_wrap else s.point_ids.find(r.d)
		if a<0 or b<a or c<0 or d<=c or not shape.closed:
			seam_warning=L10n.t("Нарушена привязка концов стыка.")
			continue
		var coords=[]
		g.refresh_values()
		var curve=xf.affine_inverse()*g.global_transform*s.matrix*g.free_contour(s,coords)
		var segment=PackedVector2Array()
		for j in coords.size():
			if coords[j]>=c-0.00001 and coords[j]<=d+0.00001:segment.append(curve[j])
		guides[i]=segment
		rules.append({"id":i,"guide":i,"start":a,"end":b,"priority":r.priority,"reverse":r.reverse,"travel":r.travel})
	if rules:
		var result=Seams.solve(path,material,rules,guides)
		if result.errors:seam_warning=L10n.t("Проверьте стыки · ")+", ".join(result.errors)
		path=result.path
		material=result.marks
	if marks!=null:marks.append_array(material)
	return path

func free_contour(shape,marks=null,override_delta=null):
	if not has_surface():return planar(shape,marks,override_delta)
	var ids=[] if marks==null else marks
	var path=planar(shape,ids,override_delta)
	return surface_target.surface_field().project(surface_target,self,shape,path,ids)

func planar(shape,marks=null,override_delta=null):
	if shape.curve_smoothing.is_empty() or not has_warp() or linked_slide_shape(shape):
		return raw_planar(shape,marks,override_delta)
	var material=[]
	var path=raw_planar(shape,material,override_delta)
	if marks!=null:marks.append_array(material)
	return CurveCorrection.apply(shape,path,material) if parameter_value("warp",100.0)>0.0 else path

func linked_slide_shape(s):
	var own=effects.get("slide",{})
	if own.get("enabled",false) and own.get("source","")==s.svg_id:return true
	if is_instance_valid(figure):
		for n in figure.find_children("*","Node2D",true,false):
			if n.has_method("contour") and n.slide_guide==self:
				var r=n.effects.get("slide",{})
				if r.get("enabled",false) and r.get("guide","")==s.svg_id:return true
	return false

func raw_planar(shape,marks=null,override_delta=null):
	var mask=FX.Heat.get_map(self,shape,"warp") if has_warp() else {}
	if mask and marks==null:marks=[]
	var path=before_warp(shape,marks,override_delta)
	if not has_warp():return path
	if mask:
		var dense=FX.Heat.expand(path,marks,mask,Vector2.ZERO,-1,[])
		path=dense.path
		marks.assign(dense.marks)
	return warp.deform(path,marks,(warp_space.global_transform*warp.basis).affine_inverse()*global_transform*shape.matrix,mask,parameter_value("warp",100.0)*0.01)

func before_warp(shape,marks=null,override_delta=null):
	if override_delta!=null or not dynamic(shape):return posed_contour(shape,marks,override_delta)
	var material=[]
	var path=posed_contour(shape,material)
	if path.size()<2:
		if marks!=null:marks.append_array(material)
		return path
	if not bodies.has(shape.svg_id):bodies[shape.svg_id]=SoftBodySolver.new()
	var body=bodies[shape.svg_id]
	body.prepare(self,shape,path,material,soft_settings[shape.svg_id])
	var result=body.deform(path,material)
	if marks!=null:marks.append_array(result.marks)
	return result.path

const CurveCorrection=preload("curve_correction.gd")
# Correction is before soft dynamics and warp, so point constraints consume
# the same geometry as the renderer. Neutral pose is kept exactly unchanged.
func posed_contour(shape,marks=null,override_delta=null):
	if shape.curve_smoothing.is_empty():return raw_posed_contour(shape,marks,override_delta)
	var material=[]
	var path=raw_posed_contour(shape,material,override_delta)
	if marks!=null:marks.append_array(material)
	var skin=skin_owner()
	var active=skin and skin.field.valid and skin.field.posed!=skin.field.rest
	var delta=override_delta if override_delta!=null else offsets(shape)
	for v in delta:
		if not v.is_zero_approx():active=true;break
	return CurveCorrection.apply(shape,path,material) if active else path

func keyform_curve(shape,c,delta):
	# Skinning projects the original line first. Preserve that stage and
	# effect priority/mixing whenever the solver owns the displacement.
	if skin_owner() or effects or FX.has_contact(self):return c
	var shift=PoseTangents.cubic_offsets(self,shape)
	if shift.is_empty():return c
	var curve=c.duplicate()
	for i in shift.size():
		curve.set_point_position(i,curve.get_point_position(i)+shift[i])
		delta[i]-=shift[i]
	return curve

func raw_posed_contour(shape, marks = null, override_delta = null):
	var c: Curve2D = pose_curve(shape)
	var heat := {}
	var requested = marks
	var delta = override_delta
	if delta == null:
		if effects.has("slide") and effects.slide.source == shape.svg_id:
			heat = FX.solve(self, shape)
			delta = heat.get("before", heat.delta)
			if heat.has("line"):
				marks = []
		else:
			delta = offsets(shape)
	# Keyform extraction and in-flight node edits modify a local copy.
	delta = delta.duplicate()
	if override_delta == null and pose_draft.get("shape") == shape:
		for i in pose_draft.delta:
			delta[i] += pose_draft.delta[i]
	c = drawing_curve(keyform_curve(shape, c, delta))
	var changed := false
	for v in delta:
		if not v.is_zero_approx():
			changed = true
			break

	var bones: Dictionary = LineSkin.available(self, shape)
	var layer = skin_owner() if bones else null
	var local := Transform2D.IDENTITY
	if bones:
		local = layer.global_transform.affine_inverse() * global_transform * shape.matrix
		if absf(local.determinant()) < 0.000001:
			bones = {}
		if marks == null:
			marks = []
	var smooth: bool = has_warp() and warp.grid.get("smooth", false)
	if not changed and marks == null:
		var path := c.tessellate(8, 0.65) if smooth else c.tessellate(6, 2.0)
		if path.size() > 1 and shape.closed and path[0] != path[-1]:
			path.append(path[0])
		return project_path(shape, path)
	var out := PackedVector2Array()
	var n := c.point_count
	var close: bool = shape.closed and n > 1 and c.get_point_position(0) != c.get_point_position(n - 1)
	var segment := Curve2D.new()
	for j in range(1, n + int(close)):
		var k := j % n
		segment.clear_points()
		segment.add_point(c.get_point_position(j - 1), Vector2.ZERO, c.get_point_out(j - 1))
		segment.add_point(c.get_point_position(k), c.get_point_in(k))
		var original := segment.tessellate(8, 0.65) if smooth else segment.tessellate(6, 2.0)
		var indices = [] if marks != null else null
		var path: PackedVector2Array = project_path(shape, original, indices)
		if path.size() < 2:
			continue
		if marks != null:
			var arc := _segment_lengths(original)
			var coords := _segment_marks(j - 1, path.size(), indices, arc)
			if bones:
				var dense: Dictionary = LineSkin.segment(bones, layer.field, local, original, path, coords, arc)
				path = dense.path
				coords = dense.marks
			if not out.is_empty():
				coords.pop_front()
			marks.append_array(coords)
		var part: PackedVector2Array = Param.displace(path, delta[j - 1], delta[k]) if changed else path
		if not out.is_empty():
			part.remove_at(0)
		out.append_array(part)
	if heat.has("line"):
		var expanded: Dictionary = FX.Heat.expand(out, marks, heat.line, heat.shift, heat.anchor, heat.gates)
		out = expanded.path
		if requested != null:
			requested.append_array(expanded.marks)
	if shape.closed and out.size() > 1:
		out[-1] = out[0]
	return out

static func _segment_lengths(points: PackedVector2Array) -> PackedFloat64Array:
	var arc := PackedFloat64Array()
	arc.resize(points.size())
	for i in range(1, points.size()):
		arc[i] = arc[i - 1] + points[i - 1].distance_to(points[i])
	return arc

# Map any cuts introduced by skinning back to the original segment.
static func _segment_marks(start: int, count: int, indices: Array, arc: PackedFloat64Array) -> Array:
	var coords := []
	coords.resize(count)
	var total := maxf(arc[-1], 0.000001)
	var projected := not indices.is_empty()
	for i in count:
		var t := float(indices[i]) if projected else float(i)
		var a := mini(floori(t), arc.size() - 2)
		coords[i] = start + lerpf(arc[a], arc[a + 1], t - a) / total
	return coords

var preview_layer := "":
	set(value):
		preview_layer = value
		queue_redraw()

# Shared identity within a scene. Pose and binding properties stay on each node.
@export_storage var symbol:Resource
@export_storage var symbol_master:=false

func symbol_members():
	var members=[]
	if symbol and is_inside_tree():
		var scene=get_tree().edited_scene_root
		if scene:
			for n in scene.find_children("*","Node2D",true,false):
				if n.get_script()==get_script() and n.symbol==symbol:members.append(n)
	return members

func original():
	for n in symbol_members():
		if n.symbol_master:return n
	return null

const SvgPaint=preload("svg_paint.gd")
const SvgFill=preload("svg_fill.gd")

# Inspector aliases expose the active SVG resources without serializing an
# extra copy. They remain attached when a contour editor replaces a Shape.
@export var fill_gradient:SvgPaint:
	get:return _first_paint("fill_gradient")
	set(value):_replace_paint("fill_gradient",value)
@export var stroke_gradient:SvgPaint:
	get:return _first_paint("stroke_gradient")
	set(value):_replace_paint("stroke_gradient",value)

func _first_paint(key:String):
	var shapes=document.get("shapes",[])
	if shapes.is_empty() or not shapes[0] is Shape:return null
	return shapes[0].get(key)

func _replace_paint(key:String,value:SvgPaint):
	var shapes=document.get("shapes",[])
	if shapes.is_empty() or not shapes[0] is Shape or shapes[0].get(key)==value:return
	var next=document.duplicate()
	next.shapes=shapes.duplicate()
	next.shapes[0]=shapes[0].duplicate()
	next.shapes[0].set(key,value)
	document=next

func _validate_property(property:Dictionary):
	if property.name in ["fill_gradient","stroke_gradient"]:
		property.usage=PROPERTY_USAGE_EDITOR if _first_paint(property.name) else PROPERTY_USAGE_NONE

func _watch_paint(doc:Dictionary,connect_signals:bool):
	for s in doc.get("shapes",[]):
		if not s is Shape:continue
		for paint in [s.fill_gradient,s.stroke_gradient]:
			if not paint:continue
			if connect_signals and not paint.changed.is_connected(_paint_changed):paint.changed.connect(_paint_changed)
			elif not connect_signals and paint.changed.is_connected(_paint_changed):paint.changed.disconnect(_paint_changed)

func _paint_changed():
	motion_version+=1
	queue_redraw()

# A held node gesture is painted by the caller's own canvas. Keep one
# document for pose, masks, hit tests and serialization. Only defer the
# invisible native redraw until the ordinary commit or cancel assignment.
var _document: Dictionary = {}
@export_storage var document: Dictionary:
	get:
		return _document
	set(value):
		_replace_document(value, true)

func preview_geometry(value: Dictionary):
	_replace_document(value, not Engine.is_editor_hint())

func _replace_document(value: Dictionary, redraw_native: bool):
	var had_paint := fill_gradient != null or stroke_gradient != null
	_watch_paint(_document, false)
	for shape in value.get("shapes", []):
		if shape is Shape:
			shape.ensure_ids()
	_document = value
	_watch_paint(_document, true)
	if had_paint or fill_gradient or stroke_gradient:
		notify_property_list_changed()
	bodies.clear()
	motion_version += 1
	textures.clear()
	_profile_cache.clear()
	if redraw_native:
		# A held node can still reuse the other contours of this drawing.
		_edit_fills = null
		queue_redraw()

# The selection overlay consumes the exact fill/stroke geometry emitted by
# the editor render instead of tessellating and cutting it again. The cache
# is local to this CanvasItem and is never serialized or used by the solver.
var overlay_paths=[]
var overlay_failed_fills={}
var overlay_ready=false

func _draw() -> void:
	render_to(ScreenRenderer.new(self,Transform2D.IDENTITY,Color.WHITE,smoothing_enabled()),Engine.is_editor_hint())

func shade_triangles(indices,points,colors):
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),indices,points,colors)

const VariableStroke=preload("variable_stroke.gd")

func paint_bounds(points:PackedVector2Array)->Rect2:
	var bounds=Rect2(points[0],Vector2.ZERO)
	for p in points:bounds=bounds.expand(p)
	return bounds

func emit_fill(sink,shape:Shape,points:PackedVector2Array,bounds:Rect2):
	if shape.fill_gradient and sink.has_method("paint_polygon"):
		sink.paint_polygon(points,shape.fill,shape.fill_gradient,bounds)
	else:sink.draw_colored_polygon(points,shape.fill)

func subpaths(shape:Shape)->Array:
	var paths=[]
	if shape.compound_owner!="":
		for s in document.get("shapes",[]):
			if s.svg_id==shape.svg_id or s.compound_owner!=shape.svg_id:continue
			var inner=styled_shape(s)
			if not inner.ink_visible:continue
			var marks=[]
			var path=contour(s,marks)
			paths.append(VariableStroke.fillet(inner,path,marks))
		return paths
	for i in shape.compound_curves.size():
		var curve=shape.compound_curves[i]
		var sub=curve.tessellate(6,2.0)
		if shape.compound_closed[i] and sub.size()>1 and sub[0]!=sub[-1]:sub.append(sub[0])
		paths.append(project_path(shape,sub))
	return paths

func compound_ink(shape:Shape,points:PackedVector2Array,more:Array,saved:FillCache.Entry=null)->Dictionary:
	# The cache key includes all posed rings. Fill rule can change even
	# when the geometry stays identical. Color and gradients are painted live.
	if saved and saved.mesh and saved.even_odd==shape.even_odd:
		return saved.mesh
	var ink=SvgFill.tessellate([points]+more,shape.even_odd)
	if saved and ink and ink.points.size()<=4096:
		saved.mesh=ink
		saved.even_odd=shape.even_odd
	return ink

func draw_compound(sink,shape:Shape,points:PackedVector2Array,more:Array,shape_index:int,record_overlay:bool,saved:FillCache.Entry=null):
	if shape.fill.a>0:
		if not saved and record_overlay and Engine.is_editor_hint() and sink is ScreenRenderer:
			saved=fill_entry(shape_index,points,more)
		var ink=compound_ink(shape,points,more,saved)
		if not ink.is_empty():
			if sink.has_method("paint_mesh"):sink.paint_mesh(ink,shape.fill,shape.fill_gradient,paint_bounds(ink.points))
			elif sink.has_method("shade_triangles"):
				var colors=PackedColorArray()
				colors.resize(ink.points.size())
				colors.fill(shape.fill)
				sink.shade_triangles(ink.indices,ink.points,colors)
			if record_overlay:overlay_paths.append([shape.matrix,points,true,0.0,shape_index,ink])
		elif record_overlay:overlay_failed_fills[shape_index]=points
	if shape.stroke.a>0 and shape.width>0:
		for path in more:
			if path.size()>1:emit_stroke(sink,shape,path,null,shape_index,record_overlay)

func stroke_representation(shape,path,marks,run_style:Dictionary={}):
	if preserve_stroke_width:
		return VariableStroke.scene_width(shape,path,marks,global_transform*shape.matrix,run_style)
	return VariableStroke.representation(shape,path,marks,run_style)

const ProfileCache = preload("profile_cache.gd")
var _profile_cache := ProfileCache.new()
var animated_strokes: Dictionary:
	get: return _profile_cache.slots

func animated_profile(s, path, marks, slot):
	return _profile_cache.evaluate(s, path, marks, slot, Engine.is_editor_hint())

func emit_stroke(sink,shape,path,marks,shape_index,record_overlay,run_style:Dictionary={}):
	# The Edit canvas redraws every visible layer during a held gesture. The
	# existing exact profile cache is equally valid for an unchanged editor
	# path: keep the complete outline for picking, and still apply live seam
	# trimming and paint only after the cached strip has been evaluated.
	var retained=sink is ScreenRenderer and (record_overlay or (not Engine.is_editor_hint() and not parameters.is_empty())) \
		and pen_preview==null and not preserve_stroke_width and run_style.is_empty() and marks!=null and not shape.line_style.is_empty() \
		and not shape.line_style.has("preset") and shape.curve and shape.curve.point_count>=2
	var r=animated_profile(shape,path,marks,shape_index) if retained else stroke_representation(shape,path,marks,run_style)
	var bounds=run_style.bounds if run_style.has("bounds") else paint_bounds(path) if shape.stroke_gradient else Rect2()
	if r.kind=="none":return
	if r.kind=="mesh":
		var rule=Branch.limb_rule(self,shape.svg_id)
		if rule.get("clean_contact",false) and not rule.get("merge",false):
			var trimmed=Branch.trim(self,shape,r.ink)
			r=r.duplicate()
			r.ink=trimmed
			r.erase("sides")
			if trimmed.indices.is_empty():return
		var strip=r.has("sides") and sink.has_method("paint_strip")
		var ink_outline=VariableStroke.editor_ink(r.ink) if record_overlay or not strip else {}
		if strip:sink.paint_strip(r.ink,r.sides,shape.stroke,shape.stroke_gradient,bounds,r.orientation)
		elif shape.stroke_gradient and sink.has_method("paint_gradient_ink"):sink.paint_gradient_ink(r.ink,ink_outline.outlines,shape.stroke,shape.stroke_gradient,bounds)
		elif shape.stroke_gradient and sink.has_method("paint_mesh"):sink.paint_mesh(r.ink,shape.stroke,shape.stroke_gradient,bounds)
		elif sink.has_method("shade_ink"):sink.shade_ink(r.ink,ink_outline.outlines)
		else:sink.shade_triangles(r.ink.indices,r.ink.points,r.ink.colors)
		if record_overlay:overlay_paths.append([shape.matrix,path,false,0.0,shape_index,ink_outline])
		return
	if shape.stroke_gradient and sink.has_method("paint_line"):
		sink.paint_line(path,shape.stroke,shape.width,shape.stroke_gradient,bounds)
	else:sink.draw_polyline(path,shape.stroke,shape.width,true)
	if record_overlay and path.size()>1:overlay_paths.append([shape.matrix,path,false,shape.width,shape_index])

# Rendering tolerance is separate from the solver's material topology. Plain
# rigid or point-keyed curves can be resampled safely. Constraints/skin/warp
# continue to use their existing material path and anchor IDs.
func can_refine(shape) -> bool:
	return _can_refine_shape(shape) and _can_refine_layer()

func _can_refine_shape(shape: Shape) -> bool:
	if not shape.curve or shape.curve.point_count < 2:
		return false
	if not shape.curve_smoothing.is_empty() or dynamic(shape):
		return false
	for branch in live_branches():
		if branch.stem == shape.svg_id or branch.limb == shape.svg_id:
			return false
	return (patch_rule.is_empty() and patch_preview.is_empty()) or not masked(shape)

# These constraints apply to every path in the drawing. Recheck on each
# render, including after Undo or after another layer changes its guides.
func _can_refine_layer() -> bool:
	if patch_mask == self or self in patch_masks:
		return false
	if skin_owner() != null or has_surface() or has_warp() or not relief.is_empty():
		return false
	if not seam_preview.is_empty() or not seam_rules.is_empty():
		return false
	if not effects.is_empty() or FX.has_contact(self):
		return false
	if is_instance_valid(figure):
		for node in figure.find_children("*", "Node2D", true, false):
			if node == self or not node.has_method("contour"):
				continue
			if node.slide_guide == self or node.patch_mask == self or self in node.patch_masks:
				return false
			if node.surface_target == self or self in node.seam_guides:
				return false
	return true

func rendered_contour(shape, marks, screen_xf: Transform2D) -> PackedVector2Array:
	return _rendered_contour(shape, marks, screen_xf, _can_refine_layer())

func _rendered_contour(shape, marks, screen_xf: Transform2D, allow_refine: bool) -> PackedVector2Array:
	if not allow_refine or not _can_refine_shape(shape):
		return contour(shape, marks)
	var c=pose_curve(shape)
	var delta=offsets(shape)
	if pose_draft.get("shape")==shape and not pose_draft.delta.is_empty():
		delta=delta.duplicate()
		for i in pose_draft.delta:delta[i]+=pose_draft.delta[i]
	c=drawing_curve(keyform_curve(shape,c,delta))
	var out:=PackedVector2Array()
	var n:int=c.point_count
	if n<2 or delta.size()!=n:return contour(shape,marks)
	var close:bool=shape.closed and c.get_point_position(0)!=c.get_point_position(n-1)
	for j in range(1,n+int(close)):
		var k:=j%n
		var a:Vector2=c.get_point_position(j-1)
		var d:Vector2=c.get_point_position(k)
		var b:Vector2=a+c.get_point_out(j-1)
		var control_c:Vector2=d+c.get_point_in(k)
		var part:PackedVector2Array
		# A zero-handle segment already takes the cheap original path; don't
		# allocate cache entry/result dictionaries for a two-point stroke.
		if a==b and control_c==d:
			# Both controls are endpoints of the chord, so no adaptive
			# split is possible. Preserve normalization of very short spans.
			part = PackedVector2Array([a, d])
			if marks != null:
				if out.is_empty():
					marks.append(float(j - 1))
				var length := a.distance_to(d)
				marks.append(j - 1 + length / maxf(length, 0.000001))
		else:
			var segment:Dictionary=shape.render_segment(j-1,n-1+int(close),a,b,control_c,d,screen_xf,marks!=null)
			part=segment.points
			if marks!=null:
				for i in range(0 if out.is_empty() else 1,part.size()):marks.append(j-1+float(segment.marks[i]))
		if not delta[j-1].is_zero_approx() or not delta[k].is_zero_approx():part=Param.displace(part,delta[j-1],delta[k])
		if not out.is_empty():part.remove_at(0)
		out.append_array(part)
	if shape.closed and out.size()>1:out[-1]=out[0]
	return out

# Transient Pen geometry uses the same renderer without replacing the document.
var pen_preview:Shape

const LineMotion=preload("line_motion.gd")

func styled_shape(s):
	var value=line_material(s)
	return value if live_branches().is_empty() else Branch.style(self,value)

func line_material(s):
	return LineMotion.effective(self,s) if parameters else s

func render_to(sink, record_overlay = false):
	clip_warning = ""
	branch_warning = ""
	if record_overlay:
		overlay_paths = []
		overlay_failed_fills = {}
		overlay_ready = false
	refresh_values()
	var shapes := _visible_shapes()
	var merged = Branch.plan(self, shapes) if not live_branches().is_empty() else {}
	var allow_refine: bool = sink.has_method("screen_transform") and _can_refine_layer()
	for index in shapes.size():
		if merged.has(index):
			Branch.emit(self, merged[index], sink, record_overlay)
		else:
			_render_shape(sink, shapes[index], index, record_overlay, allow_refine)
	sink.draw_set_transform_matrix(Transform2D.IDENTITY)
	if record_overlay:
		overlay_ready = true

func _visible_shapes() -> Array:
	var shapes: Array = document.get("shapes", [])
	if not pen_preview or not Engine.is_editor_hint():
		return shapes
	shapes = shapes.duplicate()
	var index := shapes.find_custom(func(s): return s.svg_id == pen_preview.svg_id)
	if index < 0:
		shapes.append(pen_preview)
	else:
		shapes[index] = pen_preview
	return shapes

func _render_shape(sink, material: Shape, index: int, record_overlay: bool, allow_refine: bool):
	# A transient width draft is already styled. Deform the source curve and
	# use the same material marks for the visible stroke and the hit overlay.
	var draft := material == pen_preview and bool(material.get_meta(&"_line_width_draft", false))
	var shape: Shape = material if draft else styled_shape(material)
	if not shape.ink_visible or (shape.compound_owner != "" and shape.compound_owner != shape.svg_id):
		return
	if preview_layer != "" and (shape.layers.is_empty() or shape.layers[0] != preview_layer):
		return
	if not shape.png.is_empty():
		_draw_image(sink, shape)
		return

	var varied := not shape.line_style.is_empty() or (not shape.closed and not shape.width_profile.is_empty())
	var plan: Array = Patch.prepare(self, shape) if not patch_rule.is_empty() or not patch_preview.is_empty() else []
	var marks = [] if varied or plan else null
	var points: PackedVector2Array
	if sink.has_method("screen_transform"):
		points = _rendered_contour(material, marks, sink.screen_transform(shape.matrix), allow_refine)
	else:
		points = contour(material, marks)
	if points.size() < 2:
		return
	if not shape.line_style.get("corners", {}).is_empty():
		points = VariableStroke.fillet(shape, points, marks)
	sink.draw_set_transform_matrix(shape.matrix)
	if shape.compound_owner != "" or not shape.compound_curves.is_empty():
		draw_compound(sink, shape, points, subpaths(shape), index, record_overlay)
	elif shape.fill.a > 0 and points.size() >= 3:
		_draw_fill(sink, shape, points, plan, index, record_overlay)
	# Rejected fills still have fully editable outlines.
	if shape.stroke.a > 0 and shape.width > 0:
		# Only co-planar tips on plain, unposed paths can share coverage.
		if (shape.has_meta(&"_atelier_cut_tips") and allow_refine and not preserve_stroke_width
				and not plan and not parameters and not pose_corrections and not pen_preview
				and preview_layer == "" and not live_branches()):
			var caps := VariableStroke.ProfileMesh.cut_caps(document.shapes, index)
			if caps:
				emit_stroke(sink, shape, points, marks, index, record_overlay, caps)
				return
		_draw_outline(sink, shape, points, marks, plan, index, record_overlay)

func _draw_image(sink, shape: Shape):
	if not textures.has(shape.svg_id):
		var image := Image.new()
		if image.load_png_from_buffer(shape.png) != OK:
			return
		textures[shape.svg_id] = ImageTexture.create_from_image(image)
	sink.draw_set_transform_matrix(shape.matrix)
	sink.draw_texture(textures[shape.svg_id], Vector2.ZERO)

const FillCache = preload("fill_cache.gd")
var _edit_fills: FillCache

# Edge i ends at vertex i (including the closing edge at zero).
static func first_crossing(p:PackedVector2Array):
	var edges=Patch.EdgeBins.new(p)
	for i in p.size():
		var lo=edges.lows[i]
		var hi=edges.highs[i]
		for j in edges.candidates(lo,hi):
			if j<=i+1 or (i==0 and j==p.size()-1) or not edges.overlaps(j,lo,hi):continue
			var hit=Geometry2D.segment_intersects_segment(p[i-1],p[i],p[j-1],p[j])
			if hit!=null:return hit
	return null

# Native ear clipping sometimes succeeds on overlapping loops. An indexed
# draw would then apply translucent paint twice. Only inspect static contours,
# and cache the geometric decision, never the eligibility of a moving layer.
func static_fill(shape: Shape) -> bool:
	return (shape.closed and not driver and not upstream() and not skin_owner()
		and not skin_data and not warp and not warp_space and not slide_guide
		and not parameters and not preview_key and not preview_channels
		and not pose_corrections and not pose_draft and not soft_settings and not effects
		and not surface_target and not relief and not relief_preview
		and not seam_rules and not seam_preview and not branch_rules and not branch_preview
		and not patch_rule and not patch_preview and not patch_mask and not patch_masks)

func fill_entry(index: int, polygon: PackedVector2Array, more: Array = []) -> FillCache.Entry:
	if not _edit_fills:
		_edit_fills = FillCache.new()
	return _edit_fills.lookup(index, polygon, more)

func winding_fill(shape: Shape, polygon: PackedVector2Array, triangles: PackedInt32Array, saved: FillCache.Entry) -> bool:
	if triangles.is_empty():
		return shape.has_meta("svg_fill_rule") or static_fill(shape)
	if polygon.size() < 4 or (saved and saved.crossing_checked and not saved.crossed):
		return false
	if not static_fill(shape):
		return false
	if saved and saved.crossing_checked:
		return saved.crossed
	var crossed := first_crossing(polygon) != null
	if saved:
		saved.crossed = crossed
		saved.crossing_checked = true
	return crossed

func _draw_fill(sink, shape: Shape, points: PackedVector2Array, plan: Array, index: int, record_overlay: bool):
	var polygon := points.duplicate()
	if polygon[0] == polygon[-1]:
		polygon.resize(polygon.size() - 1)
	var saved: FillCache.Entry
	if record_overlay and Engine.is_editor_hint() and sink is ScreenRenderer:
		saved = fill_entry(index, polygon)
	var triangles := PackedInt32Array()
	if polygon.size() >= 3:
		triangles = saved.indices if saved else Geometry2D.triangulate_polygon(polygon)
	if winding_fill(shape, polygon, triangles, saved):
		draw_compound(sink, shape, points, [], index, record_overlay, saved)
		return
	if triangles.is_empty():
		if record_overlay:
			overlay_failed_fills[index] = polygon
		return

	var cut = clip_patches(polygon, plan)
	if not cut.error.is_empty():
		clip_warning = L10n.pair("Отверстие или некорректное отсечение. Пропущена только эта маска.", "Hole or invalid clip. Only this mask was skipped.")
	var bounds := paint_bounds(polygon) if shape.fill_gradient else Rect2()
	# Without a cut, the only piece is the original polygon. A successful
	# mask changes topology, so each piece needs its own triangulation.
	for piece in cut.pieces:
		var shaded = not shape.fill_gradient and not relief.is_empty() and surface_field().shade(self, shape, piece, sink)
		if not shaded:
			if not cut.clipped and sink is ScreenRenderer:
				sink.paint_indexed_fill(polygon, triangles, shape.fill, shape.fill_gradient, bounds, saved)
			else:
				emit_fill(sink, shape, piece, bounds)
		if record_overlay:
			overlay_paths.append([shape.matrix, piece, true, 0.0, index])

	# Legacy non-screen sinks retain the thin edge on opaque, uninked fills.
	if sink.has_method("screen_transform") or cut.clipped or not has_warp() or not warp.grid.get("smooth", false):
		return
	if shape.fill.a == 1.0 and (shape.stroke.a == 0 or shape.width <= 0):
		sink.draw_polyline(polygon + PackedVector2Array([polygon[0]]), shape.fill, 0.25, true)

func _draw_outline(sink, shape: Shape, points: PackedVector2Array, marks, plan: Array, index: int, record_overlay: bool):
	if shape.closed and points[0] != points[-1]:
		points.append(points[0])
	if plan:
		var result = cut_patches(shape, points, marks, plan)
		if result.removed > 0:
			for run in result.runs.size():
				emit_stroke(sink, shape, result.runs[run], result.run_marks[run], index, record_overlay, result.styles[run])
			return
	emit_stroke(sink, shape, points, marks, index, record_overlay)
