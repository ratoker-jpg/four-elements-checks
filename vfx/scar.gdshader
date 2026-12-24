shader_type spatial;
// Soot and a chip on whatever stands in this box: a wall is half lit by its own paint, a Decal cannot darken that.
// The box looks up what is drawn behind it and lays the mark over it. One draw for all of them.
// INSTANCE_CUSTOM: born, life, seed, how hard the gun was. Below zero it lies on the ground: -1 burnt, -2 the square of a house, -3 rime.
render_mode unshaded,cull_front,depth_test_disabled,depth_draw_never,shadows_disabled,fog_disabled,blend_mix;
global uniform vec3 sky_fill;
uniform sampler2D depth:hint_depth_texture,filter_nearest,repeat_disable;
uniform float clock;
varying flat vec4 rx;
varying flat vec4 ry;
varying flat vec4 rz;
varying flat vec4 own;
varying flat vec3 out_;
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
	mat4 back=transpose(inverse(MODEL_MATRIX));
	rx=back[0];
	ry=back[1];
	rz=back[2];
	own=INSTANCE_CUSTOM;
	out_=normalize(MODEL_MATRIX[1].xyz);
}
void fragment(){
	float left=1.-smoothstep(.72,1.,(clock-own.x)/max(own.y,.01));
	float d=textureLod(depth,SCREEN_UV,0.).r;
	vec4 v=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,d,1.);
	vec4 w=INV_VIEW_MATRIX*vec4(v.xyz/v.w,1.);
	w.w=1.;
	vec3 p=vec3(dot(rx,w),dot(ry,w),dot(rz,w));      // -.5 .. .5, y away from the wall
	if(left<=0.||any(greaterThan(abs(p),vec3(.5)))) discard;
	// the roof and the ground beside the wall take none of it
	vec3 face=normalize(cross(dFdx(w.xyz),dFdy(w.xyz)));
	float turned=smoothstep(.12,.42,abs(dot(face,out_)));
	vec2 q=p.xz*2.;
	float s=own.z*61.;
	if(own.w<0.){
		float way=atan(q.y,q.x);
		float r=own.w<-1.5&&own.w>-2.5?pow(pow(abs(q.x),5.)+pow(abs(q.y),5.),.2)*1.12:length(q);
		float torn=n2(vec2(cos(way),sin(way))*3.1+s)*.34+n2(vec2(cos(way),sin(way))*8.+s)*.16+n2(q*6.+s)*.16;
		float in_=1.-smoothstep(.34+torn*.6,.62+torn*.72,r);
		in_*=1.-smoothstep(.9,1.,max(abs(q.x),abs(q.y)));
		float spots=n2(q*vec2(9.,8.)+s*1.3)*.6+n2(q*23.+s)*.4;
		if(own.w<-2.5){
			// rime: a white crust, its edge in needles, dark cracks in it
			float crack=1.-smoothstep(.0,.030,abs(n2(q*4.2+s*2.)-.5));
			// needles of ice reach out of its rim, the grass shows through
			float spike=(n2(vec2(cos(way),sin(way))*11.+s)*.6+n2(vec2(cos(way),sin(way))*27.+s)*.4-.5)*.22;
			in_=1.-smoothstep(.20+torn*.62+spike,.52+torn*.74+spike,r);
			in_*=(1.-smoothstep(.9,1.,max(abs(q.x),abs(q.y))))*mix(.55,1.,smoothstep(.30,.62,spots));
			ALBEDO=mix(vec3(.50,.72,.86),vec3(.86,.95,.99),spots)*mix(1.,.72,crack)*sky_fill;
			ALPHA=clamp(in_*(.34+.62*spots),0.,.74)*left*smoothstep(0.,.5,clock-own.x)*turned;
		}else{
			// ash in the middle, soot round it, bare spots
			float ash=smoothstep(.55,.80,spots)*(1.-smoothstep(.15,.55,r));
			ALBEDO=mix(vec3(.022,.019,.016),vec3(.14,.125,.11),ash)*sky_fill;
			ALPHA=clamp(in_*(.42+.62*spots),0.,own.w<-1.5?.80:.72)*left*smoothstep(0.,.35,clock-own.x)*turned;
		}
	}else{
	float a=atan(q.y,q.x);
	float l=length(q);
	// soot in uneven tongues, more of it above the place than below: the flame licks up
	float ray=n2(vec2(cos(a),sin(a))*2.6+s)*.62+n2(vec2(cos(a),sin(a))*6.+s)*.30;
	float lick=length(vec2(q.x*(1.+.35*max(q.y,0.)),q.y>0.?q.y*.66:q.y*1.25));
	float soot=(1.-smoothstep(.16,.50+.62*ray,lick))*(.72+.60*n2(q*vec2(6.,3.2)+s));
	soot*=1.-smoothstep(.86,1.,max(abs(q.x),abs(q.y)));
	// what the shell broke, never twice the same: its own turn, one of four kinds, as large as the gun is strong
	float turn=own.z*173.;
	vec2 h=mat2(vec2(cos(turn),sin(turn)),vec2(-sin(turn),cos(turn)))*q;
	float kind=floor(fract(own.z*7.3)*4.);
	float hit=own.w<.2?.062:.105+.105*min(own.w,1.);
	// the bites are as large as the hole itself, whatever the gun
	float grain=n2(h/hit*4.3+s),chunk=n2(h/hit*1.45+s*1.7);
	float e=1e3;
	if(own.w<.2){
		// bullets: a handful of small pits
		for(int i=0;i<6;i++){
			vec2 at=vec2(hash(vec2(float(i),s))-.5,hash(vec2(s,float(i)+3.))-.5)*1.15;
			e=min(e,length(h-at)-hit*(.55+.8*hash(vec2(float(i)+9.,s)))-.03*(grain-.5));
		}
	}else if(kind<1.){
		// a hole punched through, its edge bitten
		e=length(h*vec2(1.,1.35))-hit*(.95+1.25*(chunk-.5)+.42*(grain-.5));
	}else if(kind<2.){
		// a gash: the shell came at an angle and tore the plate along
		vec2 g=vec2(h.x,h.y+.10*sin(h.x*7.+s));
		e=max(abs(g.y)*2.3-hit*(1.15-abs(g.x)*2.2),abs(g.x)-.40)-hit*(.75*(chunk-.5)+.35*(grain-.5));
	}else if(kind<3.){
		// a corner of a plate broken off: straight edges
		vec2 g=abs(vec2(h.x+.35*h.y,h.y-.2*h.x));
		e=max(max(g.x-hit*1.35,g.y-hit*.85),(g.x+g.y)*.72-hit*1.15)-hit*(.55*(chunk-.5)+.22*(grain-.5));
	}else{
		// a dent with splinters round it
		e=length(h*vec2(1.3,1.))-hit*(.72+1.05*(chunk-.5)+.35*(grain-.5));
		for(int i=0;i<4;i++){
			float w=float(i)*1.7+hash(vec2(s,float(i)))*1.2;
			vec2 at=vec2(cos(w),sin(w))*hit*(1.7+1.3*hash(vec2(float(i),s+2.)));
			e=min(e,length((h-at)*vec2(1.6,1.))-hit*(.16+.26*hash(vec2(float(i)+5.,s)))-.02*(grain-.5));
		}
	}
	// cracks run off a heavy blow
	float ray_=atan(h.y,h.x)+.5*(n2(h*6.+s)-.5);
	float crack=(1.-smoothstep(.0,.035,abs(fract(ray_*.955+own.z*5.)-.5)*length(h)))*smoothstep(hit*2.9,hit*1.1,length(h))*step(.45,own.w)*step(.42,hash(vec2(floor(ray_*.955+own.z*5.),s)));
	if(own.w>9.){ e=1e3; crack=0.; }      // burnt from inside: soot without a chip
	float hole=1.-smoothstep(-.010,.010,e);
	// the bare edge of the plate: thin, and only here and there
	float rim=(1.-smoothstep(.004,.018,e))*(1.-hole)*smoothstep(.48,.66,n2(h/hit*2.3+s*3.));
	float alpha=clamp(soot,0.,.88);
	vec3 c=vec3(.030,.025,.021);
	c=mix(c,vec3(.27,.25,.22)*(.7+.5*grain),rim);
	alpha=max(alpha,rim*.75);
	hole=max(hole,crack*.85);
	c=mix(c,mix(vec3(.008,.008,.010),vec3(.030,.031,.036),smoothstep(.55,.8,grain)),hole);
	alpha=max(alpha,hole*.96);
	ALBEDO=c*sky_fill;
	ALPHA=alpha*left*turned;
	}
}
