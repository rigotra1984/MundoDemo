shader_type spatial;

// Los modelos KayKit usan una paleta de 8x4 celdas. Este shader sustituye las celdas de piel,
// pelo y ropa por el color elegido y deja el resto igual.
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform vec3 skin : source_color = vec3(1.0);
uniform vec3 hair : source_color = vec3(1.0);
uniform vec3 cloth : source_color = vec3(1.0);
uniform int cells[32]; // 0 = original, 1 = piel, 2 = pelo, 3 = ropa

void fragment() {
	ALBEDO = texture(atlas, UV).rgb;
	vec2 g = clamp(UV, 0.0, 0.9999) * vec2(8.0, 4.0);
	int kind = cells[int(g.y) * 8 + int(g.x)];
	float shade = fract(g.y); // cada celda es un degradado de claro a oscuro
	if (kind == 1) ALBEDO = skin * mix(1.08, 0.82, shade);
	else if (kind == 2) ALBEDO = hair * mix(1.25, 0.6, shade);
	else if (kind == 3) ALBEDO = cloth * mix(1.25, 0.45, shade);
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
