// The one material of the interface: a rounded sheet of tinted glass lying on the living field.
// GLASS_BLUR: the field is seen through it, blurred (the screen is copied and blurred once a frame, by the engine).
// Without it the sheet is an even dark tint: the cheap kind, see options.gd "glass".
uniform vec4 box=vec4(0.,0.,100.,100.);   // position and size, pixels
uniform vec4 round_=vec4(18.);            // radii: left top, right top, right bottom, left bottom
uniform float k=1.;                       // pixels in a unit of the 1080 screen
uniform vec4 coat:source_color=vec4(1.);
uniform float deep=0.;                    // 0 a plate, 1 a page: how much darker the glass is
uniform float glow=0.;                    // the rim in the colour of the faction: 0..1
uniform int kind=0;                       // 0 a sheet, 1 the whole screen behind a page, 2 the soft shade of the menu
uniform float veil=.6;
#ifdef GLASS_BLUR
uniform sampler2D screen:hint_screen_texture,repeat_disable,filter_linear_mipmap;
#endif
varying vec2 at;
void vertex(){at=VERTEX;}
float hash(vec2 p){p=fract(p*vec2(.1031,.1030));p+=dot(p,p.yx+33.33);return fract((p.x+p.y)*p.x);}
float sheet(vec2 p,vec2 h){
	vec2 side=p.x<0.?round_.xw:round_.yz;
	float r=min(p.y<0.?side.x:side.y,min(h.x,h.y));
	vec2 q=abs(p)-h+r;
	return min(max(q.x,q.y),0.)+length(max(q,0.))-r;
}
#ifdef GLASS_BLUR
vec3 field(vec2 uv,vec2 px,float lod){
	vec2 s=px*exp2(lod)*.9;
	vec3 c=textureLod(screen,uv,lod).rgb*2.;
	c+=textureLod(screen,uv+s*vec2(1.,.4),lod).rgb+textureLod(screen,uv+s*vec2(-.4,1.),lod).rgb;
	c+=textureLod(screen,uv+s*vec2(-1.,-.4),lod).rgb+textureLod(screen,uv+s*vec2(.4,-1.),lod).rgb;
	return c/6.;
}
#endif
// Bright or dark, the field comes out in the narrow band where light words are read.
vec3 tone(vec3 c,float low,float most){
	float g=dot(c,vec3(.299,.587,.114));
	c=max(vec3(0.),mix(vec3(g),c,1.3));
	float to=low+most*g/(g+.42);
	c*=to/max(g,.03);
	return min(c,vec3(to*1.9+.02));
}
void fragment(){
	float dust=(hash(FRAGCOORD.xy)-.5)/255.*2.2;
	if(kind==2){
		// the menu: only a soft shade behind the glass, never a wall
		float a=veil*smoothstep(.62,0.,SCREEN_UV.x)*.8+.35*smoothstep(.72,1.05,SCREEN_UV.y)+.25*smoothstep(.3,-.05,SCREEN_UV.y);
		COLOR=vec4(vec3(.02,.03,.04),clamp(a+dust,0.,1.));
	}else if(kind==1){
		vec2 q=SCREEN_UV-.5;
#ifdef GLASS_BLUR
		vec3 c=field(SCREEN_UV,SCREEN_PIXEL_SIZE,4.);
		c=tone(c,.045,.40);
		c=mix(c,vec3(.10,.14,.16)*(.4+2.*dot(c,vec3(.33))),.45);
		c=mix(c,mix(vec3(.030,.042,.052),coat.rgb*.10,.35),veil)*(1.12-dot(q,q)*.9);
		COLOR=vec4(c+dust,COLOR.a);
#else
		COLOR=vec4(mix(vec3(.030,.042,.052),coat.rgb*.10,.35)*(1.2-dot(q,q)*.9)+dust,(.62+.36*veil)*COLOR.a);
#endif
	}else{
		vec2 h=box.zw*.5;
		vec2 p=at-box.xy-h;
		float d=sheet(p,h);
		vec2 n=vec2(sheet(p+vec2(.5,0.),h)-sheet(p-vec2(.5,0.),h),sheet(p+vec2(0.,.5),h)-sheet(p-vec2(0.,.5),h));
		n/=max(length(n),.001);
		float down=clamp(p.y/h.y*.5+.5,0.,1.);
		vec3 c;
		float a=1.;
		float bend=clamp(1.+d/(9.*k),0.,1.);
		bend*=bend;
#ifdef GLASS_BLUR
		// the thick edge bends the field and shows it sharper than the middle
		vec2 uv=SCREEN_UV-n*bend*20.*k*SCREEN_PIXEL_SIZE;
		// the plates of a page are large: there the field is only a calm wash of colour
		float calm=min(1.,deep*8.);
		c=field(uv,SCREEN_PIXEL_SIZE,mix(mix(3.5,5.3,calm),mix(1.2,3.5,calm),bend)+log2(max(k,.5)));
		c=tone(c,mix(.085,.065,deep),mix(.310,.19,deep));
		// frost: a cool milk in the glass, or grass would turn it into a swamp
		c=mix(c,vec3(.150,.200,.225)*mix(1.,.62,deep)*(.72+dot(c,vec3(.4))),mix(.27,.55,calm));
#else
		c=vec3(.105,.135,.150)*(1.-.25*deep);
		a=.93;
#endif
		c=mix(c,coat.rgb*(.10+.9*dot(c,vec3(.33))),.10);
		c*=mix(1.16,.84,down);
		// light from above lies inside the sheet, a shade gathers at the bottom
		c+=vec3(.95,1.,1.)*.060*exp(-(p.y+h.y)/(20.*k));
		c*=1.-.30*exp(-(h.y-p.y)/(7.*k));
		c+=coat.rgb*glow*.20*exp(d/(10.*k));
		// the rim: a bright hair along the top, glints in two corners, the colour of the side below
		float w=max(1.,1.2*k);
		float hair=smoothstep(w+.6,w-.4,-d);
		float up=max(0.,-n.y);
		float glint=pow(max(0.,dot(n,normalize(vec2(-.72,-.7)))),6.)+.55*pow(max(0.,dot(n,normalize(vec2(.72,.7)))),6.);
		vec3 light=mix(vec3(.93,.98,1.),coat.rgb,.35+.35*glow);
		c+=light*hair*(.15+.38*up+.42*glint+.30*glow);
		c+=light*bend*(.055*up+.085*glint);
		float inside=clamp(.5-d,0.,1.);
		float far=max(sheet(p-vec2(0.,5.*k),h),0.);
		float shade=.46*exp(-far/(8.*k))+.10*exp(-far/(2.5*k));
		COLOR=vec4(mix(vec3(0.),c+dust,inside),max(inside*a,shade*(1.-inside))*COLOR.a);
	}
}
