
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_texture :
	hint_screen_texture, repeat_disable, filter_nearest;

uniform float radial_strength = 0.0;
uniform vec2 turn_blur = vec2(0.0);

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 center = uv - vec2(0.5);

	// increase radial blur towards the edges
	float edge = smoothstep(0.05, 0.65, length(center));

	vec2 direction = (
		center * radial_strength * edge
		+ turn_blur
	);

	vec3 color = vec3(0.0);
	float total_weight = 0.0;

	// weighted directional sampling
	for (int i = -3; i <= 3; i++) {
		float offset = float(i) / 3.0;
		float weight = 4.0 - abs(float(i));

		vec2 sample_uv = clamp(
			uv + direction * offset,
			vec2(0.0),
			vec2(1.0)
		);

		color += textureLod(
			screen_texture,
			sample_uv,
			0.0
		).rgb * weight;

		total_weight += weight;
	}

	COLOR = vec4(color / total_weight, 1.0);
}
