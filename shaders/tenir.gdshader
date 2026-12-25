shader_type spatial;
// Convierte en rojo lo azul de un modelo, para que cada equipo tenga sus casas sin otro archivo.
render_mode diffuse_burley;

uniform sampler2D atlas : source_color, filter_linear_mipmap;

void fragment() {
	vec3 c = texture(atlas, UV).rgb;
	float blue = smoothstep(0.02, 0.12, c.b - max(c.r, c.g * 0.92));
	ALBEDO = mix(c, vec3(c.b, c.r * 0.75, c.r * 0.7), blue);
	ROUGHNESS = 1.0;
}
