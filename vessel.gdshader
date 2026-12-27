shader_type spatial;
render_mode unshaded,cull_back,depth_draw_never,shadows_disabled;
instance uniform float energy = 0.;
void fragment(){
	vec3 n=normalize(NORMAL);
	float face=clamp(dot(n,normalize(VIEW)),0.,1.);
	float edge=1.-face;
	// two thin upright glints that stay with the viewer
	float glint=smoothstep(.035,.012,abs(n.x+.70))*.42+smoothstep(.018,.006,abs(n.x+.60))*.22+smoothstep(.03,.01,abs(n.x-.78))*.18;
	vec3 tint=mix(vec3(.085,.105,.115),vec3(.20,.235,.25),clamp(energy,0.,1.));
	ALBEDO=mix(tint,vec3(.78,.83,.85),clamp(glint,0.,1.));
	ALPHA=clamp(.035+.50*edge*edge*edge+glint,0.,.8);
}
