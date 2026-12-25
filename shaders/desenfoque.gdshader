shader_type canvas_item;

// Disco de cristal esmerilado: desenfoca lo que hay detras. Muestrea a mano, sin mipmaps de la pantalla,
// para que se vea igual en todos los renderers.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 spread = vec2(0.012); // radio del desenfoque, en fraccion de pantalla
uniform vec4 tint : source_color = vec4(0.055, 0.07, 0.095, 0.3);

const int SAMPLES = 40;

void fragment() {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < SAMPLES; i++) {
		float r = sqrt((float(i) + 0.5) / float(SAMPLES));
		float a = float(i) * 2.39996; // angulo aureo: reparte las muestras por igual
		sum += textureLod(screen, SCREEN_UV + vec2(cos(a), sin(a)) * r * spread, 0.0).rgb;
	}
	float d = length(UV - 0.5) * 2.0;
	float edge = fwidth(d);
	COLOR = vec4(mix(sum / float(SAMPLES), tint.rgb, tint.a), 1.0 - smoothstep(1.0 - edge, 1.0, d));
}
