shader_type canvas_item;

uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec2 mouse_uv = vec2(0.5, 0.5);
uniform vec3 accent_color : source_color = vec3(0.22, 0.72, 0.98);
uniform vec3 secondary_color : source_color = vec3(0.11, 0.36, 0.62);
uniform vec2 click_uv = vec2(0.5, 0.5);
uniform float click_time = 10.0;
uniform float click_active = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float hex_dist(vec2 q) {
	vec2 qa = abs(q);
	return max(dot(qa, normalize(vec2(1.0, 1.7320508))), qa.x);
}

float hex_grid(vec2 q, float scale, out vec2 cell_id) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 p_scaled = q * scale;
	vec2 a = mod(p_scaled, r) - h;
	vec2 b = mod(p_scaled - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	cell_id = p_scaled - gv;
	return 0.5 - hex_dist(gv);
}

void fragment() {
	float aspect = resolution.x / max(resolution.y, 1.0);
	vec2 uv = UV;
	vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
	vec2 m = (mouse_uv - 0.5) * vec2(aspect, 1.0);
	vec2 c = (click_uv - 0.5) * vec2(aspect, 1.0);

	// 1. Deep tactical midnight backdrop + dual drifting nebula glows
	float radial = length(p * vec2(0.82, 1.08));
	vec3 col = mix(vec3(0.062, 0.092, 0.145), vec3(0.024, 0.036, 0.062), smoothstep(0.0, 0.95, radial));

	vec2 drift1 = vec2(sin(TIME * 0.22) * 0.28, cos(TIME * 0.17) * 0.18);
	vec2 drift2 = vec2(cos(TIME * 0.19) * 0.34, sin(TIME * 0.24) * 0.22);
	float neb1 = exp(-length(p - drift1) * 2.2);
	float neb2 = exp(-length(p + drift2) * 2.6);
	col += secondary_color * (neb1 * 0.22);
	col += accent_color * (neb2 * 0.11);

	// 2. Parallax square micro-grid + hexagonal lattice
	vec2 parallax_p = p - m * 0.048;

	vec2 sq_uv = fract(parallax_p * 17.0) - 0.5;
	float sq_edge = max(abs(sq_uv.x), abs(sq_uv.y));
	float sq_line = smoothstep(0.47, 0.495, sq_edge);
	col += vec3(0.16, 0.28, 0.42) * sq_line * 0.11;

	vec2 hex_id = vec2(0.0);
	float hex_edge_dist = hex_grid(parallax_p, 8.5, hex_id);
	float hex_line = smoothstep(0.026, 0.004, hex_edge_dist);
	vec2 cell_center = hex_id / 8.5;

	float cell_noise = hash21(floor(hex_id * 10.0 + 0.5));
	float cell_pulse = 0.5 + 0.5 * sin(TIME * 2.4 + cell_noise * 6.28318);

	// 3. Mouse reactive hex cell fill, border excitation & cursor spotlight
	float d_cell_mouse = length(cell_center - m);
	float d_frag_mouse = length(p - m);
	float hex_mouse_glow = exp(-d_cell_mouse * 4.4);
	float cursor_spot = exp(-d_frag_mouse * 3.4);

	col += accent_color * hex_mouse_glow * (0.14 + 0.12 * cell_pulse);
	col += mix(secondary_color, accent_color, clamp(hex_mouse_glow * 1.4, 0.0, 1.0)) * hex_line * (0.18 + hex_mouse_glow * 0.92);
	col += accent_color * cursor_spot * 0.18;

	// 4. Click radar wave shock illuminating hex lattice
	float wave_band = 0.0;
	if (click_active > 0.5 && click_time < 1.8) {
		float wave_r = click_time * 1.15;
		float d_click = length(p - c);
		float ring = exp(-pow((d_click - wave_r) * 26.0, 2.0));
		wave_band = ring * exp(-click_time * 2.1);
		col += accent_color * wave_band * (0.42 + hex_line * 0.95);
	}

	// 5. Holographic horizontal sweep & fine scanlines
	float sweep_y = mod(TIME * 0.18, 1.6) - 0.8;
	float sweep = exp(-pow((p.y - sweep_y) * 14.0, 2.0));
	col += accent_color * sweep * (0.04 + hex_line * 0.08);

	float scanline = 0.96 + 0.04 * sin(uv.y * resolution.y * 1.4 + TIME * 2.5);
	col *= scanline;

	// 6. Outer tactical vignette keeping center panel clean
	float vig = smoothstep(1.08, 0.32, length(p * vec2(0.88, 1.12)));
	col *= mix(0.62, 1.0, vig);

	COLOR = vec4(col, 1.0);
}
