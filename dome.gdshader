shader_type spatial;
render_mode unshaded;
// Blue glass of the laboratory: flat facets of six-sided panes. Opaque, the light inside is painted on it.
// UV.x 0 at the seam of a pane .. 1 in its middle, UV.y tone of the facet.
global uniform vec3 sky_fill;
global uniform float sky_night;
instance uniform float power = 0.;       // 0 idle .. 1 at work
instance uniform float sweep = 0.;       // where the light inside is now, radians
instance uniform vec4 look_a = vec4(0.); // an instrument looks in here: direction, strength
instance uniform vec4 look_b = vec4(0.);
instance uniform float made = 1.;        // while it is being built the glass closes from below
varying vec3 here;
varying vec3 up;
void vertex(){here=VERTEX;up=(MODEL_MATRIX*vec4(NORMAL,0.)).xyz;}
void fragment(){
	vec3 dir=normalize(here);
	if(dir.y>made*1.05) discard;
	float face=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	float sun=clamp(dot(normalize(up),normalize(vec3(-.35,.68,.62)))*.5+.5,0.,1.);
	float tone=clamp(UV.y*.62+(sun-.5)*.95,0.,1.);
	vec3 c=mix(vec3(.004,.050,.22),vec3(.012,.19,.52),smoothstep(0.,.55,tone));
	c=mix(c,vec3(.05,.42,.86),smoothstep(.5,1.,tone)*.85);
	c=mix(c,c*vec3(.45,.55,.70),1.-face);
	float gleam=smoothstep(.965,.995,dot(normalize(up),normalize(vec3(-.30,.62,.72))));
	float px=max(fwidth(UV.x),.0005);
	float seam=1.-smoothstep(.035,.035+px*1.5,UV.x);
	// idle: the same glass with nothing behind it
	vec3 idle=mix(vec3(dot(c,vec3(.25,.5,.25))),c,.55)*.40;
	vec3 body=mix(idle,c*.80,power);
	body=mix(body,body*1.5+vec3(.02,.05,.07),seam*.6)+vec3(.16,.22,.25)*gleam;
	// the slow light inside, and the places where the instruments look
	float turn=.5+.5*dot(normalize(dir.xz+vec2(1e-4)),vec2(cos(sweep),sin(sweep)));
	float slow=pow(turn,3.)*(1.-smoothstep(.75,1.,dir.y))*smoothstep(-.1,.25,dir.y);
	float a=smoothstep(.70,1.,dot(dir,normalize(look_a.xyz+vec3(0.,1e-4,0.))))*look_a.w;
	float b=smoothstep(.70,1.,dot(dir,normalize(look_b.xyz+vec3(0.,1e-4,0.))))*look_b.w;
	vec3 lit=vec3(.008,.20,.40)*(.25+1.15*slow)*(.35+1.05*UV.y)+vec3(.05,.50,.66)*(a+b)*.55*(.5+.7*UV.y);
	ALBEDO=body*sky_fill+lit*power*(.75-.33*sky_night);
}
