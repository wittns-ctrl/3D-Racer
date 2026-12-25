// The parts of a car that aren't painted: glass, chrome, plastic and so on. It looks the same
// as Godot's own material, but it can bend in a crash. car_damage.gd makes a shader
// from this for every kind of material, and sets the words after #ifdef.
#include "res://shaders/car_damage.gdshaderinc"

#ifndef FILTER
#define FILTER filter_linear_mipmap
#endif

uniform sampler2D albedo_texture : source_color, FILTER, repeat_enable, hint_default_white;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float metallic = 0.0;
uniform sampler2D metallic_texture : FILTER, repeat_enable, hint_default_white;
uniform vec4 metallic_channel = vec4(0.0);
uniform float roughness = 1.0;
uniform sampler2D roughness_texture : FILTER, repeat_enable, hint_default_white;
uniform vec4 roughness_channel = vec4(0.0);
uniform float specular = 0.5;
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
#ifdef HAS_NORMAL_MAP
uniform sampler2D normal_texture : hint_roughness_normal, FILTER, repeat_enable;
uniform float normal_scale = 1.0;
#endif
#ifdef HAS_EMISSION
uniform sampler2D emission_texture : source_color, FILTER, repeat_enable, hint_default_black;
uniform vec4 emission : source_color = vec4(0.0);
uniform float emission_energy = 1.0;
uniform bool emission_multiplies = false;
#endif
#ifdef HAS_VARNISH
uniform float varnish = 1.0;
uniform float varnish_roughness = 0.5;
#endif
#ifdef HAS_AO
uniform sampler2D ao_texture : FILTER, repeat_enable, hint_default_white;
uniform vec4 ao_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float ao_light = 0.0;
#endif
#ifdef HAS_SCISSOR
uniform float alpha_scissor = 0.5;
#endif

void vertex() {
	UV = UV * uv_scale.xy + uv_offset.xy;
	dent_place = find_dent_place(VERTEX);
	VERTEX = bend_vertex(VERTEX, dent_place);
}

// A channel of all zeros means that there is no picture.
float pick(vec4 color, vec4 channel) {
	return dot(channel, vec4(1.0)) > 0.0 ? dot(color, channel) : 1.0;
}

void fragment() {
	vec4 color = texture(albedo_texture, UV);
#ifdef HAS_VERTEX_COLOR
	color *= COLOR;
#endif
	color *= albedo_color;
	vec3 damage = bend_normal(NORMAL, VIEW_MATRIX, MODEL_MATRIX);
	float rough = pick(texture(roughness_texture, UV), roughness_channel) * roughness;
	float metal = pick(texture(metallic_texture, UV), metallic_channel) * metallic;
#ifdef HAS_ALPHA
	float crack = find_crack(damage.x);
	color = mix(color, vec4(vec3(0.75), 0.85), crack);
	ALPHA = color.a;
	rough = mix(rough, 0.6, crack);
	metal *= 1.0 - crack;
#else
	color.rgb *= 1.0 - 0.45 * damage.z;
	color.rgb = mix(color.rgb, vec3(0.16), find_bare_metal(damage, NORMAL, VIEW_MATRIX, MODEL_MATRIX) * 0.6);
	rough = mix(rough, max(rough, 0.55), max(damage.x, damage.y) * 0.7);
#endif
	ALBEDO = color.rgb;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = specular;
#ifdef HAS_NORMAL_MAP
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
#endif
#ifdef HAS_EMISSION
	vec3 glow = texture(emission_texture, UV).rgb;
	glow = emission_multiplies ? glow * emission.rgb : glow + emission.rgb;
	EMISSION = glow * emission_energy * (1.0 - smoothstep(0.3, 0.6, damage.x));
#endif
#ifdef HAS_VARNISH
	CLEARCOAT = varnish;
	CLEARCOAT_ROUGHNESS = varnish_roughness;
#endif
#ifdef HAS_AO
	AO = dot(texture(ao_texture, UV), ao_channel);
	AO_LIGHT_AFFECT = ao_light;
#endif
#ifdef HAS_SCISSOR
	ALPHA = color.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
#endif
}
