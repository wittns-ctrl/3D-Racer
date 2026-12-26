shader_type spatial;
// The road of the downloaded tracks. It keeps their own picture of the road, and adds
// real stones, bumps, tar lines and puddles, which those old pictures don't have.
// model_track.gd puts it on every Road_ part. Only grey, dark places count as
// asphalt, so painted kerbs and grass stay as they are.
#include "noise.gdshaderinc"
#include "asphalt.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 picture_tint : source_color = vec4(1.0);

group_uniforms asphalt;
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// How many metres one copy of the stones covers.
uniform float texture_size = 2.0;
// How clearly you see the stones.
uniform float stones : hint_range(0.0, 1.5) = 0.8;
uniform float bumpiness : hint_range(0.0, 2.0) = 0.9;
uniform float brightness : hint_range(0.3, 2.0) = 1.0;

group_uniforms wear;
uniform float cracks : hint_range(0.0, 1.0) = 0.6;
// 0 = dry, 1 = flooded.
uniform float wetness : hint_range(0.0, 1.0) = 0.3;

varying vec3 place;
varying vec3 up;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 color = texture(picture, UV).rgb * picture_tint.rgb;
	float high = max(max(color.r, color.g), color.b);
	float low = min(min(color.r, color.g), color.b);
	float colorful = (high - low) / max(high, 0.02);
	float asphalt = (1.0 - smoothstep(0.22, 0.42, colorful)) * (1.0 - smoothstep(0.30, 0.55, high));

	// The same, without the picture's fine grain, so puddles have clean edges.
	vec3 smooth_color = texture(picture, UV, 4.0).rgb;
	float smooth_high = max(max(smooth_color.r, smooth_color.g), smooth_color.b);
	float smooth_low = min(min(smooth_color.r, smooth_color.g), smooth_color.b);
	float is_road = 1.0 - smoothstep(0.35, 0.5, (smooth_high - smooth_low) / max(smooth_high, 0.02));

	// Two copies of the stones at different sizes and angles, mixed in patches, so
	// long straights never show a repeating pattern.
	const mat2 turn = mat2(vec2(0.796, 0.605), vec2(-0.605, 0.796));
	vec2 uv_a = place.xz / texture_size;
	vec2 uv_b = turn * place.xz / (texture_size * 1.37) + 0.37;
	vec3 stone = texture(color_map, uv_a).rgb;
	vec3 usual = textureLod(color_map, vec2(0.5), 12.0).rgb;
	float rough = texture(roughness_map, uv_a).r;
	vec2 bump = texture(normal_map, uv_a).rg * 2.0 - 1.0;
	if (simple_ground < 0.5) {
		float patch_mix = smoothstep(0.35, 0.65, noise(place.xz * 0.23));
		stone = mix(stone, texture(color_map, uv_b).rgb, patch_mix);
		rough = mix(rough, texture(roughness_map, uv_b).r, patch_mix);
		bump = mix(bump, turn * (texture(normal_map, uv_b).rg * 2.0 - 1.0), patch_mix);
	}
	bump *= bumpiness;

	// Old pictures of roads are often a little purple. Real asphalt is grey.
	color = mix(color, vec3(dot(color, vec3(0.3, 0.55, 0.15))) * vec3(1.0, 0.985, 0.96), asphalt * 0.85);
	const vec3 eye = vec3(0.3, 0.55, 0.15);
	color *= mix(1.0, dot(stone, eye) / max(dot(usual, eye), 0.001), stones * asphalt);
	color *= mix(1.0, mix(0.82, 1.16, soft_noise(place.xz * 0.09)), asphalt) * brightness;

	float tar = tar_lines(place.xz) * cracks * asphalt;
	color *= 1.0 - 0.6 * tar;
	rough = mix(rough, 0.45, tar);

	// Water only stays where it is flat.
	vec2 wet = water(place.xz, wetness) * smoothstep(0.990, 0.998, up.y) * is_road;
	color *= 1.0 - 0.45 * wet.x;
	rough = mix(mix(rough, rough * 0.8, wet.x), 0.04, wet.y);
	bump *= mix(mix(0.3, 1.0, asphalt) * (1.0 - 0.6 * wet.x), 0.02, wet.y);

	ALBEDO = color;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	SPECULAR = mix(0.4, 0.5, wet.y);
	vec3 tilted = normalize(up + vec3(bump.x, 0.0, -bump.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(FRONT_FACING ? tilted : -tilted, 0.0)).xyz);
}
