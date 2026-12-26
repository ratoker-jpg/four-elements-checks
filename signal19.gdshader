shader_type spatial;
render_mode unshaded;
instance uniform vec4 team:source_color;
instance uniform float pulse;
instance uniform float on;
varying float local_z;
void vertex(){local_z=VERTEX.z;}
void fragment(){
	float lamp=step(.133,local_z);
	vec3 cool=vec3(.018,.056,.075)+vec3(.007,.32,.49)*on;
	ALBEDO=mix(vec3(.027,.039,.05),mix(cool,team.rgb*.88,pulse),lamp);
}

