extends RefCounted
## Experimental hybrid correction batch. Owner must certify all geometry and
## supply complete obstacle bounds. No live installation; no cross-revision reuse.
const PAD:float=.025
var gate:RefCounted
var rev:int=-1
var api:Object
var heights:PackedFloat32Array
var mask:PackedByteArray
var n:int
var spacing:float
var origin:Vector2
var ready:bool=false
var fast:int=0
var fallback:int=0
# Cost-only selector: never reuses a hit or changes geometry certification.
var adaptive_enabled:bool=false
var rejected_batches:int=0
var cooldown:int=0
var bypassed_batches:int=0
const BACKOFF_BATCHES:int=8
func reset_selection():
	rejected_batches=0
	cooldown=0
func configure(g:RefCounted,c:Object,h:PackedFloat32Array,cells:int,step:float,o:Vector2,bounds:Array[AABB],complete:bool)->bool:
	ready=false
	reset_selection()
	if not complete or g==null or not g.allows_reuse() or not is_instance_valid(c) or not c.has_method("p5_test_batch"):return false
	if cells<1 or cells>2048 or h.size()!=(cells+1)*(cells+1) or not is_finite(step) or step<=0 or not o.is_finite():return false
	var new_mask:=PackedByteArray()
	new_mask.resize(cells*cells)
	for b in bounds:
		if not b.position.is_finite() or not b.end.is_finite() or not b.size.is_finite() or b.size.x<0 or b.size.y<0 or b.size.z<0:return false
		var low:Vector2=(Vector2(b.position.x,b.position.z)-o-Vector2.ONE*PAD)/step
		var high:Vector2=(Vector2(b.end.x,b.end.z)-o+Vector2.ONE*PAD)/step
		if not low.is_finite() or not high.is_finite():return false
		if high.x<0 or high.y<0 or low.x>=cells or low.y>=cells:continue
		var lo:=Vector2i(floori(clampf(low.x,0,cells-1)),floori(clampf(low.y,0,cells-1)))
		var hi:=Vector2i(floori(clampf(high.x,0,cells-1)),floori(clampf(high.y,0,cells-1)))
		for z in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):new_mask[z*cells+x]=1
	gate=g
	rev=g.revision
	api=c
	heights=h
	mask=new_mask
	n=cells
	spacing=step
	origin=o
	ready=true
	return true
func correction(contact:RefCounted,space:PhysicsDirectSpaceState3D,points:PackedVector3Array,anchor:float)->float:
	# Native batch only returns terrain height; never use for footfall RID,
	# support, camera, or arbitrary queries. Any rejected point uses the
	# original contact implementation (including offset retry and filters).
	var eligible:bool=ready and gate.allows_reuse() and gate.revision==rev and is_instance_valid(api) and points.size()<=256 and is_finite(anchor)
	if not eligible:
		reset_selection()
		fallback+=points.size()
		return contact.correction(space,points,anchor)
	if adaptive_enabled and cooldown>0:
		cooldown-=1
		bypassed_batches+=1
		fallback+=points.size()
		return contact.correction(space,points,anchor)
	var output:=PackedFloat32Array()
	var fast_before:int=fast
	if eligible:
		var queries:=PackedVector3Array()
		queries.resize(points.size())
		for i in range(points.size()):
			var p:=points[i]
			queries[i]=Vector3(p.x,anchor,p.z) if p.is_finite() else Vector3(NAN,anchor,NAN)
		output=api.p5_test_batch(heights,mask,n,spacing,origin,queries)
	var required:float=-INF
	var valid_batch:bool=output.size()==points.size()*4
	for i in range(points.size()):
		var p:=points[i]
		if valid_batch and p.is_finite() and is_finite(output[i*4]):
			fast+=1
			required=maxf(required,output[i*4]-p.y+.006)
		else:
			fallback+=1
			var hit:Dictionary=contact.sample(space,p,anchor,2)
			if not hit.is_empty():required=maxf(required,float(hit.position.y)-p.y+.006)
	if adaptive_enabled and points.size()>=8:
		if fast==fast_before:
			rejected_batches+=1
			if rejected_batches>=2:
				cooldown=BACKOFF_BATCHES
				rejected_batches=0
		else:
			rejected_batches=0
	return clampf(required,-.50,.65) if is_finite(required) else 0.0
