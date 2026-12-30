@tool
extends RefCounted

# A key stores paint, not geometry. The curve, IDs, driver and simulation stay
# on the authoring Shape. Signed branches meet at the unmodified rest style.
const Profile=preload("ink_profile.gd")
const Falloff=preload("paint_falloff.gd")
const Fields=["width","stroke","fill","ink_visible","line_style","width_profile","fill_gradient","stroke_gradient"]

static func snapshot(s):
	var out={}
	for key in Fields:
		var v=s.get(key)
		if v is Dictionary:v=v.duplicate(true)
		elif v is Resource:v=v.duplicate(true)
		out[key]=v
	return out

static func owner(art,id):
	for token in art.parameters:
		if art.parameters[token].get("line_keys",{}).get(id,{}):return token
	return ""

static func paint(a,b,t):
	if a==b or t<=0.0:return a
	if t>=1.0:return b
	if not a or not b or a.kind!=b.kind or not a.stops or not b.stops:return a if t<0.5 else b
	var result=a.duplicate(false)
	result.transform=a.transform.interpolate_with(b.transform,t)
	result.start=a.start.lerp(b.start,t)
	result.end=a.end.lerp(b.end,t)
	result.radius=lerpf(a.radius,b.radius,t)
	var offsets=PackedFloat32Array()
	var colors=PackedColorArray()
	if a.stops.get_point_count()==b.stops.get_point_count():
		result.falloff=a.falloff if t<0.5 else b.falloff
		result.sigma=lerpf(a.sigma,b.sigma,t)
		for i in a.stops.get_point_count():
			offsets.append(lerpf(a.stops.get_offset(i),b.stops.get_offset(i),t))
			colors.append(a.stops.get_color(i).lerp(b.stops.get_color(i),t))
	else:
		# The sampled colors already include the falloff of each key.
		result.falloff=Falloff.Mode.LINEAR
		for i in 33:
			var u=float(i)/32.0
			offsets.append(u)
			colors.append(a.sample(u).lerp(b.sample(u),t))
	var gradient=Gradient.new()
	gradient.interpolation_color_space=a.stops.interpolation_color_space if t<0.5 else b.stops.interpolation_color_space
	gradient.offsets=offsets
	gradient.colors=colors
	result.stops=gradient
	return result

static func profile(s,a,b,t):
	# A marker which crosses a knot is still a single editable marker.
	# Travel in rest arc length, independent of the current pose and zoom.
	var markers={}
	for index in 2:
		var side=a if index==0 else b
		for m in side:
			if not markers.has(m.id):markers[m.id]=[{},{}]
			markers[m.id][index]=m
	var out=[]
	var lengths=null
	for pair in markers.values():
		var p=pair[0]
		var q=pair[1]
		var m=(q if not p else p).duplicate()
		if p and q and p.anchor!=q.anchor:
			if lengths==null:lengths=Profile.lengths(s)
			if lengths.size()>1:
				var x=Profile.arc(lengths,Profile.position(s,p))
				var y=Profile.arc(lengths,Profile.position(s,q))
				var d=lerpf(x,y,t)
				if s.closed and absf(y-x)>lengths[-1]*0.5:
					d=fposmod(lerpf(x,y-signf(y-x)*lengths[-1],t),lengths[-1])
				Profile.place(s,m,Profile.at_arc(lengths,d))
		else:m.u=lerpf(p.get("u",m.u),q.get("u",m.u),t)
		for k in ["left","right","alpha"]:m[k]=lerpf(p.get(k,1.0),q.get(k,1.0),t)
		out.append(m)
	return out

static func blend_dict(s,a,b,t,default_value=null):
	var out={}
	var fields=a.duplicate()
	fields.merge(b)
	for key in fields:
		var v=a.get(key)
		var w=b.get(key)
		if key=="profile":
			out[key]=profile(s,a.get(key,[]),b.get(key,[]),t)
		elif v is Dictionary or w is Dictionary:
			out[key]=blend_dict(s,a.get(key,{}),b.get(key,{}),t)
		elif v is float or w is float or v is int or w is int:
			var base=default_value if default_value!=null else {"radius":0.0,"length":0.0,"limit":3.0,"bias":0.5,"phase":0.0,"dash":0.0,"gap":0.0}.get(key,v if v!=null else w)
			out[key]=lerpf(a.get(key,base),b.get(key,base),t)
			if key=="version":out[key]=int(out[key])
		elif (v if t<0.5 else w)!=null:out[key]=v if t<0.5 else w
	return out

static func sample(s,keys,x,hold=false):
	if not keys or is_zero_approx(x):return s
	var lo=0
	var hi=0
	for k in keys:
		if k*x<=0:continue
		if absf(k)<=absf(x) and absf(k)>absf(lo):lo=k
		if absf(k)>absf(x) and (hi==0 or absf(k)<absf(hi)):hi=k
	if lo==0 and (hi==0 or hold):return s
	var t=0.0 if hold or hi==0 else (x-lo)/float(hi-lo)
	var result=s.duplicate(false)
	var a=keys.get(lo,{})
	var b=keys.get(hi,{})
	for k in Fields:
		var p=a.get(k,s.get(k))
		var q=b.get(k,s.get(k))
		var v=p
		if t>0.0 and p!=q:
			match k:
				"width":v=lerpf(p,q,t)
				"fill","stroke":v=p.lerp(q,t)
				"ink_visible":v=p if t<0.5 else q
				"fill_gradient","stroke_gradient":v=paint(p,q,t)
				"width_profile":v=blend_dict(s,p,q,t,100.0)
				"line_style":v=blend_dict(s,p,q,t)
		result.set(k,v)
	return result

static func effective(art,s):
	var token=owner(art,s.svg_id)
	if token=="":return s
	var channel=art.parameters[token]
	var rule=art.effects.get("rules",{}).get(s.svg_id,{}).get(token,{})
	if not rule.get("enabled",true):return s
	return sample(s,channel.line_keys[s.svg_id],art.values.get(token,0.0),channel.get("hold",false))
