extends RefCounted
## Experimental mathematical reader of already validated P6 payload.
## Not wired to live contact. Engine diagonal and transform need certification.
static func cell(heights:PackedFloat32Array,n:int,x:int,z:int,u:float,v:float,spacing:float,diagonal:int)->Dictionary:
	if n<1 or x<0 or z<0 or x>=n or z>=n or heights.size()!=(n+1)*(n+1):return {}
	if not is_finite(u) or not is_finite(v) or not is_finite(spacing) or spacing<=0:return {}
	if u<=.0001 or v<=.0001 or u>=.9999 or v>=.9999:return {}
	var a:float=heights[n-z+x*(n+1)]
	var b:float=heights[n-z+(x+1)*(n+1)]
	var c:float=heights[n-z-1+x*(n+1)]
	var d:float=heights[n-z-1+(x+1)*(n+1)]
	if not is_finite(a) or not is_finite(b) or not is_finite(c) or not is_finite(d):return {}
	var h:float
	var dx:float
	var dz:float
	if diagonal==0:
		if absf(u-v)<.0001:return {}
		if u>v:
			dx=b-a
			dz=d-b
		else:
			dx=d-c
			dz=c-a
		h=a+u*dx+v*dz
	elif diagonal==1:
		if absf(u+v-1)<.0001:return {}
		if u+v<1:
			dx=b-a
			dz=c-a
			h=a+u*dx+v*dz
		else:
			dx=d-c
			dz=d-b
			h=d+(u-1)*dx+(v-1)*dz
	else:return {}
	return {"height":h,"normal":Vector3(-dx/spacing,1,-dz/spacing).normalized()}
