shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled;

// Fog of war as a full screen layer, on a grid. For every pixel it works out where in the world
// that pixel is (from the depth of what is drawn there), finds which grid square that spot is in,
// and darkens the pixel if that square has not been revealed yet.
//
// The Overlay mesh this is on must be a QuadMesh with Size (2, 2), Flip Faces on and a big
// Extra Cull Margin (16384), so that it covers the whole screen.

// One pixel per grid square: white = revealed. Nearest, so every square is a clean block.
uniform sampler2D fog_tex : filter_nearest, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

// The world X and Z of the top left corner of the grid, and how big the grid is in the world.
uniform vec2 map_origin;
uniform vec2 map_world_size;
// How many squares the grid has (columns, rows). Only used to draw the debug lines.
uniform vec2 grid_size = vec2(16.0, 16.0);

uniform vec4 fog_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// 1 = the fog hides everything. Lower it to see through the fog (for the storyteller).
uniform float fog_opacity : hint_range(0.0, 1.0) = 1.0;
// Is everything outside the grid fogged too?
uniform bool fog_outside_map = true;
// Debug view, one at a time: 0 = off, 1 = bounds (green = inside the area the grid covers,
// red = outside, pink line = its edge), 2 = grid (cyan lines between the squares).
uniform int debug_view : hint_range(0, 2) = 0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);

	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;

	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec2 uv = (world.xz - map_origin) / map_world_size;
	bool inside = uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0;

	float revealed = texture(fog_tex, uv).r;
	float fog = inside ? 1.0 - step(0.5, revealed) : (fog_outside_map ? 1.0 : 0.0);

	ALBEDO = fog_color.rgb;
	ALPHA = fog * fog_opacity;

	if (debug_view == 2 && inside) {
		vec2 cell_pos = uv * grid_size;
		vec2 to_line = abs(fract(cell_pos + 0.5) - 0.5);
		if (min(to_line.x, to_line.y) < 0.02) {
			ALBEDO = vec3(0.0, 1.0, 1.0);
			ALPHA = 1.0;
		}
	}

	if (debug_view == 1) {
		float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
		if (inside && edge < 0.004) {
			ALBEDO = vec3(1.0, 0.0, 1.0);
			ALPHA = 1.0;
		} else {
			ALBEDO = inside ? vec3(0.0, 0.6, 0.0) : vec3(0.6, 0.0, 0.0);
			ALPHA = 0.35;
		}
	}
}
