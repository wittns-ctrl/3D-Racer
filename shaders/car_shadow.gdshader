shader_type spatial;
// The dark patch on the road under a car. A Decal can't hide what the road reflects, so a
// shiny road kept glowing under the car. This multiplies the finished picture instead.
// It is put on a flat box around the bottom of the car. For each pixel it works out which
// place on the road is behind it, and how dark it is there.
render_mode unshaded, blend_mul, cull_front, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform float darkness : hint_range(0.0, 1.0) = 0.85;
// Half the width and length of the car.
uniform vec2 half_size = vec2(1.0, 2.3);
// The middle of the front left tyre, and of the rear left one, from the middle of the box.
uniform vec2 front_tire = vec2(0.84, 1.3);
uniform vec2 rear_tire = vec2(0.84, -1.3);
// How far below the car the shadow fades away, in metres, for jumps.
uniform float reach = 0.55;

varying mat4 to_car;

void vertex() {
	to_car = inverse(MODEL_MATRIX);
}

float tire(vec2 place, vec2 middle) {
	vec2 away = (vec2(abs(place.x), place.y) - middle) / vec2(0.24, 0.34);
	return 1.0 - smoothstep(0.25, 1.0, length(away));
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	// The box is at the height of the road, so y = 0 is where the tyres stand.
	vec3 place = (to_car * INV_VIEW_MATRIX * vec4(seen.xyz / seen.w, 1.0)).xyz;
	vec2 outside = max(abs(place.xz) - half_size * vec2(0.80, 0.86), vec2(0.0));
	float body = 1.0 - smoothstep(0.0, 0.42, length(outside));
	float tires = max(tire(place.xz, front_tire), tire(place.xz, rear_tire));
	// Only the road, not the car above it.
	float height = (1.0 - smoothstep(0.05, 0.10, place.y)) * smoothstep(-reach, -0.06, place.y);
	float dark = max(body * darkness, tires * 0.95) * height;
	ALBEDO = vec3(1.0 - dark);
}
