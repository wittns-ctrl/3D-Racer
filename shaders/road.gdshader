shader_type spatial;
// Asphalt with painted lines. UV.x is metres from the middle of the road,
// and UV.y is metres along it.
#include "noise.gdshaderinc"
#include "asphalt.gdshaderinc"

group_uniforms asphalt;
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// How many metres one copy of the texture covers. The real surface is 2 m wide.
uniform float texture_size = 2.0;
uniform vec3 tint : source_color = vec3(0.93, 0.965, 1.0);
uniform float brightness : hint_range(0.5, 12.0) = 5.0;
uniform float bumpiness : hint_range(0.0, 2.0) = 1.0;

group_uniforms lines;
uniform vec3 paint_color : source_color = vec3(0.86, 0.86, 0.82);
uniform float half_width = 5.0;
uniform float dash_spacing = 9.0;
uniform float dash_length = 3.0;
uniform float start_line = 40.0;

group_uniforms wear;
// Cracks sealed with tar.
uniform float cracks : hint_range(0.0, 1.0) = 0.7;
// Square repairs of newer, darker asphalt.
uniform float repairs : hint_range(0.0, 1.0) = 0.6;
// 0 = dry, 1 = flooded.
uniform float wetness : hint_range(0.0, 1.0) = 0.2;

varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	// The road is flat, so the texture directions are the same everywhere.
	NORMAL = vec3(0.0, 1.0, 0.0);
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, -1.0);
}

// 1.0 inside a band and 0.0 outside, with a smooth edge.
float band(float value, float centre, float width) {
	float blur = fwidth(value);
	return 1.0 - smoothstep(width * 0.5 - blur * 0.5, width * 0.5 + blur * 0.5, abs(value - centre));
}

void fragment() {
	// Two copies of the texture, at different sizes and angles, are mixed in
	// random patches. That hides the repeating pattern.
	const float angle = 0.65;
	mat2 turn = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	vec2 uv_a = place / texture_size;
	vec2 uv_b = turn * place / (texture_size * 1.37) + 0.37;
	vec3 color = texture(color_map, uv_a).rgb;
	float rough = texture(roughness_map, uv_a).r;
	vec2 bump = texture(normal_map, uv_a).rg * 2.0 - 1.0;
	if (simple_ground < 0.5) {
		float patch_mix = smoothstep(0.35, 0.65, noise(place * 0.23));
		color = mix(color, texture(color_map, uv_b).rgb, patch_mix);
		rough = mix(rough, texture(roughness_map, uv_b).r, patch_mix);
		// Turn the second copy's bumps back to match the first. V points down in
		// textures but up in normal maps, which reverses the direction.
		bump = mix(bump, turn * (texture(normal_map, uv_b).rg * 2.0 - 1.0), patch_mix);
	}

	// Large, soft light and dark areas, as on a real old road.
	float wear = soft_noise(place * 0.09);
	color *= tint * brightness * mix(0.78, 1.2, wear);

	// Darker, smoother strips where most tyres run.
	float lane = abs(abs(UV.x) - half_width * 0.5);
	float tyres = band(lane, 0.8, 0.1) + exp(-pow((lane - 0.8) / 0.45, 2.0));
	tyres = clamp(tyres, 0.0, 1.0) * (simple_ground > 0.5 ? 0.75 : 0.5 + 0.5 * noise(vec2(UV.x * 1.5, UV.y * 0.06)));
	color *= 1.0 - 0.28 * tyres;
	rough -= 0.10 * tyres;

	// Repairs: one square in some of the 11 m long pieces of each lane.
	vec2 piece = vec2(floor(UV.x / half_width), floor(UV.y / 11.0));
	vec2 inside = vec2(fract(UV.x / half_width) * half_width, fract(UV.y / 11.0) * 11.0);
	float chance = hash(piece + 3.0);
	vec2 from_edge = min(inside - vec2(0.9, 2.0), vec2(half_width - 1.0, 5.0 + chance * 20.0) - inside);
	float edge = min(from_edge.x, from_edge.y);
	float has_repair = step(chance, 0.13) * repairs;
	float repair = smoothstep(0.0, 0.03 + fwidth(edge), edge) * has_repair;
	float seam = (1.0 - smoothstep(0.03, 0.06 + fwidth(edge), abs(edge))) * has_repair;
	color *= 1.0 - 0.28 * repair;
	float tar = max(tar_lines(place) * cracks, seam);
	color *= 1.0 - 0.6 * tar;
	rough = mix(rough, 0.45, tar);

	// Painted lines: solid at both edges, dashed in the middle.
	float paint = band(abs(UV.x), half_width - 0.35, 0.15);
	float along = mod(UV.y, dash_spacing);
	paint = max(paint, band(UV.x, 0.0, 0.12) * band(along, dash_spacing * 0.5, dash_length));

	// Chequered start line.
	float in_start = band(UV.y, start_line, 1.5) * step(abs(UV.x), half_width - 0.45);
	vec2 square = floor(vec2(UV.x, UV.y - start_line + 0.75) / 0.5);
	paint = mix(paint, mod(square.x + square.y, 2.0), in_start);
	color = mix(color, vec3(0.02), in_start * 0.8);

	// Old paint is thin and chipped.
	if (paint > 0.0 && simple_ground < 0.5) {
		paint *= mix(0.55, 1.0, smoothstep(0.15, 0.55, noise(place * 5.0) * 0.6 + noise(place * 21.0) * 0.4));
	} else {
		paint *= 0.85;
	}

	color = mix(color, paint_color * 0.75, paint);
	rough = mix(rough, 0.6, paint);
	vec2 wet = water(place, wetness);
	color *= 1.0 - 0.45 * wet.x;
	rough = mix(mix(rough, rough * 0.8, wet.x), 0.04, wet.y);

	ALBEDO = color;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	SPECULAR = mix(0.4, 0.5, wet.y);
	NORMAL_MAP = vec3(bump * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = bumpiness * mix(1.0, 0.4, paint) * mix(1.0 - 0.6 * wet.x, 0.02, wet.y);
}
