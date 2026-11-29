@tool
extends RefCounted
# Pure, bounded grid footprint. No native calls or persistent mutation.
const MAX_CELLS:=4096
const MAX_SCAN:=16384
static func cells(center: Vector2, radius: float, spacing: float, previous: Vector2=Vector2(INF,INF)) -> Dictionary:
	var out: Array[Vector2i]=[]
	if not center.is_finite() or not is_finite(radius) or not is_finite(spacing) or spacing<0.01 or radius<spacing*0.5 or radius>36.0 or absf(center.x)>1000000.0 or absf(center.y)>1000000.0:
		return {"ok":false,"cells":out}
	# Only accept a certified straight sweep from the existing live sampler.
	var start:=previous if previous.is_finite() else center
	if start.distance_to(center)>4.0*radius:
		return {"ok":false,"cells":out}
	var lo:=Vector2i(ceili((minf(start.x,center.x)-radius)/spacing),ceili((minf(start.y,center.y)-radius)/spacing))
	var hi:=Vector2i(floori((maxf(start.x,center.x)+radius)/spacing),floori((maxf(start.y,center.y)+radius)/spacing))
	var width:=hi.x-lo.x+1
	var height:=hi.y-lo.y+1
	if width<=0 or height<=0 or width*height>MAX_SCAN:
		return {"ok":false,"cells":out}
	var delta:=center-start
	var length2:=delta.length_squared()
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var p:=Vector2(x*spacing,y*spacing)
			var t:=clampf((p-start).dot(delta)/length2,0.0,1.0) if length2>0.0000001 else 0.0
			if p.distance_squared_to(start+delta*t)<=radius*radius+0.000001:
				if out.size()>=MAX_CELLS:
					return {"ok":false,"cells":[]}
				out.append(Vector2i(x,y))
	return {"ok":true,"cells":out}
