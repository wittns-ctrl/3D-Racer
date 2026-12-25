shader_type spatial;
render_mode cull_disabled;
// Leaves of the trees and hedges of the home circuit. The models already carry the light
// direction of a round crown. This adds wind, light through the leaves and small
// differences of colour between the trees.
#include "noise.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float cut : hint_range(0.0, 1.0) = 0.45;
uniform float brightness : hint_range(0.3, 3.0) = 1.0;
uniform float wind : hint_range(0.0, 0.5) = 0.09;

varying vec3 tint;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float high = clamp(VERTEX.y * 0.1, 0.0, 1.0);
	float gust = sin(TIME * 0.8 + root.x * 0.05 + root.z * 0.04) + 0.4 * sin(TIME * 2.1 + root.x);
	float flutter = sin(TIME * 4.3 + place.x * 2.3 + place.y * 1.7) * 0.3 * UV.y;
	VERTEX.xz += (gust * high + flutter) * wind * high;
	float kind = hash(floor(root.xz));
	tint = mix(vec3(0.80, 0.95, 0.85), vec3(1.25, 1.08, 0.80), kind) * brightness;
}

void fragment() {
	vec4 leaf = texture(picture, UV);
	ALPHA = leaf.a;
	// Far away the picture gets blurred, and would lose its leaves.
	ALPHA_SCISSOR_THRESHOLD = mix(cut, cut * 0.5, clamp(length(VERTEX) / 120.0, 0.0, 1.0));
	ALBEDO = leaf.rgb * tint;
	if (!FRONT_FACING) {
		// Both sides of a leaf get the light of the crown.
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	BACKLIGHT = leaf.rgb * tint * 0.6;
}
