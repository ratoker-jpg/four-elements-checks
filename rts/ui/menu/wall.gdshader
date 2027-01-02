shader_type spatial;
// Painted steel of the hangar: panels, seams, rivets, streaks under them, a band in the colour of the side. Hall units.
#include "res://rts/ui/menu/studio.gdshaderinc"
uniform vec3 paint:source_color=vec3(.30,.36,.42);
uniform vec3 coat:source_color=vec3(.4,.8,.3);
uniform float band=-1.;           // height of the coloured band, below 0 none
uniform vec2 panel=vec2(2.05,2.75);
uniform float unit=2.05;          // hall units in a metre
varying vec3 at;varying vec3 n0;
void vertex(){at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz*unit;n0=normalize(mat3(MODEL_MATRIX)*NORMAL);}
void fragment(){
	vec3 a=abs(n0);
	vec2 p=a.x>a.z?vec2(at.z,at.y):vec2(at.x,at.y);
	if(a.y>.7)p=at.xz;
	vec2 g=p/panel;
	vec2 f=(fract(g)-.5)*panel;
	vec2 e=panel*.5-abs(f);
	float w=max(fwidth(p.x),fwidth(p.y));
	float seam=1.-smoothstep(.018,.030+w,min(e.x,e.y));
	float id=hash(floor(g)+3.);
	// rivets along the seams
	vec2 r=vec2(abs(e.x-.11),abs(fract(p.y*2.2)-.5)/2.2);
	vec2 r2=vec2(abs(e.y-.11),abs(fract(p.x*2.2)-.5)/2.2);
	float rivet=(1.-smoothstep(.028,.036+w,length(r)))+(1.-smoothstep(.028,.036+w,length(r2)));
	float dirt=noise(p*.45+id*9.)*.6+noise(p*1.9)*.25+noise(p*23.)*.15;
	float streak=noise(vec2(p.x*7.,p.y*.35))*smoothstep(0.,1.3,e.y+.4);
	vec3 c=paint*(.80+.30*id)*(.72+.52*dirt);
	c*=1.-.22*streak;
	c=mix(c,coat*.62*(.7+.5*dirt),band>0.?smoothstep(.36,.34,abs(at.y-band))*smoothstep(.30,.42,dirt+.12):0.);
	// worn to the metal only along the edges of the panels
	c=mix(c,vec3(.36,.37,.38),smoothstep(.55,.75,noise(p*7.+2.))*(1.-smoothstep(.0,.16,min(e.x,e.y)))*.5);
	c*=1.-.62*seam;
	c+=rivet*.05;
	ALBEDO=c;
	ROUGHNESS=mix(.42,.72,dirt);METALLIC=.35;SPECULAR=.5;
	NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(0.,seam*.25-rivet*.2,0.,0.)).xyz);
}
