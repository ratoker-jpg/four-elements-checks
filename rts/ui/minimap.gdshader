shader_type canvas_item;
// Land, then the colours of the sides, then the fog as the player has it.
uniform sampler2D seen:filter_linear;
uniform sampler2D known:filter_linear;
uniform sampler2D land:filter_nearest;   // see fog_view.land_texture: R how far it is painted, G faction+1
uniform vec2 part=vec2(1.);        // the masks are a little wider than the map
uniform bool fog=false;
uniform vec4 coats[4]:source_color;
void fragment(){
	vec3 c=texture(TEXTURE,UV).rgb;
	if(fog){
		vec4 l=texture(land,UV);
		int who=int(l.g*255.+.5)-1;
		if(who>=0)c=mix(c,coats[clamp(who,0,3)].rgb*(.35+.5*dot(c,vec3(.33))),l.r*.72);
		float s=texture(seen,UV*part).r;
		float k=texture(known,UV*part).r;
		// not seen yet: a dim drawing of the country, nothing alive on it; known: calm; in sight: full colour
		float g=min(.62,dot(texture(TEXTURE,UV).rgb,vec3(.3,.6,.1)));
		vec3 blank=vec3(.040,.054,.060)+vec3(.46,.52,.53)*g*g*1.5+vec3(.13,.15,.155)*g;
		vec3 known_=mix(vec3(dot(c,vec3(.3,.6,.1))),c,.7)*.66;
		c=mix(mix(blank,known_,max(k,s)),c*1.12,s);
	}
	COLOR=vec4(c,1.);
}
