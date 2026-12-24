// Overlay drawn on top of a tank's own material while a status is active.
// kind 0 = frost (white rime in patches with an edge of their own, thick on top faces; between them the paint only grows dull: a thin
//          blue film over red or purple paint would make it lilac)
// kind 1 = burn (the paint chars in patches from below, their edges glow; no red wash over the colour of the side)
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
		// fine grain with loose edges: hoarfrost, not blots of winter camouflage
		float n = noise(wpos * 3.1) * 0.34 + noise(wpos * 8.5) * 0.30 + noise(wpos * 23.0) * 0.36;
		float crystals = smoothstep(0.55, 0.75, noise(wpos * 22.0));
		float edge = 0.66 - 0.20 * k;
		float cover = smoothstep(edge, edge + 0.24, n * (0.55 + 0.6 * up) + rim * 0.22);
		float rime = cover * (0.78 + 0.20 * crystals);
		float dull = 0.15 * (1.0 - rime);
		vec3 white = mix(color_a.rgb, color_b.rgb, clamp(crystals + up * 0.4, 0.0, 1.0));
		ALBEDO = (white * rime + vec3(0.13, 0.21, 0.23) * dull) / max(rime + dull, 0.001);
		ALPHA = (rime + dull) * min(1.0, k * 1.6);
	} else if (kind == 1) {
		float n = noise(vec3(wpos.x * 2.5, wpos.y * 2.5 - vfx_time * 3.0, wpos.z * 2.5));
		float flick = 0.75 + 0.25 * sin(vfx_time * 23.0 + wpos.x * 3.0);
		float low = 1.0 - smoothstep(0.2, 1.6, wpos.y - (MODEL_MATRIX[3].y));
		float heat = clamp(n * 1.2 * flick * (0.45 + 0.55 * low) + rim * 0.3, 0.0, 1.0);
		// char: patches that grow with the heat, soot on top faces; it stays where it is, only the glow runs
		float patch_ = noise(wpos * 2.2 - MODEL_MATRIX[3].xyz * 2.2) * 0.62 + noise(wpos * 6.5 - MODEL_MATRIX[3].xyz * 6.5) * 0.38;
		float edge = 0.86 - 0.62 * k;
		float charred = smoothstep(edge, edge + 0.10, patch_ + 0.10 * low);
		// embers: here and there along the rim of the char, never a net over the whole machine
		float spot = smoothstep(0.50, 0.72, noise(wpos * 3.7 - MODEL_MATRIX[3].xyz * 3.7 + vec3(0.0, -vfx_time * 0.35, 5.0)));
		float glow = (1.0 - smoothstep(0.0, 0.050, abs(patch_ + 0.10 * low - edge - 0.02))) * flick * spot;
		float licks = smoothstep(0.62, 0.95, heat) * low;
		vec3 hot = mix(vec3(1.5, 0.22, 0.02), mix(color_a.rgb, color_b.rgb, n) * 1.7, smoothstep(0.4, 1.0, glow * n * 1.6 + licks * 0.5));
		ALBEDO = mix(vec3(0.020, 0.016, 0.013), hot, clamp(glow * 0.95 + licks * 0.55, 0.0, 1.0));
		ALPHA = clamp(charred * 0.88 + glow * 0.95 + licks * 0.32 + 0.14, 0.0, 0.94) * min(1.0, k * 1.4);
	} else {
		float p = 0.6 + 0.4 * sin(vfx_time * 6.0);
		float band = smoothstep(0.0, 0.08, 0.08 - abs(fract(wpos.y * 0.9 - vfx_time * 0.8) - 0.5) + 0.04);
		ALBEDO = mix(color_a.rgb, color_b.rgb, rim);
		ALPHA = clamp(rim * 0.8 * p + band * 0.25, 0.0, 0.8) * k;
	}
}
