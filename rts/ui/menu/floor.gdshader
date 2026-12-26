shader_type spatial;
// Poured floor of the hangar: big plates, oil and water that mirror the lights, painted lines, worn.
#include "res://rts/ui/menu/studio.gdshaderinc"
uniform vec3 coat:source_color=vec3(.4,.8,.3);
uniform float unit=2.05;          // hall units in a metre
varying vec3 at;
void vertex(){at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz*unit;}
void fragment(){
	vec2 p=at.xz;
	float far=length(p);
	float big=noise(p*.35+9.)*.6+noise(p*.9)*.4;
	float fine=noise(p*9.)*.5+noise(p*31.)*.5;
	vec2 q=abs(fract(p/4.+.5)-.5)*4.;
	float w=fwidth(p.x)+.012;
	float joint=1.-smoothstep(.02,.02+w*1.5,min(q.x,q.y));
	float wet=smoothstep(.40,.60,big);
	vec3 c=mix(vec3(.060,.066,.074),vec3(.105,.110,.116),fine*.7+big*.3);
	c*=1.-.55*joint;
	// a ring round the turntable and the way out to the gate
	float a=atan(p.y,p.x);
	float ring=smoothstep(.10,.07,abs(far-5.45))*step(.35,fract(a/6.2831853*36.));
	float lane=smoothstep(.09,.06,abs(abs(p.x)-3.4))*step(p.y,-4.6)*step(.4,fract(p.y*.55));
	float paint=max(ring,lane)*smoothstep(.25,.55,fine+.25);
	c=mix(c,mix(vec3(.82,.70,.32),coat,.35)*.75,paint*.8);
	ALBEDO=c*(1.-.35*wet);
	ROUGHNESS=mix(.38+.2*fine,.06,wet)+.15*paint;
	METALLIC=0.;SPECULAR=.6;
}
