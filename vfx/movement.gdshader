shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
uniform float clock;
varying float age;
varying float seed;
varying flat int kind;
varying flat float glow;   // of a column of smoke: how much fire is under it
// The wind of the match: smoke goes where the crowns lean.
const vec3 WIND=vec3(.85,0.,.30);
varying float high;      // of a puff over the place it was born at: it melts into the ground, no line cuts it

void vertex(){
 float life=max(.001,INSTANCE_CUSTOM.y);
 float t=clamp(clock-INSTANCE_CUSTOM.x,0.,life);
 age=t/life;
 kind=int(INSTANCE_CUSTOM.w);
 seed=fract(INSTANCE_CUSTOM.w);
 glow=length(MODEL_MATRIX[0].xyz)-1.;
 // Z stores displacement or launch velocity, X stores the wake tangent.
 vec3 center=MODEL_MATRIX[3].xyz;
 vec3 v=MODEL_MATRIX[2].xyz;
 float size=INSTANCE_CUSTOM.z;
 if(kind==0){
  center+=v*(age*(1.6-.6*age));
  size*=.62+age*1.65;
 }else if(kind<=2||kind==7){
  center+=v*t;
  center.y-=4.9*t*t;
  size*=1.-.55*age;
 }else if(kind<6){
  center+=v*age;
  size*=.55+age*1.5;
 }else if(kind==8){
  center+=v*age;
  size*=.22+.78*sqrt(age);
 }else if(kind==12){
  center+=v*age+WIND*life*age*age*.35;
 }else if(kind==9){
  center+=v*(age*(1.7-.7*age))+WIND*life*age*age*.9;
  size*=.45+1.15*sqrt(age);
 }else if(kind==13){
  // one column: every ball goes the same way, only later; narrow at the fire, wide and slow above
  center+=v*(age*(1.45-.45*age))+WIND*life*age*age*1.05;
  size*=.50+1.55*pow(age,.8);
 }
 if((kind>=3&&kind<=6)||kind==8||kind==11){
  vec3 axis=MODEL_MATRIX[0].xyz;
  vec3 side=cross(axis,vec3(0.,1.,0.));
  MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(axis,0.),vec4(side,0.),vec4(0.,1.,0.,0.),vec4(center,1.));
  if(kind==3) VERTEX.y*=.44;
  if(kind==8||kind==11) MODELVIEW_MATRIX[3].z+=.55;      // uneven ground must not cut it
  if(kind==5){
   VERTEX.y*=.66;
   VERTEX.z=.41*(1.-age)*(1.-abs(UV.x*2.-1.));
  }
 }else{
  MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],vec4(center,1.));
  if(kind==1||kind==7){
   vec2 vel=(VIEW_MATRIX*vec4(v-vec3(0.,9.8*t,0.),0.)).xy;
   vec2 tangent=normalize(vel+vec2(.0001));
   VERTEX.xy=mat2(vec2(tangent.y,-tangent.x),tangent)*vec2(VERTEX.x*.66,VERTEX.y*(kind==7?1.8+1.05*length(vel):1.4+.42*length(vel)));
  }
  // a tongue of flame stands on its foot, is drawn up and torn off
  if(kind==12) VERTEX=vec3(VERTEX.x*(1.05-.35*age),(VERTEX.y+.40)*(.62+.80*age),0.);
  // a jet of water stands on its foot: up at once, then it sinks into itself
  if(kind==10) VERTEX=vec3(VERTEX.x*(.42+.22*age),(VERTEX.y+.5)*sin(min(1.,age*1.25+.12)*3.14159),0.);
 }
 VERTEX.xy*=size;
 high=(COLOR.a<1.||kind>8)?1.:center.y+INV_VIEW_MATRIX[1].y*VERTEX.y-MODEL_MATRIX[3].y+.14;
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
		ALPHA = (1.0-smoothstep(.02,1.0,dot(p,p)+.52*(.5-n)))*(.34+.46*n)*(1.0-age)*smoothstep(0.0,.07,age)*smoothstep(0.,.42,high);
	}
 else if(kind<=2){
  float r=length(vec2(p.x*(1.-.33*p.y),p.y));
  if(kind==2&&COLOR.a<1.){
   // a torn tuft: blades out of a clot of earth
   float turn=seed*6.28+age*(5.*seed-2.5);
   vec2 q=mat2(vec2(cos(turn),sin(turn)),vec2(-sin(turn),cos(turn)))*p;
   float blade=abs(fract((q.x*.5+.5)*4.5+seed)-.5)*2.;
   float top=.95-.75*abs(q.x)-.35*blade;
   r=q.y<-top||q.y>.42-.4*q.x*q.x||abs(q.x)>.72?1.:.0;
   ALBEDO=q.y>.12?vec3(.075,.042,.018):COLOR.rgb*(1.15-.45*blade);
  }else if(kind==2){
   // a lump: broken edges, turning over in the air, its upper side takes the light
   float a=atan(p.y,p.x)+seed*6.28+age*(6.*seed-3.);
   r=length(p)*(1.10+.12*cos(a*3.+seed*9.)+.09*cos(a*5.+seed*23.));
   ALBEDO=COLOR.rgb*(p.y+.35*p.x<-.12?1.30:(p.y>.34?.60:1.));
  }
  ALPHA=(1.-smoothstep(.68,.96,r))*smoothstep(0.,.09,age)*(1.-smoothstep(.6,1.,age));
  if(kind==1){
   ALPHA*=.62;
   ALBEDO=mix(COLOR.rgb,vec3(.65,.94,1.),.52);
   ALBEDO=mix(ALBEDO,vec3(.69,.82,.79),.84*(1.-smoothstep(.15,.55,length(p+vec2(.17,.21)))));
  }
 }else if(kind==7){
		// white-hot, then red: it shines by itself, whatever the hour
		float r=length(vec2(p.x,p.y));
		ALPHA=(1.-smoothstep(.35,1.,r))*(1.-smoothstep(.55,1.,age))*step(.0001,age);
		ALBEDO=mix(mix(vec3(1.9,1.75,1.35),COLOR.rgb*2.1,smoothstep(0.,.35,age)),vec3(1.1,.20,.03),smoothstep(.45,1.,age));
 }else if(kind==8){
		// a low sheet of dust that runs away from a blast, thicker along the shot (x); torn, it settles where it got to
		float r=length(p);
		float a=atan(p.y,p.x);
		float n=noise2d(vec2(a*2.1+seed*40.,r*2.2-age*1.6))*.6+noise2d(p*6.5+seed*31.)*.4;
		float edge=.90-.26*n;
		float inner=mix(.10,.74,sqrt(age));
		float band=smoothstep(inner-.34,inner+.12,r)*(1.-smoothstep(edge-.20,edge,r));
		float along=mix(1.,.5+.5*cos(a),COLOR.a);
		ALPHA=band*(.30+.75*n)*along*smoothstep(0.,.05,age)*pow(1.-age,1.2)*1.25;
		ALPHA=min(ALPHA,.82);
		ALBEDO=COLOR.rgb*(.86+.26*n);
 }else if(kind==9){
		// smoke: a torn edge that is eaten away, darker below; it climbs and the wind takes it
		vec2 q=p*1.7+seed*47.;
		float n=noise2d(q+vec2(0.,age*1.3))*.55+noise2d(q*2.6+vec2(age*.9,0.))*.30+noise2d(q*6.1)*.15;
		float body=1.-length(p*vec2(1.,1.08));
		ALPHA=smoothstep(.0,.40,body-(.34+.62*age)*(1.-n)*1.75+.22)*smoothstep(0.,.10,age)*(1.-smoothstep(.62,1.,age))*COLOR.a;
		ALBEDO=COLOR.rgb*(.72+.62*n-.22*p.y);
 }else if(kind==13){
		// the column: soft balls that run into one another, dense and black at the fire, pale and thin above; lit from below
		vec2 q=p*1.25+seed*47.;
		float n=noise2d(q+vec2(0.,age*1.1))*.60+noise2d(q*2.7+vec2(age*.8,0.))*.40;
		float body=1.-length(p);
		float dense=smoothstep(0.,.30,body)*smoothstep(-.10,.95,body+(n-.5)*(.55+.75*age));
		ALPHA=dense*smoothstep(0.,.07,age)*pow(1.-age,1.15)*COLOR.a*1.25;
		ALPHA=min(ALPHA,.94);
		ALBEDO=mix(COLOR.rgb,max(COLOR.rgb,vec3(.40,.385,.37)),smoothstep(.08,.85,age)*.85)*(.74+.50*n-.20*p.y);
		ALBEDO+=vec3(.62,.17,.022)*glow*(1.-smoothstep(0.,.20,age))*(.45+.55*p.y+.5*n);
 }else if(kind==12){
		// flame: a broad ragged foot, a torn top, white-yellow inside, red where it goes out. It shines by itself
		vec2 q=vec2(p.x,.5-.5*p.y);         // q.y: 0 at the foot, 1 on top
		float w=noise2d(vec2(p.x*2.6+seed*31.,q.y*2.1-age*2.8))*.56+noise2d(vec2(p.x*6.2+seed*13.,q.y*4.6-age*6.))*.44;
		float px=p.x+(noise2d(vec2(q.y*2.4-age*2.4,seed*57.))-.5)*1.15*q.y;
		float wide=mix(.60,.02,pow(q.y,.72))*smoothstep(-.06,.20,q.y)+.62*(w-.5)*(.35+q.y);
		float body=wide-abs(px);
		float gone=smoothstep(.45,1.,age);
		ALPHA=smoothstep(0.,.085,body-.34*gone*(1.-w))*smoothstep(0.,.10,age)*(1.-smoothstep(.82,1.,age));
		float heat=clamp(body*2.4+.42*(1.-q.y)-.55*age+.35*(w-.5),0.,1.);
		ALBEDO=mix(mix(vec3(.62,.035,.006),vec3(2.1,.46,.030),smoothstep(.03,.40,heat)),vec3(3.0,1.62,.30),smoothstep(.50,1.05,heat));
 }else if(kind==10){
		// the jet: strands of white water, ragged on top, thin where it falls apart
		vec2 q=vec2(p.x,.5-.5*p.y);         // q.y: 0 at the foot, 1 on top
		float strand=noise2d(vec2(p.x*5.5+seed*40.,q.y*2.4-age*3.2))*.62+noise2d(vec2(p.x*13.+seed*17.,q.y*6.-age*6.))*.38;
		// broad foot, narrow uneven head, one body and not a row of spikes
		float lean=.22*(seed-.5)*q.y*q.y;
		float px=p.x-lean;
		float wide=mix(.62,.20,sqrt(q.y))+.30*(strand-.5)*(.4+q.y);
		float top=.80-.55*px*px*2.+.30*(noise2d(vec2(px*7.+seed*9.,age*2.6))-.5);
		float foot=smoothstep(-.02,.10,q.y-.16*px*px);
		ALPHA=foot*(1.-smoothstep(wide-.24,wide,abs(px)))*(1.-smoothstep(top-.34,top,q.y))*smoothstep(.20,.62,strand+.46*(1.-age)-.34*q.y)*(1.-smoothstep(.55,1.,age))*.92;
		ALBEDO=mix(COLOR.rgb,vec3(.93,.98,.98),smoothstep(.42,.72,strand));
 }else if(kind==11){
		// a patch of foam: it lies on the water and goes to pieces
		float r=length(p);
		float n=noise2d(p*3.+seed*33.)*.34+noise2d(p*7.5+seed*11.+age)*.36+noise2d(p*17.+seed*5.)*.30;
		ALPHA=(1.-smoothstep(.55+.35*n,.72+.35*n,r))*smoothstep(.24+.42*age,.44+.44*age,n)*smoothstep(0.,.04,age)*(1.-smoothstep(.6,1.,age))*.72;
 }else if(kind==6){
		// a floe of ice: a flat many-sided plate with a light rim
		float a=atan(p.y,p.x)+seed*6.28;
		float r=length(p)*(1.+.22*cos(a*5.)+.14*cos(a*3.+seed*11.));
		ALPHA=(1.-smoothstep(.82,.9,r))*smoothstep(0.,.12,age)*(1.-smoothstep(.65,1.,age))*.95;
		ALBEDO=mix(COLOR.rgb*vec3(.82,.93,1.),vec3(1.),smoothstep(.5,.75,r));
 }else{
  float r=length(p)+(COLOR.a<1.?.20:.12)*(noise2d(p*4.+seed*21.)-.5);
  float ring=1.-smoothstep(.02,kind==4?.09:.26,abs(r-.67));
  if(kind==5) ring=max(ring,.66*(1.-smoothstep(.48,.88,r)));
  if(COLOR.a<1.) ring*=1.5*smoothstep(.34,.56,noise2d(vec2(atan(p.y,p.x)*1.9+seed*50.,age*1.4)));
  ALPHA=ring*smoothstep(0.,.1,age)*(1.-age)*(kind==4?.38:.77);
 }
 if(kind!=7&&kind!=12) ALBEDO*=sky_fill;
}
