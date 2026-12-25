shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled;
// Makes a car's lamps shine. It is drawn on top of the lamp's own material, so the
// glass still looks like glass. car_look.gd chooses which materials get it.

// Only in the version for damaged cars. car_damage.gd makes it from this one.
#ifdef CAN_BEND
#include "res://shaders/car_damage.gdshaderinc"
#endif

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
// True when the whole material is one lamp. Otherwise only its red parts (at the
// back) and white parts (at the front) shine.
uniform bool is_all_lamp = false;
uniform vec3 rear_color : source_color = vec3(1.0, 0.0, 0.0);
uniform vec3 front_color : source_color = vec3(1.0, 0.93, 0.82);
uniform float tail_light = 0.25;
uniform float brake_light = 1.8;
uniform float headlight = 1.6;

// From 0 to 1, for each car.
instance uniform float braking : instance_index(0) = 0.0;
// 1 = switched on, 0 = off, but the brake lights still work.
instance uniform float lit : instance_index(6) = 1.0;
// Turns a place in this part into metres in front of the middle of the car.
instance uniform vec4 forwards : instance_index(1) = vec4(0.0, 0.0, 1.0, 0.0);

varying float ahead;

void vertex() {
	ahead = dot(forwards.xyz, VERTEX) + forwards.w;
#ifdef CAN_BEND
	dent_place = find_dent_place(VERTEX);
	VERTEX = bend_vertex(VERTEX, dent_place);
#endif
}

void fragment() {
	// A broken lamp is dark.
	float works = 1.0;
#ifdef CAN_BEND
	vec3 normal = NORMAL;
	works -= smoothstep(0.3, 0.6, bend_normal(normal, VIEW_MATRIX, MODEL_MATRIX).x);
#endif
	vec3 color = texture(picture, UV).rgb;
	float high = max(max(color.r, color.g), color.b);
	float red = is_all_lamp ? 1.0 : smoothstep(0.04, 0.22, color.r - max(color.g, color.b));
	float white = is_all_lamp ? 1.0 : smoothstep(0.45, 0.85, min(min(color.r, color.g), color.b));
	vec3 rear = rear_color * red * (tail_light * lit + brake_light * braking);
	vec3 front = front_color * white * headlight * lit;
	// Red glass hides what is behind it. The headlights only add light.
	ALBEDO = ahead < -0.6 ? rear : (ahead > 0.6 ? front : vec3(0.0));
	ALBEDO *= works;
	ALPHA = ahead < -0.6 ? red * 0.75 * works * max(lit, braking) : 0.0;
}
