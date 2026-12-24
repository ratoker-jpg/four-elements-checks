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
	tint=vec3(.66,.67,.74)*mix(.72,1.,smoothstep(.75,1.35,length(VERTEX.xz)));       // darker and colder than the land, darkest round the crystals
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
	n=normalize(n+(side*(grain.r*2.-1.)+vec3(0.,-(grain.g*2.-1.),0.))*.18*big);
	q.a=clamp(.5+(q.a-.5)*1.12+(grain.b-.5)*.26*big,0.,1.);
	vec3 c=rock*tint*mix(vec3(.46,.44,.50),vec3(1.66,1.63,1.56),smoothstep(.02,.98,q.a));
	c*=clamp(.90+.60*dot(n,vec3(-.72,.42,.12)),.44,1.46);          // the painter's light: upper left of the screen, as on the plants
	// earth splashed up the foot, moss on what looks up and in the hollows of the shaded side
	float low=1.-smoothstep(.0,.42,above+(q.a-.5)*.35);
	c=mix(c,soil*mix(.55,1.35,q.a),low*mix(.55,.30,step(tint.b,.8)));
	vec4 turf=texture(coat,vec3(world.xz/7.,0.));
	float place=.5+.5*sin(world.x*.9+sin(world.z*.7)*1.7);
	float moss=mossy*smoothstep(.52,.60,n.y*.72+(1.-q.a)*.12+place*.26+(turf.a-.5)*.16-.27);
	c=mix(c,mix(moss_deep,moss_light,turf.b*.9+.22*n.y-.05),moss*.94*bare);
	ALBEDO=c;
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
	ROUGHNESS=1.;
	SPECULAR=0.;
}
