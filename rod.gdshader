shader_type spatial;
instance uniform float extension=1.;
void vertex(){VERTEX.y*=extension;}
void fragment(){
 float band=pow(abs(dot(NORMAL,normalize(vec3(.4,.1,1.)))),6.);
 ALBEDO=vec3(.69,.78,.91)*COLOR.rgb;
 METALLIC=.7;
 ROUGHNESS=.18;
 EMISSION=vec3(.17,.2,.26)+band*.54;
}
