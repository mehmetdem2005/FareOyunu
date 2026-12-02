extends RefCounted

const P7_MODES := ["k4","p7_no_tex","p7_unlit","p7_both"]
const VSYNC_ENABLED := 1
const HEIGHT := "textureGrad(_texture_array_albedo,vec3(tuv,0.0),dx,dy).a"
const COLOR := "textureGrad(_texture_array_albedo,vec3(uvp,0.0),dx,dy).rgb"
const SURFACE := "textureGrad(raw_surface,uvp,dx,dy)"
const END := "SPECULAR = 0.5;"

static func anchor_ok(anchor: Dictionary, row: Dictionary) -> bool:
	return not anchor.is_empty() and row.get("start",{})==anchor and row.get("end",{})==anchor and not row.get("changed",true)

static func requested_vsync(android: bool, saved: int) -> int:
	return VSYNC_ENABLED if android else saved

static func variants(base: String) -> Dictionary:
	if base.count("render_mode ")!=1 or base.count(HEIGHT)!=1 or base.count(COLOR)!=1 or base.count(SURFACE)!=1 or base.count(END)!=1:
		return {}
	# Read every packed channel in the unlit color so the optimizer cannot
	# discard the packed fetch when lighting stops consuming it.
	const SHOW_SURFACE := "\n\tALBEDO = mix(ALBEDO,vec3(surface.r,surface.g,0.5*(surface.b+surface.a)),0.125);"
	var no_tex := base.replace(HEIGHT,"p7_height_constant").replace(COLOR,"p7_albedo_constant").replace(SURFACE,"p7_surface_constant")
	no_tex=no_tex.replace("void fragment() {","uniform vec3 p7_albedo_constant = vec3(0.24,0.30,0.12);\nuniform vec4 p7_surface_constant = vec4(.5,.5,.85,.72);\nuniform float p7_height_constant = 0.6;\nvoid fragment() {")
	return {
		"p7_no_tex":no_tex,
		"p7_unlit": base.replace("render_mode ","render_mode unshaded,").replace(END,END+SHOW_SURFACE),
		"p7_both":no_tex.replace("render_mode ","render_mode unshaded,").replace(END,END+SHOW_SURFACE),
	}
