// The factory floor of a faction drawn on the ground, see rts/plating.gd. Flat: only colour and a weak slope of the light.
// A plate lives by the times of its texel in floor_table:
//   born: a thin line runs along the future seam - soil darkens - the plate comes out from the seam inwards - the seam flares and calms
//   dark: energy leaves the seams.   sunk: the plate cracks and crumbles, then grass takes the soil back
uniform bool floor_on = false;
uniform float floor_clock = 0.;
uniform vec2 floor_origin;
uniform ivec2 floor_grid;
uniform sampler2D floor_table : filter_nearest, repeat_disable;
uniform sampler2D floor_near : filter_nearest, repeat_disable;   // cells of 4 m with something of a floor about
uniform vec3 floor_ground = vec3(.12,.09,.05);   // bare earth of the country
uniform sampler2D floor_plan : filter_nearest, repeat_enable;
uniform sampler2D floor_form : filter_linear_mipmap, repeat_enable;
uniform sampler2D floor_relief : filter_linear_mipmap, repeat_enable;
uniform sampler2D floor_grain : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray floor_skin : source_color, filter_linear_mipmap, repeat_enable;

uniform sampler2D floor_moss : filter_linear_mipmap, repeat_enable;     // cushions, see creep/stone.py

// sun-warmed patches that lie across the stone, and the sand of the seams
const vec3 FLOOR_WARM[4] = vec3[4](vec3(.250,.330,.330),vec3(.330,.300,.150),vec3(.640,.480,.285),vec3(.185,.108,.125));
// where the light of the picture comes from and where the viewer stands, on the ground
const vec2 FLOOR_SUN = vec2(-.41,.91);
const vec2 FLOOR_EYE = vec2(.57,.82);
//                                    cyan                  green                 yellow                purple
const vec3 FLOOR_GLOW[4] = vec3[4](vec3(.10,.78,1.0),  vec3(.36,1.0,.20),   vec3(1.0,.62,.12),   vec3(.56,.16,1.0));
const vec3 FLOOR_SOIL[4] = vec3[4](vec3(.085,.078,.060),vec3(.100,.076,.045),vec3(.205,.155,.090),vec3(.070,.054,.046));
const vec3 FLOOR_EDGE[4] = vec3[4](vec3(.022,.034,.040),vec3(.016,.030,.025),vec3(.085,.052,.025),vec3(.020,.017,.027));     // the side of a plate, the seam
const vec3 FLOOR_MOSS_DEEP[4] = vec3[4](vec3(.120,.200,.215),vec3(.085,.140,.016),vec3(.270,.205,.080),vec3(.085,.060,.120));
const vec3 FLOOR_MOSS_LIGHT[4] = vec3[4](vec3(.330,.480,.490),vec3(.270,.360,.050),vec3(.520,.420,.190),vec3(.235,.165,.330));
const float FLOOR_MOSSY[4] = float[4](.45,1.,.50,.45);

vec4 floor_read(vec2 q,vec2 plan){              // q: metres from the corner of the map
	int code=int(plan.g/25.+.5);
	ivec2 tile=ivec2(floor(q/32.))+ivec2(code/3-1,code%3-1);
	if(any(lessThan(tile,ivec2(0)))||any(greaterThanEqual(tile,floor_grid))) return vec4(0.);
	return texelFetch(floor_table,ivec2(int(plan.r+.5),tile.x+tile.y*floor_grid.x),0);
}
vec4 floor_entry(vec2 q){return floor_read(q,texelFetch(floor_plan,ivec2(fract(q/32.)*1024.),0).rg*255.);}
bool floor_whole(vec4 e){int c=int(e.a+.5);return c>0&&(c&8)==0;}

// cushions of moss: how much of them covers this place (0..1 is asked), their colour. wet: the metre of a pixel
vec4 floor_cushions(vec2 p,float px,float want,int who){
	if(want<=0.) return vec4(0.);
	vec4 m=texture(floor_moss,p/8.,-.4);
	float in_=step(m.g,want)*smoothstep(.10,.10+.25+px*6.,m.r);
	float lit=dot((m.ba-.5)*2.,FLOOR_SUN);
	vec3 c=mix(FLOOR_MOSS_DEEP[who],FLOOR_MOSS_LIGHT[who],clamp(.20+m.r*.45+lit*.75,0.,1.));
	return vec4(c,in_);
}
struct Floor{vec3 colour;float body;vec3 soil;float dirt;vec3 glow;vec2 slope;float gloss;float pale;};      // pale: tracks show light on it

