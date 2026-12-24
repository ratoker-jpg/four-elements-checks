shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Torn fire and smoke of the reactor. A puff has no round edge: noise eats it from the rim, and fire that goes out breaks into rags
// instead of shrinking as a ball. INSTANCE_CUSTOM: colour, what is left of it; over 1 it burns by itself. The third axis of the
// instance carries its own number, so the rags of a puff stay the same while it lives.
global uniform vec3 sky_fill;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying flat vec4 tint;
varying flat float seed;
void vertex(){
	tint=INSTANCE_CUSTOM;
	seed=length(MODEL_MATRIX[2].xyz);
	MODELVIEW_MATRIX=mat4(vec4(length(MODEL_MATRIX[0].xyz),0.,0.,0.),vec4(0.,length(MODEL_MATRIX[1].xyz),0.,0.),vec4(0.,0.,1.,0.),MODELVIEW_MATRIX[3]);
}
void fragment(){
	vec2 p=UV*2.-1.;
	vec2 g=p*.21+vec2(seed*.37,seed*.71);
	float n=texture(grain,g).r*.60+texture(grain,g*2.9+.3).r*.40-.5;
	float r=length(p);
	float hot=smoothstep(.85,1.6,max(tint.r,max(tint.g,tint.b)));
	float body=1.-r+n*1.15;
	float cut=.14+hot*(1.-tint.a)*.62;
	float edge=smoothstep(cut,cut+mix(.40,.13,hot),body)*(1.-smoothstep(.84,1.,r));
	float deep=smoothstep(cut,cut+.62,body);
	vec3 smoke=tint.rgb*(.80-.30*p.y-.15*p.x+n*.55)*sky_fill;
	vec3 fire=tint.rgb*mix(vec3(.62,.34,.22),vec3(1.12,1.12,1.05),deep);
	ALBEDO=mix(smoke,fire,hot);
	ALPHA=edge*mix(tint.a,min(1.,tint.a*2.6),hot);
}
