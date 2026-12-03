extends RefCounted

const FADE := "float fade = 1.0-smoothstep(0.01,0.08,max(length(dx),length(dy)));"
const FAST_FADE := "float rho2 = max(dot(dx,dx),dot(dy,dy));\n\tfloat fade = rho2 >= 0.00642 ? 0.0 : 1.0-smoothstep(0.01,0.08,sqrt(rho2));"
const HEIGHT := "textureGrad(_texture_array_albedo,vec3(tuv,0.0),dx,dy).a"
const SURFACE := "uniform highp sampler2D raw_surface : filter_linear_mipmap_anisotropic, repeat_enable;"

static func variants(base: String) -> Dictionary:
	if base.count(FADE)!=1 or base.count(HEIGHT)!=1 or base.count(SURFACE)!=1:
		return {}
	var math := base.replace(FADE,FAST_FADE)
	return {
		"p6_math": math,
		"p6_height_r8": math.replace(SURFACE,SURFACE+"\nuniform highp sampler2D p6_height : filter_linear_mipmap_anisotropic, repeat_enable;").replace(HEIGHT,"textureGrad(p6_height,tuv,dx,dy).r"),
		"p6_surface_filter": math.replace(SURFACE,SURFACE.replace("filter_linear_mipmap_anisotropic","filter_linear_mipmap")),
	}

static func extract_alpha_rgba8(bytes: PackedByteArray) -> PackedByteArray:
	var alpha := PackedByteArray()
	if bytes.is_empty() or bytes.size()%4!=0:
		return alpha
	alpha.resize(bytes.size() >> 2)
	for i in alpha.size():
		alpha[i]=bytes[(i<<2)+3]
	return alpha
