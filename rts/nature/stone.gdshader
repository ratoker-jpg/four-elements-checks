shader_type spatial;
// Weathered stone (blender/nature/stones.py). stones.png: r,g,b slope in the axes of the stone, a tone with the small shade in it.
// Every stone stands upright and is only turned: the turn is carried to the picture, no tangents needed.
// BED: the nest of a deposit. COLOR.r when this stone starts to go, .g how deep it must sink (half), .b its turn, UV2 where it slumps.
uniform sampler2D stones : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray coat : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 rock=vec3(.275,.238,.255);
uniform vec3 soil=vec3(.255,.180,.095);
uniform vec3 moss_deep=vec3(.085,.150,.016);
uniform vec3 moss_light=vec3(.300,.400,.060);
uniform float mossy=1.;
uniform float cover=0.;         // 0 moss in patches, 1 a cap that lies on everything that looks up: snow, less of it sand and ash
uniform float beds=0.;          // soft rock: the wind has eaten its beds out
uniform vec3 nest=vec3(.66,.67,.74);
varying vec3 world;
varying vec2 turn;
varying float above;       // metres over the foot of the stone
varying float big;         // 0 a pebble, 1 a rock
varying vec3 tint;
varying float bare;        // inside a nest nothing grows
#ifdef BED
instance uniform float sink=0.;
#endif
#ifdef FLOOR
#include "res://rts/plating_root.gdshaderinc"
#endif
void vertex(){
	#ifdef FLOOR
	if(UV2.x<-.5) VERTEX.y=mix(-.30,VERTEX.y,smoothstep(.35,1.,grown((MODEL_MATRIX*vec4(VERTEX,1.)).xyz)));      // a wide heap goes stone by stone
	else VERTEX*=grown(MODEL_MATRIX[3].xyz);
	#endif
	float size=length(MODEL_MATRIX[1].xyz);
	turn=normalize(vec2(MODEL_MATRIX[0].x,MODEL_MATRIX[0].z));
	tint=COLOR.rgb;
	bare=1.;
	big=smoothstep(.35,1.3,size);
	#ifndef BED
	if(UV2.x<-.5){           // many stones in one mesh: UV2.y the turn of each
		float mine=UV2.y*6.2831853;
		bare=0.;              // rolled stones carry no moss
		turn=vec2(turn.x*cos(mine)+turn.y*sin(mine),turn.y*cos(mine)-turn.x*sin(mine));
	}
	#endif
	#ifdef BED
	tint=vec3(1.);
	big*=.4;
	bare=smoothstep(.85,1.20,length(VERTEX.xz));
	tint=nest*mix(.72,1.,smoothstep(.75,1.35,length(VERTEX.xz)));       // darker and colder than the land, darkest round the crystals
	float own=COLOR.b*6.2831853;
	turn=vec2(turn.x*cos(own)-turn.y*-sin(own),turn.y*cos(own)+turn.x*-sin(own));
	float k=clamp((sink-COLOR.r)/.42,0.,1.);
	k=k*k*(1.6-.6*k);
	VERTEX.y-=k*COLOR.g*2.;
	VERTEX.xz+=UV2*k;
	#endif
	above=VERTEX.y*size;
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec4 q=texture(stones,UV);
	vec3 n=q.rgb*2.-1.+vec3(0.,.01,0.);
	n=normalize(vec3(turn.x*n.x-turn.y*n.z,n.y,turn.y*n.x+turn.x*n.z));
	// the sheet is made for a stone of a metre: on the big ones the grain of the cliffs goes on
	vec3 side=normalize(abs(n.y)>.75?vec3(1.,0.,0.):vec3(n.z,0.,-n.x));
	vec4 grain=texture(coat,vec3(vec2(dot(world,side),abs(n.y)>.75?world.z:-world.y)/3.7,3.));
	n=normalize(n+(side*(grain.r*2.-1.)+vec3(0.,-(grain.g*2.-1.),0.))*(.18*big+.42*beds*step(.02,big)));
	q.a=clamp(.5+(q.a-.5)*1.12+(grain.b-.5)*.26*big,0.,1.);
	vec3 c=rock*tint*mix(vec3(.46,.44,.50),vec3(1.66,1.63,1.56),smoothstep(.02,.98,q.a));
	c*=mix(vec3(1.),mix(vec3(.66,.60,.58),vec3(1.26,1.18,1.06),smoothstep(.30,.72,grain.b)),beds*(1.-smoothstep(.45,.80,n.y)));      // pale and red beds one over another
	c*=clamp(.90+.60*dot(n,vec3(-.72,.42,.12)),.44,1.46);          // the painter's light: upper left of the screen, as on the plants
	// earth splashed up the foot, moss on what looks up and in the hollows of the shaded side
	float low=1.-smoothstep(.0,.42,above+(q.a-.5)*.35);
	low*=mix(1.,smoothstep(-.10,.55,dot(n.xz,vec2(.55,.83))),max(cover,beds));        // snow and sand are blown up one side only
	c=mix(c,soil*mix(.55,1.35,q.a),low*mix(mix(.55,.30,step(tint.b,.8)),.92,max(cover,beds)*step(.8,tint.b)));
	vec4 turf=texture(coat,vec3(world.xz/7.,0.));
	float place=.5+.5*sin(world.x*.9+sin(world.z*.7)*1.7);
	q.a=clamp(q.a+(grain.b-.5)*1.05*beds,0.,1.);
	float moss=mossy*smoothstep(.52,.60,n.y*.72+(1.-q.a)*.12+place*.26+(turf.a-.5)*.16-.27);
	c=mix(c,mix(moss_deep,moss_light,turf.b*.9+.22*n.y-.05),moss*.94*bare);
	// a cap lies thick on what looks up, its rim torn, a blue shade under it; it drifts up the lee side of the foot
	float warm_off=bare;
	float cap=cover*smoothstep(.62,.72,n.y+(turf.a-.5)*.15+(q.a-.5)*.05)*mix(.12,1.,warm_off);      // it fills the cracks, the warmth of the ore keeps it off
	c=mix(c,c*vec3(.72,.76,.86),cover*(1.-cap)*smoothstep(.30,.46,n.y));
	c=mix(c,mix(moss_deep,moss_light,smoothstep(.45,.95,n.y)*.8+.2*turf.b),cap);
	ALBEDO=c;
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
	ROUGHNESS=1.;
	SPECULAR=0.;
}
