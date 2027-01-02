shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
// rts/dressing/landmarks.gd: the soft round puff of steam.gdshader with colours of its own, white over water and dark over fire.
uniform vec3 low_ink=vec3(.55,.60,.63);
uniform vec3 high_ink=vec3(.90,.92,.92);
uniform float most=.42;
instance uniform float fade = 0.;
instance uniform float age = 0.;
instance uniform float seed = 0.;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
void vertex(){
	mat4 m=mat4(vec4(length(MODEL_MATRIX[0].xyz),0.,0.,0.),vec4(0.,length(MODEL_MATRIX[1].xyz),0.,0.),vec4(0.,0.,1.,0.),VIEW_MATRIX*MODEL_MATRIX[3]);
	m[3].z+=1.6;  // in front of its own chimney rim: no cut line where the quad meets the ring
	MODELVIEW_MATRIX=m;
}
void fragment(){
	vec2 v=UV*2.-1.;
	float r=length(v);
	vec2 p=v*.16+vec2(seed*.137,seed*.081-age*.10);
	float n=texture(grain,p).r*.7+texture(grain,p*2.3+.31).r*.3;
	float body=1.-smoothstep(.12,.92,r+(n-.5)*.62);
	body*=1.-smoothstep(.72,.96,r);
	// lit from the upper left, bluish on the far side
	float light=clamp(.55-.32*v.x*.6-.42*v.y+(n-.5)*.7,0.,1.);
	ALBEDO=mix(low_ink,high_ink,light)*sky_fill;
	ALPHA=clamp(body*fade*.34,0.,most);
}
