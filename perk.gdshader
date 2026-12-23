shader_type spatial;
// The parts that show the perks of tanks. The paint answers to light like that of the tanks (vfx/wet.gdshader), so they are of one piece.
// Alpha of the paint: 1 metal and armour, .5 the colour of the owner, 0 lamp. UV2.x over 1: a face that moves.
global uniform float sky_night;
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D occlusion : filter_linear_mipmap, repeat_disable;
// numbers of their own: frost and fire (vfx.gd) write status_k into the first place of the same mesh
instance uniform float status_k : instance_index(0) = 0.;
instance uniform vec4 team : source_color, instance_index(8) = vec4(.2,.9,.2,1.);
instance uniform vec4 move : instance_index(9) = vec4(0.);      // kind, pivot
instance uniform float phase : instance_index(10) = 0.;
mat2 turn(float a){return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));}
void vertex(){
	if(UV2.x>1. && move.x>.5){
		float t=TIME+phase*11.;
		float free=1.-smoothstep(0.,.3,status_k);     // frost and fire lie on the part at rest: under them it stands still
		if(move.x<1.5){          // a drum: one step of six, then a long rest
			float n=t/3.6;
			mat2 m=turn(smoothstep(0.,.16,fract(n))*1.0471976*free);
			VERTEX.xy=m*(VERTEX.xy-move.yz)+move.yz;
			NORMAL.xy=m*NORMAL.xy;
		}else if(move.x<2.5){    // a ring: goes round without haste, rises and sinks
			mat2 m=turn(mod(t*.42,1.5707963)*free);
			VERTEX.xz=m*(VERTEX.xz-move.yw)+move.yw;
			NORMAL.xz=m*NORMAL.xz;
			VERTEX.y+=.028*sin(t*1.5)*free;
		}else{                   // eyes: each looks aside, waits, looks back
			float s=sign(VERTEX.x);
			vec2 c=vec2(move.y*s,move.w);
			float a=.34*s*(smoothstep(.10,.28,fract(t/7.))-smoothstep(.58,.76,fract(t/7.)));
			mat2 m=turn(a*free);
			VERTEX.xz=m*(VERTEX.xz-c)+c;
			NORMAL.xz=m*NORMAL.xz;
		}
	}
}
void fragment(){
	vec4 q=texture(paint,UV);
	float ao=texture(occlusion,vec2(fract(UV2.x),UV2.y)).r;
	float lamp=1.-smoothstep(.08,.30,q.a);
	float mask=(1.-smoothstep(.10,.32,abs(q.a-.5)))*(1.-lamp);
	vec3 c=q.rgb;
	float top=max(c.r,max(c.g,c.b));
	float low=min(c.r,min(c.g,c.b));
	float grey=1.-smoothstep(.35,.6,(top-low)/max(top,.001));
	c=mix(c,team.rgb*(.25+.85*top),smoothstep(.45,.8,top)*grey*.40)*mix(1.,.86,grey*(1.-mask));       // white armour takes a little of the colour of the side
	c=mix(c,team.rgb*clamp(q.g*1.45,.2,1.05),mask);
	c*=mix(.55,1.,ao);
	ALBEDO=mix(c,vec3(.02),lamp);
	EMISSION=q.rgb*lamp*(1.15+.18*sin((TIME+phase*7.)*1.4))*(1.+.35*sky_night);
	METALLIC=.1;
	ROUGHNESS=.72;
}
