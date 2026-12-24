shader_type spatial;
// What lies on the ground under a shot, a stream, a beam and a column of smoke: a shadow or a patch of light (vfx/under.gd).
// Instance: x half its length, y its way over its life, z half its width, all in the world. CUSTOM: born, life, kind, softness.
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
global uniform float vfx_time;
global uniform float sky_night;
varying float age;
varying flat int kind;
varying flat float soft;
varying vec3 at;
varying vec2 q;
varying flat float own;
float hash(vec2 p){
	vec3 v=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float n2(vec2 p){
	vec2 i=floor(p),u=fract(p);
	u=u*u*(3.-2.*u);
	return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),u.x),u.y);
}
void vertex(){
	age=(vfx_time-INSTANCE_CUSTOM.x)/max(INSTANCE_CUSTOM.y,.001);
	kind=int(INSTANCE_CUSTOM.z);
	soft=INSTANCE_CUSTOM.w;
	q=UV*2.-1.;
	own=fract(MODEL_MATRIX[3].x*.37+MODEL_MATRIX[3].z*.73);
	at=MODEL_MATRIX[3].xyz+MODEL_MATRIX[1].xyz*clamp(age,0.,1.)+MODEL_MATRIX[0].xyz*q.x+MODEL_MATRIX[2].xyz*q.y;
	MODELVIEW_MATRIX=VIEW_MATRIX;
	MODELVIEW_MATRIX[3].z+=.30;      // uneven ground must not cut it
	VERTEX=at+vec3(0.,.05,0.);
	if(age<0.||age>=1.) VERTEX=vec3(0.);
}
void fragment(){
	float r=length(q);
	// pieces of a strip overlap by half, in length and in time: two neighbours always make one
	float strip=max(0.,1.-abs(q.x))*(1.-abs(age*2.-1.));
	float across=max(0.,1.-q.y*q.y);
	float a;
	bool light=kind>=1&&kind<=3||kind==6;
	if(kind==0) a=(1.-smoothstep(mix(.50,.05,soft),1.,r))*mix(1.,.50,soft);
	else if(kind==1) a=pow(max(0.,1.-r),1.7)*1.5;
	else if(kind==2) a=max(0.,1.-abs(q.x))*pow(across,3.)*pow(1.-age,2.);
	else if(kind==3) a=strip*across*across*mix(1.,.55+.9*n2(at.xz*.55+vec2(vfx_time*7.,-vfx_time*5.)),soft);
	else if(kind==4) a=strip*pow(across,1.3)*(.62+.70*n2(at.xz*.85-vec2(vfx_time*2.2)));
	else if(kind==6) a=pow(max(0.,1.-r),1.25)*(1.-abs(age*2.-1.))*(.55+.90*n2(vec2(own*7.,vfx_time*6.)));
	else a=pow(max(0.,1.-r*r),1.6)*(1.-abs(age*2.-1.))*(.60+.75*n2(at.xz*.42-vec2(.55,.20)*vfx_time));
	a*=COLOR.a;
	if(light){
		// a thin layer of something very bright: it adds to the ground and never paints it over. The dark ground of night needs less
		ALBEDO=COLOR.rgb*5.;
		ALPHA=clamp(a*mix(.040,.030,sky_night),0.,.12);
	}else{
		ALBEDO=COLOR.rgb;
		ALPHA=clamp(a*mix(1.,.38,sky_night),0.,.75);
	}
}
