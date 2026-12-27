shader_type spatial;
render_mode unshaded,cull_back;
// Brushed steel of the logo and the crests: bright worn edges, a glint that can be led across.
#include "res://rts/ui/menu/studio.gdshaderinc"
uniform vec3 tint:source_color=vec3(.93,.92,.90);
uniform float dark=0.;            // 0 polished, 1 burnt black
uniform vec4 aura:source_color=vec4(0.);   // light of the element that falls on the metal, a its strength
uniform vec3 aura_at=vec3(0.);
uniform float sweep=-9.;          // x of the running glint
uniform float show=1.;
uniform vec2 span=vec2(0.,1.);    // foot and top of the thing: the sky lies on its upper half, the ground on the lower one
varying vec3 at;varying vec3 n0;varying float tall;
void vertex(){tall=(VERTEX.y-span.x)/(span.y-span.x);at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;n0=normalize(mat3(MODEL_MATRIX)*NORMAL);}
void fragment(){
	vec3 v=normalize(CAMERA_POSITION_WORLD-at);
	vec3 n=normalize(n0);
	vec2 q=at.xy;
	float grain=noise(q*vec2(5.,150.))*.6+noise(q*vec2(17.,420.)+7.)*.4-.5;
	float blot=noise(q*3.1+3.)-.5;
	n=normalize(n+vec3(blot*.10,grain*.16+blot*.14,0.));
	vec3 l=studio(reflect(-v,n),.16+.10*dark);
	vec3 c=l*mix(tint,vec3(.20,.21,.23),dark);
	// chrome: bright towards the horizon, a dark line, then the ground
	float h=tall+blot*.05+grain*.02;
	vec3 sky=mix(vec3(.36,.45,.56),vec3(1.,.99,.96),smoothstep(1.05,.50,h));
	vec3 land=mix(vec3(.10,.095,.10),vec3(.52,.47,.42),smoothstep(.47,-.05,h));
	vec3 lie=mix(land,sky,smoothstep(.455,.50,h));
	c=mix(c,lie*tint*(1.+.22*grain),.62*(1.-dark)*smoothstep(.75,1.,n0.z));
	float edge=smoothstep(.055,.0,UV.x)*step(.2,n0.z);
	c+=vec3(1.,.98,.94)*edge*(.22+.25*noise(q*22.))*(1.-.5*dark);
	c+=vec3(1.,.97,.90)*exp(-pow((at.x+at.y*.45-sweep)*4.5,2.))*(.55+.45*max(0.,n.z));
	vec3 to=aura_at-at;
	c+=aura.rgb*aura.a*(.12+max(0.,dot(n,normalize(to))))/(.35+dot(to,to)*1.6);
	ALBEDO=c*show;
}
