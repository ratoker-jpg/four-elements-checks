shader_type spatial;
// COLOR.r: 1 on a ford, COLOR.g: depth / 2 m.
// UV: metres along and across the stream. UV2: distance from the bank, distance from the nearest stone or pier.
uniform float time;
uniform vec4 water_tone=vec4(0.);      // colour of the country (rts/biomes.json) and how much of it
varying vec3 world;
float hash(vec2 p){
	// whole numbers only: a float hash may round differently in two neighbouring cells and leave straight seams
	uvec2 q=uvec2(ivec2(p))*uvec2(1597334673u,3812015801u);
	uint h=(q.x^q.y)*1597334673u;
	return float((h^(h>>15u))&0xffffu)/65535.;
}
float n(vec2 p){vec2 i=floor(p),u=smoothstep(vec2(0),vec2(1),fract(p));return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);}
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
#ifdef HAZE
// country beyond the map fades into the sky colour; switched on only in the materials of apron.gd
uniform vec4 haze_box=vec4(0.,0.,1e6,1e6);
uniform vec3 haze:source_color=vec3(.616,.718,.788);
float haze_at(vec2 p){return haze_box.z>1e5?0.:smoothstep(6.,56.,length(max(abs(p-haze_box.xy)-haze_box.zw,vec2(0.))));}
#endif
void fragment(){
	float bank=UV2.x,rock=UV2.y;
	float d=min(bank,rock+.12);
	float s=UV.x-time*.85,t=UV.y;
	float bend=n(vec2(s*.22,t*.45))*1.6;
	float broad=n(vec2(s*.17,t*.62+bend));
	vec3 c=mix(vec3(.040,.42,.44),vec3(.008,.185,.27),smoothstep(.1,2.7,bank));
	c*=mix(.88,1.15,smoothstep(.35,.65,broad));
	float ford=COLOR.r;
	c=mix(c,vec3(.045,.60,.62)*mix(.92,1.1,smoothstep(.35,.65,broad)),ford);
	// a broad ford is clear at the banks and deeper in tone along the middle, with slow darker bands of current
	float wide=ford*smoothstep(1.2,6.,bank);
	if(wide>0.){
	float band=n(vec2(s*.10+3.,t*.42+bend*.5));
	c=mix(c,mix(vec3(.018,.40,.47),vec3(.030,.50,.55),smoothstep(.35,.65,band)),wide*.85);
	}
	// long thin glints, only where the current is free
	float lane=t*1.35+bend*1.1;
	float id=floor(lane);
	float x=fract(lane)-.5;
	float run=n(vec2(s*.30+id*17.3,id*3.));
	float width=.075*smoothstep(.62,.80,run);
	float glint=(1.-smoothstep(width*.4,width+.001,abs(x+(n(vec2(s*.8,id))-.5)*.35)))*step(.005,width);
	c=mix(c,vec3(.20,.66,.70),glint*.5*smoothstep(.5,1.3,d));
	// foam: a broken rim and one lapping line behind it
	float foam=0.;
	if(d<1.4){     // only near a bank or a stone
	float wob=(n(vec2(s*1.1,t*1.3))-.5)*.34+(n(world.xz*2.7+vec2(time*.25,0.))-.5)*.22;
	float lap=.06*sin(time*1.5+n(world.xz*.4)*9.);
	float e=d+wob+lap;
	foam=1.-smoothstep(.16,.21,e);
	float line=(1.-smoothstep(.030,.065,abs(e-.46-.1*broad)))*smoothstep(.42,.55,n(vec2(s*.6,t*.7)+4.));
	foam=max(foam,line*.75);
	}
	// the stream breaks where the raised bed begins and ends, and ripples a little over the stones
	float lip=smoothstep(.08,.40,ford)*(1.-smoothstep(.62,.97,ford));
	if(lip>.01){
	float churn=n(vec2(s*.8,t*2.6))*.6+n(vec2(s*1.9,t*5.3)+7.)*.4;
	foam=max(foam,smoothstep(.69,.74,churn*.80+lip*.30)*.85);
	}
	if(ford>0.){
	float ripple=1.-smoothstep(.02,.06,abs(n(vec2(s*.9,t*1.5)+21.)-.5));
	c=mix(c,vec3(.45,.80,.78),ripple*ford*.22);
	}
	c=mix(c,dot(c,vec3(.2126,.7152,.0722))*water_tone.rgb,water_tone.a);
	c=mix(c,vec3(.74,.90,.88),foam);
	ALBEDO=c;
	ALPHA=mix(mix(mix(.50,.93,smoothstep(0.,1.9,bank)),mix(.46,.66,wide),ford),.95,foam)*smoothstep(-.5,-.42,bank);
	ROUGHNESS=.6;
	SPECULAR=.12;
#ifdef HAZE
	float far_off=haze_at(world.xz);
	ALBEDO*=1.-far_off;
	EMISSION=haze*far_off;
	ALPHA=mix(ALPHA,1.,far_off*step(.5,ALPHA));
#endif
}
