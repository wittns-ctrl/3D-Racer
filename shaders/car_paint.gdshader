shader_type spatial;
// Car paint in layers, like the real thing: coloured metallic paint with tiny flakes,
// under a smooth layer of clear varnish that gives the sharp reflections.

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec4 paint_color : source_color = vec4(0.8, 0.05, 0.04, 1.0);
uniform float metallic : hint_range(0.0, 1.0) = 0.5;
uniform float roughness : hint_range(0.0, 1.0) = 0.36;
// Paint looks darker where you see it from the side.
uniform float edge_darkness : hint_range(0.0, 1.0) = 0.4;

group_uniforms flakes;
uniform float flake_strength : hint_range(0.0, 0.5) = 0.025;
// Flakes in one metre. They are only drawn close to the camera.
uniform float flake_density = 700.0;

group_uniforms varnish;
uniform float varnish : hint_range(0.0, 1.0) = 1.0;
uniform float varnish_roughness : hint_range(0.0, 1.0) = 0.03;

varying vec3 place;

void vertex() {
	place = VERTEX;
}

vec3 random_direction(vec3 cell) {
	vec3 q = fract(cell * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yxx) * q.zyx) * 2.0 - 1.0;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float side = 1.0 - facing;
	ALBEDO = texture(picture, UV).rgb * paint_color.rgb * (1.0 - edge_darkness * side * side);
	METALLIC = metallic;
	ROUGHNESS = roughness;
	float near = 1.0 - smoothstep(2.5, 7.0, -VERTEX.z);
	if (near > 0.0) {
		NORMAL = normalize(NORMAL + random_direction(floor(place * flake_density)) * flake_strength * near);
	}
	CLEARCOAT = varnish;
	CLEARCOAT_ROUGHNESS = varnish_roughness;
}
