shader_type spatial;
// Windows: dark glass that reflects the sky, with a curtain or a lamp behind some of them.
#include "noise.gdshaderinc"

// 1 at night, when more people have their lamps on. See day_and_night.gd.
global uniform float night;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Every window is a little different.
	float kind = hash(floor(vec2(place.x + place.z * 1.7, place.y) / 2.4));
	float folds = 0.75 + 0.25 * sin(UV.x * 55.0);
	float curtain = step(0.45, kind) * smoothstep(0.02, 0.0, UV.x - 0.32 * kind);
	vec3 room = mix(vec3(0.012, 0.014, 0.018), vec3(0.045, 0.04, 0.035), clamp(UV.y * 0.6, 0.0, 1.0));
	ALBEDO = mix(room, vec3(0.42, 0.4, 0.36) * folds, curtain * 0.8);
	EMISSION = step(mix(0.86, 0.5, night), kind) * vec3(0.55, 0.33, 0.14) * mix(0.55 * (1.0 - curtain), 1.5 * (1.0 - 0.6 * curtain), night);
	ROUGHNESS = 0.06;
	SPECULAR = 0.75;
	METALLIC = 0.12;
}
