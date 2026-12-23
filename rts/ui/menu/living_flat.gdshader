shader_type canvas_item;
// The same on a flat page.
#include "res://rts/ui/menu/living.gdshaderinc"
void fragment(){
	vec2 px=fwidth(UV)*512.;
	vec4 c=living(UV,max(0.,log2(max(px.x,px.y))-.6));
	COLOR=vec4(c.rgb,c.a*COLOR.a);
}
