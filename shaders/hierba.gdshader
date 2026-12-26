shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Hierba, algas y hojas: se mecen por arriba y estan clavadas por abajo. Mas lejos de reach se encogen hasta
// desaparecer, para que no salten a la vista al entrar en ella.

uniform float sway = 0.12;
uniform float speed = 1.6;
uniform float reach = 48.0;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float far = distance(root, INV_VIEW_MATRIX[3].xyz);
	VERTEX *= 1.0 - smoothstep(reach * 0.75, reach, far);
	float bend = VERTEX.y * VERTEX.y;
	float t = TIME * speed + root.x * 0.35 + root.z * 0.27;
	VERTEX.x += bend * sway * (sin(t) + 0.4 * sin(t * 2.7 + root.z));
	VERTEX.z += bend * sway * 0.7 * cos(t * 0.8 + root.x);
	NORMAL = vec3(0.0, 1.0, 0.0); // todas miran al cielo: iluminadas como el suelo, sin caras negras
	COLOR.rgb *= mix(0.78, 1.18, clamp(UV.y, 0.0, 1.0));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
