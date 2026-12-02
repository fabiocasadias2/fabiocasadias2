shader_type spatial;
// Placas de publicidade GENÉRICAS (sem marcas reais): painéis de cores com formas simples; LED rola com `scroll`.
// UV.x em metros ao longo da placa, UV.y 0 (topo) .. 1 (base).
render_mode diffuse_lambert, specular_disabled;

uniform float scroll = 0.0;
uniform float panel = 7.5;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.21);
}

void fragment() {
	float u = UV.x + TIME * scroll * 4.0;
	float id = floor(u / panel);
	float x = fract(u / panel);
	float y = UV.y;
	vec3 pal[6] = vec3[](vec3(0.85, 0.12, 0.12), vec3(0.1, 0.3, 0.85), vec3(0.95, 0.75, 0.1),
		vec3(0.08, 0.55, 0.3), vec3(0.12, 0.12, 0.14), vec3(0.95, 0.95, 0.95));
	int a = int(hash(id) * 6.0);
	int b = (a + 1 + int(hash(id + 3.1) * 5.0)) % 6;
	vec3 bg = pal[a];
	vec3 fg = pal[b];
	vec3 c = bg;
	int kind = int(hash(id + 7.7) * 4.0);
	vec2 p = vec2(x * panel / 0.95, y);
	if (kind == 0) {
		// "logotipo" circular + barras de texto abstratas
		if (length(p - vec2(1.0, 0.5)) < 0.3) { c = fg; }
		if (p.x > 1.6 && p.x < panel / 0.95 - 0.6 && abs(p.y - 0.5) < 0.12) { c = fg; }
	} else if (kind == 1) {
		// listras diagonais
		if (fract((p.x + p.y) * 1.2) < 0.35) { c = fg; }
	} else if (kind == 2) {
		// chevrons
		float cx = fract(p.x * 0.5);
		if (abs(cx - 0.5 - abs(p.y - 0.5) * 0.6) < 0.12) { c = fg; }
	} else {
		// faixa + losango
		if (abs(p.y - 0.5) < 0.1) { c = fg; }
		vec2 q = abs(p - vec2(panel / 0.95 * 0.5, 0.5));
		if (q.x * 0.6 + q.y < 0.38) { c = fg * 0.9 + 0.1; }
	}
	ALBEDO = c;
	EMISSION = c * scroll * 0.9;
	ROUGHNESS = 0.6;
}
