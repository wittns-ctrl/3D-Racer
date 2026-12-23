shader_type spatial;
// Red and white painted concrete. UV.y is metres along the road.
#include "noise.gdshaderinc"

uniform vec3 color_a : source_color = vec3(0.62, 0.06, 0.05);
uniform vec3 color_b : source_color = vec3(0.82, 0.81, 0.77);
uniform float stripe_length = 1.5;

varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float wave = abs(mod(UV.y / stripe_length, 2.0) - 1.0);
	float blur = fwidth(UV.y / stripe_length);
	vec3 color = mix(color_a, color_b, smoothstep(0.5 - blur, 0.5 + blur, wave));
	float dirt = noise(place * 3.0) * 0.6 + noise(place * 17.0) * 0.4;
	ALBEDO = color * mix(0.5, 1.0, smoothstep(0.1, 0.6, dirt));
	ROUGHNESS = 0.75;
}
