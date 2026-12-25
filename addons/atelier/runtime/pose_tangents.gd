@tool
extends RefCounted

const Param=preload("parameter.gd")

# Paired offsets (in, out) in local curve coordinates. The ordinary shape
# track owns time, branch and neutral. Older keys have zero handle offsets.
static func sample(parameter,path,x,count):
	var values=parameter.get("bezier",{}).get(path,{})
	if values.is_empty():return PackedVector2Array()
	var zero=PackedVector2Array()
	zero.resize(count*2)
	var frames={}
	for frame in parameter.tracks.get(path,{}):
		frames[frame]=values.get(frame,zero)
	return Param.sample(frames,x,count*2)

static func effective(art,s):
	var result=s.curve
	for token in art.parameters:
		var parameter=art.parameters[token]
		if not parameter.has("bezier"):continue
		var field=sample(parameter,s.svg_id,art.values.get(token,0.0),s.curve.point_count)
		if field.is_empty():continue
		var rule=art.effects.get("rules",{}).get(s.svg_id,{}).get(token,{})
		if not rule.get("enabled",true):continue
		var gain=rule.get("strength",100.0)*0.01
		if result==s.curve:result=s.curve.duplicate()
		for i in result.point_count:
			result.set_point_in(i,result.get_point_in(i)+field[i*2]*gain)
			result.set_point_out(i,result.get_point_out(i)+field[i*2+1]*gain)
	return result

static func sync_time(parameter,path,old,next=null):
	var keys=parameter.get("bezier",{}).get(path,{})
	if keys.has(old):
		if next!=null:keys[next]=keys[old]
		keys.erase(old)

static func write(art,s,token,frame,delta,tangent_delta):
	var data=art.parameters.duplicate(true)
	if not data.has(token):data[token]={"tracks":{},"title":"Форма"}
	var p=data[token]
	var count=s.curve.point_count
	var id=s.svg_id
	var handles=sample(p,id,frame,count)
	if handles.is_empty():handles.resize(2*count)
	for i in tangent_delta:handles[i]+=tangent_delta[i]
	var samples=p.tracks.get(id,{})
	var points=Param.sample(samples,frame,count)
	for i in delta:points[i]+=delta[i]
	samples[frame]=points
	p.tracks[id]=samples
	if not tangent_delta.is_empty() or p.get("bezier",{}).has(id):
		if not p.has("bezier"):p.bezier={}
		if not p.bezier.has(id):p.bezier[id]={}
		p.bezier[id][frame]=handles
	return data
