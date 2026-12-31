// The light of a photo studio, worked out in the shader: what a polished thing sees around itself. r: where it looks.
uniform vec3 warm:source_color=vec3(1.,.93,.82);
uniform vec3 cool:source_color=vec3(.62,.80,1.);
uniform float turn=0.;            // the lamps go round: a glint runs over the metal
float box(float x,float a,float b,float soft){return smoothstep(a-soft,a+soft,x)*smoothstep(b+soft,b-soft,x);}
vec3 studio(vec3 r,float soft){
	float c=cos(turn),s=sin(turn);
	r.xz=vec2(c*r.x-s*r.z,s*r.x+c*r.z);
	vec3 l=mix(vec3(.030,.036,.046),vec3(.20,.23,.27),smoothstep(-.35,.65,r.y));
	l+=warm*1.25*box(r.y,.34,.80,soft)*box(r.x,-.62,.40,soft*1.3);
	l+=cool*.95*box(r.x,.62,.94,soft)*box(r.y,-.45,.75,soft*2.);
	l+=cool*.45*box(r.x,-.97,-.78,soft)*box(r.y,-.6,.5,soft*2.);
	l+=warm*.20*box(r.y,-.62,-.40,soft);
	l*=1.-.55*box(r.y,-.10,.06,soft);
	return l;
}
float hash(vec2 p){p=fract(p*vec2(.1031,.1030));p+=dot(p,p.yx+33.33);return fract((p.x+p.y)*p.x);}
float noise(vec2 p){
	vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
