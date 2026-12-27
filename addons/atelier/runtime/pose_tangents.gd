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
	return Param.sample(frames,x,count*2,parameter.get("hold",false))

# When skin or a seam owns displacement, animated handles act before
# that solver. A newly inserted anchor therefore needs its own pre-solver
# offset. Mixing it into the ordinary key would also move nearby samples.
static func center_sample(parameter,path,x,count):
	var values=parameter.get("bezier_centers",{}).get(path,{})
	if values.is_empty():return PackedVector2Array()
	var zero=PackedVector2Array()
	zero.resize(count)
	var frames={}
	for frame in parameter.tracks.get(path,{}):
		frames[frame]=values.get(frame,zero)
	return Param.sample(frames,x,count,parameter.get("hold",false))

static func centers(art,s):
	var result=PackedVector2Array()
	for token in art.parameters:
		var parameter=art.parameters[token]
		if not parameter.has("bezier_centers"):continue
		var field=center_sample(parameter,s.svg_id,art.values.get(token,0.0),s.curve.point_count)
		if field.is_empty():continue
		var rule=art.effects.get("rules",{}).get(s.svg_id,{}).get(token,{})
		if not rule.get("enabled",true):continue
		if not result.size():result.resize(field.size())
		for i in field.size():result[i]+=field[i]*rule.get("strength",100.0)*0.01
	return result

static func effective(art,s):
	var result=s.curve
	var shift=centers(art,s)
	if shift.size():
		result=s.curve.duplicate()
		for i in shift.size():result.set_point_position(i,s.curve.get_point_position(i)+shift[i])
	for token in art.parameters:
		var parameter=art.parameters[token]
		var preview=art.preview_key
		var extra=preview.get("handles",{}) if preview.get("shape")==s.svg_id and preview.get("id")==token else {}
		if not parameter.has("bezier") and not extra:continue
		var field=sample(parameter,s.svg_id,art.values.get(token,0.0),s.curve.point_count)
		if field.is_empty():
			if not extra:continue
			field.resize(2*s.curve.point_count)
		for i in extra:field[i]+=extra[i]
		var rule=art.effects.get("rules",{}).get(s.svg_id,{}).get(token,{})
		if not rule.get("enabled",true):continue
		var gain=rule.get("strength",100.0)*0.01
		if result==s.curve:result=s.curve.duplicate()
		for i in result.point_count:
			result.set_point_in(i,result.get_point_in(i)+field[i*2]*gain)
			result.set_point_out(i,result.get_point_out(i)+field[i*2+1]*gain)
	return result

# Keyforms which transform both anchors and handles need the entire cubic
# transformed before tessellation. Keep legacy arc-length displacement separate.
static func cubic_offsets(art,s):
	var sum=PackedVector2Array()
	for token in art.parameters:
		var param=art.parameters[token]
		var marked=param.get("cubic_keys",{}).get(s.svg_id,{})
		var preview=art.preview_key
		var x=art.values.get(token,0.0)
		var editing=preview.get("id")==token and preview.get("shape")==s.svg_id and (preview.get("handles",{}) or marked.has(roundi(x)))
		if not marked and not editing:continue
		var n=s.curve.point_count
		if not sum.size():sum.resize(n)
		var zero=PackedVector2Array()
		zero.resize(n)
		var samples={}
		var frames=param.tracks.get(s.svg_id,{})
		for k in frames:samples[k]=frames[k] if marked.has(k) else zero
		var offsets=Param.sample(frames if editing else samples,x,n,param.get("hold",false))
		if editing:
			for i in preview.delta:offsets[i]+=preview.delta[i]
		for i in n:sum[i]+=offsets[i]
	return sum

static func sync_time(parameter,path,old,next=null):
	var cubic=parameter.get("cubic_keys",{}).get(path,{})
	if cubic.erase(old) and next!=null:cubic[next]=true
	for name in ["bezier","bezier_centers"]:
		var keys=parameter.get(name,{}).get(path,{})
		if keys.has(old):
			if next!=null:keys[next]=keys[old]
			keys.erase(old)

static func write(art,s,token,frame,delta,tangent_delta,keyform=false):
	var data=art.parameters.duplicate(true)
	if not data.has(token):data[token]={"tracks":{},"title":"Форма"}
	var p=data[token]
	var count=s.curve.point_count
	var id=s.svg_id
	if keyform and tangent_delta:
		if not p.has("cubic_keys"):p.cubic_keys={}
		if not p.cubic_keys.has(id):p.cubic_keys[id]={}
		p.cubic_keys[id][frame]=true
	var shift=center_sample(p,id,frame,count)
	if shift.size():p.bezier_centers[id][frame]=shift
	var handles=sample(p,id,frame,count)
	if handles.is_empty():handles.resize(2*count)
	for i in tangent_delta:handles[i]+=tangent_delta[i]
	var samples=p.tracks.get(id,{})
	var points=Param.sample(samples,frame,count,p.get("hold",false))
	for i in delta:points[i]+=delta[i]
	samples[frame]=points
	p.tracks[id]=samples
	if not tangent_delta.is_empty() or p.get("bezier",{}).has(id):
		if not p.has("bezier"):p.bezier={}
		if not p.bezier.has(id):p.bezier[id]={}
		p.bezier[id][frame]=handles
	return data
