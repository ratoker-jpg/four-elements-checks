shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
uniform float clock;
varying float age;
varying float seed;
varying flat int kind;

void vertex(){
 float life=max(.001,INSTANCE_CUSTOM.y);
 float t=clamp(clock-INSTANCE_CUSTOM.x,0.,life);
 age=t/life;
 kind=int(INSTANCE_CUSTOM.w);
 seed=fract(INSTANCE_CUSTOM.w);
 // Z stores displacement or launch velocity, X stores the wake tangent.
 vec3 center=MODEL_MATRIX[3].xyz;
 vec3 v=MODEL_MATRIX[2].xyz;
 float size=INSTANCE_CUSTOM.z;
 if(kind==0){
  center+=v*(age*(1.6-.6*age));
  size*=.62+age*1.65;
 }else if(kind<=2){
  center+=v*t;
  center.y-=4.9*t*t;
  size*=1.-.55*age;
 }else if(kind<6){
  center+=v*age;
  size*=.55+age*1.5;
 }
 if(kind>=3){
  vec3 axis=MODEL_MATRIX[0].xyz;
  vec3 side=cross(axis,vec3(0.,1.,0.));
  MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(axis,0.),vec4(side,0.),vec4(0.,1.,0.,0.),vec4(center,1.));
  if(kind==3) VERTEX.y*=.44;
  if(kind==5){
   VERTEX.y*=.66;
   VERTEX.z=.41*(1.-age)*(1.-abs(UV.x*2.-1.));
  }
 }else{
  MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],vec4(center,1.));
  if(kind==1){
   vec2 vel=(VIEW_MATRIX*vec4(v-vec3(0.,9.8*t,0.),0.)).xy;
   vec2 tangent=normalize(vel+vec2(.0001));
   VERTEX.xy=mat2(vec2(tangent.y,-tangent.x),tangent)*vec2(VERTEX.x*.66,VERTEX.y*(1.4+.42*length(vel)));
  }
 }
 VERTEX.xy*=size;
 if(age>=1.) VERTEX=vec3(0.);
}
float hash(vec2 p){
	vec3 q = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2d(vec2 p){
	vec2 i=floor(p), u=fract(p);
	u=u*u*(3.0-2.0*u);
	return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),u.x),u.y);
}
void fragment(){
	vec2 p = UV*2.0-1.0;
	ALBEDO = COLOR.rgb;
	if(kind==0) {
		vec2 q = p*2.4+seed*57.0+vec2(0.0,age);
		float n = noise2d(q)*.65+noise2d(q*2.7)*.35;
		ALPHA = (1.0-smoothstep(.02,1.0,dot(p,p)+.52*(.5-n)))*(.34+.46*n)*(1.0-age)*smoothstep(0.0,.07,age);
	}
 else if(kind<=2){
  float r=length(vec2(p.x*(1.-.33*p.y),p.y));
  ALPHA=(1.-smoothstep(.68,.96,r))*smoothstep(0.,.09,age)*(1.-smoothstep(.6,1.,age));
  if(kind==1){
   ALPHA*=.62;
   ALBEDO=mix(COLOR.rgb,vec3(.65,.94,1.),.52);
   ALBEDO=mix(ALBEDO,vec3(.69,.82,.79),.84*(1.-smoothstep(.15,.55,length(p+vec2(.17,.21)))));
  }
 }else if(kind==6){
		// a floe of ice: a flat many-sided plate with a light rim
		float a=atan(p.y,p.x)+seed*6.28;
		float r=length(p)*(1.+.22*cos(a*5.)+.14*cos(a*3.+seed*11.));
		ALPHA=(1.-smoothstep(.82,.9,r))*smoothstep(0.,.12,age)*(1.-smoothstep(.65,1.,age))*.95;
		ALBEDO=mix(COLOR.rgb*vec3(.82,.93,1.),vec3(1.),smoothstep(.5,.75,r));
 }else{
  float r=length(p)+.12*(noise2d(p*4.+seed*21.)-.5);
  float ring=1.-smoothstep(.02,kind==4?.09:.26,abs(r-.67));
  if(kind==5) ring=max(ring,.66*(1.-smoothstep(.48,.88,r)));
  ALPHA=ring*smoothstep(0.,.1,age)*(1.-age)*(kind==4?.38:.77);
 }
 ALBEDO*=sky_fill;
}
