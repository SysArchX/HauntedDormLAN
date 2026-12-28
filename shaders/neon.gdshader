shader_type canvas_item;

uniform float pulse_speed := 2.0;
uniform float intensity := 1.0;
uniform vec4 neon_color : source_color = vec4(0.2, 0.9, 1.0, 1.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float p = 0.5 + 0.5 * sin(TIME * pulse_speed);
	c.rgb += neon_color.rgb * p * intensity * 0.4;
	COLOR = c;
}
