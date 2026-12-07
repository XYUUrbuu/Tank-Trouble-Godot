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

	// 1. Clean obsidian-slate focal lighting (left hero bias + subtle studio gradient)
	float focal_dist = length(p - vec2(-0.24, -0.05));
	vec3 col = mix(vec3(0.068, 0.098, 0.156), vec3(0.026, 0.038, 0.064), smoothstep(0.05, 1.05, focal_dist));

	vec2 drift = vec2(sin(TIME * 0.16) * 0.18, cos(TIME * 0.14) * 0.12);
	float wash = exp(-length(p - vec2(-0.35, -0.18) - drift) * 2.1);
	col += secondary_color * (wash * 0.14);

	// 2. Crisp architectural hex blueprint lattice (aligned parallax for both grid and pointer!)
	vec2 parallax_shift = m * 0.022;
	vec2 parallax_p = p - parallax_shift;
	vec2 parallax_m = m - parallax_shift;

	vec2 hex_id = vec2(0.0);
	float hex_edge_dist = hex_grid(parallax_p, 7.2, hex_id);
	float hex_line = smoothstep(0.020, 0.003, hex_edge_dist);
	vec2 cell_center = hex_id / 7.2;

	float cell_noise = hash21(floor(hex_id * 10.0 + 0.5));
	float cell_pulse = 0.5 + 0.5 * sin(TIME * 1.8 + cell_noise * 6.28318);

	// 3. Exact 1:1 cursor spotlight illuminating the hovered hexagon without edge drift
	float d_cell_mouse = length(cell_center - parallax_m);
	float d_frag_mouse = length(p - m);
	float hex_focus = exp(-d_cell_mouse * 5.8);
	float cursor_halo = exp(-d_frag_mouse * 4.6);

	col += accent_color * hex_focus * (0.08 + 0.04 * cell_pulse);
	col += mix(vec3(0.18, 0.25, 0.36), accent_color, clamp(hex_focus * 1.45, 0.0, 1.0)) * hex_line * (0.065 + hex_focus * 0.62);
	col += accent_color * cursor_halo * 0.095;

	// 4. Crisp wave pulse on empty backdrop clicks
	if (click_active > 0.5 && click_time < 1.35) {
		float wave_r = click_time * 1.05;
		float d_click = length(p - c);
		float ring = exp(-pow((d_click - wave_r) * 32.0, 2.0)) * exp(-click_time * 2.4);
		col += accent_color * ring * (0.28 + hex_line * 0.85);
	}

	// 5. Soft radial outer vignette for foreground contrast
	float vig = smoothstep(1.18, 0.38, length(p * vec2(0.84, 1.08)));
	col *= mix(0.68, 1.0, vig);

	COLOR = vec4(col, 1.0);
}
