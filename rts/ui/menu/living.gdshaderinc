// The numeral of the logo, alive: a wave rolls and drops fall from its crest, wind goes along the vine, the sun breathes,
// the flame climbs. One whole picture is bent a little, less and less towards the borders of the elements, so nothing comes apart.
// The clocks come from living.gd: they run faster under the mouse without a jump. Baked by tools/crest/living.py
uniform sampler2D picture:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D map:filter_linear,repeat_disable;
uniform sampler2D drop:source_color,filter_linear_mipmap,repeat_disable;
uniform vec4 clocks=vec4(0.);      // water, leaf, sun, flame, seconds
uniform vec4 alive=vec4(0.);       // 1 under the mouse
uniform vec4 lit=vec4(1.);         // 0 asleep: dark and still, for the loading
uniform float still=0.;            // 1: nothing moves, see the settings
const vec2 SUN=vec2(.658,.307);
float lh(vec2 p){p=fract(p*vec2(.1031,.1030));p+=dot(p,p.yx+33.33);return fract((p.x+p.y)*p.x);}
float ln(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(lh(i),lh(i+vec2(1.,0.)),f.x),mix(lh(i+vec2(0.,1.)),lh(i+1.),f.x),f.y);}
vec4 look(vec2 p,float lod){return textureLod(picture,p,lod);}
// Slides along a stream for ever: two copies half a turn apart, each fades out before it starts anew.
vec4 stream(vec2 p,vec2 way,float t,float lod){
	float a=fract(t),b=fract(t+.5);
	return mix(look(p-way*(a-.5),lod),look(p-way*(b-.5),lod),abs(a*2.-1.));
}
vec4 living(vec2 p,float lod){
	if(any(lessThan(p,vec2(0.)))||any(greaterThan(p,vec2(1.)))) return vec4(0.);
	vec4 m=textureLod(map,p,0.);
	int who=int(texelFetch(map,ivec2(p*vec2(textureSize(map,0))),0).r*3.+.5);
	float on=lit[who],near=alive[who],t=clocks[who];
	float go=m.g*(1.-still)*smoothstep(.2,1.,on);
	vec4 c;
	if(go<.002) c=look(p,lod);
	else if(who==0){
		// the swell runs up the wave and turns over in the crest
		float up=clamp((.56-p.y)/.44,0.,1.);
		vec2 way=mix(vec2(.030,-.034),vec2(-.030,.004),smoothstep(.62,.95,up))*go;
		vec2 q=p+go*vec2(sin(t*1.25+p.y*15.)*.0045,sin(t*1.25+p.x*13.+1.)*.0050)*(.35+up)*(1.+.7*near);
		c=stream(q,way*(1.+.4*near),t*.17,lod);
		float foam=m.b*smoothstep(.45,.75,ln(p*vec2(16.,13.)+vec2(t*.7,-t*.35)));
		c.rgb+=c.a*vec3(.20,.24,.25)*foam*(.7+near);
		float glint=pow(ln(p*30.+vec2(-t*.5,t*.8)),7.);
		c.rgb+=c.a*glint*vec3(.55,.75,.85)*(.7+near);
	}else if(who==1){
		// a gust passes from left to right, the leaves give way more than the stem
		float gust=.45+.55*sin(t*.55-p.x*5.);
		float leaf=.25+m.b*1.2;
		vec2 q=p+go*leaf*gust*(1.+1.1*near)*vec2(sin(t*2.1-p.x*17.+p.y*7.)*.0075,cos(t*1.7-p.x*13.)*.0060);
		c=look(q,lod);
		c.rgb*=1.+.16*m.b*(.6+near)*sin(t*1.7-p.x*13.+1.);
	}else if(who==2){
		vec2 d=p-SUN;
		float r=length(d),a=atan(d.y,d.x);
		float ray=smoothstep(.045,.075,r)*(1.-smoothstep(.10,.17,r));
		float breath=sin(t*1.15)*.5+sin(t*1.15+a*3.)*.35+(ln(vec2(a*2.5+9.,t*.6))-.5)*.8;
		vec2 q=SUN+d*(1.-go*ray*breath*.10*(1.+.7*near));
		// the ball boils
		float ball=1.-smoothstep(.040,.060,r);
		q+=go*ball*.0065*(vec2(ln(p*70.+vec2(t*.6,3.)),ln(p*70.+vec2(7.,-t*.5)))-.5)*2.;
		c=look(q,lod);
		float heat=ray*(.55+.45*breath)+ball*(.35+.35*ln(p*45.-vec2(0.,t*.5)));
		c.rgb*=1.+heat*(.22+.25*near);
		// light wanders in the amber
		c.rgb+=c.a*m.b*vec3(.30,.17,.03)*(1.-ball)*pow(max(0.,sin(p.x*9.+p.y*14.-t*.8)),6.)*(.5+near);
	}else{
		float bend=(ln(vec2(p.x*9.,p.y*7.+t*.55))-.5)*.026+(ln(vec2(p.x*21.,p.y*17.+t*1.1))-.5)*.010;
		vec2 q=p+go*vec2(bend,bend*.35)*(.35+m.b)*(1.+.6*near);
		c=mix(look(q,lod),stream(q,vec2(.010,-.034)*go*(1.+.5*near),t*.21,lod),.55*m.b);
		float tongue=smoothstep(.45,.85,ln(vec2(p.x*8.+sin(p.y*12.+t)*.4,p.y*9.+t*.9)));
		c.rgb+=c.a*m.b*tongue*vec3(.26,.10,.30)*(.8+near);
	}
	// asleep: only the shape of the stone
	float grey=dot(c.rgb,vec3(.3,.55,.15));
	c.rgb=mix(vec3(.060,.075,.090)+grey*vec3(.12,.14,.16),c.rgb,on);
	// drops leave the crest one after another and are gone before the vine
	if(p.x<.50&&p.y<.62&&still<.5&&lit.x>.5) for(int i=0;i<4;i++){
		float n=float(i);
		float life=clocks.x*(.21+.023*n)+n*.27,s=fract(life),turn=floor(life);
		float side=lh(vec2(turn,n*7.+1.));
		vec2 at=vec2(.315+.05*side,.150)+vec2(-.02-.20*s*(.6+.5*side),-.045*s+.52*s*s);
		float size=(.013+.012*lh(vec2(n,turn+3.)))*smoothstep(0.,.10,s)*(1.-smoothstep(.72,1.,s))*(1.+.3*alive.x);
		if(size<.002) continue;
		vec2 v=vec2(-.13,-.045+1.04*s);
		vec2 dir=normalize(v),e=p-at;
		// longer the faster it falls
		vec2 f=vec2(dot(e,dir)/(1.+.5*s),dot(e,vec2(-dir.y,dir.x)));
		vec2 uv=(dir*f.x+vec2(-dir.y,dir.x)*f.y)/size*.5+.5;
		if(all(greaterThan(uv,vec2(0.)))&&all(lessThan(uv,vec2(1.)))){
			vec4 b=textureLod(drop,uv,max(0.,lod+log2(64./(size*2.*512.))));
			b.a*=lit.x;
			c.rgb=mix(c.rgb,b.rgb,b.a);
			c.a=max(c.a,b.a);
		}
	}
	return c;
}
