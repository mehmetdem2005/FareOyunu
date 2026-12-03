extends SceneTree
const OCC=preload("res://gameplay/terrain_occlusion.gd")
func _initialize():call_deferred("run")
func run():
	# Exhaust adjacent-grid parity and all four snapped world phases.
	for scale in [2,4,8,16,32]:
		for phase in range(4):
			for parity in range(2):
				var a:float=float(phase);var b:float=a+1.0
				var aa:float=a-float(parity)*round((fposmod(a*.25,1.0)-.5)*4.0)
				var bb:float=b-float(1-parity)*round((fposmod(b*.25,1.0)-.5)*4.0)
				assert((maxf(maxf(a,b),maxf(aa,bb))-minf(minf(a,b),minf(aa,bb)))*scale+1.0<OCC.PAD*OCC.BLOCK)
	var m:=PackedFloat32Array();m.resize(OCC.GRID*OCC.GRID);m.fill(50.0)
	var o=OCC.build(m);assert(o!=null)
	assert(o.indices.size()/3==2*(OCC.GRID-2*OCC.PAD)*(OCC.GRID-2*OCC.PAD))
	for v:Vector3 in o.vertices:assert(v.y==48.0)
	m[24*OCC.GRID+24]=-INF
	assert(not is_finite(OCC.safe_height(m,24,24)))
	assert(not is_finite(OCC.safe_height(m,17,17)))
	assert(OCC.safe_height(m,16,16)==48.0)
	var o2=OCC.build(m);assert(o2.indices.size()<o.indices.size())
	m.fill(-1.0);assert(OCC.build(m)==null)
	print("OCCLUSION_POLICY_PASS conservative minima, hole exclusion, empty fallback")
	quit()
