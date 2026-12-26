shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled, cull_back, fog_disabled;
// A fighting buff on a tank, inside its own outline: light along the edges and one slow gleam that runs over the armour. No flicker.
global uniform float sky_night;
uniform vec4 ink : source_color = vec4(1.,.36,.06,1.);
uniform float strength = 1.;       // rises and fades, one for all tanks of a side
varying vec3 way;
varying vec3 at;
void vertex(){way=(MODEL_MATRIX*vec4(NORMAL,0.)).xyz;at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz-MODEL_MATRIX[3].xyz;}
void fragment(){
	vec3 n=normalize(way);
	float rim=pow(1.-clamp(dot(n,INV_VIEW_MATRIX[2].xyz),0.,1.),3.6);
	float run=fract((at.x*.5+at.z*.7+at.y*.8)*.10-TIME*.22);
	float gleam=smoothstep(.0,.08,run)*(1.-smoothstep(.08,.30,run));
	ALBEDO=ink.rgb*(rim*.85+gleam*.13*(.35+.65*max(n.y,0.)))*strength*(1.-.60*sky_night);
}
