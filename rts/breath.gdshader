shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
// Quick warm puffs of a building that is being driven. INSTANCE_CUSTOM.x: its own moment.
global uniform vec3 sky_fill;
instance uniform float power = 0.;
varying float age;
void vertex(){
	age=fract(TIME/1.25+INSTANCE_CUSTOM.x);
	vec3 at=(MODEL_MATRIX*vec4(0.,1.7*age,0.,1.)).xyz;
	float size=.55+1.15*sqrt(age);
	mat4 m=mat4(vec4(size,0.,0.,0.),vec4(0.,size,0.,0.),vec4(0.,0.,1.,0.),VIEW_MATRIX*vec4(at,1.));
	m[3].z+=1.4;
	MODELVIEW_MATRIX=m;
}
void fragment(){
	vec2 v=UV*2.-1.;
	float body=1.-smoothstep(.05,.95,length(v));
	ALBEDO=mix(vec3(1.05,.58,.22),vec3(.82,.76,.70)*sky_fill,smoothstep(0.,.45,age));
	ALPHA=body*body*.62*power*smoothstep(0.,.12,age)*(1.-smoothstep(.45,1.,age));
}
