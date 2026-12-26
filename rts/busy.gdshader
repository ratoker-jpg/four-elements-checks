shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,cull_disabled,shadows_disabled,fog_disabled;
// The frame of a building that is being changed: a beam and a sheet of light under it.
instance uniform vec4 faction : source_color = vec4(0.,.75,.86,1.);
void fragment(){
	float sheet=step(.5,UV.x);
	float fade=pow(1.-UV.y,2.);
	float slow=.85+.15*sin(TIME*1.6);
	ALBEDO=mix(faction.rgb*.62+vec3(.03),faction.rgb*.24*fade*slow,sheet);
}
