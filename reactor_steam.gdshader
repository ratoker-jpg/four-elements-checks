shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
// As steam.gdshader, for the chimneys of the reactor: near the mouth it carries the light of the plasma below.
// Soft round puff. Density reaches zero well inside the quad, so its border never shows.
instance uniform float fade = 0.;
instance uniform float age = 0.;
instance uniform float seed = 0.;
instance uniform vec4 faction : source_color = vec4(0.,.75,.86,1.);
instance uniform float near = 0.;      // to the blast: denser and hot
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
	vec3 c=mix(vec3(.40,.50,.56),vec3(.80,.84,.84),light)*sky_fill;
	float lit=(1.-smoothstep(.05,.75,age))*(.55+.45*near);
	ALBEDO=mix(c,mix(faction.rgb,vec3(1.25,.62,.16),near*.75)*(.45+.75*light),lit);
	ALPHA=clamp(body*fade*.46,0.,.62);
}
