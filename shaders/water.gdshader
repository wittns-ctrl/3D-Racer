shader_type spatial;
// Seas, harbours and ponds. The surface is flat: small waves that move across each other only
// bend the light, so the water reflects the sky, glitters in the sun and is darker from above.
#include "noise.gdshaderinc"

// 1 = night. Set by day_and_night.gd.
global uniform float night;

uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// The colour deep down, and the light that comes back out of the waves.
uniform vec3 deep_color : source_color = vec3(0.012, 0.11, 0.15);
uniform vec3 wave_color : source_color = vec3(0.05, 0.30, 0.33);
// How steep the waves are, and how fast they move.
uniform float roughness_of_sea : hint_range(0.0, 2.0) = 1.0;
uniform float speed : hint_range(0.0, 3.0) = 1.0;
// How many metres the longest waves cover in one copy of the picture.
uniform float wave_size = 46.0;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// The slope of one set of waves. Waves smaller than a pixel fade out, or they would flicker.
vec2 waves(vec2 spot, float size, vec2 wind, float pixel) {
	vec2 slope = texture(ripples, spot / size + wind * TIME * speed / size).xy * 2.0 - 1.0;
	return slope * (1.0 - smoothstep(0.03, 0.35, pixel / size));
}

void fragment() {
	vec2 spot = place.xz;
	float pixel = length(fwidth(spot));
	// Gusts of wind: rough and calm patches wander over the water.
	float gust = mix(0.45, 1.15, noise(spot / 34.0 + TIME * 0.03 * speed)) * roughness_of_sea;
	const mat2 turn = mat2(vec2(0.76, 0.65), vec2(-0.65, 0.76));
	vec2 slope = waves(spot, wave_size, vec2(1.5, 0.5), pixel) * 0.55;
	slope += turn * waves(spot * turn, wave_size * 0.31, vec2(-0.6, 0.9), pixel) * 0.6;
	if (simple_ground < 0.5) {
		slope += waves(spot.yx, wave_size * 0.11, vec2(0.35, 0.3), pixel) * 0.6;
	}
	slope *= gust;
	vec3 up = normalize(vec3(-slope.x, 1.0, slope.y));
	// Never mirror what is below the water: such a wave would be hidden behind the next one.
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - place);
	vec3 mirrored = reflect(-to_eye, up);
	mirrored.y = abs(mirrored.y) + 0.06;
	up = normalize(to_eye + normalize(mirrored));
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);

	// Low over the water you mostly see the sky in it. From above you look into it.
	float down = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float crest = clamp(0.35 + dot(slope, vec2(0.7, 0.5)) * 1.6, 0.0, 1.0);
	vec3 color = mix(deep_color, wave_color, crest * (0.35 + 0.4 * down)) * mix(0.85, 1.1, noise(spot / 90.0));
	// Most of the colour is light from deep down, which has no sharp shadows.
	ALBEDO = color * 0.35;
	EMISSION = color * 0.45 * mix(1.0, 0.015, night);
	// Water reflects 2% straight on. The rest comes by itself at low angles.
	SPECULAR = 0.28;
	// Waves too small to see still make the reflection softer.
	ROUGHNESS = clamp(0.06 + 0.22 * smoothstep(0.02, 2.5, pixel) * gust, 0.05, 0.4);
}
