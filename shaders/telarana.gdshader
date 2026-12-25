shader_type spatial;
render_mode cull_disabled, shadows_disabled;

// Telaraña dibujada con matematicas: radios desde una esquina del cuadrado y arcos que cuelgan entre ellos.
void fragment() {
	vec2 p = vec2(UV.x, UV.y);
	float r = length(p);
	float a = atan(p.y, p.x) / (PI * 0.5) * 6.0;
	float cell = abs(fract(a) - 0.5);
	float width = fwidth(r) * 1.2 + 0.004;
	float ray = smoothstep(width / max(r, 0.05) * 3.0, 0.0, 0.5 - cell);
	float sag = r * 7.0 + (0.25 - cell * cell) * 1.6;
	float ring = smoothstep(0.09 + fwidth(sag), 0.03, abs(fract(sag) - 0.5));
	ALBEDO = vec3(0.86, 0.88, 0.92);
	ALPHA = clamp(max(ray, ring), 0.0, 1.0) * 0.55 * step(r, 0.97);
	ROUGHNESS = 1.0;
}
