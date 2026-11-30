@tool
extends RefCounted
# CPU apply-time candidate. No terrain mutation, no GPU uploads, no file writes.
# Input maps must already have validated, appropriate color-space mip chains.
const KEYS=["albedo","normal","roughness","height"]

static func _valid(im: Image, size: Vector2i, mips: int, bytes: int) -> bool:
	return im!=null and im.get_format()==Image.FORMAT_RGBA8 and im.get_size()==size and im.get_mipmap_count()==mips and im.get_data().size()==bytes

static func pack(base_a: Image, base_n: Image, replacements: Dictionary={}, settings: Dictionary={}) -> Dictionary:
	if base_a==null or base_n==null or base_a.is_empty():
		return {"ok":false,"reason":"missing base"}
	var size:=base_a.get_size()
	if size.x!=size.y or size.x<2 or size.x>1024 or (size.x&(size.x-1))!=0:
		return {"ok":false,"reason":"size"}
	var mips:=int(log(float(size.x))/log(2.0))
	var a:=base_a.get_data()
	var n:=base_n.get_data()
	if not _valid(base_a,size,mips,a.size()) or not _valid(base_n,size,mips,a.size()):
		return {"ok":false,"reason":"base format or mip chain"}
	for key in settings:
		if not key in ["albedo","normal","roughness","height","flip_green","invert_height","rough_multiplier"]:
			return {"ok":false,"reason":"unsupported setting"}
		if key!="rough_multiplier" and not settings[key] is bool:
			return {"ok":false,"reason":"setting type"}
	var multiplier: Variant=settings.get("rough_multiplier",1.0)
	if not (multiplier is int or multiplier is float) or not is_finite(float(multiplier)) or float(multiplier)<0.0 or float(multiplier)>2.0:
		return {"ok":false,"reason":"rough multiplier"}
	var src: Dictionary={}
	for key in replacements:
		if not key in KEYS or not replacements[key] is Image or not _valid(replacements[key],size,mips,a.size()):
			return {"ok":false,"reason":"replacement format or unsupported channel"}
		src[key]=replacements[key].get_data()
	var use_a:=bool(settings.get("albedo",true))
	var use_n:=bool(settings.get("normal",true))
	var use_r:=bool(settings.get("roughness",true))
	var use_h:=bool(settings.get("height",true))
	var flip:=bool(settings.get("flip_green",false))
	var invert:=bool(settings.get("invert_height",false))
	# Default is an exact byte copy, including authored mip levels.
	if not src.is_empty() or not use_a or not use_n or not use_r or not use_h or flip or invert or float(multiplier)!=1.0:
		var ra: PackedByteArray=src.get("albedo",PackedByteArray())
		var rn: PackedByteArray=src.get("normal",PackedByteArray())
		var rr: PackedByteArray=src.get("roughness",PackedByteArray())
		var rh: PackedByteArray=src.get("height",PackedByteArray())
		for i in range(0,a.size(),4):
			if not use_a:
				a[i]=188; a[i+1]=188; a[i+2]=188 # approx linear 0.5 encoded sRGB
			elif not ra.is_empty():
				a[i]=ra[i]; a[i+1]=ra[i+1]; a[i+2]=ra[i+2]
			if not use_h:
				a[i+3]=128
			else:
				if not rh.is_empty():
					a[i+3]=rh[i]
				if invert:
					a[i+3]=255-a[i+3]
			if not use_n:
				n[i]=128; n[i+1]=128; n[i+2]=255
			else:
				if not rn.is_empty():
					n[i]=rn[i]; n[i+1]=rn[i+1]; n[i+2]=rn[i+2]
				if flip:
					n[i+1]=255-n[i+1]
			if not use_r:
				n[i+3]=128
			else:
				if not rr.is_empty():
					n[i+3]=rr[i]
				n[i+3]=clampi(roundi(float(n[i+3])*float(multiplier)),0,255)
	var out_a:=Image.create_from_data(size.x,size.y,true,Image.FORMAT_RGBA8,a)
	var out_n:=Image.create_from_data(size.x,size.y,true,Image.FORMAT_RGBA8,n)
	if not _valid(out_a,size,mips,a.size()) or not _valid(out_n,size,mips,n.size()):
		return {"ok":false,"reason":"output validation"}
	return {"ok":true,"albedo_height":out_a,"normal_roughness":out_n}
