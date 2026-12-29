shader_type canvas_item;
// Everything but one rounded place is darker; its rim beats and sends a wave.
uniform vec4 hole;
uniform float radius=14.;
uniform float scale=1.;
uniform float dark=.3;
uniform float lit=1.;
uniform float beat=0.;
uniform vec3 coat:source_color=vec3(.5,1.,.5);
varying vec2 at;
void vertex(){at=VERTEX;}
void fragment(){
	vec2 h=hole.zw*.5;
	vec2 q=abs(at-hole.xy-h)-h+radius;
	float d=(length(max(q,vec2(0.)))+min(max(q.x,q.y),0.)-radius)/scale;
	float pulse=.5+.5*sin(beat*4.2);
	float shade=dark*smoothstep(-1.,26.,d);
	float line=smoothstep(2.6+pulse*.8,1.2,abs(d-1.));
	float glow=exp(-max(d,0.)/(7.+pulse*6.))*step(0.,d)*(.35+.35*pulse);
	float p=fract(beat*.7);
	float wave=smoothstep(2.4,.4,abs(d-2.-p*24.))*(1.-p)*.7;
	float ink=clamp(max(line,max(glow,wave)),0.,1.)*lit*smoothstep(0.,.12,dark);
	COLOR=vec4(mix(vec3(0.,.015,.025),coat,ink/max(ink+shade*(1.-ink),.001)),ink+shade*(1.-ink));
}
