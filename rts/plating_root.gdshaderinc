// How much of a plant is left where it stands: it sinks before the plate comes and returns after the soil is gone.
uniform float floor_clock = 0.;
uniform vec2 floor_origin;
uniform ivec2 floor_grid;
uniform sampler2D floor_table : filter_nearest, repeat_disable;
uniform sampler2D floor_plan : filter_nearest, repeat_enable;
float grown(vec3 root){
	vec2 q=root.xz-floor_origin;
	vec3 plan=texelFetch(floor_plan,ivec2(fract(q/32.)*1024.),0).rgb*255.;
	int code=int(plan.g/25.+.5);
	ivec2 tile=ivec2(floor(q/32.))+ivec2(code/3-1,code%3-1);
	if(any(lessThan(tile,ivec2(0)))||any(greaterThanEqual(tile,floor_grid))) return 1.;
	vec4 e=texelFetch(floor_table,ivec2(int(plan.r+.5),tile.x+tile.y*floor_grid.x),0);
	int kind=int(e.a+.5);
	if(kind==0||((kind&16)!=0)!=(root.y>2.)) return 1.;
	float gone=smoothstep(.2,1.5,floor_clock-e.x)*(1.-smoothstep(3.,5.4,floor_clock-e.z));
	// on the torn soil some of it stays, more of it where the floor is green
	float keep=(kind&8)!=0?(((kind&7)==2)?.8:(fract(dot(root.xz,vec2(1.7,2.3)))<.35?.7:0.)):0.;
	return mix(1.,keep,gone);
}
