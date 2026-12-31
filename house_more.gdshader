shader_type spatial;
render_mode cull_disabled;
// What a house has got on top of itself (rts/house_state.gd). All of it is one mesh; whole part of UV2.x is the group of a face,
// `wear` says which groups are there. Paint and light as in building.gdshader.
global uniform vec3 sky_fill;
global uniform float sky_night;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D occlusion : filter_linear_mipmap, repeat_disable;
uniform float lift_first = 99.;          // groups from this one on slide out of each other
uniform float lift_step = 0.;
uniform float runner = 99.;              // the group whose drawing runs along
instance uniform vec4 faction : source_color, instance_index(1) = vec4(.0,.75,.86,1.);
instance uniform vec4 plate : source_color, instance_index(12) = vec4(.0,.75,.86,1.);   // the paint of the side, Tank.OWN_SIDES; `faction` is its light
instance uniform float glow : instance_index(2) = 0.;
instance uniform float wear : instance_index(3) = 0.;      // bits of the groups
instance uniform float rise : instance_index(4) = 0.;      // of the sliding ones, 0..1
instance uniform float mood : instance_index(5) = 0.;
instance uniform vec2 fresh : instance_index(6) = vec2(0.); // the group that is being made and the height it has reached
varying flat float group;
varying float high;
void vertex(){
	group=floor(UV2.x);
	if((int(wear)>>int(group)&1)==0) VERTEX=vec3(0.);
	else if(group>=lift_first) VERTEX.y+=rise*lift_step*(group-lift_first+1.);
	high=VERTEX.y;
}
void fragment(){
	bool made=group==fresh.x && fresh.x>0.;
	if(made && high>fresh.y) discard;
	if(!FRONT_FACING && !made) discard;
	vec4 texel=texture(atlas,UV);
	float ao=texture(occlusion,vec2(fract(UV2.x),UV2.y)).r;
	if(group==runner){                    // chevrons run to the gate while there is energy
		float s=fract(UV.x*1.35+abs(UV.y-.5)*1.1+TIME*.55*step(.05,glow));
		texel=vec4(mix(vec3(.035,.037,.045),vec3(.80,.47,.03),smoothstep(.46,.50,s)*(1.-smoothstep(.96,1.,s))),1.);
	}
	float lamp=1.-smoothstep(.06,.14,texel.a);
	float ink=(1.-smoothstep(.06,.12,abs(texel.a-.25)));
	float mask=(1.-smoothstep(.06,.14,abs(texel.a-.5)));
	vec3 paint=plate.rgb*clamp(texel.g*1.52,.12,1.05);
	float coat=smoothstep(.19,.48,texel.r)*smoothstep(.20,.45,texel.b/max(texel.r,.02));
	vec3 sheet=mix(texel.rgb+max(vec3(0.),vec3(.99,.95,.812)-texel.rgb)*coat*.756,paint,mask);
	sheet*=mix(.42,1.,ao);
	float power=clamp(glow,0.,1.2);
	power*=mix(1.+max(mood,0.)*(.30+.26*sin(TIME*4.4)),.20+.07*sin(TIME*.8),max(-mood,0.));
	float top=max(texel.r,max(texel.g,texel.b));
	float low=min(texel.r,min(texel.g,texel.b));
	float own=smoothstep(.3,.6,(top-low)/max(top,.01));            // a lamp with a colour of its own keeps it
	vec3 pale=mix(faction.rgb,vec3(1.05,.56,.13),clamp(mood,0.,1.)*.92)*clamp(texel.r,0.,1.);
	vec3 lit=mix(pale*1.36,texel.rgb*1.9*(1.+.10*sin(TIME*1.3)),own)*power;
	lit=mix(lit,mix(faction.rgb,sqrt(max(faction.rgb,vec3(0.))),.25)*1.9*power,ink);
	vec3 off=vec3(.018,.050,.064)*(.45+clamp(texel.r,0.,1.));
	off=mix(off,faction.rgb*vec3(.24),ink);                         // the flasks tell their colour also when they rest
	float light_=max(lamp,ink);
	ALBEDO=mix(sheet*mix(1.,.72,mask)*vec3(.724,.689,.604),vec3(.02,.05,.06),light_);
	EMISSION=mix(sheet*mix(vec3(.375,.327,.278),vec3(.54),mask)*mix(.62,1.,ao)*sky_fill,off*sky_fill+lit*(1.+.9*sky_night*(1.-own))*(1.-.45*own*sky_night),light_);
	if(made){
		vec3 heat=faction.rgb*1.5;
		EMISSION+=heat*exp(-(fresh.y-high)*6.);
		if(!FRONT_FACING){ALBEDO=vec3(0.);EMISSION=vec3(.10,.10,.11)*sky_fill+heat*exp(-(fresh.y-high)*3.);}
	}
	ROUGHNESS=.77;
	SPECULAR=.08;
}
void light(){
	float cosine=max(dot(NORMAL,LIGHT),0.);
	DIFFUSE_LIGHT+=ALBEDO*min(LIGHT_COLOR/PI*cosine*.86,vec3(.64,.66,.68))*ATTENUATION;
}
