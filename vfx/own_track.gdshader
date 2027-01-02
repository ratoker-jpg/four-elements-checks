shader_type spatial;
// Track of our own tanks: separate links that run round the middle line of the track. blender/own/build.py wrote into every vertex
// the place of its link on the line (UV2.x), its own place along the link (UV2.y) and its height over the line (COLOR.r).
#include "res://vfx/own_life.gdshaderinc"
global uniform vec3 sky_fill;
uniform sampler2D tread : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 path[40];       // z, y, way from the start; the last point closes the loop
uniform int count=16;
uniform float pitch=26.;
uniform float tone=1.;           // the links of the Raider are lighter, as on its drawing (tank.gd)
uniform float pad=1.;            // the shoes, all but the flanks of the links: that lighter tone was found on the flanks, and the shoes behind came out like tiles
uniform float gap=0.;            // the links of the Raider reach each other (blender/own/reyder_belt.py): so wide is the dark line drawn between two shoes, units of the model
varying float flank;
varying float along;              // the place along such a link, 0..1; below zero: the band of the far meshes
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
	flank=step(.7,abs(NORMAL.x));
	along=COLOR.g<.5?-1.:COLOR.b;                 // the band seen from far away has no gaps to draw: its links are in its picture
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
	VERTEX.y+=bump((MODEL_MATRIX*vec4(sign(VERTEX.x)*ride.x,0.,VERTEX.z,1.)).xz,life.x)*(1.-smoothstep(12.,34.,VERTEX.y))*(1.-smoothstep(175.,215.,abs(VERTEX.z-8.)));
}
void fragment(){
	float light=tone*mix(pad,1.,flank);
	float open=0.;
	if(gap>0.&&along>-.5){               // not 0: on the edge of a link the smoothing asks a little past it
		float off=min(along,1.-along)*pitch;
		float soft=max(fwidth(along)*pitch*.7,.12);
		open=1.-smoothstep(gap*.5-soft,gap*.5+soft,off);
		light*=(1.-.90*open)*(1.-.30*exp(-max(off-gap*.5,0.)/.7));      // black between the shoes, a little shade on their edges
	}
	vec3 metal=texture(tread,UV).rgb;
	NORMAL_MAP=vec3(texture(relief,UV).rg,1.);
	ALBEDO=metal*vec3(1.18,1.05,.84)*light*(1.-.36*wetness);      // warm: the air of a match is blue and made the dark steel blue
	EMISSION=metal*.26*light*sky_fill*(1.-.36*wetness);
	ROUGHNESS=.62-.35*wetness;
	METALLIC=.2;
	SPECULAR=.35*(1.-open);
}
