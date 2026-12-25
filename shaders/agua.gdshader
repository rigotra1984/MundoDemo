shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform vec3 shallow : source_color = vec3(0.24, 0.66, 0.68);
uniform vec3 deep : source_color = vec3(0.05, 0.27, 0.42);
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying vec3 world;

float wave(vec2 p) {
	return sin(p.x * 0.55 + TIME * 1.1) * 0.035 + sin(p.y * 0.8 - TIME * 0.9 + p.x * 0.3) * 0.03;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += wave(world.xz);
	world.y += wave(world.xz);
}

void fragment() {
	// Caras planas, como el resto del mundo.
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;

	float raw = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, raw) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float thickness = clamp(VERTEX.z - view.z / view.w, 0.0, 30.0);

	float d = 1.0 - exp(-thickness * 0.28);
	ALBEDO = mix(shallow, deep, d);
	ALPHA = mix(0.45, 0.93, d);
	float edge = thickness + sin(world.x * 2.3 + TIME) * 0.06 + sin(world.z * 2.9 - TIME * 1.3) * 0.06;
	float foam = FRONT_FACING ? 1.0 - smoothstep(0.12, 0.3, edge) : 0.0;
	ALBEDO = mix(ALBEDO, vec3(0.95), foam * 0.8);
	ALPHA = max(ALPHA, foam * 0.85);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
