shader_type spatial;
// Draws a grid from world position: thin lines every 2 m, thick every 10 m.

uniform vec3 ground_color : source_color = vec3(0.23, 0.26, 0.29);
uniform vec3 line_color : source_color = vec3(0.55, 0.6, 0.65);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid(vec2 point, float spacing, float width) {
	vec2 p = point / spacing;
	vec2 blur = fwidth(p);
	vec2 half_width = vec2(width / spacing * 0.5);
	vec2 dist = abs(fract(p - 0.5) - 0.5);
	vec2 line = 1.0 - smoothstep(half_width, half_width + blur * 1.5, dist);
	// Fade lines out when they get too close together to draw cleanly.
	line *= 1.0 - smoothstep(0.2, 0.6, blur);
	return max(line.x, line.y);
}

void fragment() {
	float thin = grid(world_position.xz, 2.0, 0.04) * 0.3;
	float thick = grid(world_position.xz, 10.0, 0.15) * 0.8;
	ALBEDO = mix(ground_color, line_color, max(thin, thick));
	ROUGHNESS = 0.95;
}
