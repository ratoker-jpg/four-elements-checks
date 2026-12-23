shader_type spatial;
// Faceted stone and masonry. The clamp matters: with MSAA the vertex colour is extrapolated past a silhouette edge
// and a negative value turns into a black dot.
#ifdef HAZE
// country beyond the map fades into the sky colour; switched on only in the materials of apron.gd
uniform vec4 haze_box=vec4(0.,0.,1e6,1e6);
uniform vec3 haze:source_color=vec3(.616,.718,.788);
float haze_at(vec2 p){return haze_box.z>1e5?0.:smoothstep(6.,56.,length(max(abs(p-haze_box.xy)-haze_box.zw,vec2(0.))));}
#endif
void fragment(){
	vec3 c=clamp(COLOR.rgb,vec3(.015),vec3(.86));
	ALBEDO=mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(.04045,c));
	ROUGHNESS=1.;
	SPECULAR=0.;
#ifdef HAZE
	float far_off=haze_at((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xz);
	ALBEDO*=1.-far_off;
	EMISSION=haze*far_off;
#endif
}
