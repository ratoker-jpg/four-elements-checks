shader_type spatial;
render_mode unshaded,cull_back,depth_draw_never,shadows_disabled,fog_disabled;
// The living numeral over the gate, see living.gdshaderinc
#include "res://rts/ui/menu/living.gdshaderinc"
uniform float show=1.;
void fragment(){
	vec2 px=fwidth(UV)*512.;
	vec4 c=living(UV,max(0.,log2(max(px.x,px.y))-.6));
	// the hall adds contrast and colour of its own
	c.rgb=mix(vec3(dot(c.rgb,vec3(.3,.59,.11))),c.rgb,.86);
	ALBEDO=c.rgb*show*.84;
	ALPHA=c.a*show;
}
