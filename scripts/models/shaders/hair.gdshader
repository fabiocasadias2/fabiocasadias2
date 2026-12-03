shader_type spatial;
// Cabelo com geometria (Agente 3D: CgHair, corte único "curto") + faixa. Sem texturas: casca com volume + fitas
// (cards) em camadas; o shader dá a cor (raiz mais escura → ponta, variação suave por mecha), FIOS recortados por
// alpha scissor (as fitas viram feixes de fios que afinam na ponta; a borda da casca na linha do cabelo fica rala,
// com densidade suave em vez de uma linha dura), brilho anisotrópico ao longo do fio (Kajiya-Kay com 2 lobos),
// grisalho e as ENTRADAS do veterano (mechas da testa recolhem no vértice).
// Atributos: UV = (através, ao longo 0 raiz..1 ponta | casca: volta, 0 linha do cabelo..1 topo), UV2.x = limiar de
// entradas, COLOR = (AO, acessório, variação, casca), CUSTOM0.xyz = direção do fio, CUSTOM0.w = aleatório por mecha.
render_mode blend_mix, depth_draw_opaque, cull_disabled;

instance uniform vec3 hair_color : source_color = vec3(0.23, 0.14, 0.09);
instance uniform vec3 accent_color : source_color = vec3(1.0, 1.0, 1.0);
instance uniform float grey = 0.0;
instance uniform float tips = 0.0;
instance uniform float recede = 0.0;

varying vec3 v_dir;
varying float v_rnd;
varying vec3 v_local;
varying float v_shell;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_dir = (MODELVIEW_MATRIX * vec4(CUSTOM0.xyz, 0.0)).xyz;
	v_rnd = CUSTOM0.w;
	v_local = VERTEX;
	v_shell = COLOR.a;
	if (COLOR.g < 0.5 && recede > UV2.x) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	float along = UV.y;
	float shell = COLOR.a;
	vec3 hc = mix(hair_color, vec3(0.60, 0.59, 0.58), grey * (0.55 + 0.45 * v_rnd));
	vec3 base = hc;
	float alpha = 1.0;
	// cada fita é um feixe de fios: recorte ao longo da largura, mais ralo na ponta
	float px = max(fwidth(UV.x), 1e-4);
	if (shell < 0.5 && COLOR.g < 0.5) {
		float a = fract(UV.x * 2.0);                         // 0..1 através da fita
		float fib = sin(a * 3.14159 * 7.0 + v_rnd * 40.0) * 0.5 + 0.5;
		float thin = smoothstep(0.35, 1.0, along);           // quanto mais perto da ponta, menos fios
		float edge = 1.0 - smoothstep(0.35, 0.5, abs(a - 0.5)) * (0.4 + 0.6 * thin);
		alpha = mix(1.0, step(thin * 0.75, fib), smoothstep(0.02, 0.06, 1.0 / (px * 60.0 + 1.0))) * edge;
		alpha = max(alpha, 1.0 - smoothstep(0.0, 0.25, along));
		base *= 0.80 + 0.28 * v_rnd;                          // variação suave entre mechas
		base *= mix(0.62, 1.0, COLOR.r);                      // raiz e camadas de baixo mais escuras
		base *= 0.92 + 0.16 * fib;
		base = mix(base, vec3(0.93, 0.86, 0.62), tips * smoothstep(0.35, 0.95, along));
	} else if (shell > 0.5) {
		// casca: tom das mechas de baixo, com fios curtos e borda rala na linha do cabelo
		float g = vnoise(vec2(UV.x * 900.0, UV.y * 60.0)) * 0.6 + vnoise(vec2(UV.x * 2300.0, UV.y * 150.0)) * 0.4;
		base = hc * mix(0.58, 0.82, g) * mix(0.8, 1.0, COLOR.r);
		float dens = smoothstep(0.0, 0.16, along);
		float h = hash3(floor(v_local * 2600.0));
		alpha = step(h, dens * 1.15 - 0.05);
		// fios curtos no relevo da casca (quebra o brilho liso de "capacete")
		n = normalize(n + normalize(v_dir) * (g - 0.5) * 0.5);
	}
	vec3 col = base;
	float rough = 0.62;
	if (COLOR.g > 0.5) {
		col = accent_color;   // faixa
		rough = 0.6;
		alpha = 1.0;
	}
	NORMAL = n;
	ALBEDO = col;
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = rough;
	SPECULAR = 0.16;
	BACKLIGHT = vec3(0.10) * col;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float d = clamp((ndl + 0.35) / 1.35, 0.0, 1.0);
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
	// Kajiya-Kay: realce ao longo do fio (lobo branco estreito + lobo colorido deslocado e largo)
	vec3 t = normalize(v_dir);
	vec3 H = normalize(LIGHT + VIEW);
	float th = dot(t, H);
	float s1 = pow(sqrt(max(0.0, 1.0 - th * th)), 90.0);
	float th2 = dot(t, H) - 0.15;
	float s2 = pow(sqrt(max(0.0, 1.0 - th2 * th2)), 18.0);
	float vis = smoothstep(-0.1, 0.4, ndl);
	SPECULAR_LIGHT += (vec3(0.09) * mix(1.0, 0.25, v_shell) * s1 + ALBEDO * mix(0.45, 0.15, v_shell) * s2) * vis * ATTENUATION * LIGHT_COLOR / PI;
}
