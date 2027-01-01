shader_type spatial;
// Rubber belt with cleats that runs up. UV: metres along the belt, 0..1 across.
global uniform vec3 sky_fill;
instance uniform float run = 0.;      // metres it has gone
uniform vec3 rubber_col = vec3(.050,.056,.068);     // linear; the older house keeps these
uniform vec3 cleat_col = vec3(.125,.135,.155);      // the tray of the painted outpost is light from above
void fragment(){
	float s=fract((UV.x-run)/.24);
	float px=max(fwidth(UV.x/.24),.001);
	float cleat=smoothstep(.0,px+.02,s)*(1.-smoothstep(.26,.26+px+.02,s));
	float lip=smoothstep(.20,.26,s)*(1.-smoothstep(.26,.34+px,s));       // the shade behind a cleat
	float edge=smoothstep(.0,.05,UV.y)*smoothstep(1.,.95,UV.y);
	vec3 c=mix(rubber_col,cleat_col,cleat);
	c*=mix(1.,.55,lip)*mix(1.35,1.,edge);
	ALBEDO=c;
	EMISSION=c*.42*sky_fill;
	ROUGHNESS=.85;
	SPECULAR=.1;
}
