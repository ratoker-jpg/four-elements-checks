shader_type spatial;
render_mode specular_disabled;
instance uniform float wetness : instance_index(2);

uniform sampler2D tread : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 mapping; // repeats per atlas U, first V, inverse V span
uniform vec3 profile[16]; // U station, shared local normal YZ
// U at the rear/front ends of the contact patch and corrections for
// the sloped segments, in atlas units. No intermediate vertices on a ramp.
uniform vec4 ramps = vec4(0.0, 1.0, 0.0, 0.0);
instance uniform vec2 belt_phase : instance_index(1);

void vertex() {
	// U decreases towards the rear on the contact patch. Positive travel
	// samples farther forward, so the tread moves back relative to the body.
	float phase = VERTEX.x < 0.0 ? belt_phase.x : belt_phase.y;
	float u = UV.x;
	for (int i = 0; i < 16; ++i) {
		if (abs(profile[i].x - u) < 0.002) {
			NORMAL = vec3(0.0, profile[i].yz);
			break;
		}
	}
	if (u < ramps.x - 0.00001) u -= ramps.z;
	if (u > ramps.y + 0.00001) u += ramps.w;
	UV = vec2(u * mapping.x + phase, (UV.y - mapping.y) * mapping.z);
}

void fragment() {
	// Repeat along U only. Keep both edges inside the strip.
	float inset = 0.5 / float(textureSize(tread, 0).y);
	float v = clamp(UV.y, 0.0, 1.0);
	float across = 2.0 * v - 1.0;
	vec2 coord = vec2(UV.x, mix(inset, 1.0 - inset, v));
	vec3 metal = texture(tread, coord).rgb;
	float edge = 1.0 - 0.32 * smoothstep(0.90, 1.0, abs(across));
	ALBEDO = edge * metal / (1.0 + 1.5 * metal);
	ALBEDO *= 1.0 - wetness*.36;
	ROUGHNESS = 1.0 - wetness*.55;
}
