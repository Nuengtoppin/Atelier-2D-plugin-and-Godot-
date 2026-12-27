@tool
extends RefCounted

const Heat=preload("../runtime/line_heat.gd")
const L10n=preload("localization.gd")

# Transfer a profile by source segment and fraction of the material length.
# The same operation applies to rest data and to every style key.
static func transfer(op,source,target,style,widths):
	var ids=target.point_ids
	var count=Heat.count(target)
	# A repeated endpoint is a second handle slot for the first node.
	# Legacy width evaluation wraps to that first visual ID as well.
	var wrap=Heat.count(source) if source.closed else source.point_ids.size()
	var corners=style.get("corners",{})
	for token in source.point_ids:
		if ids.has(token):continue
		if corners.has(token):
			return L10n.pair("У узла есть собственный стык или радиус. Сначала снимите настройку.","Remove the local join or radius before deleting this point.")
		if widths.has(token):
			var i=source.point_ids.find(token)
			if i==0 or (not source.closed and i+1>=source.point_ids.size()):return L10n.pair("Узел задаёт ширину линии.","Point controls stroke width.")
			var x=op.material_position(float(i),op.old_marks,op.new_marks)
			var left=widths.get(source.point_ids[i-1],100.0)
			var right=widths.get(source.point_ids[(i+1)%wrap],100.0)
			if absf(lerpf(left,right,x-floorf(x))-float(widths[token]))>0.01:
				return L10n.pair("Узел задаёт ширину линии. Сначала сбросьте ширину узла.","Reset the local stroke width before removing the point.")
			widths.erase(token)
	if op.inserted>=0:
		var a=widths.get(source.point_ids[op.source_a],100.0)
		var b=widths.get(source.point_ids[op.source_b%wrap],100.0)
		var value=lerpf(a,b,op.fraction)
		if not is_equal_approx(value,100.0):widths[ids[op.inserted]]=value
	for stop in style.get("profile",[]):
		var j=source.point_ids.find(stop.get("anchor",""))
		if j<0 or j>=Heat.count(source):return L10n.pair("Проверьте опору профиля линии.","Check the stroke profile anchor.")
		# Appending at either end must leave marks at the old endpoints on
		# their original segments. In particular do not pin u=1 to a new tail.
		if op.inserted<0 and ids.size()>source.point_ids.size():continue
		var point=op.material_position(j+float(stop.u),op.old_marks,op.new_marks)
		var i=clampi(floori(point),0,count-1)
		stop.anchor=ids[i]
		stop.u=clampf(point-i,0,1)
	return ""

static func rest(op,source,target):
	target.line_style=source.line_style.duplicate(true)
	target.width_profile=source.width_profile.duplicate(true)
	var error=transfer(op,source,target,target.line_style,target.width_profile)
	if error!="":return error
	target.curve_smoothing=source.curve_smoothing.duplicate(true)
	if op.inserted>=0:
		var token=source.point_ids[op.source_a]
		if target.curve_smoothing.has(token):
			var rule=target.curve_smoothing[token]
			var mid=target.point_ids[op.inserted]
			target.curve_smoothing[mid]=rule.duplicate()
			rule.end=mid
	elif op.removed>=0:
		var left=source.point_ids[op.removed-1]
		var mid=source.point_ids[op.removed]
		var rules=target.curve_smoothing
		if rules.get(left,{}).get("gain",0.0)!=rules.get(mid,{}).get("gain",0.0):
			return L10n.pair("У участков разное смягчение. Выровняйте его перед удалением.","Match segment correction strengths before removing this node.")
		if rules.has(mid):
			if rules.has(left):rules[left].end=rules[mid].end
			rules.erase(mid)
	if source.has_meta(&"_atelier_node_modes"):
		var modes=source.get_meta(&"_atelier_node_modes").duplicate()
		for token in modes.keys():
			if not target.point_ids.has(token):modes.erase(token)
		# Splitting shortens only the two handles facing the new point. Do
		# not let a later automatic edit undo the exact Bézier subdivision.
		if op.inserted>=0:
			for idx in [op.source_a,op.source_b]:
				var key=source.point_ids[idx]
				if modes.get(key,0) in [2,3]:modes[key]=1
		target.set_meta(&"_atelier_node_modes",modes)
	return ""

