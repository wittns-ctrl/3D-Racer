shader_type spatial;
render_mode cull_disabled;
// Grass blades that sway in the wind and shrink away in the distance.
#include "grass_color.gdshaderinc"

uniform float wind_strength : hint_range(0.0, 0.3) = 0.04;
uniform float fade_start = 30.0;
uniform float fade_end = 60.0;

varying vec2 place;
varying float tip;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	place = base.xz;
	tip = UV.y;
	float fade = 1.0 - smoothstep(fade_start, fade_end, distance(base, CAMERA_POSITION_WORLD));
	VERTEX *= fade;
	float gust = sin(TIME * 1.7 + base.x * 0.35 + base.z * 0.25) + 0.5 * sin(TIME * 3.9 + base.x);
	VERTEX.x += gust * wind_strength * tip * tip * fade;
	// Light the blades like flat ground, which looks softer.
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = grass_color(place) * mix(0.6, 1.5, tip);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	BACKLIGHT = vec3(0.10, 0.14, 0.03) * tip;
}
