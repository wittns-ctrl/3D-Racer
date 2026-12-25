shader_type spatial;
render_mode cull_disabled;
// Rims, tyres and brake calipers with a colour the player chose. CarStyler fills this in.

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_picture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 old_color : source_color = vec4(1.0);
uniform float metallic = 0.0;
uniform float roughness = 0.5;
// The new colour of the rim or the caliper. An alpha of 0 changes nothing.
uniform vec4 new_color : source_color = vec4(0.0);
// Only this colour of the picture changes. An alpha of 0 means the whole picture.
uniform vec4 key_color : source_color = vec4(0.0);
uniform bool is_caliper = false;
// The line on the side of the tyre.
uniform vec4 line_color : source_color = vec4(0.0);
// From the part to the middle of the wheel, whose axle is the X axis.
uniform mat4 to_wheel = mat4(1.0);
// 1 on the left side of the car, and -1 on the right.
uniform float outside = 1.0;
// How far the rim and the tyre reach from the axle, in metres.
uniform float edge = 0.27;
uniform float tyre = 0.34;
// The paint starts this far from the middle of the wheel, in metres. -1 = everywhere.
uniform float rim_depth = -1.0;

varying vec3 spot;

void vertex() {
	spot = (to_wheel * vec4(VERTEX, 1.0)).xyz;
	spot.x *= outside;
}

void fragment() {
	vec3 color = texture(picture, UV).rgb * old_color.rgb;
	NORMAL_MAP = texture(normal_picture, UV).rgb;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	float far = length(spot.yz);
	float painted = new_color.a;
	if (key_color.a > 0.0) {
		float share = dot(color, key_color.rgb) / dot(key_color.rgb, key_color.rgb);
		painted *= smoothstep(0.55, 0.3, length(color - key_color.rgb * share) / (length(color) + 0.01))
				* smoothstep(0.15, 0.4, share);
	}
	if (!is_caliper && rim_depth > -1.0) {
		painted *= step(rim_depth, spot.x) * smoothstep(edge, edge - 0.002, far);
	}
	color = mix(color, new_color.rgb, painted);
	METALLIC = mix(METALLIC, is_caliper ? 0.1 : 0.55, painted);
	ROUGHNESS = mix(ROUGHNESS, is_caliper ? 0.3 : 0.3, painted);
	if (line_color.a > 0.0 && !is_caliper) {
		float middle = edge + (tyre - edge) * 0.42;
		float width = (tyre - edge) * 0.085;
		float soft = fwidth(far) + 0.0004;
		float line = smoothstep(width + soft, width, abs(far - middle)) * step(0.0, spot.x);
		color = mix(color, line_color.rgb, line);
		METALLIC *= 1.0 - line;
		ROUGHNESS = mix(ROUGHNESS, 0.7, line);
	}
	ALBEDO = color;
}
