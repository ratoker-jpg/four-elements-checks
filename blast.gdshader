shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// Smoke and dust are grey and take the hour of the match; flame is coloured or white-hot and burns by itself.
global uniform vec3 sky_fill;
vec3 by_hour(vec3 c){
	float top=max(c.r,max(c.g,c.b)),low=min(c.r,min(c.g,c.b));
	return c*mix(sky_fill,vec3(1.),max(smoothstep(.22,.55,(top-low)/max(top,.001)),smoothstep(.85,1.15,top)));
}
varying vec4 tint;
void vertex(){
	tint=INSTANCE_CUSTOM;
	MODELVIEW_MATRIX=mat4(vec4(length(MODEL_MATRIX[0].xyz),0.,0.,0.),vec4(0.,length(MODEL_MATRIX[1].xyz),0.,0.),vec4(0.,0.,1.,0.),MODELVIEW_MATRIX[3]);
}
void fragment(){
	vec2 p=UV*2.-1.;
	float a=atan(p.y,p.x);
	float r=length(p)*(1.+.035*cos(7.*a)+.022*sin(4.*a));
	float light=.8-.28*p.y-.14*p.x-.21*r*r;
	ALBEDO=tint.rgb*mix(light,floor(light*6.)/6.,.32);
	ALBEDO=by_hour(ALBEDO);
	ALPHA=tint.a*(1.-smoothstep(.79,1.,r));
}