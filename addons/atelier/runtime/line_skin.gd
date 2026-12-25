@tool
extends RefCounted

# Per-contour overrides, in the same bone ID space as the mesh. The extra
# coverage channel keeps unpainted portions on the original triangulation.
const Heat=preload("line_heat.gd")

static func available(art,s):
	var m=Heat.get_map(art,s,"bones")
	if not m:return {}
	var layer=art.skin_owner()
	if not layer or not layer.field.valid or layer.field.missing:return {}
	var f=layer.field
	if f.order.size()!=m.channels.size() or f.transforms.size()!=f.order.size():return {}
	for id in f.order:
		if not m.channels.has(id):return {}
	return m

static func create(art,s):
	var m=Heat.create(s,{})
	m.channels={}
	var layer=art.skin_owner()
	var xf=layer.global_transform.affine_inverse()*art.global_transform*s.matrix
	var f=layer.field
	var samples=PackedVector2Array()
	for j in Heat.count(s):
		var k=(j+1)%s.curve.point_count
		var seg=Curve2D.new()
		seg.add_point(s.curve.get_point_position(j),Vector2.ZERO,s.curve.get_point_out(j))
		seg.add_point(s.curve.get_point_position(k),s.curve.get_point_in(k))
		for i in range(m.starts[j],m.starts[j+1]):
			samples.append(xf*seg.sample_baked((m.knots[i]-j)*seg.get_baked_length()))
	samples.append(samples[0] if s.closed else xf*s.curve.get_point_position(s.curve.point_count-1))
	for id in f.order:
		var values=PackedFloat32Array()
		for p in samples:values.append(clampf(f.sampled(f.maps[id],p),0,1))
		m.channels[id]=values
	return m

# Release01/influence_line.gd: distribute the remaining weight proportionally.
static func redistribute(m,prior,id,i,value):
	var remainder=0.0
	for key in prior:
		if key!=id:remainder+=prior[key][i]
	for key in prior:
		if key==id:m.channels[key][i]=value
		else:
			var share=prior[key][i]/remainder if remainder>0.000001 else 1.0/(prior.size()-1)
			m.channels[key][i]=(1.0-value)*share
		if i==0 and m.closed:m.channels[key][-1]=m.channels[key][0]
	m.weights[i]=1.0
	if i==0 and m.closed:m.weights[-1]=1.0

static func position(m,f,xf,rest,posed,t):
	var gain=Heat.weight(m,t)
	if gain<=0:return posed
	var j=clampi(floori(t),0,m.starts.size()-2)
	var u=lerpf(m.starts[j],m.starts[j+1],t-j)
	var i=mini(floori(u),m.weights.size()-2)
	var point=Vector2.ZERO
	for b in f.order.size():
		var w=m.channels[f.order[b]]
		point+=(f.transforms[b]*(xf*rest))*lerpf(w[i],w[i+1],u-i)
	# Per-line bone override must not erase the shared cage displacement.
	point+=f.sculpt_delta(xf*rest)
	return posed.lerp(xf.affine_inverse()*point,gain*f.safety)

static func segment(m,f,xf,original,path,coords,arc):
	var dense=Heat.expand(path,coords,m,Vector2.ZERO,-1,[])
	var k=1
	for i in dense.path.size():
		var t=dense.marks[i]
		var distance=(t-coords[0])*arc[-1]
		while k+1<arc.size() and arc[k]<distance:k+=1
		var u=(distance-arc[k-1])/maxf(0.000001,arc[k]-arc[k-1])
		var rest=original[k-1].lerp(original[k],u)
		dense.path[i]=position(m,f,xf,rest,dense.path[i],t)
	return dense

