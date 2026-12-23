shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Glass of a head lamp: a small spark turned to the camera, brighter when it looks at us.
varying float shine;
void vertex(){
	vec3 out_of=normalize((MODEL_MATRIX*vec4(0.,0.,-1.,0.)).xyz);
	float facing=dot(out_of,INV_VIEW_MATRIX[2].xyz);
	shine=smoothstep(-.35,.75,facing)*COLOR.a;
	vec3 at=MODEL_MATRIX[3].xyz+INV_VIEW_MATRIX[2].xyz*.25;
	at+=(INV_VIEW_MATRIX[0].xyz*VERTEX.x+INV_VIEW_MATRIX[1].xyz*VERTEX.y)*mix(.35,.85,shine);
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(at,1.);
}
void fragment(){
	float r=length(UV*2.-1.);
	float core=1.-smoothstep(.10,.32,r);
	float halo=pow(max(0.,1.-r),2.6);
	ALBEDO=mix(COLOR.rgb,vec3(1.),core*.6)*(core*1.5+halo*.55)*shine;
}
