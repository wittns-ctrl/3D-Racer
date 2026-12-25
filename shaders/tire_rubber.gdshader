shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
// Black rubber that many tyres have left where cars brake and corner. RubberLine makes
// the shape. UV.x goes from 0 to 1 across one strip, UV.y is metres along the road, and
// the vertex colour says how much rubber there is.
#include "noise.gdshaderinc"

uniform float darkness : hint_range(0.0, 1.0) = 0.62;

varying float amount;

void vertex() {
	amount = COLOR.r;
	// A little closer to the camera than the road, so the two don't flicker.
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += (CAMERA_POSITION_WORLD - place) * 0.004;
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	// Many thin streaks along the road, each with its own start and end.
	float streaks = noise(vec2(UV.x * 14.0, UV.y * 0.05)) * 0.6 + noise(vec2(UV.x * 37.0, UV.y * 0.13)) * 0.4;
	ALBEDO = vec3(0.012, 0.012, 0.013);
	ROUGHNESS = 0.55;
	SPECULAR = 0.4;
	ALPHA = smoothstep(0.0, 0.45, across) * smoothstep(0.25, 0.8, streaks) * amount * darkness;
}