// road: distance to the road edge, high: 1 on a plateau, water: distance to the water
Floor floor_at(vec2 p,float px,float road,float high,float water){
	Floor f=Floor(vec3(0.),0.,vec3(0.),0.,vec3(0.),vec2(0.),0.,0.);
	vec2 q=p-floor_origin;
	if(texelFetch(floor_near,clamp(ivec2(q/4.),ivec2(0),textureSize(floor_near,0)-1),0).r<.5) return f;
	vec4 grain=texture(floor_grain,p/11.);
	vec4 plan=texelFetch(floor_plan,ivec2(fract(q/32.)*1024.),0);
	vec4 e=floor_read(q,plan.rg*255.);
	int code=int(e.a+.5);
	bool mine=code>0&&(code&8)==0&&((code&16)!=0)==(high>.5)&&floor_clock>e.x;
	float near=9.;
	vec2 form_ba=vec2(0.);
	float wide=0.;
	bool outer=false;
	bool foe=false;
	vec2 away=plan.ba*2.-1.;
	if(mine){
		vec4 form=texture(floor_form,q/32.);
		near=form.r*.4;
		wide=form.g*2.4;
		form_ba=form.ba;
		// what lies across the seam: open ground, another faction or a neighbour of our own
		if(near<.38&&(code&32)!=0){
			vec4 over=floor_entry(q-away*(near+.14));
			outer=!floor_whole(over)||floor_clock<over.x+1.;
			if(near<.06&&!floor_whole(floor_entry(q+away*.17))) outer=true;      // a pixel right on the seam
			foe=!outer&&(int(over.a+.5)&7)!=(code&7);
		}
	}
	// under a finished plate nothing of the soil can be seen
	if(!mine||outer||foe||floor_clock<e.x+3.2||floor_clock>e.z){
		// the soil is torn: its border is pushed about by the noise; four looks a pixel, or it goes in steps
		vec2 torn=(grain.rg-.5)*.8+(texture(floor_grain,p/3.7).gb-.5)*.22;
		float reach=.30+1.5*grain.r*grain.b;
		int whose=-1;
		float sum=0.;
		for(int j=0;j<4;j++){
			vec2 at=q+torn+(vec2(float(j&1),float(j>>1))-.5+vec2(.17,-.17)*(j==1||j==2?1.:-1.))*max(px,.03);
			vec4 s=floor_entry(at);
			if(s.a>.5&&!floor_whole(s)){           // only a narrow belt of the next plates is dug up
				vec4 found=vec4(0.);
				// no seam within reach: no other plate either
				if(textureLod(floor_form,at/32.,0.).g*2.4<reach) for(int i=0;i<6;i++){
					float a=float(i)*1.0472;
					vec4 o=floor_entry(at+vec2(cos(a),sin(a))*reach);
					if(floor_whole(o)){found=o;break;}
				}
				s=found;
			}
			int kind=int(s.a+.5);
			if(kind==0||((kind&16)!=0)!=(high>.5)) continue;
			whose=(kind&7)-1;
			float k=grain.g*.6+grain.b*.4;
			sum+=smoothstep(k-.12,k+.12,smoothstep(.2,1.9,floor_clock-s.x)*1.3-.15)*(1.-smoothstep(k-.12,k+.12,smoothstep(1.6,5.2,floor_clock-s.z)*1.3-.15));
		}
		if(whose>=0){
			f.dirt=sum*.25*smoothstep(1.0,1.9,water+(grain.g-.5)*.8);
			// packed earth with stones pressed into it, each with a lit and a shaded side
			vec4 bits=texture(floor_grain,p/4.1);
			vec4 bits2=texture(floor_grain,(p-FLOOR_SUN*.03)/4.1);
			vec3 earth=mix(FLOOR_SOIL[whose],floor_ground,.45);
			f.soil=earth*mix(.72,1.12,smoothstep(.40,.60,bits.g));
			f.soil=mix(f.soil,earth*1.55+.015,smoothstep(.30,.42,bits.a)*.7);
			f.soil*=1.+clamp((bits.a-bits2.a)*1.3,-.45,.45);
			// the plates stand above it: a shade at their foot, their side where it looks at the viewer
			float low=texture(floor_form,q/32.).g*2.4;
			if(!mine&&low<.5){
				vec4 over=floor_entry(q-away*(low+.14));
				if(floor_whole(over)&&floor_clock>over.x+2.&&floor_clock<over.z){
					float seen=max(0.,dot(away,FLOOR_EYE));
					float side=1.-smoothstep(.13*seen,.13*seen+max(px,.015),low);
					float shade=mix(.42,1.,smoothstep(0.,.20+.26*max(0.,dot(away,-FLOOR_SUN)),low));
					f.soil=mix(f.soil*shade,FLOOR_EDGE[whose]*1.6+.35*FLOOR_EDGE[whose]*step(.09*seen,low),side*step(.05,seen));
				}
			}
			float edge_=1.-abs(sum*.5-1.);         // most of the moss sits on the border itself
			vec4 tuft=floor_cushions(p,px,(.10+.55*smoothstep(.40,.60,grain.g)*(1.-smoothstep(.1,.55,low))+.35*edge_)*FLOOR_MOSSY[whose]*step(.5,sum),whose);
			f.soil=mix(f.soil*(1.-.35*tuft.a),tuft.rgb,tuft.a);
		}
	}
	if(!mine) return f;
	int who=(code&7)-1;
	float t=floor_clock-e.x;
	vec4 relief=texture(floor_relief,q/32.);
	float seed=fract(e.x*7.31);
	float ruin=floor_clock-e.z;
	// from the seam inwards, with a slightly rough front
	float front=smoothstep(1.0,3.0,t)*2.7-.1;
	float body=1.-smoothstep(front-.10,front+.02,wide+(grain.b-.5)*.35);
	// it falls apart along cracks, from the cracks into the pieces
	float gap=form_ba.y*.3+(grain.b-.5)*.05;
	float wound=ruin>0.?smoothstep(0.,.9,ruin)*.025+smoothstep(.7,2.6,ruin)*.40:-1.;
	body*=smoothstep(wound-.015,wound+.02,gap);
	if(outer) body*=smoothstep(0.,.03+px*.5,near);
	if(foe) body*=smoothstep(.26,.29,near+(grain.b-.5)*.06);      // a strip of bare soil between two factions
	// body of the plate: stone painted with a broad brush, every plate in its own direction, mostly across the view
	float way=-.61+(fract(seed*5.3)-.5)*1.2;
	mat2 hand=mat2(vec2(cos(way),-sin(way)),vec2(sin(way),cos(way)));
	vec4 skin=texture(floor_skin,vec3(hand*q/8.+vec2(seed,seed*3.7),float(who)),-.6);
	vec3 c=skin.rgb*(.96+.10*seed)*(1.+1.15*(relief.b-.5));
	vec4 far=texture(floor_grain,p/41.+.37);
	float warm=smoothstep(-.06,.16,far.r-.60+(skin.a-.5)*.34+(relief.b-.5)*.5);      // its border runs along the strokes
	float lit_=dot(skin.rgb,vec3(.33));
	c=mix(c,FLOOR_WARM[who]*(.62+lit_*2.8*(who==2?.42:(who==3?2.6:1.))),warm*.62);
	if(who==3) c=mix(c,c*vec3(.72,.80,1.28),step(.70,seed));                   // some plates are blued steel
	// cracks, nicks, carving: a dark cut with a lit lip
	c*=1.-1.25*max(0.,.5-relief.a);
	c*=1.+1.1*max(0.,relief.a-.5);
	if(road<.6){                                                        // the road still shows: dust driven into the plates
		float dust=(1.-smoothstep(-.5,.6,road+(grain.g-.5)*1.2))*(.30+.35*grain.g);
		c=mix(c,vec3(.30,.23,.14),dust*.12);
	}
	// the bevel: light from one side, its upper arris, then the dark seam
	float soft=max(px*.6,.012);
	float bevel=1.-smoothstep(.140-soft,.140+soft,near);
	float turn=dot(-away,FLOOR_SUN);
	c*=1.-.22*(1.-smoothstep(.10,.42,near));                                   // the stone is darker towards its rim
	c*=1.+bevel*(.02+.40*max(turn,0.)-.30*max(-turn,0.));
	float line=smoothstep(.112-soft*2.,.112,near)*(1.-smoothstep(.142,.142+soft*2.,near));
	c*=1.+line*(.40+.30*turn);
	float edge=bevel;
	float slit=1.-smoothstep(.052-soft,.052+soft,near);
	c=mix(c,FLOOR_EDGE[who],slit*(outer?.55:.94));
	// the wind has filled some of the seams with sand
	float sandy=smoothstep(.57,.68,far.g)*smoothstep(.115,.03,near+(grain.b-.5)*.13);
	c=mix(c,FLOOR_WARM[who]*(.50+.45*grain.b),sandy*.65);
	float grow=outer?(1.-smoothstep(.05,.62,near))*(.35+.75*smoothstep(.42,.60,grain.g)):(1.-smoothstep(.06,.34,near))*smoothstep(.55,.70,grain.g*.7+grain.r*.3)*.9;
	vec4 tuft=floor_cushions(p,px,grow*FLOOR_MOSSY[who],who);
	c=mix(c*(1.-.4*smoothstep(.0,.6,grow)*FLOOR_MOSSY[who]*(1.-tuft.a)),tuft.rgb,tuft.a);
	edge*=1.-tuft.a;
	f.body=body;
	f.pale=who==0||who==3?1.:0.;
	f.colour=c;
	f.slope=((relief.rg-.5)*.55-away*bevel*(1.-slit)*.34)*(1.-tuft.a);
	f.gloss=(who==0?.20:.12)*(1.-tuft.a);
	if(near>.21) return f;
	// energy: thin, only in some of the seams; slowly wanders along them
	float power=smoothstep(.0,.5,t)*(1.-smoothstep(0.,1.6,floor_clock-e.y));
	float young=1.-smoothstep(2.6,5.0,t);
	float carries=outer||foe?young*.6:max(smoothstep(.86,.94,form_ba.x),young*.75);
	float slow=.72+.28*sin(floor_clock*.7+(p.x*.55+p.y*.8)+grain.r*9.);
	float core=1.-smoothstep(.030-soft*.5,.030+soft,near);
	float halo=(1.-smoothstep(0.,.20,near));
	float flare=1.+1.4*exp(-pow((t-2.9)*1.6,2.));
	float ahead=step(grain.g*.8,t);                                     // the first line is drawn piece by piece
	f.glow=FLOOR_GLOW[who]*power*carries*slow*flare*ahead*(core*1.15+halo*halo*.13);
	return f;
}
