shader_type spatial;
// Faceted stone and masonry. The clamp matters: with MSAA the vertex colour is extrapolated past a silhouette edge
// and a negative value turns into a black dot.
#ifdef HAZE
// country beyond the map fades into the sky colour; switched on only in the materials of apron.gd
uniform vec4 haze_box=vec4(0.,0.,1e6,1e6);
uniform vec3 haze:source_color=vec3(.616,.718,.788);
float haze_at(vec2 p){return haze_box.z>1e5?0.:smoothstep(6.,56.,length(max(abs(p-haze_box.xy)-haze_box.zw,vec2(0.))));}
#endif
// The face of a rock baked from beds, flats and cracks (rts/nature, layer 3). A facet is flat, so one look along its own plane is enough.
uniform sampler2DArray coat : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float nature=0.;
uniform float mossy=1.;          // masonry: nothing grows on a bridge that is driven over
uniform float cover=0.;          // snow, sand or ash on what looks up
uniform float worn=1.;           // how deep the beds and cracks go
uniform vec3 moss_deep=vec3(.085,.150,.016);
uniform vec3 moss_light=vec3(.300,.400,.060);
varying vec3 world;
varying vec3 facing;
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	facing=normalize(mat3(MODEL_MATRIX)*NORMAL);
}
void fragment(){
	vec3 c=clamp(COLOR.rgb,vec3(.015),vec3(.86));
	ALBEDO=mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(.04045,c));
	if(nature>.5){
		vec3 f=normalize(facing);
		vec3 side=normalize(abs(f.y)>.94?vec3(1.,0.,0.):vec3(f.z,0.,-f.x));
		vec3 fall=cross(side,f);
		fall*=fall.y>0.?-1.:1.;
		vec3 own=fract(sin(floor(f*9.+.5)*vec3(12.99,78.23,37.72))*437.58);     // neighbours do not go on with the same bed
		vec4 q=texture(coat,vec3(vec2(dot(world,side),dot(world,fall))/6.4+own.xy*.35+own.z*.2,3.));
		ALBEDO*=mix(vec3(1.),mix(vec3(.46,.45,.49),vec3(1.52,1.50,1.45),smoothstep(.02,.98,q.b)),worn);
		vec3 bend=(side*(q.r*2.-1.)+fall*(q.g*2.-1.))*.62*worn;
		// moss sits on what looks up and creeps down the cracks
		float damp=smoothstep(.30,.80,f.y+(1.-q.a)*.42-.18+.22*sin(world.x*.9+sin(world.z*.7)*1.7));
		float moss=mossy*smoothstep(.55,.63,damp*.9+(texture(coat,vec3(world.xz/7.,0.)).a-.5)*.34);
		ALBEDO=mix(ALBEDO,mix(moss_deep,moss_light,q.b*.55+.25*clamp(f.y,0.,1.)),moss*.88);
		float cap=cover*smoothstep(.56,.66,f.y+(q.a-.5)*.10);
		ALBEDO=mix(ALBEDO,ALBEDO*vec3(.74,.78,.88),cover*(1.-cap)*smoothstep(.20,.50,f.y));
		ALBEDO=mix(ALBEDO,mix(moss_deep,moss_light,.35+.55*q.b),cap);
		moss=max(moss,cap);
		NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(bend,0.)).xyz*(1.-.5*moss));
	}
	ROUGHNESS=1.;
	SPECULAR=0.;
#ifdef HAZE
	float far_off=haze_at((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xz);
	ALBEDO*=1.-far_off;
	EMISSION=haze*far_off;
#endif
}
