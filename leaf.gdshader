shader_type spatial;
// Roots stand still, the top sways a little.
uniform float time;
void vertex(){
	float k=.0011*VERTEX.y*VERTEX.y;
	float a=MODEL_MATRIX[3].x*.31+MODEL_MATRIX[3].z*.23;
	VERTEX.x+=k*sin(time*1.5+a);
	VERTEX.z+=k*.6*sin(time*1.1+a*1.7);
}
#ifdef HAZE
// country beyond the map fades into the sky colour; switched on only in the materials of apron.gd
uniform vec4 haze_box=vec4(0.,0.,1e6,1e6);
uniform vec3 haze:source_color=vec3(.616,.718,.788);
float haze_at(vec2 p){return haze_box.z>1e5?0.:smoothstep(6.,56.,length(max(abs(p-haze_box.xy)-haze_box.zw,vec2(0.))));}
#endif
void fragment(){
	ALBEDO=pow(clamp(COLOR.rgb,0.,1.),vec3(2.2));
	ROUGHNESS=1.;
	SPECULAR=0.;
#ifdef HAZE
	float far_off=haze_at((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xz);
	ALBEDO*=1.-far_off;
	EMISSION=haze*far_off;
#endif
}
