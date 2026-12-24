shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,shadows_disabled,cull_disabled;
// Warm light of a lamp on the ground before a house (structure.gd, lay_pools).
instance uniform float power = 0.;
void fragment(){
	float d=1.-smoothstep(0.,1.,length(UV));
	ALBEDO=vec3(.50,.27,.085)*d*d*power*.62;
}
