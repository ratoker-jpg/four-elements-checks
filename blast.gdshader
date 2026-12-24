shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// Smoke and dust are grey and take the hour of the match; flame is coloured or white-hot and burns by itself.
global uniform vec3 sky_fill;
vec3 by_hour(vec3 c){
	float top=max(c.r,max(c.g,c.b)),low=min(c.r,min(c.g,c.b));
	return c*mix(sky_fill,vec3(1.),max(smoothstep(.22,.55,(top-low)/max(top,.001)),smoothstep(.85,1.15,top)));
}
varying vec4 tint;
varying flat float own;
float hash(vec2 p){
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float n2(vec2 p){
	vec2 i=floor(p),u=fract(p);
	u=u*u*(3.-2.*u);
	return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),u.x),u.y);
}
void vertex(){
	tint=INSTANCE_CUSTOM;
	own=float(INSTANCE_ID)*7.31;
	MODELVIEW_MATRIX=mat4(vec4(length(MODEL_MATRIX[0].xyz),0.,0.,0.),vec4(0.,length(MODEL_MATRIX[1].xyz),0.,0.),vec4(0.,0.,1.,0.),MODELVIEW_MATRIX[3]);
}
void fragment(){
	vec2 p=UV*2.-1.;
	// a rolling ball with a torn edge: lobes bulge and tear off as it thins out, dark folds between the hot ones
	float left=clamp(tint.a,0.,1.);
	float big=n2(p*1.7+own+vec2(0.,-1.6*left)),small=n2(p*4.6+own*1.7+vec2(0.,-3.*left));
	float n=big*.62+small*.38;
	float r=length(p)*(1.+.95*(1.-left*.55)*(.62-n));
	float light=.86-.24*p.y-.12*p.x-.20*r*r+.75*(n-.5);
	ALBEDO=tint.rgb*max(light,.12);
	// what burns is darker and redder in its folds
	float hot=smoothstep(.55,1.2,tint.r);
	ALBEDO=mix(ALBEDO,ALBEDO*vec3(.55,.24,.12),hot*(1.-smoothstep(.30,.52,n)));
	ALBEDO=by_hour(ALBEDO);
	ALPHA=min(1.,tint.a*1.15)*(1.-smoothstep(.66,.92,r));
}
