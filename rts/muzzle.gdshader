shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
// A shot of a turret in one draw: tongues of fire along their own way, a white heart and torn smoke.
// INSTANCE_CUSTOM: kind (0 tongue, 1 smoke, 2 heart, 3 spark, lies as a tongue), age 0..1, its own number, strength.
// A tongue lies along the third axis of the instance and turns its flat side to the eye; the rest faces the eye.
global uniform vec3 sky_fill;
varying flat vec4 q;
// without sine: that one gave neighbouring cells different corners, and the smoke had straight edges
float dot_of(vec2 p){
	uvec2 k=uvec2(ivec2(p)+4096)*uvec2(1597334673u,3812015801u);
	return float((k.x^k.y)*1597334673u>>8u)/16777216.;
}
float grain(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(dot_of(i),dot_of(i+vec2(1.,0.)),f.x),mix(dot_of(i+vec2(0.,1.)),dot_of(i+vec2(1.)),f.x),f.y);
}
void vertex(){
	q=INSTANCE_CUSTOM;
	vec3 at=(VIEW_MATRIX*MODEL_MATRIX[3]).xyz;
	float wide=length(MODEL_MATRIX[0].xyz);
	if(q.x<.5 || q.x>2.5){
		vec3 way=(VIEW_MATRIX*vec4(MODEL_MATRIX[2].xyz,0.)).xyz;
		vec3 side=normalize(cross(way,vec3(0.,0.,1.))+vec3(1e-4,0.,0.));
		VERTEX=at+way*(UV.y)+side*(UV.x-.5)*wide;
	}else VERTEX=at+vec3((UV.x-.5)*wide,(.5-UV.y)*wide,0.);
	MODELVIEW_MATRIX=mat4(1.);
}
void fragment(){
	vec2 p=UV*2.-1.;
	float seed=q.z*17.3;
	if(q.x>2.5){
		ALBEDO=mix(vec3(4.5,3.2,1.5),vec3(2.6,.7,.08),q.y);
		ALPHA=(1.-abs(p.x))*smoothstep(0.,.5,UV.y)*q.w;
	}else if(q.x<.5){
		float along=UV.y;
		float n=grain(vec2(p.x*2.4+seed,along*5.-q.y*6.))*.6+grain(vec2(p.x*5.+seed,along*11.-q.y*11.))*.4;
		float shape=smoothstep(0.,.10,along)*mix(.62,.12,along*along)+.10*(1.-along);      // narrow at the muzzle, wide, then a torn tip
		float body=1.-abs(p.x)/max(shape*1.5,.02)-along*along*.9-q.y*.55+(n-.5)*1.5;
		float edge=smoothstep(0.,.16,body);
		float heart=smoothstep(.30,.95,body);
		ALBEDO=mix(vec3(2.1,.52,.05),vec3(4.6,3.4,1.7),heart);
		ALPHA=edge*(1.-smoothstep(.80,.98,abs(p.x)))*(1.-smoothstep(.88,1.,along))*q.w;
	}else if(q.x<1.5){
		float r=length(p);
		float n=grain(p*1.7+seed)*.6+grain(p*4.1+seed*1.7)*.4;
		float body=1.-r+(n-.5)*1.1-q.y*.42;
		float light=.72-.34*p.y-.12*p.x+(n-.5)*.5;
		ALBEDO=mix(vec3(.60,.42,.27),vec3(.50,.48,.45),smoothstep(0.,.25,q.y))*light*sky_fill;
		ALPHA=smoothstep(0.,.55,body)*(1.-smoothstep(.62,.98,r))*q.w;
	}else{
		float r=length(p);
		float rays=.55+.45*grain(vec2(atan(p.y,p.x)*2.6+seed,q.y*3.));
		ALBEDO=vec3(4.2,2.7,1.1);
		ALPHA=pow(clamp(1.-r/rays,0.,1.),1.6)*q.w;
	}
}
