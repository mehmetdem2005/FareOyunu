shader_type spatial;
render_mode cull_disabled,depth_draw_opaque,diffuse_burley,specular_schlick_ggx;
uniform bool river=false;
uniform sampler2D shore_height : filter_linear,repeat_disable;
uniform vec3 shallow : source_color=vec3(.08,.43,.39);
uniform vec3 deep : source_color=vec3(.015,.16,.25);
varying vec3 world;
float wave(vec2 p,float t) {
	return .085*sin(dot(p,vec2(.72,.34))*.48+t*1.55)+.045*sin(dot(p,vec2(-.21,.93))*.81-t*1.9)+.025*sin(dot(p,vec2(.91,-.42))*1.25+t*2.4);
}
void vertex() {
	vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float a=river?.12:1.;
	VERTEX.y+=wave(wp.xz,TIME)*a;
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment() {
	vec2 p=world.xz;
	float t=TIME;
	float k=river?.50:1.;
	float ph1=dot(p,vec2(.72,.34))*2.8+t*1.55;
	float ph2=dot(p,vec2(-.21,.93))*4.8-t*1.9;
	float ph3=river?UV.y*3.2-t*3.0:dot(p,vec2(.91,-.42))*8.4+t*2.4;
	vec2 bump=(vec2(.72,.34)*cos(ph1)*.17+vec2(-.21,.93)*cos(ph2)*.15+vec2(.91,-.42)*cos(ph3)*.08)*k;
	NORMAL_MAP=vec3(bump*.5+.5,1.);
	NORMAL_MAP_DEPTH=.65;
	float floor_h=-10.;
	if(all(greaterThanEqual(p,vec2(0.)))&&all(lessThan(p,vec2(512.)))) {
		floor_h=texture(shore_height,p/512.).r;
	}
	float depth=max(0.,world.y-floor_h);
	float foam=river?pow(abs(sin(UV.x*3.14159-1.5708)),10.)*(.35+.25*sin(ph3)): (1.-smoothstep(.12,.85,depth))*(.55+.35*sin(ph1+ph2));
	float ripples=.025*sin(ph3)*sin(ph2);
	ALBEDO=mix(shallow,deep,smoothstep(.2,6.,depth))+ripples;
	ALBEDO=mix(ALBEDO,vec3(.75,.87,.80),clamp(foam,0.,.85));
	ROUGHNESS=.23+clamp(foam,0.,.6);
	METALLIC=0.;
	SPECULAR=.5;
}
