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
#include "res://rts/plating.gdshaderinc"
// The country: its colours come from rts/biomes.json, the green one is written here.
uniform vec3 land_deep=vec3(.188,.270,.038);
uniform vec3 land_light=vec3(.292,.356,.058);
uniform vec3 land_worn=vec3(.315,.318,.082);      // trodden rim of roads and bare spots
uniform vec3 land_low=vec3(.74,.86,1.10);         // low ground against the plateaus
uniform vec3 road_deep=vec3(.43,.275,.128);
uniform vec3 road_light=vec3(.565,.385,.195);
uniform vec3 soil_deep=vec3(.36,.245,.125);
uniform vec3 soil_light=vec3(.47,.335,.18);
uniform vec3 bank_deep=vec3(.36,.29,.17);
uniform vec3 bank_light=vec3(.47,.38,.23);
uniform vec3 pebble_deep=vec3(.26,.235,.20);
uniform vec3 pebble_light=vec3(.42,.385,.33);
uniform vec3 track_ink=vec3(0.);                  // tracks on dark ground show pale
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
	bool shore=UV2.x<1.7;
	bool road=UV.x<2.8;
	float s=0.;
	vec3 c=vec3(0.);
	vec3 grass=vec3(0.);
	Floor base=Floor(vec3(0.),0.,vec3(0.),0.,vec3(0.),vec2(0.),0.,0.);
	if(floor_on&&!under) base=floor_at(p,px,UV.x,COLOR.g,UV2.x);
	bool hidden=base.body>.995;       // nothing of the grass can be seen here
	float small=hidden?.5:n(p*2.3)*.6+n(p*5.1+3.)*.4;
	float ember=0.;
	if(!under&&!hidden){
	float big=n(p*.16+7.)*.6+n(p*.55)*.4;
	// brushy patches of two close greens
	float brush=n(vec2(p.x*1.15+p.y*.5,p.y*2.1-p.x*.4)+n(p*1.7)*1.3);
	grass=mix(land_deep,land_light,smoothstep(.28,.74,big*.72+brush*.28));
	grass*=mix(.945,1.04,smoothstep(.46,.54,brush*.6+small*.4));
	grass=mix(grass*land_low,grass,smoothstep(.1,.9,UV2.y));
	if(country==1){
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
	c=grass;
	if(road){
	s=n(p*vec2(.9,.9))*.5+n(p*3.1)*.3+small*.2;
	// road: ragged but crisp edge, a thin shaded lip, trodden grass outside
	float d=UV.x+(n(p*.8+11.)-.5)*.85+(n(p*2.9)-.5)*.42+(small-.5)*.22;
	c=mix(land_worn,grass,smoothstep(.0,.62,d+(brush-.5)*.3));
	vec3 earth=mix(road_deep,road_light,smoothstep(.25,.75,s));
	float track=abs(UV.y+(n(p*.5)-.5)*.3-.82);
	float w=1.-smoothstep(.17,.36,track+(n(p*2.2)-.5)*.16);
	earth*=1.-.17*w*smoothstep(0.,.5,-d);
	// ramps: two worn ruts, broad pale and dark drifts, a few washouts winding down the slope
	vec2 fall=normalize(tilt+vec2(1e-5,0.));
	vec2 q=vec2(dot(p,vec2(-fall.y,fall.x)),dot(p,fall));
	float slope=smoothstep(.10,.20,length(tilt))*COLOR.b;   // ramps only
	if(slope>0.){
	float drift=n(vec2(q.x*.34+3.,q.y*.11));
	earth*=1.+slope*(.20*(drift-.5)-.15*w);
	float wash=abs(n(vec2(q.x*.21+(n(q*.23)-.5)*.5,q.y*.045+9.))-.5);
	float cut=(1.-smoothstep(.012,.040,wash+.016*(small-.5)))*smoothstep(.25,.42,n(vec2(q.x*.2,q.y*.14)+31.));
	earth*=1.-slope*.34*cut;
	earth*=1.+slope*.10*(smoothstep(.038,.052,wash)-smoothstep(.052,.10,wash))*smoothstep(.25,.42,n(vec2(q.x*.2,q.y*.14)+31.));
	d+=slope*(.5*(small-.5)+.9*(brush-.5));
	}
	earth*=mix(.80,1.,smoothstep(.02,.30,-d));
	c=mix(earth,c,smoothstep(-px,px,d));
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
	// river bank and bed
	if(shore&&!hidden){
	vec3 peb=chip(p*1.75);
	vec3 stone=mix(pebble_deep,pebble_light,peb.x)*mix(.62,1.,smoothstep(.02,.14,peb.y));
	vec3 sand=mix(bank_deep,bank_light,small);
	float few=step(.52,peb.x)*smoothstep(.06,.12,peb.y);
	vec3 bank=mix(sand,stone,few);
	bank*=mix(.50,1.,smoothstep(-1.95,-1.05,UV2.y*4.));   // darker with real depth, so a ford stays bright
	float edge=UV2.x+(n(p*1.4)-.5)*.7+(small-.5)*.25;
	c=mix(bank,c,smoothstep(.72-px,.72+px,edge));
	c*=mix(1.,.82,(1.-smoothstep(.72,1.1,edge))*step(.72,edge));
	}
	c=mix(mix(c,base.soil,base.dirt),base.colour,base.body);
	vec2 imprint_value=footprint(p);
	float dark=mix(1.-smoothstep(.13,.24,c.g),base.pale,base.body);
	// tracks darken the ground, but leave pale dust on the dark plates
	c=mix(c,vec3(.30,.25,.17),base.body*dark*min(.62,imprint_value.x*1.25));
 c*=1.-(1.-base.body*mix(.08,.95,dark))*min(vec3(.71),imprint_value.x*vec3(.75,1.,1.16)+imprint_value.y*vec3(.48,.43,.33));
 c=mix(c,track_ink,step(.001,track_ink.r)*(1.-base.body)*min(.55,imprint_value.x));
 float shade=mix(COLOR.r,1.,.6*max(base.body,base.dirt))*spot_shade;   // old contact shade fades under the floor
	ALBEDO=c*mix(vec3(.62,.70,.92),vec3(1.),shade)*shade;
	ROUGHNESS=mix(1.,.46,base.body);
	SPECULAR=base.gloss*base.body;
	if(base.body>.0) NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(base.slope.x,0.,base.slope.y,0.)).xyz*base.body);
	EMISSION=base.glow+vec3(1.30,.36,.05)*ember*(1.-base.body)*shade;
#ifdef HAZE
	float far_off=haze_at(world.xz);
	ALBEDO*=1.-far_off;
	EMISSION=haze*far_off;
#endif
}
