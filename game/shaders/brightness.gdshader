shader_type canvas_item;

// Яркость из настроек, когда кассета выключена (с кассетой её применяет vhs.gdshader)
uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
uniform float gamma = 1.0;

void fragment() {
	COLOR = vec4(pow(texture(screen_texture, SCREEN_UV).rgb, vec3(1.0 / gamma)), 1.0);
}
