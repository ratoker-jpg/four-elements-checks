shader_type sky;
// The sky of the film: the haze of the country at the horizon, so the far land melts into it, deeper overhead, soft clouds.
uniform vec3 low:source_color=vec3(.62,.72,.79);
uniform vec3 high:source_color=vec3(.2,.42,.7);
uniform vec3 cloud:source_color=vec3(1.,.96,.9);
uniform float amount=.55;
float hash(vec2 p){p=fract(p*vec2(.1031,.1030));p+=dot(p,p.yx+33.33);return fract((p.x+p.y)*p.x);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);}
float heap(vec2 p){return n(p)*.5+n(p*2.1+7.)*.27+n(p*4.3+3.)*.15+n(p*8.9)*.08;}
void sky(){
	float h=max(EYEDIR.y,0.);
	vec3 c=mix(low,high,1.-exp(-h*3.6));
	vec2 p=EYEDIR.xz/(h+.16)*1.3;
	float k=smoothstep(.5,.78,heap(p))*smoothstep(.02,.16,h)*amount;
	float lit=smoothstep(.45,.8,heap(p+vec2(.12,.08)));
	COLOR=mix(c,mix(cloud,mix(low,high,.35),lit*.55),k);
}
