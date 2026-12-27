shader_type spatial;
// Track of our own tanks: separate links that run round the middle line of the track. blender/own/build.py wrote into every vertex
// the place of its link on the line (UV2.x), its own place along the link (UV2.y) and its height over the line (COLOR.r).
#include "res://vfx/own_life.gdshaderinc"
global uniform vec3 sky_fill;
uniform sampler2D tread : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 path[20];       // z, y, way from the start; the last point closes the loop
uniform int count=16;
uniform float pitch=26.;
instance uniform vec2 belt_phase : instance_index(1);
instance uniform float wetness : instance_index(2);
instance uniform vec4 life : instance_index(3);     // roughness of the ride
vec2 spot(float s){
	s=mod(s,path[count-1].z);
	for(int i=1;i<count;i++) if(s<=path[i].z) return mix(path[i-1].xy,path[i].xy,(s-path[i-1].z)/(path[i].z-path[i-1].z));
	return path[0].xy;
}
vec2 way(float s){return normalize(spot(s+9.)-spot(s-9.));}
void vertex(){
	float phase=fract(VERTEX.x<0.?belt_phase.x:belt_phase.y);
	if(COLOR.g<.5) UV.x+=phase;                    // the band seen from far away stands still, the links run in its picture
	else if(phase>0.){
		float s=UV2.x-phase*pitch;               // on the ground the links stay behind a tank that goes forward
		vec2 was=way(UV2.x);
		vec2 now=way(s);
		vec2 up=vec2(now.y,-now.x);
		vec2 old=vec2(was.y,-was.x);
		vec2 p=spot(s)+now*UV2.y+up*(COLOR.r*16.-8.);
		VERTEX.zy=p;
		NORMAL.zy=now*dot(NORMAL.zy,was)+up*dot(NORMAL.zy,old);
		TANGENT.zy=now*dot(TANGENT.zy,was)+up*dot(TANGENT.zy,old);
	}
	// under the wheels the track goes over the bumps with them
	VERTEX.y+=bump((MODEL_MATRIX*vec4(sign(VERTEX.x)*147.,0.,VERTEX.z,1.)).xz,life.x)*(1.-smoothstep(12.,34.,VERTEX.y))*(1.-smoothstep(175.,215.,abs(VERTEX.z-8.)));
}
void fragment(){
	vec3 metal=texture(tread,UV).rgb;
	NORMAL_MAP=vec3(texture(relief,UV).rg,1.);
	ALBEDO=metal*vec3(1.18,1.05,.84)*(1.-.36*wetness);      // warm: the air of a match is blue and made the dark steel blue
	EMISSION=metal*.26*sky_fill*(1.-.36*wetness);
	ROUGHNESS=.62-.35*wetness;
	METALLIC=.2;
	SPECULAR=.35;
}
