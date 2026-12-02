extends RefCounted
# All calculations use shared world coordinates, not region-local coordinates.
const SIZE:=512.0
const SPACING:=0.25
const REGION:=512
const SEA:=0.0
const ISLANDS:=[Vector4(118,113,91,83),Vector4(377,112,99,90),Vector4(125,378,96,88),Vector4(374,370,106,100)]
const PEAKS: Array[float]=[22.0,57.0,16.0,76.0]
const RIVERS:=[Vector4(86,180,117,2.7),Vector4(350,478,358,3.8)]
var broad:=FastNoiseLite.new()
var detail:=FastNoiseLite.new()
func _init() -> void:
	broad.seed=120226
	broad.frequency=.018
	broad.fractal_octaves=4
	detail.seed=29111
	detail.frequency=.11
	detail.fractal_octaves=2
func river_z(r: Vector4,x: float) -> float:
	return r.z+10.0*sin((x-r.x)*.054)+3.5*sin((x-r.x)*.119)
func river_y(r: Vector4,x: float) -> float:
	var t:=clampf((x-r.x)/(r.y-r.x),0.0,1.0)
	return (8.0 if r.x<100.0 else 19.0)*pow(1.0-t,1.55)
func river_width(r: Vector4,x: float) -> float:
	return r.w*(.72+.28*clampf((x-r.x)/(r.y-r.x),0.0,1.0))
func height(x: float,z: float) -> float:
	var h:=-13.0
	var n:=broad.get_noise_2d(x,z)
	var d:=detail.get_noise_2d(x,z)
	for i in range(ISLANDS.size()):
		var a: Vector4=ISLANDS[i]
		var radius:=Vector2((x-a.x)/a.z,(z-a.y)/a.w).length()+n*.12
		var coast:=clampf((1.0-radius)/.25,-1.0,1.0)
		var uplift: float=PEAKS[i]*pow(maxf(0.0,1.0-radius),1.55)
		var hh: float=coast*5.0+uplift+smoothstep(.03,.5,1.0-radius)*(n*9.0+d*1.3)
		h=maxf(h,hh)
	for r: Vector4 in RIVERS:
		if x<r.x-8.0 or x>r.y+4.0:
			continue
		var q:=absf(z-river_z(r,x))
		var w:=river_width(r,x)
		var ends:=smoothstep(r.x-8.0,r.x,x)*(1.0-smoothstep(r.y,r.y+4.0,x))
		var influence:=(1.0-smoothstep(w,w+7.0,q))*ends
		var bed:=river_y(r,x)-.55-1.0*(1.0-smoothstep(0.0,w,q))
		h=lerpf(h,minf(h,bed),influence)
	return h
func water_level(x: float,z: float) -> float:
	for r: Vector4 in RIVERS:
		if x>=r.x and x<=r.y and absf(z-river_z(r,x))<river_width(r,x):
			return maxf(SEA,river_y(r,x))
	return SEA
func material(x: float,z: float,h: float) -> Vector3i:
	var slope:=Vector2(height(x+.5,z)-height(x-.5,z),height(x,z+.5)-height(x,z-.5)).length()
	var river:=false
	for r: Vector4 in RIVERS:
		if x>r.x-3.0 and x<r.y+3.0 and absf(z-river_z(r,x))<river_width(r,x)+3.0:
			river=true
	if river:
		return Vector3i(4,2,100)
	if h<2.0:
		return Vector3i(2,4,int(80.0*smoothstep(-2.0,2.0,h)))
	if slope>1.05 or h>43.0:
		return Vector3i(3,5,int(160.0*smoothstep(.8,2.0,slope)))
	var forest:=broad.get_noise_2d(x+103.0,z-67.0)
	if z>285.0 and x>280.0:
		return Vector3i(1,0,int(150.0*smoothstep(-.4,.4,forest)))
	return Vector3i(0,1,int(170.0*smoothstep(-.25,.45,forest)))
func control_word(m: Vector3i) -> int:
	# Terrain3D: base bits 27..31, overlay 22..26, blend 14..21.
	# Auto and hole flags deliberately off.
	return (m.x<<27)|(m.y<<22)|(m.z<<14)
