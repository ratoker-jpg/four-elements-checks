shader_type spatial;
render_mode unshaded,shadows_disabled;
// What glows on the portal: emitters under the bars, feed lines, the substance in the tank. All in the faction colour.
#include "res://rts/raise/tools/portal.gdshaderinc"
instance uniform vec4 faction : source_color, instance_index(1);
varying flat float kind;
varying vec3 at;
void vertex(){
	kind=unfold(VERTEX,COLOR);
	at=VERTEX;
}
void fragment(){
	float light=state.y;
	float tone;
	if(kind>8.5 || (kind>.5 && kind<1.5)){
		// a row of lenses with a light running along it
		bool carriage=kind>8.;
		float along=carriage ? at.x : at.x+at.z;
		float px=max(fwidth(along)*4.,.001);
		float lens=mix(smoothstep(.10,.18,abs(fract(along*4.)-.5)),.8,clamp(px,0.,1.));
		float run=carriage ? .75+.25*sin(at.x*5.-TIME*14.) : .30+.70*pow(.5+.5*sin(along*1.6-TIME*5.),4.);
		tone=mix(.10,.35+.65*lens,1.)*mix(.12,1.25*run,light);
	}
	else if(kind<2.5){
		// the feed: portions leave the tank and run out to the bars
		float along=at.y+abs(at.x)+max(at.z,0.);
		tone=mix(.22,.45+.95*smoothstep(.62,.95,fract(along*.55-TIME*1.7)),light);
	}
	else{
		tone=.80+.16*sin(at.z*9.+TIME*(1.5+4.*light))+.08*sin(at.z*23.-TIME*2.);
	}
	vec3 hue=faction.rgb;
	ALBEDO=mix(hue,sqrt(hue),.30*smoothstep(.7,1.3,tone))*tone*1.15;
}
