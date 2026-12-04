extends RefCounted
## Shadow-only candidate. Explicitly certified payload and complete obstacle snapshot
## are supplied by the owner. No filesystem access or active geometry mutation.
const CELL=preload("res://p5_cell.gd")
const BUCKET:float=2.0
const PAD:float=.025
const MAX_BUCKETS:int=32768
var gate:RefCounted
var heights:PackedFloat32Array
var region_size:int=0
var spacing:float=0.0
var region_origin:=Vector2.ZERO
var obstacle_buckets:Dictionary={}
var ready:bool=false
var revision:int=-1
var terrain_rid:RID
func invalidate():
	ready=false
func configure(g:RefCounted,data:PackedFloat32Array,n:int,step:float,origin:Vector2,rid:RID,bounds:Array[AABB],coverage_complete:bool)->bool:
	invalidate()
	if not coverage_complete or g==null or not g.allows_reuse() or not rid.is_valid():return false
	if n<1 or n>2048 or data.size()!=(n+1)*(n+1) or not is_finite(step) or step<=0 or not origin.is_finite():return false
	var index:Dictionary={}
	for b in bounds:
		if not b.position.is_finite() or not b.size.is_finite() or not b.end.is_finite():return false
		if b.size.x<0 or b.size.y<0 or b.size.z<0:return false
		if maxf(maxf(absf(b.position.x),absf(b.position.z)),maxf(absf(b.end.x),absf(b.end.z)))>10000000:return false
		var lo:=Vector2i(floori((b.position.x-PAD)/BUCKET),floori((b.position.z-PAD)/BUCKET))
		var hi:=Vector2i(floori((b.end.x+PAD)/BUCKET),floori((b.end.z+PAD)/BUCKET))
		if (hi.x-lo.x+1)*(hi.y-lo.y+1)>MAX_BUCKETS:return false
		for z in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				index[Vector2i(x,z)]=true
				if index.size()>MAX_BUCKETS:return false
	gate=g
	heights=data
	region_size=n
	spacing=step
	region_origin=origin
	terrain_rid=rid
	obstacle_buckets=index
	revision=g.revision
	ready=true
	return true
func predict(point:Vector3,anchor_y:float)->Dictionary:
	if not ready or gate==null or not gate.allows_reuse() or gate.revision!=revision:return {}
	if not point.is_finite() or not is_finite(anchor_y):return {}
	# Reject obstacle columns altogether, including the offset retry ray.
	for offset:Vector2 in [Vector2.ZERO,Vector2(.007,.011)]:
		var p:=Vector2(point.x,point.z)+offset
		var key:=Vector2i(floori(p.x/BUCKET),floori(p.y/BUCKET))
		if obstacle_buckets.has(key):return {}
	var local:Vector2=(Vector2(point.x,point.z)-region_origin)/spacing
	if not local.is_finite() or local.x<0 or local.y<0 or local.x>=region_size or local.y>=region_size:return {}
	var x:=floori(local.x)
	var z:=floori(local.y)
	var u:=local.x-x
	var v:=local.y-z
	# Additional margin for floating-point transform and edge ambiguity.
	var margin:=maxf(.0002,.002/spacing)
	if minf(minf(u,v),minf(1-u,1-v))<=margin or absf(u-v)<=margin:return {}
	var surface:=CELL.cell(heights,region_size,x,z,u,v,spacing,0)
	if surface.is_empty() or surface.normal.y<=.18:return {}
	var h:float=surface.height
	if h>=anchor_y+.62-.002 or h<=anchor_y-.75+.002:return {}
	return {"position":Vector3(point.x,h,point.z),"normal":surface.normal,"rid":terrain_rid}
