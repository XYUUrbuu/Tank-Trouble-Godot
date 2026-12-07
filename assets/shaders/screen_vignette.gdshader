shader_type canvas_item;

uniform float ambient_strength : hint_range(0.0, 1.0) = 0.16;
uniform float ambient_softness : hint_range(0.1, 1.0) = 0.52;
uniform vec4 ambient_color : source_color = vec4(0.04, 0.06, 0.10, 1.0);
uniform float danger_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 danger_color : source_color = vec4(0.96, 0.65, 0.14, 1.0);

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered * vec2(1.18, 1.0));
	float edge = smoothstep(0.32, 0.32 + ambient_softness, dist);
	float danger_edge = smoothstep(0.28, 0.78, dist);

	float amb_a = edge * ambient_strength;
	float dng_a = danger_edge * danger_intensity * 0.42;
	float total_a = clamp(amb_a + dng_a, 0.0, 0.75);
	float mix_t = total_a > 0.0001 ? clamp(dng_a / total_a, 0.0, 1.0) : 0.0;
	vec3 col = mix(ambient_color.rgb, danger_color.rgb, mix_t);

	COLOR = vec4(col, total_a);
}
