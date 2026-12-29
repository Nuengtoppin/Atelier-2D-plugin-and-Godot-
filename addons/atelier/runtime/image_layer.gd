@tool
extends "art.gd"
## One textured artwork node. Edit and the game share the same UV grid,
## deformers and local coordinates, including the SVG drawing's origin.
const ImageSource=preload("image_source.gd")
const GRID=32
@export_storage var source:ImageSource:
	set(value):
		source=value
		motion_version+=1
		overlay_ready=false
		queue_redraw()
		if is_inside_tree():update_configuration_warnings()

func _init():
	set_meta("atelier_image",true)
	set_meta("artwork",true)
	document={"shapes":[],"item_id":Resource.generate_scene_unique_id()}

func _get_configuration_warnings()->PackedStringArray:
	if not source or not source.texture or source.texture.get_width()<=0:
		return PackedStringArray(["Missing image resource. Use Atelier Layers → Replace Image."])
	return PackedStringArray()

func _mapping()->Array:
	var owner_layer=skin_owner()
	var result=[]
	if owner_layer and owner_layer.field.valid and absf(owner_layer.global_transform.determinant())>0.000001:
		var xf:Transform2D=owner_layer.global_transform.affine_inverse()*global_transform
		if absf(xf.determinant())>0.000001:
			result.append([owner_layer.field,xf,xf.affine_inverse(),1.0])
	if has_warp():
		var space:Transform2D=warp_space.global_transform*warp.basis
		if absf(space.determinant())>0.000001:
			var xf:Transform2D=space.affine_inverse()*global_transform
			if absf(xf.determinant())>0.000001:
				result.append([warp,xf,xf.affine_inverse(),parameter_value("warp",100.0)*0.01])
	# Use the same leader-local projection for the rendered UVs and picking.
	# Offset belongs to the material input only, so keep the unshifted inverse.
	if has_surface():
		var leader=surface_target
		var relief_map=leader.surface_field()
		if absf(leader.global_transform.determinant())>0.000001 and relief_map.prepare(leader):
			var xf:Transform2D=leader.global_transform.affine_inverse()*global_transform
			if absf(xf.determinant())>0.000001:
				var back:=xf.affine_inverse()
				xf.origin+=relief_map.offset_for(self)
				result.append([relief_map,xf,back,1.0])
	return result

func _point(uv:Vector2,mapping:Array)->Vector2:
	var p:=source.rect.position+uv*source.rect.size
	for step in mapping:
		p=p.lerp(step[2]*step[0].map(step[1]*p),step[3])
	return p

func image_outline(rest:=false)->PackedVector2Array:
	var points:=PackedVector2Array()
	if not source or not source.texture:return points
	var mapping:=[] if rest else _mapping()
	var corners:=[Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]
	var divisions:=1 if mapping.is_empty() else GRID
	for side in 4:
		for i in divisions:
			points.append(_point(corners[side].lerp(corners[(side+1)%4],float(i)/divisions),mapping))
	return points

func render_to(sink,record_overlay=false):
	if not source or not source.texture:return
	refresh_values()
	var mapping:=_mapping()
	sink.draw_set_transform_matrix(Transform2D.IDENTITY)
	if mapping.is_empty():
		sink.item.draw_texture_rect(source.texture,source.rect,false,sink.tint)
	else:
		var points:=PackedVector2Array()
		var uv:=PackedVector2Array()
		var indices:=PackedInt32Array()
		var colors:=PackedColorArray()
		for y in GRID+1:
			for x in GRID+1:
				var pos:=Vector2(x,y)/GRID
				var i:=points.size()
				uv.append(pos)
				points.append(_point(pos,mapping))
				colors.append(sink.tint)
				if x<GRID and y<GRID:
					var j:=i+GRID+1
					indices.append_array([i,i+1,j,j,i+1,j+1])
		RenderingServer.canvas_item_add_triangle_array(sink.item.get_canvas_item(),indices,points,colors,uv,PackedInt32Array(),PackedFloat32Array(),source.texture.get_rid())
	if record_overlay:
		overlay_paths=[[Transform2D.IDENTITY,image_outline(),true,0.0,-1]]
		overlay_ready=true
