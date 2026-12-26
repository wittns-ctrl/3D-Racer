shader_type spatial;
// The ground under the grass blades.
#include "grass_color.gdshaderinc"

varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// Fine detail fades out with distance, so it doesn't shimmer.
	float detail_size = length(fwidth(place));
	float fine = mix(0.5, noise(place * 14.0), clamp(1.0 - detail_size * 8.0, 0.0, 1.0));
	float coarse = simple_ground > 0.5 ? 0.5 : mix(0.5, noise(place * 2.3), clamp(1.0 - detail_size * 1.5, 0.0, 1.0));
	ALBEDO = grass_color(place) * (0.45 + 0.5 * fine + 0.45 * coarse);
	ROUGHNESS = 1.0;
	SPECULAR = 0.15;
}
