shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
// Soft puff turned to the camera. It fades out near the ground, so no hard cut is seen there.
instance uniform float age = 0.;
instance uniform float seed = 0.;
instance uniform float floor_y = 0.;
varying float high;
float hash(vec2 p){
	// whole numbers only: a float hash may round differently in two neighbouring cells and leave straight seams
	uvec2 q=uvec2(ivec2(p))*uvec2(1597334673u,3812015801u);
	uint h=(q.x^q.y)*1597334673u;
	return float((h^(h>>15u))&0xffffu)/65535.;
}
float n(vec2 p){vec2 i=floor(p),u=smoothstep(vec2(0),vec2(1),fract(p));return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);}
void vertex(){
	float s=length(MODEL_MATRIX[0].xyz);
	vec3 w=MODEL_MATRIX[3].xyz+(INV_VIEW_MATRIX[0].xyz*VERTEX.x+INV_VIEW_MATRIX[1].xyz*VERTEX.y)*s;
	high=w.y-floor_y;
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(w,1.);
}
void fragment(){
	vec2 p=UV*2.-1.;
	float d=length(p)+(n(p*1.8+seed*7.)-.5)*.5;
	float a=1.-smoothstep(.15,.9,d);
	a*=smoothstep(0.,.18,age)*(1.-smoothstep(.35,1.,age))*smoothstep(-.1,.45,high);
	ALBEDO=mix(vec3(.50,.38,.23),vec3(.66,.54,.37),n(p*1.3+seed*3.))*sky_fill;
	ALPHA=a*.42;
}
