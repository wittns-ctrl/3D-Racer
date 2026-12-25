shader_type spatial;
// The dark patch on the road under a car. A Decal can't hide what the road reflects, so a
// shiny road kept glowing under the car. This puts black over the finished picture instead.
// It is put on a flat box around the bottom of the car. For each pixel it works out which
// place on the road is behind it, and how dark it is there.
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform float darkness : hint_range(0.0, 1.0) = 0.72;
// Around the tyres.
uniform float tire_darkness : hint_range(0.0, 1.0) = 0.82;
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

// What is seen at this point of the screen, as a place in the car.
vec3 find_place(vec2 uv, mat4 from_screen, mat4 from_view) {
	vec4 seen = from_screen * vec4(uv * 2.0 - 1.0, texture(depth_texture, uv).r, 1.0);
	return (from_view * vec4(seen.xyz / seen.w, 1.0)).xyz;
}

// The way to a pixel next to this one: to the side that is nearer, so that edges stay clean.
vec3 find_step(vec2 uv, vec2 pixel, vec3 place, mat4 from_screen, mat4 from_view) {
	vec3 after = find_place(uv + pixel, from_screen, from_view) - place;
	vec3 before = place - find_place(uv - pixel, from_screen, from_view);
	return dot(after, after) < dot(before, before) ? after : before;
}

void fragment() {
	mat4 from_view = to_car * INV_VIEW_MATRIX;
	// The box is at the height of the road, so y = 0 is where the tyres stand.
	vec3 place = find_place(SCREEN_UV, INV_PROJECTION_MATRIX, from_view);
	vec2 outside = max(abs(place.xz) - half_size * vec2(0.80, 0.86), vec2(0.0));
	float body = 1.0 - smoothstep(0.0, 0.42, length(outside));
	float tires = max(tire(place.xz, front_tire), tire(place.xz, rear_tire));
	// Only the road, not the car above it.
	float height = (1.0 - smoothstep(0.05, 0.10, place.y)) * smoothstep(-reach, -0.06, place.y);
	// The bottom of the tyres is as low as the road, but stands upright. Painting it black
	// made the wheels look sunk into the road.
	vec2 pixel = 1.0 / VIEWPORT_SIZE;
	vec3 facing = normalize(cross(
			find_step(SCREEN_UV, vec2(pixel.x, 0.0), place, INV_PROJECTION_MATRIX, from_view),
			find_step(SCREEN_UV, vec2(0.0, pixel.y), place, INV_PROJECTION_MATRIX, from_view)));
	height *= smoothstep(0.55, 0.85, abs(facing.y));
	float dark = max(body * darkness, tires * tire_darkness) * height;
	ALBEDO = vec3(0.0);
	ALPHA = dark;
}
