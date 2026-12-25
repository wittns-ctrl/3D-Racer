shader_type spatial;
render_mode cull_disabled;
// Trees, hedges and bushes of the big tracks. They are flat pictures, so lighting them like
// flat boards shows hard triangles of light and dark. Here they are lit like a round crown:
// bright on top, darker below, with sunlight shining through the leaves.
#include "noise.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cut : hint_range(0.0, 1.0) = 0.4;
// Old tree pictures are dark and grey.
uniform float brightness : hint_range(0.5, 4.0) = 1.5;
uniform float freshness : hint_range(0.0, 2.0) = 1.25;
uniform float wind : hint_range(0.0, 0.3) = 0.05;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Slow swaying of the whole crown and a quick flutter of the leaves.
	float gust = sin(TIME * 0.9 + place.x * 0.08 + place.z * 0.06);
	float flutter = sin(TIME * 3.1 + place.x * 0.9 + place.y * 1.3) * 0.35;
	VERTEX.x += (gust + flutter) * wind * clamp(1.0 - UV.y, 0.0, 1.0);
}

void fragment() {
	vec4 leaf = texture(picture, UV);
	// Keep the leaves from vanishing far away, where the picture gets blurred.
	float far = clamp(length(VERTEX) / 250.0, 0.0, 1.0);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = mix(cut, cut * 0.55, far);

	float grey = dot(leaf.rgb, vec3(0.3, 0.55, 0.15));
	vec3 color = max(mix(vec3(grey), leaf.rgb, freshness), 0.0) * brightness;
	// Every tree is a slightly different green.
	float kind = noise(place.xz * 0.07);
	color *= mix(vec3(0.82, 0.92, 0.80), vec3(1.22, 1.08, 0.82), kind);
	ALBEDO = color;

	// The round crown: mostly upwards, and a little towards the camera with small lumps.
	vec3 lumps = vec3(noise(place.xy * 0.9) - 0.5, 0.0, noise(place.zy * 0.9 + 9.0) - 0.5);
	vec3 crown = normalize(vec3(0.0, 1.0, 0.0) + lumps * 0.45);
	NORMAL = normalize((VIEW_MATRIX * vec4(crown, 0.0)).xyz + vec3(0.0, 0.0, 0.55));
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	BACKLIGHT = color * 0.55;
}
