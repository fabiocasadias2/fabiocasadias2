shader_type spatial;
// Arquibancadas: cor por vértice (concreto/assentos) + "torcida pintada" procedural nos degraus
// (COLOR.a = 0 nos pisos dos assentos) — preenche o estádio de longe por quase nenhum custo.
render_mode diffuse_lambert, specular_disabled;

uniform vec3 home_a : source_color = vec3(0.8, 0.1, 0.15);
uniform vec3 home_b : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 away_a : source_color = vec3(0.1, 0.3, 0.85);
uniform float fill = 0.7;
uniform float away_x = 40.0;

varying vec3 wp;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = COLOR.rgb;
	if (COLOR.a < 0.5 && fill > 0.0) {
		vec2 cell = floor(vec2(wp.x + wp.z * 0.37, wp.z - wp.x * 0.37) / 0.55);
		float h = hash(cell + floor(wp.y * 2.0) * 17.0);
		if (h < fill) {
			float k = hash(cell * 1.7 + 3.0);
			vec3 shirt = k < 0.6 ? home_a : (k < 0.8 ? home_b : vec3(0.15 + 0.6 * hash(cell + 9.0)));
			if (wp.x > away_x && k < 0.85) {
				shirt = away_a;
			}
			vec2 f = fract(vec2(wp.x + wp.z * 0.37, wp.z - wp.x * 0.37) / 0.55);
			float head = step(length(f - vec2(0.5, 0.5)), 0.22);
			c = mix(shirt * (0.7 + 0.3 * hash(cell + 5.0)), vec3(0.55, 0.4, 0.3) * (0.5 + 0.6 * hash(cell + 2.0)), head * 0.6);
		}
	}
	ALBEDO = c;
	ROUGHNESS = 0.95;
}
