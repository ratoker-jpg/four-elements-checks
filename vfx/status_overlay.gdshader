// Overlay drawn on top of a tank's own material while a status is active.
// kind 0 = frost (patchy rime on top faces and edges, not a blue paint job)
// kind 1 = burn (flickering heat glow rising from below, scorched darkening)
// kind 2 = heal (soft pulsing rim in the Isida colour)
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, shadows_disabled, cull_back, fog_disabled;

global uniform float vfx_time;
uniform int kind = 0;
uniform vec4 color_a : source_color = vec4(0.75, 0.9, 1.0, 1.0);
uniform vec4 color_b : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float strength = 1.0;
instance uniform float status_k = 0.0;

varying vec3 wpos;
varying vec3 wnorm;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
				   mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
				   mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float k = status_k * strength;
	if (k <= 0.001) discard;
	vec3 vdir = normalize((INV_VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	float rim = pow(1.0 - clamp(abs(dot(wnorm, vdir)), 0.0, 1.0), 2.0);
	float up = clamp(wnorm.y, 0.0, 1.0);
	if (kind == 0) {
		float n = noise(wpos * 3.1) * 0.6 + noise(wpos * 9.0) * 0.4;
		float crystals = smoothstep(0.55, 0.75, noise(wpos * 22.0));
		float cover = smoothstep(0.62 - 0.45 * k, 0.9 - 0.4 * k, n * (0.55 + 0.6 * up) + rim * 0.35);
		ALBEDO = mix(color_a.rgb, color_b.rgb, clamp(crystals + up * 0.4, 0.0, 1.0));
		ALPHA = clamp(cover * 0.85 + crystals * cover * 0.3 + rim * 0.25, 0.0, 0.95) * k;
	} else if (kind == 1) {
		float n = noise(vec3(wpos.x * 2.5, wpos.y * 2.5 - vfx_time * 3.0, wpos.z * 2.5));
		float flick = 0.75 + 0.25 * sin(vfx_time * 23.0 + wpos.x * 3.0);
		float low = 1.0 - smoothstep(0.2, 1.6, wpos.y - (MODEL_MATRIX[3].y));
		float heat = clamp(n * 1.2 * flick * (0.45 + 0.55 * low) + rim * 0.3, 0.0, 1.0);
		ALBEDO = mix(vec3(0.78, 0.018, 0.008), mix(color_a.rgb, color_b.rgb, n), smoothstep(0.35, 0.8, heat));
		ALPHA = clamp(0.39 + heat * 0.46, 0.0, 0.85) * k;
	} else {
		float p = 0.6 + 0.4 * sin(vfx_time * 6.0);
		float band = smoothstep(0.0, 0.08, 0.08 - abs(fract(wpos.y * 0.9 - vfx_time * 0.8) - 0.5) + 0.04);
		ALBEDO = mix(color_a.rgb, color_b.rgb, rim);
		ALPHA = clamp(rim * 0.8 * p + band * 0.25, 0.0, 0.8) * k;
	}
}
