shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_always,shadows_disabled,cull_disabled,fog_disabled;
// The heart of the pillar of light (beam.gdshader is the glow round it). It leaves its depth, as the sign does: the fog of war then
// judges it by the place it stands on, which everybody knows, and does not cut it off over ground nobody has seen.
instance uniform vec4 hue : source_color = vec4(.80,.92,1.,1.);
instance uniform float power = 1.;
uniform float tall = 46.;
uniform float wide = .17;
void vertex(){
	float metre=PROJECTION_MATRIX[1][1]*.5*1080.;        // dots in a metre, the camera has no perspective
	float up=UV.y<.5?1.:0.;
	float w=max(wide,2.2/metre)*mix(1.,.35,up);           // it runs out to a point instead of fading: what is faint leaves no depth worth having
	vec3 o=MODEL_MATRIX[3].xyz+vec3(0.,up*tall,0.)+INV_VIEW_MATRIX[0].xyz*(UV.x-.5)*2.*w;
	o-=INV_VIEW_MATRIX[2].xyz*3.;                          // behind the sign and the lantern: it must not cross them out
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(o,1.);
}
void fragment(){
	float y=clamp(1.-UV.y,0.,1.);
	ALBEDO=mix(hue.rgb,vec3(1.),.28)*(.55+.75*power);
	ALPHA=mix(.92,.62,y);
}
