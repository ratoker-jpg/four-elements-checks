shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Takes the baked shade of a tree that is not there out of the ground (rts/woods_view.gd, clean). COLOR.r: the shade as it is baked,
// COLOR.g: as it would be without the tree. The ground is multiplied by what land.gdshader makes of the second over the first.
vec3 lit(float s){return mix(vec3(.62,.70,.92),vec3(1.),s)*s;}
void fragment(){ALBEDO=lit(COLOR.g)/lit(max(COLOR.r,.3));}
