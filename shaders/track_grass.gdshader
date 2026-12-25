shader_type spatial;
// The grass beside the big tracks. It keeps the track's own picture and hides that it
// repeats: large light and dry patches, and fine blades close to the camera.
#include "noise.gdshaderinc"
#include "grass_color.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 picture_tint : source_color = vec4(1.0);
// How much of the colour comes from the game's own grass, which the blades have too.
uniform float own_color : hint_range(0.0, 1.0) = 0.65;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 old = texture(picture, UV).rgb * picture_tint.rgb;
	vec3 usual = textureLod(picture, vec2(0.5), 12.0).rgb * picture_tint.rgb;
	const vec3 eye = vec3(0.3, 0.55, 0.15);
	// Only green places are grass. Some pictures have a kerb or sand at the edge.
	float green = smoothstep(-0.01, 0.03, old.g - max(old.b, old.r * 0.93));
	float detail_size = length(fwidth(place.xz));
	float fine = mix(0.5, noise(place.xz * 14.0), clamp(1.0 - detail_size * 8.0, 0.0, 1.0));
	float coarse = mix(0.5, noise(place.xz * 2.3), clamp(1.0 - detail_size * 1.5, 0.0, 1.0));
	vec3 lawn = grass_color(place.xz) * (0.45 + 0.5 * fine + 0.45 * coarse);
	lawn *= mix(1.0, dot(old, eye) / max(dot(usual, eye), 0.01), 0.5);
	ALBEDO = mix(old * (0.8 + 0.4 * coarse), lawn, own_color * green);
	ROUGHNESS = 1.0;
	SPECULAR = 0.15;
}
