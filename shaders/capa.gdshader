shader_type spatial;

// Las capas que se ganan: dos colores y un dibujo sobre la capa del modelo. El dibujo se situa con la posicion del
// vertice, porque la UV de KayKit solo señala un color de la paleta. En el modelo, la capa mide 0,97 de ancho y 1,14 de alto.
uniform vec3 base : source_color = vec3(1.0);
uniform vec3 trim : source_color = vec3(0.0);
uniform int pattern = 0; // 0 lisa, 1 colinas y sol, 2 dorada, 3 mitad y mitad, 4 tres aros, 5 copa, 6 telaraña

varying vec2 at; // x de -1 a 1; y de 0, abajo, a 1, arriba

void vertex() {
	at = vec2(VERTEX.x / 0.485, clamp((VERTEX.y + 1.12) / 1.14, 0.0, 1.0));
}

float ring(vec2 p, float radius, float width) {
	return step(abs(length(p) - radius), width);
}

float web(vec2 p) {
	float far = length(p);
	float turn = atan(p.x, p.y);
	float spoke = abs(fract(turn / 6.2832 * 12.0) - 0.5) * 2.0; // 1 en el hilo, 0 en medio
	float threads = step(1.0 - 0.035 / max(far, 0.12), spoke);
	float sag = far * (1.0 + 0.1 * (1.0 - spoke)); // los hilos de un radio a otro cuelgan un poco
	return max(threads, step(abs(fract(sag * 5.0) - 0.5), 0.09));
}

void fragment() {
	float mark = 0.0;
	vec2 real = vec2(at.x * 0.485, at.y * 1.14); // en metros: para que un circulo salga redondo
	if (pattern == 1) {
		mark = max(step(at.y, 0.2 + 0.06 * sin(at.x * 5.0)), step(length(real - vec2(0.14, 0.72)), 0.1));
	} else if (pattern == 2) {
		mark = max(step(at.y, 0.1), step(abs(abs(fract(at.x * 2.0 + abs(fract(at.y * 4.0) - 0.5)) - 0.5) - 0.25), 0.05) * 0.5);
	} else if (pattern == 3) {
		mark = step(0.0, at.x);
	} else if (pattern == 4) {
		mark = max(ring(real - vec2(0.0, 0.72), 0.1, 0.022), max(ring(real - vec2(-0.14, 0.46), 0.1, 0.022), ring(real - vec2(0.14, 0.46), 0.1, 0.022)));
	} else if (pattern == 5) {
		vec2 p = real - vec2(0.0, 0.62);
		float bowl = step(length(p * vec2(1.0, 0.8)), 0.14) * step(p.y, 0.03);
		float foot = step(abs(p.x), 0.02) * step(abs(p.y + 0.2), 0.06) + step(abs(p.x), 0.09) * step(abs(p.y + 0.27), 0.018);
		mark = max(max(bowl, min(foot, 1.0)), step(at.y, 0.08));
	} else if (pattern == 6) {
		mark = web(real - vec2(0.0, 0.78));
	}
	ALBEDO = mix(base, trim, mark) * mix(0.72, 1.08, at.y); // un poco mas oscura abajo, como el modelo
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
