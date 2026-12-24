// Shared code of the effect sprites: atlas animation, tint, fade, billboard / beam / flat placement.
// Life and animation run on the GPU from the spawn time (instance uniform t0) and the global vfx_time,
// so the CPU only spawns and recycles quads.
global uniform float vfx_time;
// Smoke and dust are grey and take the hour of the match; flame is coloured or white-hot and burns by itself.
global uniform vec3 sky_fill;
vec3 by_hour(vec3 c){
	float top=max(c.r,max(c.g,c.b)),low=min(c.r,min(c.g,c.b));
	return c*mix(sky_fill,vec3(1.),max(smoothstep(.22,.55,(top-low)/max(top,.001)),smoothstep(.85,1.15,top)));
}
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform int cols = 1;
uniform int rows = 1;
uniform int frames = 1;
uniform vec2 cell = vec2(1.0);        // frame size in UV (some sheets are not an exact grid)
uniform float fps = 0.0;            // 0 = the whole sheet is stretched over the life
uniform bool loop_anim = false;
uniform vec4 tint : source_color = vec4(1.0);
uniform float desat = 0.0;          // 1 = grey before tint (re-colour of a coloured original)
uniform float intensity = 1.0;      // > 1 feeds the glow
uniform float alpha_gain = 1.0;
uniform int mode = 0;               // 0 billboard, 1 beam (origin = middle, basis.y = whole vector, basis.x = width), 2 mesh-oriented (flat on ground)
uniform bool along_u = false;       // beam: texture runs along u (horizontal strip) instead of v
uniform bool flip_along = false;
uniform float fade_in = 0.0;
uniform float fade_out = 0.3;
uniform float grow = 1.0;           // size factor at the end of life
uniform float grow_w = 1.0;         // beam width factor at the end of life
uniform float uv_scroll = 0.0;      // beam: texture scroll, repeats per second
uniform float wave_amp = 0.0;       // beam: sideways wave in metres (Isida)
uniform float wave_len = 3.0;
uniform float wave_speed = 0.0;
uniform float pulse = 0.0;          // alpha flicker amount
uniform float pulse_speed = 20.0;

instance uniform float t0 = 0.0;
instance uniform float life = 1.0;
instance uniform float rot = 0.0;
instance uniform float uv_len = 1.0;
instance uniform float alpha = 1.0;
instance uniform float frame0 = 0.0;
instance uniform float cut = 1.0;           // the picture ends at this share of its life, the rest is left to the smoke
instance uniform float pull = 0.0;          // metres towards the eye: the picture stays where it is, but no wall or slope cuts it
instance uniform float floor_y = -1000.0;   // the ground under a burst: a picture melts into it instead of being cut by a line

varying float v_alpha;
varying vec2 v_cell;
varying vec2 v_uv;
varying float v_high;

void vertex() {
	float age = vfx_time - t0;
	float x = clamp(age / max(life, 0.001), 0.0, 1.0);
	float a = fade_in > 0.0 ? smoothstep(0.0, fade_in, x) : 1.0;
	a *= 1.0 - smoothstep(1.0 - max(fade_out, 0.0001), 1.0, x);
	a *= cut < 1.0 ? 1.0 - smoothstep(cut * 0.55, cut, x) : 1.0;
	if (age < 0.0 || age > life) a = 0.0;
	if (pulse > 0.0) a *= 1.0 - pulse * (0.5 + 0.5 * sin(vfx_time * pulse_speed + t0 * 13.0));
	v_alpha = a * alpha;
	float nf = float(frames);
	float f;
	if (fps > 0.0) {
		f = floor(max(age, 0.0) * fps) + frame0;
		f = loop_anim ? mod(f, nf) : min(f, nf - 1.0);
	} else {
		f = min(floor(x * nf), nf - 1.0);
	}
	v_cell = vec2(mod(f, float(cols)), floor(f / float(cols)));
	v_uv = UV;
	vec3 world;
	bool ortho = PROJECTION_MATRIX[3][3] > 0.5;
	if (mode == 0) {
		float s = mix(1.0, grow, x);
		vec2 v = VERTEX.xy * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz)) * s;
		float c = cos(rot);
		float sn = sin(rot);
		v = vec2(v.x * c - v.y * sn, v.x * sn + v.y * c);
		world = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y;
	} else if (mode == 1) {
		vec3 axis = MODEL_MATRIX[1].xyz;
		float len = length(axis);
		vec3 dir = axis / max(len, 0.0001);
		float w = length(MODEL_MATRIX[0].xyz) * mix(1.0, grow_w, x);
		vec3 p = MODEL_MATRIX[3].xyz + axis * VERTEX.y;
		vec3 view_dir = ortho ? INV_VIEW_MATRIX[2].xyz : normalize(INV_VIEW_MATRIX[3].xyz - p);
		vec3 side = cross(dir, view_dir);
		side = length(side) < 0.0001 ? INV_VIEW_MATRIX[0].xyz : normalize(side);
		float t = VERTEX.y + 0.5;
		float wave = wave_amp * sin(t * 3.14159) * sin(t * len / wave_len * 6.28318 - vfx_time * wave_speed + t0 * 7.0);
		world = p + side * (VERTEX.x * w + wave);
		float along = t * uv_len - age * uv_scroll;
		if (flip_along) along = 1.0 - along;
		float across = VERTEX.x + 0.5;
		v_uv = along_u ? vec2(along, across) : vec2(across, along);
	} else {
		float s = mix(1.0, grow, x);
		world = (MODEL_MATRIX * vec4(VERTEX * vec3(s, s, s), 1.0)).xyz;
	}
	v_high = (world.y - floor_y) / max(length(MODEL_MATRIX[1].xyz), 0.001);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	VERTEX.z += pull;
}

void fragment() {
	vec2 uv = v_uv;
	vec2 cuv;
	if (cols * rows == 1) {
		cuv = uv;
	} else {
		cuv = (v_cell + clamp(uv, vec2(0.004), vec2(0.996))) * cell;
	}
	vec4 c = texture(tex, cuv);
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 rgb = mix(c.rgb, vec3(l), desat) * tint.rgb * intensity;
	ALBEDO = by_hour(rgb);
	ALPHA = clamp(c.a * tint.a * v_alpha * alpha_gain, 0.0, 1.0) * (mode == 0 ? smoothstep(0.0, 0.22, v_high) : 1.0);
}
