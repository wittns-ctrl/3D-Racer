shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The glow round a headlight. It always faces the camera, and is only there when you look
// into the lamp from the front.

uniform vec3 glow_color : source_color = vec3(1.0, 0.95, 0.86);
uniform float strength : hint_range(0.0, 10.0) = 2.6;
// How much closer to the camera it is drawn, in metres, so the car doesn't cut through it.
uniform float pull = 0.35;

varying float facing;

void vertex() {
	vec4 middle = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	vec3 to_camera = -normalize(middle.xyz);
	// The car looks along its +Z.
	facing = smoothstep(0.15, 0.95, dot(normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz), to_camera));
	// Far lamps stay visible as points of light.
	float size = 1.0 + length(middle.xyz) * 0.012;
	middle.xyz += to_camera * pull;
	POSITION = PROJECTION_MATRIX * (middle + vec4(VERTEX.xy * size, 0.0, 0.0));
}

void fragment() {
	float far = length(UV - 0.5) * 2.0;
	float core = smoothstep(0.28, 0.0, far) * 1.6;
	float halo = pow(max(1.0 - far, 0.0), 3.0) * 0.55;
	ALBEDO = glow_color * (core + halo) * strength * facing;
}
