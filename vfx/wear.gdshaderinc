// What the match leaves on a clean model (briefs/107): dust from the ground, soot, chips on the edges. One for houses and tanks.
// Nothing here is painted on the sheets: a model comes out of the works clean, `wear` is all zeros.
//   wear   x dust 0..1 (light, from below), y soot 0..1 (black, from the corners and grilles over the walls), z chips 0..1 (bare metal
//          on the edges), w a number of its own 0..1, or neighbours are dirty in the same places
//   soil   colour of the dust of this ground, linear (vfx/soil.json, "dust")
//   at     place on the model in metres, before anything moves it;   high   metres over the ground;   tall   how high dust climbs
//   nook   0 open .. 1 deep in a joint;   edge   0..1 sharp outer edge;   up   1 looks at the sky, 0 a wall
// The parameters begin with w_: this language does not allow a parameter with the name of a uniform of the file that includes it.
// call:   wear_on(sheet,rough,metal, wear,soil, at,high,tall, nook,edge,up);
// Noise in space, not on a plane: a flat one runs down slanted walls in stripes that look like shadows.
float wear_corner(ivec3 p){
	uvec3 k=uvec3(p+8192)*uvec3(1597334673u,3812015801u,2798796415u);
	return float((k.x^k.y^k.z)*1597334673u>>8u)/16777216.;
}
float wear_grain(vec3 p){
	ivec3 i=ivec3(floor(p));
	vec3 f=fract(p);
	f=f*f*(3.-2.*f);
	vec4 low=vec4(wear_corner(i),wear_corner(i+ivec3(1,0,0)),wear_corner(i+ivec3(0,1,0)),wear_corner(i+ivec3(1,1,0)));
	vec4 top=vec4(wear_corner(i+ivec3(0,0,1)),wear_corner(i+ivec3(1,0,1)),wear_corner(i+ivec3(0,1,1)),wear_corner(i+ivec3(1,1,1)));
	vec4 q=mix(low,top,f.z);
	return clamp((mix(mix(q.x,q.y,f.x),mix(q.z,q.w,f.x),f.y)-.5)*1.35+.5,0.,1.);
}
void wear_on(inout vec3 w_sheet,inout float w_rough,inout float w_metal,vec4 w_wear,vec3 w_soil,vec3 w_at,float w_high,float w_tall,float w_nook,float w_edge,float w_up){
	if(w_wear.x+w_wear.y+w_wear.z<.01) return;
	// two noises for all of it, the third one only on the edges and near the ground: every one costs
	vec3 p=w_at*vec3(1.,.6,1.)+w_wear.w*37.;
	float wide=wear_grain(p*1.25);
	float fine=wear_grain(p*5.3+11.);
	// chips first: they are under the dust. Dark steel out of light paint, bright steel out of dark
	float grit=.5;
	if(w_edge>.25 || w_high<w_tall*1.2) grit=wear_grain(p*17.+5.);
	float gone=1.10-.36*w_wear.z;
	float bare=smoothstep(gone,gone+.05,w_edge*.62+fine*.27+grit*.23)*step(.01,w_wear.z);
	w_sheet=mix(w_sheet,mix(vec3(.30,.31,.33),vec3(.075,.078,.088),smoothstep(.06,.22,max(w_sheet.r,w_sheet.g))),bare*.9);
	w_metal=mix(w_metal,.8,bare);
	w_rough=mix(w_rough,.45,bare);
	// dust lies low, more in the joints and on what looks up; its rim is torn. Paler than in the air; on dark parts
	// it is thin, or they turn to chocolate, on light ones it has to be darker than the paint to be seen at all
	float low=1.-smoothstep(0.,w_tall*(.30+1.1*wide),w_high+.16*(grit-.5));
	float dust=w_wear.x*clamp(low*(.62+.38*fine)+w_nook*low*.35+w_up*.14*wide,0.,1.);
	float pale=smoothstep(.05,.30,dot(w_sheet,vec3(.3,.6,.1)));
	vec3 settled=mix(w_soil,vec3(dot(w_soil,vec3(.3,.6,.1))),mix(.55,.20,pale));
	w_sheet=mix(w_sheet,settled*(.33+.18*grit),min(1.,dust*mix(.32,1.45,pale)));
	// soot licks upwards out of the joints: a black heart, a torn rim, a thin brown haze round it.
	// Even at the worst half of a wall stays open, or the colour of the side is lost
	// the cloud is large, its rim is torn by the fine grain, and it darkens slowly towards the heart: even spots look like camouflage
	float cloud=wide*.62+fine*.24+(grit-.5)*.08+w_nook*.50+.05;
	float rim=.90-.40*pow(w_wear.y,.55);      // two or three places are black already at half strength
	float black=smoothstep(rim,rim+.24,cloud)*step(.01,w_wear.y);
	float smoke=smoothstep(rim-.12,rim+.12,cloud)*step(.01,w_wear.y);
	w_sheet*=mix(vec3(1.),vec3(.66,.60,.55),smoke);
	w_sheet=mix(w_sheet,vec3(.013,.012,.011),black*.93);
	w_rough=mix(w_rough,.95,max(black,dust*.8));
	w_metal*=1.-max(black,dust)*.8;
}
