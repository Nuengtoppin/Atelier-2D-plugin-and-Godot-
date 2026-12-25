@tool
extends RefCounted

# A material point on a fixed triangle of an existing silhouette skin.
# Nothing here resolves a nearest face or evaluates the target Art effects.
static func mesh_for(source,target):
	if not is_instance_valid(source.figure) or not is_instance_valid(target) or not target.is_visible_in_tree() or not target.has_method("skin_owner"):return null
	var mesh=target.skin_owner()
	if not mesh or mesh==source.skin_owner() or mesh.figure!=source.figure or not mesh.is_inside_tree() or not mesh.field:return null
	var field=mesh.field
	if not field.valid or field.missing or field.rings.is_empty() or absf(mesh.global_transform.determinant())<0.000001:return null
	return mesh

static func capture(mesh,world):
	var field=mesh.field
	var local=mesh.global_transform.affine_inverse()*world
	var hit=field.locate(local,field.posed,false)
	if hit.is_empty():return {}
	# Keep exact triangle offset and corresponding vertex indices.
	var face=PackedInt32Array([hit[0],hit[1],hit[2]])
	var at=-1
	for i in range(0,field.triangles.size(),3):
		if field.triangles[i]==face[0] and field.triangles[i+1]==face[1] and field.triangles[i+2]==face[2]:
			at=i
			break
	if at<0:return {}
	var bary=Vector3(maxf(0.0,hit[3]),maxf(0.0,hit[4]),maxf(0.0,hit[5]))
	bary/=bary.x+bary.y+bary.z
	return {"face":face,"at":at,"bary":bary,"topology":field.topology_signature}

static func resolve(source,target,rule):
	var mesh=mesh_for(source,target)
	if not mesh:return {}
	var m=mesh.field
	var r=rule.get("mesh_anchor",{})
	if not r is Dictionary:return {}
	if r.get("id","")=="" or mesh.skin_data.get("mesh_anchor_id","")!=r.id or source.figure.get_path_to(mesh)!=r.get("owner") or m.topology_signature!=r.get("topology"):return {}
	var face=r.get("face",PackedInt32Array())
	var at=r.get("at",-1)
	var bary=r.get("bary",Vector3(-1,-1,-1))
	if not face is PackedInt32Array or face.size()!=3 or not at is int or at<0 or at%3!=0 or at+2>=m.triangles.size():return {}
	if not bary is Vector3 or not bary.is_finite() or minf(bary.x,minf(bary.y,bary.z))<0.0 or absf(bary.x+bary.y+bary.z-1.0)>0.00001:return {}
	var tri=PackedVector2Array()
	for i in 3:
		if face[i]!=m.triangles[at+i] or face[i]<0 or face[i]>=m.posed.size():return {}
		tri.append(mesh.global_transform*m.posed[face[i]])
	if (tri[1]-tri[0]).cross(tri[2]-tri[0])*signf(mesh.global_transform.determinant())<=0.000001:return {}
	var point=tri[0]*bary.x+tri[1]*bary.y+tri[2]*bary.z
	tri.append(tri[0])
	return {"point":point,"path":tri}
