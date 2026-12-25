shader_type spatial;
// La membrana de un portal: remolino que gira despacio, borde brillante y ondas. Sin leer la pantalla ni la
// profundidad, para que cueste poco y valga igual en Compatibility.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.83, 0.35);
uniform vec3 second : source_color = vec3(1.0, 0.83, 0.35);
uniform vec2 size = vec2(2.6, 3.4);
uniform float stir : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * size;
	float r = length(p * vec2(1.0, 0.78));
	float a = atan(p.y, p.x);
	float t = TIME * 0.7;
	// Dos espirales a distinta velocidad; hacia el centro se enrollan mas. Al acercarse alguien, brillan mas.
	float one = sin(a * 3.0 + log(r + 0.12) * 5.0 + t * 2.0);
	float two = sin(a * 5.0 - log(r + 0.2) * 7.0 - t * 1.3 + one * 0.8);
	float ripple = sin(r * 13.0 - TIME * 3.4) * (0.1 + 0.25 * stir);
	float swirl = 0.5 + 0.28 * one + 0.18 * two + ripple;

	vec2 to_edge = size * 0.5 - abs(p);
	float edge = 1.0 - smoothstep(0.0, 0.42, min(to_edge.x, to_edge.y) + 0.05 * two);
	float heart = exp(-r * r * 2.2);

	vec3 tint = mix(color, second, smoothstep(-0.35, 0.35, sin(a + log(r + 0.12) * 2.5 + t)));
	ALBEDO = mix(tint * 0.45, tint, clamp(swirl, 0.0, 1.0)) + vec3(1.0) * (edge * 0.45 + heart * (0.25 + 0.45 * stir));
	ALPHA = clamp(0.5 + 0.28 * swirl + edge * 0.5 + heart * 0.3 + stir * 0.12, 0.0, 0.96);
}
