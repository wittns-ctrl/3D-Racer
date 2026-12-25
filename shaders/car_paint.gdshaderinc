// Car paint in layers, like the real thing: coloured metallic paint with tiny flakes,
// under a smooth layer of clear varnish that gives the sharp reflections.

// Only in the version for damaged cars. car_damage.gd makes it from this one.
#ifdef CAN_BEND
#include "res://shaders/car_damage.gdshaderinc"
#endif

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec4 paint_color : source_color = vec4(0.8, 0.05, 0.04, 1.0);
uniform float metallic : hint_range(0.0, 1.0) = 0.5;
uniform float roughness : hint_range(0.0, 1.0) = 0.36;
// Paint looks darker where you see it from the side.
uniform float edge_darkness : hint_range(0.0, 1.0) = 0.4;

// In a painted picture only this colour becomes new_color, so logos stay. Alpha 0 = off.
uniform vec4 key_color : source_color = vec4(0.0);
uniform vec4 new_color : source_color = vec4(1.0);
// Another tint where you see the paint from the side.
uniform float pearl : hint_range(0.0, 1.0) = 0.0;

group_uniforms stripes;
// 0 = none, 1 = two, 2 = one wide stripe, 3 = along the sides.
uniform int stripes = 0;
uniform vec4 stripe_color : source_color = vec4(1.0);
// From this part to the middle of the car.
uniform mat4 to_car = mat4(1.0);

group_uniforms flakes;
uniform float flake_strength : hint_range(0.0, 0.5) = 0.025;
// Flakes in one metre. They are only drawn close to the camera.
uniform float flake_density = 700.0;

group_uniforms varnish;
uniform float varnish : hint_range(0.0, 1.0) = 1.0;
uniform float varnish_roughness : hint_range(0.0, 1.0) = 0.03;

varying vec3 place;
varying vec3 car_place;
varying vec3 car_normal;

void vertex() {
	place = VERTEX;
	car_place = (to_car * vec4(VERTEX, 1.0)).xyz;
	car_normal = mat3(to_car) * NORMAL;
#ifdef CAN_BEND
	dent_place = find_dent_place(VERTEX);
	VERTEX = bend_vertex(VERTEX, dent_place);
#endif
}

// How much of this spot is inside a band. The edges are as sharp as the screen allows.
float band(float value, float from, float to) {
	float soft = fwidth(value) + 0.0005;
	return smoothstep(from - soft, from + soft, value) * smoothstep(to + soft, to - soft, value);
}

float get_stripe() {
	vec3 way = normalize(car_normal);
	float across = abs(car_place.x);
	if (stripes == 3) {
		float side = smoothstep(0.5, 0.65, abs(way.x));
		return side * max(band(car_place.y, 0.34, 0.41), band(car_place.y, 0.43, 0.445));
	}
	float top = smoothstep(0.8, 0.65, abs(way.x));
	if (stripes == 1) {
		return top * band(across, 0.07, 0.27);
	}
	return top * max(band(car_place.x, -0.24, 0.24), band(across, 0.27, 0.29));
}

vec3 random_direction(vec3 cell) {
	vec3 q = fract(cell * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yxx) * q.zyx) * 2.0 - 1.0;
}

void fragment() {
	if (dot(NORMAL, VIEW) < 0.0) {
		// The panels of some models face inwards. The varnish would turn into a mirror.
		NORMAL = -NORMAL;
	}
	vec3 damage = vec3(0.0);
	float bare = 0.0;
#ifdef CAN_BEND
	damage = bend_normal(NORMAL, VIEW_MATRIX, MODEL_MATRIX);
	bare = find_bare_metal(damage, NORMAL, VIEW_MATRIX, MODEL_MATRIX);
#endif
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float side = 1.0 - facing;
	vec3 color = texture(picture, UV).rgb;
	if (key_color.a > 0.0) {
		float share = dot(color, key_color.rgb) / dot(key_color.rgb, key_color.rgb);
		float is_key = smoothstep(0.5, 0.3, length(color - key_color.rgb * share) / (length(color) + 0.002))
				* smoothstep(0.2, 0.5, share);
		color = mix(color * paint_color.rgb, new_color.rgb * min(share, 1.2), is_key);
	} else {
		color *= paint_color.rgb;
	}
	color = mix(color, color.brg * 0.7 + vec3(0.1, 0.1, 0.16), pearl * 0.6 * pow(side, 1.6));
	if (stripes > 0) {
		color = mix(color, stripe_color.rgb, get_stripe());
	}
	color *= (1.0 - edge_darkness * side * side) * (1.0 - 0.5 * damage.z);
	ALBEDO = mix(color, vec3(0.32, 0.32, 0.33), bare);
	METALLIC = mix(metallic, 0.7, bare);
	ROUGHNESS = mix(roughness, 0.5, bare);
	float near = 1.0 - smoothstep(2.5, 7.0, -VERTEX.z);
	if (near > 0.0) {
		NORMAL = normalize(NORMAL + random_direction(floor(place * flake_density)) * flake_strength * near);
	}
	CLEARCOAT = varnish * (1.0 - bare) * (1.0 - 0.5 * damage.x);
	CLEARCOAT_ROUGHNESS = varnish_roughness;
}
