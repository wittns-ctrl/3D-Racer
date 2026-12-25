shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;
// The dashes of DrivingLine. UV2.x is how far along the lap a dash is, UV2.y the fastest
// sensible speed there in m/s, and the red of the vertex colour is 1 near corners.

uniform float car_along = 0.0;
uniform float car_speed = 0.0;
uniform float lap_length = 1000.0;
uniform bool only_corners = false;
/// The dashes fade in and out between these distances ahead of the car, in metres.
uniform float nearest = 4.0;
uniform float furthest = 170.0;
/// How much too fast is yellow and red. 1.0 = exactly right.
uniform float yellow_at = 1.05;
uniform float red_at = 1.14;
uniform vec3 go_color : source_color = vec3(0.42, 0.86, 0.38);
uniform vec3 lift_color : source_color = vec3(1.0, 0.8, 0.12);
uniform vec3 brake_color : source_color = vec3(0.95, 0.1, 0.06);

varying flat vec3 color;
varying flat float strength;

void vertex() {
	float ahead = mod(UV2.x - car_along + lap_length * 0.5, lap_length) - lap_length * 0.5;
	strength = smoothstep(nearest, nearest + 5.0, ahead) * (1.0 - smoothstep(furthest * 0.6, furthest, ahead));
	if (only_corners) {
		strength *= smoothstep(0.0, 0.5, COLOR.r);
	}
	float too_fast = car_speed / max(UV2.y, 1.0);
	color = mix(go_color, lift_color, smoothstep(1.0, yellow_at, too_fast));
	color = mix(color, brake_color, smoothstep(yellow_at, red_at, too_fast));
	if (strength <= 0.0) {
		// Not drawn at all.
		VERTEX = vec3(0.0);
	} else {
		// A little closer to the camera than the road, so the two don't flicker.
		vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX += (CAMERA_POSITION_WORLD - place) * 0.006;
	}
}

void fragment() {
	// Soft edges, about as wide as a pixel.
	vec2 edge = min(UV, 1.0 - UV) / max(fwidth(UV), vec2(0.0001));
	ALBEDO = color * 0.8;
	ALPHA = strength * 0.85 * clamp(min(edge.x, edge.y) + 0.3, 0.0, 1.0);
}
