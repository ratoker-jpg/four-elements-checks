shader_type spatial;
// UV: distance to the road edge (negative on it), side offset from its middle. UV2: distance to water, height 0..1.
// COLOR.r: baked contact shade, COLOR.g: 1 on a plateau. Colour depends on the place only, so the sheets join without a seam.
varying vec3 world;
// ore deposits: x, z, radius; state: contact shade, bare soil left by a vanished one
uniform vec4 spots[96];
uniform vec2 spot_state[96];
uniform int spot_count = 0;
uniform vec4 spot_grid = vec4(0.);     // origin, square, 1 when the table below is set
uniform sampler2D spot_map : filter_nearest, repeat_disable;   // numbers of up to four deposits near this place
varying vec2 tilt;
// What people and time have done to it, rts/dressing/dressing.gd: R road drawn back (0..4 m), G bare earth, B wet, A burnt.
uniform sampler2D wear : filter_linear, repeat_disable;
uniform sampler2D wood_floor : filter_linear, repeat_disable;
uniform vec3 duff_deep=vec3(.13,.075,.02);
uniform vec3 duff_light=vec3(.21,.13,.03);
uniform vec4 wear_box = vec4(0.);      // origin, one over the size; no size: nothing was done
#include "res://rts/plating.gdshaderinc"
// The country: its colours come from rts/biomes.json, the green one is written here.
uniform vec3 land_deep=vec3(.188,.270,.038);
uniform vec3 land_light=vec3(.292,.356,.058);
uniform vec3 land_worn=vec3(.315,.318,.082);      // trodden rim of roads and bare spots
uniform vec3 land_low=vec3(.74,.86,1.10);         // low ground against the plateaus
uniform vec3 land_top=vec3(1.68,1.27,2.00);        // the third floor against the second: drier, in full sun (height 2, only maps that have it)
uniform vec3 road_deep=vec3(.43,.275,.128);
uniform vec3 road_light=vec3(.565,.385,.195);
uniform vec3 soil_deep=vec3(.36,.245,.125);
uniform vec3 soil_light=vec3(.47,.335,.18);
uniform vec3 bank_deep=vec3(.36,.29,.17);
uniform vec3 bank_light=vec3(.47,.38,.23);
uniform vec3 pebble_deep=vec3(.26,.235,.20);
uniform vec3 pebble_light=vec3(.42,.385,.33);
uniform vec3 track_ink=vec3(0.);                  // tracks on dark ground show pale
// Pictures baked from real blades, clods and pebbles (rts/nature): 0 meadow, 1 dirt, 2 gravel; r,g slope, b tone, a height.
uniform sampler2DArray coat : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D field_map : filter_linear_mipmap, repeat_enable;       // the large drawing of the meadow, four quiet fields
uniform float nature=0.;
uniform vec3 straw=vec3(.42,.36,.115);
uniform float ridge_much=1.;                      // how much of the skin of the land holds between the ruts
uniform int country=0;                            // 1 dunes, 2 snow, 3 ash
float hash(vec2 p){
	// whole numbers only: a float hash may round differently in two neighbouring cells and leave straight seams
	uvec2 q=uvec2(ivec2(p))*uvec2(1597334673u,3812015801u);
	uint h=(q.x^q.y)*1597334673u;
	return float((h^(h>>15u))&0xffffu)/65535.;
}
float n(vec2 p){vec2 i=floor(p),u=smoothstep(vec2(0),vec2(1),fract(p));return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);}
// flat patches: nearest of jittered points
vec3 chip(vec2 p){
	vec2 i=floor(p),f=fract(p);
	float a=9.,b=9.,id=0.;
	for(int y=-1;y<2;y++)for(int x=-1;x<2;x++){
		vec2 g=vec2(float(x),float(y));
		vec2 o=g+.15+.7*vec2(hash(i+g),hash(i+g+71.))-f;
		float d=dot(o,o);
		if(d<a){b=a;a=d;id=hash(i+g+19.);}else if(d<b)b=d;
	}
	return vec3(id,sqrt(b)-sqrt(a),sqrt(a));
}
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;tilt=NORMAL.xz;}
uniform sampler2DArray prints : filter_nearest;
uniform ivec2 tile_grid;
uniform vec2 print_origin;
uniform float print_time;
vec2 imprint(ivec2 cell){
 ivec2 tile=cell/128;
 if(any(lessThan(cell,ivec2(0)))||any(greaterThanEqual(tile,tile_grid))) return vec2(0.);
 vec4 mark=texelFetch(prints,ivec3(cell%128,tile.x+tile.y*tile_grid.x),0);
 float age=print_time-mark.r;
 return mark.ba*(1.-smoothstep(vec2(.26*mark.g,1.),vec2(max(.01,mark.g),7.),vec2(age)));
}
vec2 footprint(vec2 pos){
 vec2 pixel=(pos-print_origin)*16.-.5;
 ivec2 i=ivec2(floor(pixel));
 vec2 f=fract(pixel);
 return mix(mix(imprint(i),imprint(i+ivec2(1,0)),f.x),
            mix(imprint(i+ivec2(0,1)),imprint(i+1),f.x),f.y);
}
#ifdef HAZE
// country beyond the map fades into the sky colour; switched on only in the materials of apron.gd
uniform vec4 haze_box=vec4(0.,0.,1e6,1e6);
uniform vec3 haze:source_color=vec3(.616,.718,.788);
float haze_at(vec2 p){return haze_box.z>1e5?0.:smoothstep(6.,56.,length(max(abs(p-haze_box.xy)-haze_box.zw,vec2(0.))));}
#endif
void fragment(){
	vec2 p=world.xz;
	float px=max(fwidth(p.x)+fwidth(p.y),.004);
	// Each part is counted only where it can show: the limits below leave room for the noise on every border.
	bool under=UV2.x<.1;      // river bed
	bool lived=wear_box.z>0.;
	vec4 life=lived?texture(wear,(p-wear_box.xy)*wear_box.zw):vec4(0.);
	bool shore=UV2.x<(lived?3.4:1.7);
	bool road=UV.x<2.8||life.g>.25;
	float s=0.;
	vec3 c=vec3(0.);
	vec3 grass=vec3(0.);
	Floor base=Floor(vec3(0.),0.,vec3(0.),0.,vec3(0.),vec2(0.),0.,0.);
	if(floor_on&&!under) base=floor_at(p,px,UV.x+life.r*4.,COLOR.g,UV2.x);
	bool hidden=base.body>.995;       // nothing of the grass can be seen here
	bool rich=nature>.5&&!hidden;
	vec2 gx=dFdx(p),gy=dFdy(p),off=vec2(dFdx(UV.y),dFdy(UV.y));      // taken here: inside a branch they are not to be trusted
	vec2 across=vec2(off.x*gy.y-off.y*gx.y,off.y*gx.x-off.x*gy.x)/(gx.x*gy.y-gx.y*gy.x);       // which way the road is wide
	vec4 turf=vec4(.5),earthy=vec4(.5),shingle=vec4(.5);
	vec2 lean=vec2(0.);               // slope of the small things, for the light
	float small=.5;
	if(rich){
		turf=textureGrad(coat,vec3(p/16.5,0.),gx/16.5,gy/16.5);
		small=.5+(turf.a-.5)*.9;
	}else if(!hidden) small=n(p*2.3)*.6+n(p*5.1+3.)*.4;
	float ember=0.;
	if(!under&&!hidden){
	vec4 wide=vec4(.5),mid=vec4(.5);
	if(rich){
		wide=textureGrad(field_map,p/96.,gx/96.,gy/96.);
		mid=textureGrad(field_map,p.yx/47.+.31,gx.yx/47.,gy.yx/47.);
	}
	float big=rich?mid.r:n(p*.16+7.)*.6+n(p*.55)*.4;
	// brushy patches of two close greens
	float brush=rich?mid.a:n(vec2(p.x*1.15+p.y*.5,p.y*2.1-p.x*.4)+n(p*1.7)*1.3);
	grass=mix(land_deep,land_light,smoothstep(.28,.74,big*.72+brush*.28));
	grass*=mix(.945,1.04,smoothstep(.46,.54,brush*.6+small*.4));
	if(rich&&country==0){
	// blades: dark at the root, warm at the tip; dry families; the soil looks through where the mounds stand apart
	float dry=smoothstep(.56,.74,wide.b*.62+brush*.30+(turf.a-.5)*.22);
	grass=mix(grass,straw*mix(.72,1.,brush),dry*.44);
	// the large drawing first: dark rich pools, light trodden glades, their rims torn along the mounds; the blades only whisper over it
	float tear=(turf.a-.5)*.20+(brush-.5)*.16;
	float lush=smoothstep(.50,.60,wide.r+tear);
	float glade=smoothstep(.55,.63,wide.g+tear)*(1.-lush);
	grass*=mix(vec3(1.),vec3(.70,.86,.80),lush);
	grass=mix(grass,grass*vec3(1.10,1.05,.98)+vec3(.016,.012,.0),glade);
	grass*=vec3(.90,.90,.95);                                       // a shade under the machines: they are to be seen first
	grass*=mix(vec3(.62,.71,.66),vec3(1.28,1.31,1.02),smoothstep(.10,.92,turf.b));
	lean=(turf.rg*2.-1.)*.42;
	earthy=textureGrad(coat,vec3(p/9.3+vec2(.37,.11),1.),gx/9.3,gy/9.3);
	float open=smoothstep(.50,.80,wide.a)*.50;
	float gap=smoothstep(-.07,.07,open-turf.a+(earthy.a-.5)*.25);
	vec3 soil=mix(soil_deep,soil_light,earthy.b)*mix(.55,1.35,earthy.b);
	grass=mix(grass,soil*mix(vec3(1.02,1.,.88),vec3(.74,.80,.60),smoothstep(.1,.9,UV2.y)),gap*.85);
	lean=mix(lean,(earthy.rg*2.-1.)*.6,gap);
	}
	grass=mix(grass*land_low,grass,smoothstep(.1,.9,UV2.y));
	if(rich&&country>0){
	float tear=(turf.a-.5)*.22+(brush-.5)*.16;
	earthy=textureGrad(coat,vec3(p/9.3+vec2(.37,.11),1.),gx/9.3,gy/9.3);
	lean=turf.rg*2.-1.;
	if(country==1){
		// dunes: long warm swells, ripples where the wind plays, a hard pale crust where it has swept, grit in its lee
		float swell=smoothstep(.40,.66,wide.r+tear);
		float hard=smoothstep(.53,.64,wide.g+tear)*(1.-swell);
		float lag=smoothstep(.57,.70,wide.a+tear);
		grass=mix(land_deep,land_light,.16+.74*swell+.34*(big-.5));
		grass=mix(grass,grass*vec3(1.16,1.18,1.24)+vec3(.030,.034,.030),hard);
		// red earth shows where the sand is thin
		float thin=smoothstep(.54,.68,wide.b+tear*.8)*(1.-swell);
		grass=mix(grass,mix(soil_deep,soil_light,earthy.b)*mix(.85,1.55,earthy.b),thin*.55);
		float play=mix(.42+.34*swell,.26,hard)*(1.-.5*thin);
		grass*=mix(vec3(1.),mix(vec3(.66,.61,.58),vec3(1.26,1.25,1.20),smoothstep(.10,.92,turf.b)),play);
		lean*=mix(.55,.22,hard);
		shingle=textureGrad(coat,vec3(p/8.1+vec2(.2,.63),2.),gx/8.1,gy/8.1);
		float bits=smoothstep(-.05,.06,lag*.62-(1.-shingle.a)*.86);
		grass=mix(grass,mix(pebble_deep,pebble_light,shingle.b)*mix(.7,1.35,shingle.b),bits*.80);
		lean=mix(lean,(shingle.rg*2.-1.)*.75,bits);
	}else if(country==2){
		// snow: packed bright backs and blue hollows of the drifts; where the wind or the sun has eaten it, frozen turf with last year's grass
		float back=smoothstep(.40,.62,wide.r+tear);
		float blue=smoothstep(.50,.64,wide.g+tear);
		grass=mix(land_deep,land_light,.25+.60*back+.30*(big-.5));
		grass*=mix(vec3(1.),vec3(.86,.93,1.03),blue*.75);
		grass*=mix(vec3(.80,.86,.95),vec3(1.12,1.10,1.06),smoothstep(.06,.94,turf.b));
		lean*=.52;
		float thaw=smoothstep(.585,.70,wide.a*.62+wide.b*.38);
		float gap=smoothstep(-.035,.035,thaw*.86-turf.a*.72-.12+(earthy.a-.5)*.16);
		vec3 frozen=mix(soil_deep,soil_light,earthy.b)*mix(.62,1.25,earthy.b);
		frozen=mix(frozen,straw*mix(.45,1.35,earthy.b),smoothstep(.40,.56,mid.b+(earthy.a-.5)*.5)*.85);
		frozen=mix(frozen,vec3(.105,.130,.050)*mix(.6,1.6,earthy.b),smoothstep(.54,.66,mid.a+(earthy.a-.5)*.4)*.70);        // moss keeps green under it
		grass*=1.-.30*smoothstep(-.16,-.03,thaw*.86-turf.a*.72-.12)*(1.-gap);        // the rim of the snow is thin, wet and blue
		grass=mix(grass,frozen,gap*.94);
		lean=mix(lean,(earthy.rg*2.-1.)*.7,gap);
	}else{
		// ash: a crust that has sintered into plates, pale dust over it in tongues, cinders; far from roads some seams are still hot
		float dust=smoothstep(.44,.62,wide.r+tear*1.2);
		float slag=smoothstep(.55,.66,wide.g+tear);
		grass=mix(land_deep,land_light,.35+.40*(big-.5)+.35*brush);
		grass*=mix(vec3(.50,.48,.49),vec3(1.38,1.36,1.32),smoothstep(.08,.94,turf.b));
		lean*=.62;
		vec3 pale=mix(land_light,straw,.60)*mix(.84,1.16,earthy.b);
		float lies=dust*smoothstep(.10,.55,turf.a+dust*.35);
		grass=mix(grass,pale,lies*.72);
		lean=mix(lean,(earthy.rg*2.-1.)*.4,lies*.7);
		shingle=textureGrad(coat,vec3(p/8.1+vec2(.2,.63),2.),gx/8.1,gy/8.1);
		float bits=smoothstep(-.05,.06,slag*.60-(1.-shingle.a)*.88);
		grass=mix(grass,mix(pebble_deep,pebble_light,shingle.b)*mix(.6,1.4,shingle.b),bits*.85);
		lean=mix(lean,(shingle.rg*2.-1.)*.8,bits);
		// hot fields, where they have always been: black plates of slag, the seams between them glow through a cooling crust
		float field=n(p*.062+51.)*.8+n(p*.21+8.)*.2;
		float hot=smoothstep(.55,.66,field+(turf.a-.5)*.10)*smoothstep(2.2,4.5,UV.x)*smoothstep(2.,4.,UV2.x);
		if(hot>0.){
			vec2 q=p*.27+vec2(n(p*.55),n(p*.55+40.))*.75;
			vec3 slab=chip(q);
			float width=.055+.11*n(p*.8+17.);
			float gap_=slab.y+(turf.a-.45)*.07;
			grass=mix(grass,mix(land_deep*.34,land_deep*.92,slab.x)*mix(.55,1.55,turf.b),hot*.92);
			lean=mix(lean,(turf.rg*2.-1.)*.80,hot);
			float open=smoothstep(.45,1.,hot)*smoothstep(.62,.72,field);
			grass=mix(grass,vec3(.30,.075,.018),(1.-smoothstep(width*.8,width*2.6,gap_))*open*.80);          // heat soaks into the rims
			ember=(1.-smoothstep(width*.35,width,gap_))*open*mix(.75,1.25,mid.r)*(1.-.55*smoothstep(.50,.72,turf.b));     // scabs of crust float on it
		}
	}
	grass=mix(grass*land_low,grass,smoothstep(.1,.9,UV2.y));
	}else if(country==1){
	// wind has combed the sand; coarse gravel lies between the drifts
	float warp=n(p*.21+4.)*5.+n(p*.63)*1.4;
	float wave=sin((p.x*.82+p.y*.57)*2.6+warp*2.2);
	float combed=smoothstep(.36,.62,n(p*.13+21.));
	grass*=1.+combed*(.085*smoothstep(.1,.95,wave)-.075*smoothstep(-.35,-.95,wave));
	float grit=smoothstep(.60,.66,n(p*3.7+5.))*(1.-combed);
	grass=mix(grass,grass*vec3(.80,.76,.74),grit*.8);
	}else if(country==2){
	// drifts with a blue lee side, frozen turf where the wind has swept them off
	float drift=n(vec2(p.x*.20+p.y*.07,p.y*.46-p.x*.12)+n(p*.33)*1.1);
	grass*=mix(vec3(.88,.93,.99),vec3(1.05,1.04,1.02),smoothstep(.34,.60,drift));
	float bare=smoothstep(.755,.785,n(p*.15+33.)*.74+brush*.26+(small-.5)*.10);
	grass=mix(grass,mix(vec3(.205,.200,.120),vec3(.300,.285,.170),brush),bare*.85);
	}else if(country==3){
	// a crust of slag, broken into plates; far from roads and water a few cracks are still hot
	float field=n(p*.062+51.)*.8+n(p*.21+8.)*.2;
	float crust=smoothstep(.55,.66,field+(small-.5)*.10)*smoothstep(2.2,4.5,UV.x)*smoothstep(2.,4.,UV2.x);
	if(crust>0.){
	vec2 q=p*.27+vec2(n(p*.55),n(p*.55+40.))*.75;
	vec3 slab=chip(q);
	grass*=mix(1.,mix(.44,.70,slab.x),crust);
	float width=.05+.10*n(p*.8+17.);
	ember=(1.-smoothstep(width*.35,width,slab.y))*smoothstep(.45,1.,crust)*smoothstep(.62,.72,field);
	grass*=1.-.5*(1.-smoothstep(width,width*2.2,slab.y))*crust;
	}
	// pale ash blown over the rest
	grass*=1.+(1.-crust)*.16*(smoothstep(.40,.66,n(vec2(p.x*.16+p.y*.06,p.y*.42-p.x*.1)+n(p*.4)*.9))-.4);
	}
	if(UV2.y>1.02) grass*=mix(vec3(1.),land_top,smoothstep(1.1,1.9,UV2.y));
	// the floor of a wood: needles and old leaves, thick by the trunks, torn at the edge
	vec2 wood=lived?texture(wood_floor,(p-wear_box.xy)*wear_box.zw).rg:vec2(0.);
	float duff=wood.x;
	if(duff>.02){
	float fleck=n(p*7.3+9.);
	float lies=smoothstep(.34,.58,duff*.92+(n(p*.75+17.)-.5)*.40+(small-.5)*.34);
	vec3 bed=mix(duff_deep,duff_light,smoothstep(.40,.74,fleck*.6+n(p*3.3+27.)*.4));
	bed=mix(bed,grass,.30*brush+.12);
	// on snow it only shows through: needles lie in handfuls
	float seen=country==2?.18+.62*smoothstep(.50,.66,n(p*4.6+31.)*.55+fleck*.45):.80;
	grass=mix(grass,bed*mix(land_low,vec3(1.),smoothstep(.1,.9,UV2.y)),lies*seen);
	}
	c=grass;
	if(road){
	s=n(p*vec2(.9,.9))*.5+n(p*3.1)*.3+small*.2;
	// road: ragged but crisp edge, a thin shaded lip, trodden grass outside
	float d=min(UV.x+life.r*4.,3.-life.g*6.)+(n(p*.8+11.)-.5)*.85+(n(p*2.9)-.5)*.42+(small-.5)*.22;
	if(rich) d+=(turf.a-.45)*-.55;                 // mounds hang over the edge
	c=rich?mix(mix(grass,land_worn*mix(.55,1.35,turf.b),.55),grass,smoothstep(.0,.75,d+(brush-.5)*.4)):mix(land_worn,grass,smoothstep(.0,.62,d+(brush-.5)*.3));
	vec3 earth=mix(road_deep,road_light,smoothstep(.25,.75,s));
	float middle=UV.y+(n(p*.5)-.5)*.3;
	float track=abs(middle-.82);
	float w=(1.-smoothstep(.17,.36,track+(n(p*2.2)-.5)*.16))*(1.-wood.y);
	vec2 bed_lean=vec2(0.);
	if(rich){
		shingle=textureGrad(coat,vec3(p/8.1+vec2(.2,.63),2.),gx/8.1,gy/8.1);
		float in_road=smoothstep(.15,.6,-d);
		// two wheel ruts pressed into the ground: smooth bottom, a lip thrown up on both sides
		float rut=(1.-smoothstep(.10,.34,track+(earthy.a-.5)*.10))*in_road*(1.-wood.y);
		earth=mix(road_deep,road_light,.30+.5*s)*mix(vec3(1.),mix(vec3(.60,.56,.54),vec3(1.36,1.38,1.40),earthy.b),mix(.85,.35,rut));
		earth*=1.-.24*rut;
		earth*=mix(.84,1.12,smoothstep(.30,.70,n(p*.17+45.)*.65+n(p*.6+3.)*.35));        // wide slopes and yards are not one tone
		earth*=1.+.16*smoothstep(.30,.40,track)*(1.-smoothstep(.40,.62,track))*in_road*(1.-wood.y);
		float wall=sign(middle-.82)*smoothstep(.08,.20,track)*(1.-smoothstep(.26,.42,track))*in_road*(1.-wood.y);
		bed_lean=(earthy.rg*2.-1.)*mix(.75,.25,rut)-clamp(across,-1.5,1.5)*wall*.42;
		// crumbs and pebbles gather along the edge and between the wheels
		float rim=(1.-smoothstep(.05,.95,-d))*.60+.26*(1.-smoothstep(.15,.45,abs(middle)))+.34*smoothstep(.52,.78,n(p*.7+37.));
		float peb=smoothstep(-.04,.05,rim-(1.-shingle.a)*.92-rut*.3);
		earth=mix(earth,mix(pebble_deep,pebble_light,shingle.b)*mix(.7,1.45,shingle.b)*vec3(1.12,1.03,.92),peb*.88);
		bed_lean=mix(bed_lean,(shingle.rg*2.-1.)*.9,peb);
		// grass holds on between the wheels
		// no two alike: it swells, thins out and breaks off; the blades themselves make the edge, towards the ruts only the tallest are left
		float swell=n(p*.31+17.)*.66+n(p*1.05+53.)*.34;
		float reach=.56*smoothstep(.40,.74,swell)*(.45+1.1*n(p*.83+29.));
		float strip=1.-smoothstep(reach*.10,reach+.10,abs(middle)+(n(p*2.7+71.)-.5)*.30);
		strip*=smoothstep(.02,.16,reach)*ridge_much;
		float holds=smoothstep(.0,.30,strip*.98-(1.-turf.a)*.92)*(1.-COLOR.b)*(1.-wood.y);
		earth=mix(earth,soil_deep*mix(.7,1.4,earthy.b),strip*.42);                    // held together by the roots
		earth=mix(earth,mix(grass,land_worn*mix(.6,1.3,turf.b),.30+.45*(1.-strip)),holds);
		bed_lean=mix(bed_lean,lean,holds);
	}else earth*=1.-(lived?.32:.17)*w*smoothstep(0.,.5,-d);
	// ramps: two worn ruts, broad pale and dark drifts, a few washouts winding down the slope
	vec2 fall=normalize(tilt+vec2(1e-5,0.));
	vec2 q=vec2(dot(p,vec2(-fall.y,fall.x)),dot(p,fall));
	float slope=smoothstep(.10,.20,length(tilt))*COLOR.b;   // ramps only
	if(slope>0.){
	float drift=n(vec2(q.x*.34+3.,q.y*.11));
	earth*=1.+slope*(.20*(drift-.5)-(lived?.26:.15)*w);
	float wash=abs(n(vec2(q.x*.21+(n(q*.23)-.5)*.5,q.y*.045+9.))-.5);
	float cut=(1.-smoothstep(.012,.040,wash+.016*(small-.5)))*smoothstep(.25,.42,n(vec2(q.x*.2,q.y*.14)+31.));
	earth*=1.-slope*.34*cut;
	if(lived){
	// rain has cut the slope: channels that join on the way down, stones and pale silt in them
	float bend=q.x+(n(vec2(q.x*.12,q.y*.16)+3.)-.5)*3.2;
	float gully=abs(fract(bend*.27+.5*n(vec2(floor(bend*.27),q.y*.05)+70.))-.5);
	float runs=smoothstep(.30,.50,n(vec2(bend*.27,q.y*.09)+88.));
	float deep=1.-smoothstep(.03,.15,gully+(small-.5)*.06);
	earth*=1.-slope*.52*deep*runs;
	earth=mix(earth,road_light*1.30,slope*.62*runs*(smoothstep(.14,.18,gully)-smoothstep(.18,.29,gully)));
	if(rich){
	float roll=smoothstep(.16,.36,shingle.a)*(.10+.75*runs*deep+.20*runs);       // stones have rolled into the channels
	earth=mix(earth,mix(pebble_deep,pebble_light,shingle.b)*mix(.7,1.45,shingle.b)*vec3(1.02,.92,.80),slope*roll*.75);
	bed_lean=mix(bed_lean,(shingle.rg*2.-1.)*.9,slope*roll);
	}else{
	vec3 grit=chip(p*4.6);
	earth=mix(earth,mix(road_deep*.62,pebble_light*vec3(1.,.93,.84),grit.x),slope*step(.86,grit.x)*smoothstep(.04,.09,grit.y)*.70);
	}
	}
	earth*=1.+slope*.10*(smoothstep(.038,.052,wash)-smoothstep(.052,.10,wash))*smoothstep(.25,.42,n(vec2(q.x*.2,q.y*.14)+31.));
	d+=slope*(.5*(small-.5)+.9*(brush-.5));
	}
	earth*=mix(.80,1.,smoothstep(.02,.30,-d));
	float turf_edge=rich?smoothstep(-px-.05,px+.05,d):smoothstep(-px,px,d);
	c=mix(earth,c,turf_edge);
	if(rich) lean=mix(bed_lean,lean,turf_edge);
	if(lived&&country==2){
	// snow and road have no border: a belt of slush, tongues of snow on the earth, thick on the ridge between the ruts
	// and on the shoulders, none where the tracks run
	float churn=n(p*.95+41.)*.52+n(p*2.7+7.)*.32+small*.16;
	vec3 slush=mix(earth*1.55,grass*vec3(.60,.61,.64),.35+.45*small);
	float belt=1.-smoothstep(.10,1.30,abs(d+.10)+(churn-.5)*2.4);
	c=mix(c,slush,belt*.90);
	float ridge=UV.y<2.6&&wood.y<.5?max(1.-smoothstep(.16,.50,UV.y),smoothstep(1.15,1.60,UV.y)):.62;
	float lies=smoothstep(.55,.64,churn*.70+ridge*.36-smoothstep(1.2,4.5,-d)*.10)*(1.-slope*.35);
	c=mix(c,grass*vec3(.90,.92,.95),lies*.88*(1.-smoothstep(.0,.6,d)));
	c*=1.-.34*w*smoothstep(.3,-.4,d)*step(UV.y,2.6);
	}
	}
	}
	// bare spot where a deposit stood: grass creeps back from the rim and through the soil
	float spot_shade=1.;
	bool listed=spot_grid.w>.5;
	ivec4 here=listed?ivec4(round(texelFetch(spot_map,clamp(ivec2((p-spot_grid.xy)/spot_grid.z),ivec2(0),textureSize(spot_map,0)-1),0)*255.)):ivec4(0);
	for(int k=0;k<(listed?4:spot_count);k++){
		int i=listed?here[k]-1:k;
		if(i<0) break;
		vec3 o=spots[i].xyz;
		float far=distance(p,o.xy)/o.z;
		if(far>1.9) continue;
		spot_shade=min(spot_shade,mix(1.,mix(.5,1.,smoothstep(.55,1.9,far)),spot_state[i].x));
		if(rich) spot_shade=min(spot_shade,mix(1.,mix(.50,1.,smoothstep(.92,1.34,far+(turf.a-.5)*.16)),spot_state[i].x));
		float bare=spot_state[i].y;
		if(bare<=0.) continue;
		s=n(p*vec2(.9,.9))*.5+n(p*3.1)*.3+small*.2;
		float rim=far+(n(p*.9+3.)-.5)*.34+(n(p*2.9)-.5)*.20+(small-.5)*.10;
		float gone=rim-mix(.10,.86,smoothstep(0.,.8,bare));
		float soft=.02+px*.3;
		vec3 soil=mix(soil_deep,soil_light,smoothstep(.3,.7,s))*mix(.86,1.,smoothstep(.0,.12,-gone));
		vec3 worn=mix(land_worn,grass,smoothstep(0.,.22,gone));
		float show=smoothstep(0.,.18,bare);
		c=mix(c,mix(soil,worn,smoothstep(-soft,soft,gone)),show*(1.-smoothstep(.18,.24,gone)));
	}
	float ice=0.;
	// river bank and bed
	if(shore&&!hidden){
	vec3 stone,sand=mix(bank_deep,bank_light,small);
	float few;
	if(rich){
		shingle=textureGrad(coat,vec3(p/8.1+vec2(.2,.63),2.),gx/8.1,gy/8.1);
		stone=mix(pebble_deep,pebble_light,shingle.b)*mix(.62,1.35,shingle.b);
		sand=mix(bank_deep,bank_light,shingle.b)*mix(.7,1.1,shingle.b);
		few=smoothstep(.10,.22,shingle.a)*smoothstep(-.10,.25,UV2.x);
	}else{
	vec3 peb=chip(p*1.75);
	stone=mix(pebble_deep,pebble_light,peb.x)*mix(.62,1.,smoothstep(.02,.14,peb.y));
	few=step(.52,peb.x)*smoothstep(.06,.12,peb.y);
	}
	vec3 bank=mix(sand,stone,few);
	bank*=mix(.50,1.,smoothstep(-1.95,-1.05,UV2.y*4.));   // darker with real depth, so a ford stays bright
	float edge=UV2.x+(n(p*1.4)-.5)*.7+(small-.5)*.25;
	float brink=.72;
	if(lived){
	// a beach: gravel, then earth that the water keeps dark; now a step wide, now three
	float broad=n(p*.21+60.);
	brink=.95+.55*broad;
	float dry=brink+.55+.95*broad;
	vec3 mud=mix(road_deep,road_light,small)*vec3(.50,.47,.46);
	mud=mix(mud,stone*.62,few*(rich?.8:.6));
	c=mix(mud,c,smoothstep(dry-.10-px,dry+.10+px,edge+(n(p*2.6+9.)-.5)*.55));
	bank*=mix(1.,.80,smoothstep(.35,.9,edge));
	}
	if(rich&&country==2){
		// a shelf of ice along the water, broken at its rim, old snow frozen into it
		float shelf=UV2.x+(n(p*1.9+4.)-.5)*.42+(turf.a-.5)*.22;
		ice=(1.-smoothstep(.62-px,.66+px,shelf))*smoothstep(-.05,.05,UV2.x);
		vec3 sheet=mix(vec3(.30,.46,.56),vec3(.66,.78,.84),smoothstep(.20,.80,turf.b*.6+shingle.b*.4));
		bank=mix(bank,mix(sheet,vec3(.80,.85,.89),smoothstep(.50,.64,shelf)),ice*.92);
	}
	c=mix(bank,c,smoothstep(brink-px,brink+px,edge));
	if(rich) lean=mix((shingle.rg*2.-1.)*.9,lean,smoothstep(brink+.35,brink+.65,edge));
	if(!lived) c*=mix(1.,.82,(1.-smoothstep(.72,1.1,edge))*step(.72,edge));
	}
	// burnt ground: soot, thin and streaky at the rim; wet ground: dark, glossy in the hollows
	float soot=smoothstep(.12,.80,life.a+(small-.5)*.34+(n(p*1.3+5.)-.5)*.22);
	if(life.a<=0.) soot=0.;
	c=mix(c,vec3(.050,.043,.038)*mix(.7,1.5,small),soot*.90);
	float damp=life.b<=0.?0.:smoothstep(.10,.62,life.b+(n(p*.9+2.)-.5)*.46+(small-.5)*.16);
	c*=mix(vec3(1.),vec3(.44,.40,.40),damp);
	c=mix(mix(c,base.soil,base.dirt),base.colour,base.body);
	vec2 imprint_value=footprint(p);
	if(nature>.5){
		// a track is pressed in, not painted on: its sides take the light, deepest in snow and sand
		vec2 way=vec2(dFdx(imprint_value.x),dFdy(imprint_value.x));
		vec2 sink=vec2(way.x*gy.y-way.y*gx.y,way.y*gx.x-way.x*gy.x)/(gx.x*gy.y-gx.y*gy.x);
		lean+=clamp(sink,-9.,9.)*(country==2?.075:country==1?.060:.026)*(1.-base.body);
	}
	float dark=mix(1.-smoothstep(.13,.24,c.g),base.pale,base.body);
	// tracks darken the ground, but leave pale dust on the dark plates
	c=mix(c,vec3(.30,.25,.17),base.body*dark*min(.62,imprint_value.x*1.25));
 c*=1.-(1.-base.body*mix(.08,.95,dark))*min(vec3(.71),imprint_value.x*(rich&&country==2?vec3(.62,.56,.44):rich&&country==1?vec3(.46,.56,.66):vec3(.75,1.,1.16))+imprint_value.y*vec3(.48,.43,.33));
 c=mix(c,track_ink,step(.001,track_ink.r)*(1.-base.body)*min(.55,imprint_value.x));
 float shade=mix(COLOR.r,1.,.6*max(base.body,base.dirt))*spot_shade;   // old contact shade fades under the floor
	ALBEDO=c*mix(vec3(.62,.70,.92),vec3(1.),shade)*shade;
	float pool=damp*smoothstep(.60,.74,n(p*1.1+13.)*.7+small*.3)*(1.-base.body);
	pool=max(pool,ice*.75);
	ROUGHNESS=mix(mix(1.,.22,pool),.46,base.body);
	SPECULAR=mix(pool*.55,base.gloss,base.body);
	if(rich) NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(lean.x,0.,lean.y,0.)).xyz*(1.-base.body)*(1.-pool));
	if(base.body>.0) NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(base.slope.x,0.,base.slope.y,0.)).xyz*base.body);
	EMISSION=base.glow+(rich?mix(vec3(.55,.045,.0),vec3(1.22,.40,.06),smoothstep(.10,.85,ember)):vec3(1.30,.36,.05))*ember*(1.-base.body)*shade;
#ifdef HAZE
	float far_off=haze_at(world.xz);
	ALBEDO*=1.-far_off;
	EMISSION=(rich?EMISSION*(1.-far_off):vec3(0.))+haze*far_off;
#endif
}
