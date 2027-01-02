shader_type spatial;
render_mode unshaded,fog_disabled;
// The sky behind the gate at the hour of the player's clock.
uniform vec3 low:source_color;
uniform vec3 mid:source_color;
uniform vec3 high:source_color;
uniform vec3 sun:source_color;
uniform vec2 sun_at=vec2(.545,.70);
uniform float sun_size=16.;
uniform float stars=0.;
#include "res://rts/ui/menu/studio.gdshaderinc"
void fragment(){
	float y=1.-UV.y;
	vec3 c=mix(low,mid,smoothstep(.18,.45,y));
	c=mix(c,high,smoothstep(.38,.8,y));
	float cloud=noise(UV*vec2(9.,34.)+TIME*.012)*.6+noise(UV*vec2(23.,80.))*.4;
	c=mix(c,mix(c,sun,.35)*1.2,smoothstep(.52,.80,cloud)*smoothstep(.20,.42,y)*.55*(1.-stars*.86));
	float d=length((UV-sun_at)*vec2(2.3,1.));
	c+=sun*(exp(-d*sun_size)+.9*smoothstep(.030,.022,d));
	c+=vec3(.9)*step(.9965,hash(floor(UV*vec2(700.,300.))))*stars*smoothstep(.3,.6,y);
	ALBEDO=c;
}
