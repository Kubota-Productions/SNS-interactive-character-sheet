shader_type canvas_item;

// ---------------------------------------------------------------- look
uniform float u_speed = 1.0;
uniform float u_scale : hint_range(0.3, 6.0, 0.05) = 1.2;     // bigger = smaller shapes
uniform float u_warp : hint_range(0.0, 3.0, 0.05) = 1.0;      // how much the pattern bends itself (more = more swirly)
uniform float u_contrast : hint_range(0.5, 4.0, 0.05) = 1.9;
uniform float u_gamma : hint_range(0.5, 3.0, 0.05) = 1.6;     // higher = darker overall, brighter spots stay rare

uniform vec4 u_color_low : source_color = vec4(0.01, 0.41, 0.51, 1.0);
uniform vec4 u_color_mid_red : source_color = vec4(.50, 0.10, 0.30, 1.0);
uniform vec4 u_color_high : source_color = vec4(1.0, 1.0, 1.0, 1.0);

// ---------------------------------------------------------------- mouse (set by mouse_follow.gd)
uniform vec2 mouse_pos = vec2(0.5, 0.5);                       // 0-1 across the screen
uniform float mouse_influence : hint_range(0.0, 1.0) = 0.0;    // faded in and out by the script
uniform float mouse_strength : hint_range(0.0, 1.0, 0.01) = 0.5; // how strongly the pattern is pulled towards the mouse
uniform float mouse_growth : hint_range(0.0, 1.0, 0.01) = 0.5;   // how much it brightens around the mouse
uniform float mouse_radius : hint_range(0.01, 1.0, 0.01) = 0.3;  // range of effect (1 = the screen's width)

const float TWO_PI = 6.28318530718;
const mat2 mtx = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));

// Hash without sin(): sin() of big numbers is imprecise on GPUs and shows up as blocky cells.
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Gradient noise whose gradients slowly rotate. The pattern changes shape in place and never
// slides or tears, and the quintic fade has no creases where the grid cells meet. About -1..1.
float gnoise(vec2 p, float t) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float a00 = hash12(i) * TWO_PI + t;
	float a10 = hash12(i + vec2(1.0, 0.0)) * TWO_PI + t;
	float a01 = hash12(i + vec2(0.0, 1.0)) * TWO_PI + t;
	float a11 = hash12(i + vec2(1.0, 1.0)) * TWO_PI + t;

	float n00 = dot(vec2(cos(a00), sin(a00)), f);
	float n10 = dot(vec2(cos(a10), sin(a10)), f - vec2(1.0, 0.0));
	float n01 = dot(vec2(cos(a01), sin(a01)), f - vec2(0.0, 1.0));
	float n11 = dot(vec2(cos(a11), sin(a11)), f - vec2(1.0, 1.0));

	return mix(mix(n00, n10, u.x), mix(n01, n11, u.x), u.y) * 1.4142;
}

// Every octave is half as strong as the one before and a bit faster.
float fbm(vec2 p, float t, int octaves) {
	float f = 0.0;
	float amp = 0.5;
	float norm = 0.0;
	for (int i = 0; i < octaves; i++) {
		f += amp * gnoise(p, mod(t * (1.0 + 0.4 * float(i)), TWO_PI));  // mod: keeps cos/sin precise over hours
		norm += amp;
		p = mtx * p * 2.02;
		amp *= 0.5;
	}
	return f / norm;
}

// Domain warp: the position is bent by two noise fields (one for x, one for y), then bent again.
// (The old version added one value to both x and y, which only ever pushed along one diagonal.)
float pattern(vec2 p, float t) {
	vec2 q = vec2(fbm(p, t, 3),
				  fbm(p + vec2(5.2, 1.3), t, 3));
	vec2 pq = p + u_warp * q;
	vec2 r = vec2(fbm(pq + vec2(1.7, 9.2), t * 1.2, 3),
				  fbm(pq + vec2(8.3, 2.8), t * 1.2, 3));
	return fbm(p + u_warp * r, t, 5);
}

// smoothstep blends instead of two straight lines, so there is no visible crease at 0.24
vec4 colormap(float x) {
	vec4 c = mix(u_color_low, u_color_mid_red, smoothstep(0.0, 0.24, x));
	return mix(c, u_color_high, smoothstep(0.24, 1.0, x));
}

void fragment() {
	// Same space as before (the screen, 1 unit = its width), but from SCREEN_UV so it matches the mouse
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;  // width / height
	vec2 uv = vec2(SCREEN_UV.x, SCREEN_UV.y / aspect);
	vec2 mouse = vec2(mouse_pos.x, mouse_pos.y / aspect);

	// Mouse: a smooth falloff around the cursor
	vec2 to_mouse = mouse - uv;
	float falloff = (1.0 - smoothstep(0.0, mouse_radius, length(to_mouse))) * mouse_influence;

	// Pull: the pattern is sampled from a point nearer the mouse, so it swells around the cursor
	uv += to_mouse * mouse_strength * falloff;

	float t = TIME * u_speed;
	vec2 p = uv * u_scale + vec2(0.03, 0.02) * t;  // plus a slow drift
	float f = pattern(p, t);

	float shade = pow(0.5 + 0.5 * tanh(f * u_contrast), u_gamma);

	// Growth: brightens around the mouse (it can't overshoot white)
	shade = mix(shade, 1.0, clamp(mouse_growth * falloff, 0.0, 1.0));

	COLOR = colormap(shade);
}
