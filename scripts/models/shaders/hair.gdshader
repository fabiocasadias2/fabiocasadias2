shader_type spatial;
// Cabelo com geometria (Agente 3D: CgHair) + faixa. Sem texturas: as mechas são malha; o shader dá cor
// (raiz mais escura → ponta), variação por mecha, brilho anisotrópico ao longo do fio (Kajiya-Kay simplificado),
// grisalho, pontas descoloridas e as ENTRADAS do veterano (mechas da testa recolhem no vértice).
// Atributos: UV = (através, ao longo 0 raiz..1 ponta), UV2.x = limiar de entradas, COLOR = (AO, acessório,
// variação, casca), CUSTOM0.xyz = direção do fio, CUSTOM0.w = aleatório por mecha.
render_mode blend_mix, depth_draw_opaque, cull_disabled;

instance uniform vec3 hair_color : source_color = vec3(0.23, 0.14, 0.09);
instance uniform vec3 accent_color : source_color = vec3(1.0, 1.0, 1.0);
instance uniform float grey = 0.0;
instance uniform float tips = 0.0;
instance uniform float recede = 0.0;

varying vec3 v_dir;
varying float v_rnd;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	v_dir = (MODELVIEW_MATRIX * vec4(CUSTOM0.xyz, 0.0)).xyz;
	v_rnd = CUSTOM0.w;
	if (COLOR.g < 0.5 && recede > UV2.x) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	float along = UV.y;
	float shell = COLOR.a;
	vec3 base = mix(hair_color, vec3(0.62, 0.61, 0.60), grey * (0.6 + 0.4 * v_rnd));
	// variação por mecha e escurecimento na raiz
	base *= 0.82 + 0.3 * v_rnd;
	base *= mix(0.55, 1.0, COLOR.r);
	base = mix(base, vec3(0.93, 0.86, 0.62), tips * smoothstep(0.35, 0.95, along) * (1.0 - shell));
	if (shell > 0.5) {
		// casca: base escura com "fios" curtos (densidade)
		float g = 0.5 + 0.5 * sin(UV.x * 520.0 + sin(UV.y * 90.0) * 3.0) * sin(UV.y * 170.0 + UV.x * 60.0);
		base = mix(hair_color * 0.6, hair_color * 0.85, g);
		base = mix(base, vec3(0.62, 0.61, 0.60), grey * 0.8);
	}
	// fibras finas ao longo da mecha (relevo de cor muito sutil)
	float fib = 0.9 + 0.1 * sin(UV.x * 40.0 + v_rnd * 30.0);
	base *= fib;
	vec3 col = base;
	float rough = 0.68;
	if (COLOR.g > 0.5) {
		col = accent_color;   // prendedor / faixa
		rough = 0.6;
	}
	NORMAL = n;
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.18;
	BACKLIGHT = vec3(0.12) * col;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float d = clamp((ndl + 0.3) / 1.3, 0.0, 1.0);
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
	// Kajiya-Kay: realce ao longo do fio (duas camadas: branca e colorida)
	vec3 t = normalize(v_dir);
	vec3 H = normalize(LIGHT + VIEW);
	float th = dot(t, H);
	float s1 = pow(sqrt(max(0.0, 1.0 - th * th)), 80.0);
	float th2 = dot(t, H) - 0.12;
	float s2 = pow(sqrt(max(0.0, 1.0 - th2 * th2)), 22.0);
	float vis = smoothstep(-0.1, 0.4, ndl);
	SPECULAR_LIGHT += (vec3(0.10) * s1 + ALBEDO * 0.30 * s2) * vis * ATTENUATION * LIGHT_COLOR / PI;
}
