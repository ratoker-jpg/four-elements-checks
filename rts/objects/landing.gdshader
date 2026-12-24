shader_type spatial;
render_mode blend_mix,depth_draw_never;
// The landing under an object: old concrete that lies on the ground, and round it lamps let into the earth, as wide as the place to
// stand on. They light up one after another while somebody takes it. at: metres from the middle.
global uniform vec3 sky_fill;
global uniform float sky_night;
instance uniform vec4 hue : source_color = vec4(.2,.9,.3,1.);
instance uniform vec4 calm : source_color = vec4(.80,.92,1.,1.);
instance uniform float level = 0.;
instance uniform float power = 1.;
instance uniform float rest = 1.;
instance uniform float form = 0.;       // 0 eight sides, 1 round, 2 square
instance uniform float turn = 0.;       // where the count starts, turns
uniform float ring = 8.6;
uniform float slab = 5.4;
varying vec2 at;
varying float solid;
float hash(vec2 p){p=fract(p*vec2(.1031,.1030));p+=dot(p,p.yx+33.33);return fract((p.x+p.y)*p.x*37.);}
float noise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
void vertex(){at=VERTEX.xz;solid=COLOR.r;}
const float COUNT=32.;
// the colour of a side at full light and no further: beyond that violet turns pink and light blue turns green
vec3 pure(vec3 c){return c/max(max(c.r,c.g),max(c.b,.001));}
void fragment(){
	float r=length(at);
	float a=atan(at.x,at.y);
	float px=max(length(dFdx(at)),.01);
	float n=noise(at*.9)*.6+noise(at*3.1)*.3+noise(at*9.)*.1;
	// the outline of the slab
	float eight=max(max(abs(at.x),abs(at.y)),(abs(at.x)+abs(at.y))*.7071);
	float four=max(max(abs(at.x),abs(at.y)),(abs(at.x)+abs(at.y))*.62)*1.06;
	float d=form<.5?eight:(form<1.5?r:four);
	float edge=slab-d;                                      // metres to the rim, inwards
	float bite=smoothstep(.52,.72,n)*1.1;                     // the rim has crumbled here and there
	float body=smoothstep(bite-.03-px,bite+.03+px,edge);
	// plates: across for the round one, straight for the others
	vec2 cell=form>.5&&form<1.5?vec2(a/6.28318*12.,floor(d/1.8)+fract(d/1.8)):at/1.8+vec2(.5);
	if(form>.5&&form<1.5&&d<1.8) cell.x=.5;
	vec2 f=abs(fract(cell)-.5);
	vec2 metre=form>.5&&form<1.5?vec2(d*6.28318/12.,1.8):vec2(1.8);
	float seam=min((.5-f.x)*metre.x,(.5-f.y)*metre.y);
	if(form>.5&&form<1.5&&d<1.8) seam=1.8-d;
	float tone=hash(floor(cell)+3.7);
	vec3 c=mix(vec3(.335,.325,.305),vec3(.445,.430,.395),tone)*(.86+.28*n);
	c=mix(c,vec3(.33,.185,.085),smoothstep(.60,.80,noise(at*.55+9.)*.7+n*.3)*.40);     // rust that has run from the tower
	c*=1.+.16*smoothstep(.10,.04,abs(seam-.075));
	c=mix(c,vec3(.085,.080,.072),1.-smoothstep(.030,.055+px,seam));
	// a worn band of paint near the rim, slanted yellow and dark
	float band=smoothstep(.55-px,.55,edge)*(1.-smoothstep(1.02,1.02+px,edge));
	float worn=smoothstep(.30,.46,n+hash(floor(at*6.))*.10);
	float slant=smoothstep(-.06,.06,abs(fract((at.x+at.y)*.55)-.5)-.25);
	c=mix(c,mix(vec3(.080,.080,.085),vec3(.66,.45,.10),slant),band*worn*.88);
	// a ring and four strokes in the middle: here one stands
	float mark=1.-smoothstep(.09,.09+px,abs(r-2.15));
	mark=max(mark,(1.-smoothstep(.09,.09+px,min(abs(at.x),abs(at.y))))*step(1.55,r)*step(r,2.75));
	c=mix(c,vec3(.74,.73,.68),mark*worn*.80);
	c*=1.-.35*smoothstep(.35,0.,edge-bite);
	// earth trodden round it
	float dirt=(1.-smoothstep(slab-.5,slab+1.5,d+(n-.5)*2.2))*.75;
	vec3 soil=vec3(.27,.20,.125)*(.75+.5*n);
	// the lamps in the ground
	float part=fract(turn-a/6.28318+1.);
	float i=floor(part*COUNT);
	float across=(fract(part*COUNT)-.5)*6.28318*ring/COUNT;      // metres from the middle of a lamp
	vec2 q=abs(vec2(across,r-ring));
	float frame=1.-smoothstep(-px*.5,px*.5,max(q.x-.72,q.y-.46));
	float glass=1.-smoothstep(-px*.5,px*.5,max(q.x-.58,q.y-.30));
	float lit=smoothstep(i/COUNT,(i+1.)/COUNT,level);
	float aura=exp(-2.6*max(0.,max(q.x-.58,q.y-.30)));
	vec3 light=mix(calm.rgb*rest,pure(hue.rgb)*.92,lit)*power;
	// the share that is taken lies on the ground as well, strongest at the lamps, gone at the slab
	float swept=smoothstep(part-.004,part+.004,level)*step(.004,level)*smoothstep(slab+.2,ring,r)*(1.-smoothstep(ring,ring+.5,r));
	vec3 iron=mix(vec3(.13,.135,.15),vec3(.30,.18,.10),smoothstep(.5,.7,n))*(1.+.5*smoothstep(.38,.44,q.y));
	float alpha=max(body,dirt);
	vec3 sheet=mix(soil,c,body);
	sheet=mix(sheet,iron,frame);
	alpha=max(alpha,frame);
	sheet=mix(sheet,hue.rgb*.60,swept*swept*.80*(1.-body)*(1.-frame));
	ALBEDO=sheet*.72*(1.-glass);
	vec3 shine=mix(light*1.30,sqrt(max(light,vec3(0.)))*1.2,mix(.22,.04,lit));
	EMISSION=sheet*vec3(.375,.327,.278)*sky_fill*(1.-glass)+shine*glass+light*aura*(1.-glass)*(.12+.30*sky_night)+hue.rgb*power*swept*swept*(1.-glass)*(.20+.10*sky_night);
	alpha=max(alpha,aura*dot(light,vec3(.4))*(.14+.36*sky_night)*(1.-step(.95,alpha)));
	alpha=max(alpha,swept*swept*power*.34);
	ALPHA=alpha*solid;
	ROUGHNESS=.95;
	SPECULAR=.05;
}
void light(){
	float cosine=max(dot(NORMAL,LIGHT),0.);
	DIFFUSE_LIGHT+=ALBEDO*min(LIGHT_COLOR/PI*cosine*.86,vec3(.64,.66,.68))*ATTENUATION;
}