static func xy(op,source,target,corrections):
	for other in corrections:
		for key in corrections[other]:
			var offsets=corrections[other][key]
			for token in offsets.keys():
				if target.point_ids.has(token):continue
				if not offsets[token].is_zero_approx():return L10n.pair("Узел участвует в коррекции XY.","Point is used by an XY correction.")
				offsets.erase(token)
			if op.inserted>=0:
				var a=offsets.get(source.point_ids[op.source_a],Vector2.ZERO)
				var b=offsets.get(source.point_ids[op.source_b],Vector2.ZERO)
				var value=a.lerp(b,op.fraction)
				if not value.is_zero_approx():offsets[target.point_ids[op.inserted]]=value
			elif target.closed and not source.closed and offsets.has(source.point_ids[0]):
				offsets[target.point_ids[-1]]=offsets[source.point_ids[0]]
	return ""

# De Casteljau is linear. Applying the same subdivision to the four
# control-point deltas keeps every intermediate interpolated key exact.
# For legacy keys only the handle offsets are cubic. Their displacements
# remain interpolated by material length in Art.raw_posed_contour.
static func split_key(op,old_offsets,old_handles,offsets,handles,cubic,old_centers,centers):
	var i=op.source_a
	var j=op.source_b
	var k=op.inserted
	var t=op.split_at
	var a=old_offsets[i] if cubic else Vector2.ZERO
	var d=old_offsets[j] if cubic else Vector2.ZERO
	if old_centers.size():
		a+=old_centers[i]
		d+=old_centers[j]
	var b=a+(old_handles[i*2+1] if old_handles.size() else Vector2.ZERO)
	var c=d+(old_handles[j*2] if old_handles.size() else Vector2.ZERO)
	var u=a.lerp(b,t)
	var v=b.lerp(c,t)
	var w=c.lerp(d,t)
	var left=u.lerp(v,t)
	var right=v.lerp(w,t)
	var center=left.lerp(right,t)
	if cubic:offsets[k]=center
	elif not center.is_zero_approx():
		if not centers.size():centers.resize(offsets.size())
		centers[k]=center
	if not handles.size():handles.resize(offsets.size()*2)
	handles[2*i+1]=u-a
	handles[2*(j+int(j>=k))]=w-d
	handles[2*k]=left-center
	handles[2*k+1]=right-center

# Reassemble two pieces of the same cubic when possible. A proportion of
# collinear handles gives the original split parameter. Verify all controls
# against the proposed parent before accepting a lossless node removal.
static func reconstruct(s,i):
	var c=s.curve
	var a=c.get_point_position(i-1)
	var p=c.get_point_position(i)
	var next=(i+1)%c.point_count
	var d=c.get_point_position(next)
	var left=c.get_point_in(i)
	var right=c.get_point_out(i)
	var t=left.length()/maxf(0.0000001,left.length()+right.length())
	if t<0.000001 or t>0.999999:
		var q=Geometry2D.get_closest_point_to_segment(p,a,d)
		if q.distance_to(p)<0.001 and left.is_zero_approx() and right.is_zero_approx() and c.get_point_out(i-1).is_zero_approx() and c.get_point_in(next).is_zero_approx():
			return {"out":Vector2.ZERO,"in":Vector2.ZERO}
		return {}
	var out=c.get_point_out(i-1)/t
	var incoming=c.get_point_in(next)/(1.0-t)
	var u=a+c.get_point_out(i-1)
	var v=(a+out).lerp(d+incoming,t)
	var w=d+c.get_point_in(next)
	if u.lerp(v,t).distance_to(p+left)>0.001 or v.lerp(w,t).distance_to(p+right)>0.001:return {}
	if (p+left).lerp(p+right,t).distance_to(p)>0.001:return {}
	return {"out":out,"in":incoming}
