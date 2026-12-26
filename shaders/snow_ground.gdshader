shader_type spatial;
// The land of the snow track: snow where it is flat, rock where it is too steep for snow.
// The rock is painted from three sides, so it never looks stretched on a cliff.
#include "noise.gdshaderinc"

uniform sampler2D snow : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// How many metres one copy of each picture covers.
uniform float snow_size = 6.0;
uniform float rock_size = 11.0;
// Steeper land than this is rock. 1 = flat, 0 = a wall.
uniform float steepest_snow : hint_range(0.0, 1.0) = 0.84;
uniform vec3 snow_tint : source_color = vec3(0.93, 0.95, 1.0);
uniform vec3 rock_tint : source_color = vec3(0.62, 0.57, 0.53);

varying vec3 place;
varying vec3 up;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 white = texture(snow, place.xz / snow_size).rgb * 1.18 * snow_tint;
	// Wind draws soft waves in the snow. They fade out before they are too small to see.
	float near = clamp(1.0 - length(fwidth(place.xz)) * 2.0, 0.0, 1.0);
	float waves = simple_ground > 0.5 ? 0.5 : noise(vec2(place.x * 0.9 + place.z * 0.4, place.z * 2.2 - place.x * 0.8));
	white *= mix(1.0, 0.90 + 0.14 * waves, near) * mix(0.93, 1.04, noise(place.xz * 0.11));

	vec3 sides = pow(abs(up), vec3(4.0));
	sides /= sides.x + sides.y + sides.z;
	vec3 stone = vec3(0.25);
	if (simple_ground < 0.5) {
		stone = texture(rock, place.zy / rock_size).rgb * sides.x + texture(rock, place.xz / rock_size).rgb * sides.y
				+ texture(rock, place.xy / rock_size).rgb * sides.z;
	} else if (up.y < 0.97) {
		// Flat snow never shows the rock.
		stone = texture(rock, vec2(sides.x > sides.z ? place.z : place.x, place.y) / rock_size).rgb;
	}
	stone *= rock_tint;

	// Snow also lies in the light cracks of the rock, so the edge between them is ragged.
	float light = dot(stone, vec3(0.4));
	float bare = smoothstep(0.05, -0.05, up.y - steepest_snow + (noise(place.xz * 0.35) - 0.5) * 0.16 + (light - 0.2) * 0.35);
	ALBEDO = mix(white, stone, bare);
	ROUGHNESS = mix(0.82, 0.95, bare);
	SPECULAR = 0.25;
	vec3 tilt = vec3(0.0);
	if (simple_ground < 0.5) {
		tilt = vec3(noise(place.xz * 1.7) - 0.5, 0.0, noise(place.zx * 1.7 + 7.0) - 0.5) * 0.22 * near;
	}
	vec3 tilted = normalize(up + tilt);
	NORMAL = normalize((VIEW_MATRIX * vec4(FRONT_FACING ? tilted : -tilted, 0.0)).xyz);
}
