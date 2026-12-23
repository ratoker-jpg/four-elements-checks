// How the printing portal unfolds. The whole of it is one mesh in the road pose; COLOR carries the steps of every
// vertex, see tools/builder53/build_builder.py. Telescopes are straight, so one share per section is enough.
instance uniform vec4 pose : instance_index(4) = vec4(0.);             // lift, spread, reach, way of the carriage: metres
instance uniform vec4 state : instance_index(5) = vec4(0.,0.,1.,0.);   // legs 0..1, light 0..1, tank 0..1, shift aside: metres
float unfold(inout vec3 p,vec4 colour){
	vec4 c=round(colour*32.);
	float side=p.x<0. ? -1. : 1.;
	p.y+=pose.x*c.r/7.;
	if(c.g>19.5){
		p.x+=side*.34*state.x;
		if(c.g>20.5) p.y-=.26*state.x;
	}
	else p.x+=side*pose.y*c.g/12.;
	if(c.r>6.5) p.x+=state.w;
	if(c.b>19.5) p.z=.30+(p.z-.30)*max(state.z,.01);
	else p.z+=pose.z*c.b/5.;
	if(c.a>15.5) p.z+=pose.w;
	return c.a>15.5 ? c.a-16.+8. : c.a;
}
