shader_type spatial;
// Pele/rosto/olhos do jogador gerado (Agente 3D, CgBuild). UM material compartilhado; tudo por instância.
// SEM texturas: o detalhe é geometria (malha de 15–25k tri). O shader só pinta (pele, lábios, sobrancelhas,
// barba/sombra de barba, couro cabeludo, íris) e encolhe a pele coberta pela roupa (evita atravessar o tecido).
// Atributos por vértice (CgBuild.surface_arrays):
//   COLOR   = (lábios, linha do cabelo (0,5 = na linha; > 0,5 couro), fator de entradas, AO)
//   UV      = cabeça: (x, y − olhos) em m (espaço local da cabeça) | globo ocular: coords da íris | corpo: (volta, lado)
//   UV2     = (t do braço: 0 ombro..1 punho, >1 mão | −1 ; t da perna: 0 quadril..1 tornozelo, >1 pé | −1)
//   CUSTOM0 = (região: 0 corpo, 1 cabeça, 3 borda interna da pálpebra (1..3 interpolado = margem/cílios),
//              4 orelha, 5 globo ocular; mão; tronco; lado)
render_mode blend_mix, depth_draw_opaque, cull_back;

instance uniform vec3 skin_color : source_color = vec3(0.77, 0.54, 0.39);
instance uniform vec3 hair_color : source_color = vec3(0.23, 0.14, 0.09);
instance uniform vec3 eye_color : source_color = vec3(0.37, 0.23, 0.11);
instance uniform vec3 gloves_color : source_color = vec3(0.95, 0.95, 0.95);
instance uniform vec3 band_color : source_color = vec3(0.1, 0.1, 0.1);
// cobertura pela roupa: x = manga (t do braço), y = calção/calça (t da perna), z = início do meião (t da perna;
// > 2 = sem meião), w = 1 pés cobertos (chuteira/sapato), 0 descalço
instance uniform vec4 cover_params = vec4(0.36, 0.29, 0.48, 1.0);
// x = barba (0..8), y = sobrancelha (0..4), z = couro cabeludo (0 nada, 0,5 raspado, 1 sob o cabelo), w = entradas
instance uniform vec4 face_params = vec4(0.0, 1.0, 1.0, 0.0);
// x = grisalho, y = rugas, z = luvas, w = munhequeira
instance uniform vec4 age_params = vec4(0.0);
// x = tatuagem, y = sombra de barba (0..1), z = suor (brilho), w = sujeira
instance uniform vec4 extra_params = vec4(0.0);

varying vec4 v_c0;
varying vec2 v_uv2;
varying float v_skin;
varying float v_spec;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_c0 = CUSTOM0;
	v_uv2 = UV2;
	// pele coberta pela roupa recua 4 mm (a roupa fica a 7–25 mm): nunca atravessa, nem em poses extremas
	float arm_t = UV2.x;
	float leg_t = UV2.y;
	float cov = 0.0;
	float extra_in = 0.0;   // pé dentro da chuteira de perfil baixo: recua mais (o cabedal fica rente ao pé)
	if (CUSTOM0.x < 0.5) {
		if (CUSTOM0.z > 0.5 && leg_t < -0.5) {
			cov = 1.0;   // tronco
		}
		if (arm_t > -0.5) {
			cov = 1.0 - smoothstep(cover_params.x - 0.05, cover_params.x - 0.005, arm_t);
		}
		if (leg_t > -0.5) {
			float shorts = 1.0 - smoothstep(cover_params.y - 0.05, cover_params.y - 0.005, leg_t);
			float sock = smoothstep(cover_params.z + 0.005, cover_params.z + 0.04, leg_t);
			float foot = smoothstep(0.93, 0.97, leg_t) * cover_params.w;
			extra_in = foot * 0.007;
			cov = max(max(shorts, sock), foot);
		}
	}
	VERTEX -= NORMAL * (0.004 * cov + extra_in);
}

// sobrancelha (0 fina, 1 média, 2 grossa, 3 arqueada, 4 reta) no espaço do rosto (x, y − olhos)
float brow_mask(vec2 f, int bi) {
	float bx = abs(f.x) - 0.0325;
	float t = clamp((bx + 0.019) / 0.037, 0.0, 1.0);
	float arch = (bi == 3) ? 0.0045 : ((bi == 4) ? 0.0006 : 0.0026);
	float cy = 0.0150 + arch * sin(t * 3.0) - 0.0022 * t * t;
	float th = (bi == 0) ? 0.0024 : ((bi == 2) ? 0.0048 : 0.0036);
	th *= mix(1.2, 0.45, t * t);
	float dy = abs(f.y - cy);
	float inside = (1.0 - smoothstep(th * 0.55, th, dy)) * smoothstep(-0.021, -0.017, bx) * (1.0 - smoothstep(0.0165, 0.019, bx));
	float strands = 0.55 + 0.45 * sin((bx * 2.4 + f.y * 0.8) * 2700.0 + hash(floor(f * 3200.0)) * 2.5);
	return inside * (0.65 + 0.35 * strands);
}

// barba pintada (os volumes vêm dos blend shapes beard_*), espaço do rosto; lips = máscara dos lábios
float beard_mask(vec2 f, int bd, float lips) {
	float ax = abs(f.x);
	float y = f.y;
	float cheek = -0.050 - 0.014 * smoothstep(0.015, 0.05, ax);
	float full = smoothstep(cheek + 0.004, cheek - 0.004, y) * smoothstep(-0.165, -0.135, y);
	float must = (1.0 - smoothstep(0.022, 0.028, ax)) * smoothstep(-0.0735, -0.0705, y) * (1.0 - smoothstep(-0.064, -0.060, y));
	float chin = (1.0 - smoothstep(0.016, 0.022, ax)) * smoothstep(-0.088, -0.092, y) * step(-0.15, y);
	float side = smoothstep(0.055, 0.060, ax) * smoothstep(-0.065, -0.050, y) * (1.0 - smoothstep(-0.005, 0.002, y));
	float d = 0.0;
	if (bd == 1) { d = full * 0.32; }
	else if (bd == 2) { d = max(chin, must) * 0.92; }
	else if (bd == 3) { d = must * 0.95; }
	else if (bd == 4) { d = max(full, side) * 0.62; }
	else if (bd == 5) { d = max(full, side) * 0.9; }
	else if (bd == 6) { d = max(full, side) * 0.97; }
	else if (bd == 7) { d = side * 0.9; }
	else if (bd == 8) { d = max(full * smoothstep(0.035, 0.045, ax + step(y, -0.105)), max(must, chin)) * 0.85; }
	return d * (1.0 - lips);
}

// relevo procedural (rugas, poros) aplicado à normal por derivadas de tela — só complemento da geometria
vec3 bump(vec3 n, vec3 p, float h) {
	vec3 dpx = dFdx(p);
	vec3 dpy = dFdy(p);
	float dhx = dFdx(h);
	float dhy = dFdy(h);
	vec3 r1 = cross(dpy, n);
	vec3 r2 = cross(n, dpx);
	float det = dot(dpx, r1);
	vec3 g = sign(det) * (dhx * r1 + dhy * r2);
	return normalize(abs(det) * n - g);
}

void fragment() {
	float region = v_c0.x;
	float arm_t = v_uv2.x;
	float leg_t = v_uv2.y;
	vec2 f = UV;
	float lips = COLOR.r;
	float ao = COLOR.a;
	float grey = age_params.x;
	vec3 hc = mix(hair_color, vec3(0.62, 0.61, 0.6), grey);
	vec3 skin_alb = skin_color * 0.74;   // paleta "percebida" → albedo um pouco mais escuro
	// tons muito claros: comprime a luminância (o tom 0 estourava sob a luz principal) e devolve um pouco de
	// saturação quente (pele clara real é rosada, não cinza-clara)
	float sl = dot(skin_alb, vec3(0.30, 0.59, 0.11));
	skin_alb *= mix(1.0, 0.50 / max(sl, 1e-3), smoothstep(0.46, 0.66, sl));
	skin_alb = mix(skin_alb, skin_alb * vec3(1.04, 0.95, 0.92), smoothstep(0.42, 0.6, sl));
	vec3 col = skin_alb;
	float rough = 0.66;
	float spec = 0.20;
	float skin = 1.0;
	float h = 0.0;  // relevo procedural
	if (region > 4.5) {
		// globo ocular: esclera, íris com fibras e anel limbal, pupila, brilho (córnea é geometria)
		float r = length(f);
		float iris_r = 0.47;
		vec3 sclera = vec3(0.92, 0.89, 0.85) * mix(0.86, 1.0, 1.0 - smoothstep(0.55, 0.95, r));
		sclera = mix(sclera, vec3(0.92, 0.72, 0.68), smoothstep(0.62, 0.95, abs(f.x)) * 0.35);
		float a = atan(f.y, f.x);
		float fib = 0.6 + 0.4 * sin(a * 41.0 + vnoise(vec2(a * 6.0, r * 9.0)) * 4.0) * vnoise(vec2(a * 12.0, r * 30.0));
		vec3 ic = eye_color * mix(1.45, 0.55, smoothstep(0.18, iris_r, r)) * (0.75 + 0.5 * fib);
		ic = mix(ic, eye_color * 0.25, smoothstep(iris_r - 0.07, iris_r, r));  // anel limbal
		col = mix(sclera, ic, 1.0 - smoothstep(iris_r - 0.015, iris_r + 0.015, r));
		col = mix(col, vec3(0.01), 1.0 - smoothstep(0.155, 0.18, r));
		// reflexo (catchlight) — complementa o especular real da córnea
		float cl = 1.0 - smoothstep(0.035, 0.06, length(f - vec2(-0.13, 0.15)));
		col = mix(col, vec3(1.0), cl * 0.85);
		rough = 0.05;
		spec = 0.75;
		skin = 0.0;
	} else if (region > 0.5) {
		// cabeça, pescoço e orelhas
		float lowf = vnoise(f * 230.0) * 0.6 + vnoise(f * 610.0) * 0.4;
		col *= 0.95 + 0.09 * lowf;
		vec3 blush = col * vec3(1.07, 0.86, 0.84);
		float bl = 0.5 * exp(-pow((abs(f.x) - 0.040) / 0.017, 2.0) - pow((f.y + 0.040) / 0.017, 2.0));
		bl += 0.45 * exp(-pow(f.x / 0.012, 2.0) - pow((f.y + 0.050) / 0.012, 2.0));
		bl += region > 3.5 ? 0.35 : 0.0;
		col = mix(col, blush, clamp(bl, 0.0, 1.0));
		// pálpebras um pouco mais escuras/frias e linha dos cílios
		vec2 e = vec2((abs(f.x) - 0.0325) / 0.0165, (f.y - 0.0004) / 0.0075);
		float er = length(e);
		col *= 1.0 - 0.10 * exp(-pow(er - 1.3, 2.0) * 1.5) * smoothstep(-0.3, 0.6, e.y) * (1.0 - smoothstep(1.6, 2.4, er));
		// lábios
		vec3 lipc = skin_alb * vec3(0.86, 0.60, 0.58) + vec3(0.035, 0.0, 0.0);
		col = mix(col, lipc, lips * 0.85);
		rough = mix(0.58, 0.40, lips);
		// margem da pálpebra: cílios e borda úmida (região interpolada 1 → 3)
		if (region > 1.05 && region < 3.5) {
			float lm = clamp((region - 1.0) * 0.5, 0.0, 1.0);
			col = mix(col, skin_alb * vec3(0.78, 0.52, 0.5), smoothstep(0.55, 0.9, lm));
			col = mix(col, hc * 0.15, (1.0 - smoothstep(0.35, 0.7, lm)) * smoothstep(0.03, 0.15, lm) * mix(0.35, 1.0, step(0.0, f.y)));
			rough = mix(rough, 0.25, smoothstep(0.55, 0.9, lm));
		}
		// couro cabeludo (sombra de raspado ou base sob o cabelo), com entradas
		// linha do cabelo irregular: o limiar varia com ruído (sem o contorno poligonal da malha)
		float hl_n = (vnoise(f * 700.0) - 0.5) * 0.035 + (vnoise(f * 160.0) - 0.5) * 0.03;
		float scalp = smoothstep(0.490, 0.545, COLOR.g + hl_n - face_params.w * COLOR.b * 0.30) * face_params.z;
		if (scalp > 0.001) {
			float g = vnoise(f * 2200.0);
			float dens = face_params.z >= 0.99 ? 0.92 : 0.45 + 0.3 * g;
			col = mix(col, hc * (0.45 + 0.25 * g), scalp * dens);
			rough = mix(rough, 0.85, scalp);
		}
		// sobrancelhas
		int bi = int(face_params.y + 0.5);
		float bm = brow_mask(f, bi);
		col = mix(col, hc * 0.42, bm * 0.95);
		h += bm * 0.0002;
		// barba (pintura sobre o volume) e sombra de barba
		int bd = int(face_params.x + 0.5);
		float shadow = extra_params.y * beard_mask(f, 5, lips) * smoothstep(-0.128, -0.110, f.y) * (0.85 + 0.15 * vnoise(f * 300.0)) * 0.26;
		float dm = 0.0;
		if (bd > 0) {
			dm = beard_mask(f, bd, lips);
			float g = vnoise(f * vec2(1400.0, 600.0)) * 0.6 + vnoise(f * 3100.0) * 0.4;
			col = mix(col, hc * (0.62 + 0.38 * g), dm * (0.6 + 0.4 * g));
			rough = mix(rough, 0.88, dm);
			h += dm * g * 0.00025;
		}
		col = mix(col, mix(skin_alb, hc, 0.5) * 0.8, shadow * (1.0 - dm));
		// rugas (veterano): testa, pés de galinha
		float wr = age_params.y;
		if (wr > 0.01) {
			float fh = sin(f.y * 1150.0) * smoothstep(0.030, 0.040, f.y) * (1.0 - smoothstep(0.052, 0.062, f.y)) * (1.0 - smoothstep(0.03, 0.05, abs(f.x)));
			vec2 cf = vec2(abs(f.x) - 0.051, f.y);
			float crow = sin(atan(cf.y, cf.x) * 14.0) * (1.0 - smoothstep(0.004, 0.012, length(cf))) * step(0.0, cf.x);
			h += (fh + crow) * 0.00012 * wr;
		}
		rough -= extra_params.z * 0.2;
		col *= mix(1.0, ao, 0.85);
	} else {
		// corpo
		float lowf = vnoise(f * vec2(40.0, 3.0) + v_uv2 * 30.0);
		col *= 0.95 + 0.08 * lowf;
		if (arm_t > 1.0) {
			col = mix(col, col * vec3(1.05, 0.88, 0.86), 0.3);   // mãos mais rosadas
		}
		if (leg_t > 0.4 && leg_t < 0.55) {
			col = mix(col, col * vec3(1.05, 0.88, 0.86), 0.25);  // joelhos
		}
		// luvas de goleiro e munhequeira (pintura sobre a mão/punho)
		if (age_params.z > 0.5 && arm_t > 0.96) {
			col = gloves_color;
			rough = 0.7;
			spec = 0.25;
			skin = 0.0;
		} else if (age_params.w > 0.5 && arm_t > 0.86 && arm_t < 0.96) {
			col = band_color;
			rough = 0.9;
			spec = 0.2;
			skin = 0.0;
		}
		// tatuagem (braço esquerdo, abaixo da manga)
		if (extra_params.x > 0.5 && arm_t > 0.40 && arm_t < 0.75 && v_c0.w < 0.0) {
			float a = sin(arm_t * 160.0 + sin(f.x * 40.0) * 2.0) * sin(arm_t * 70.0 - f.x * 30.0);
			col = mix(col, vec3(0.08, 0.1, 0.14), 0.7 * step(0.35, a));
		}
		if (extra_params.w > 0.0 && leg_t > 0.2) {
			float g = vnoise(vec2(leg_t * 90.0, f.x * 40.0));
			col = mix(col, vec3(0.30, 0.24, 0.16), extra_params.w * 0.45 * smoothstep(0.35, 0.8, g));
		}
	}
	// poros/microrrelevo
	if (skin > 0.5) {
		// poros só quando a frequência cabe no pixel (senão vira moiré/listras de aliasing)
		float px = max(fwidth(f.x), fwidth(f.y));
		h += (vnoise(f * 9000.0) - 0.5) * 0.00002 * (1.0 - smoothstep(0.15, 0.4, px * 9000.0));
	}
	NORMAL = bump(NORMAL, VERTEX, h);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	v_skin = skin;
	v_spec = spec;
	RIM = skin * 0.04;
	RIM_TINT = 0.6;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// "wrap" (luz atravessa o terminador, avermelhada) — SSS barato para a pele
	float w = mix(0.1, 0.4, v_skin);
	float d = clamp((ndl + w) / (1.0 + w), 0.0, 1.0);
	float term = clamp(1.0 - abs(ndl) * 2.2, 0.0, 1.0) * v_skin;
	vec3 tint = mix(vec3(1.0), vec3(1.0, 0.62, 0.5), term * 0.55);
	DIFFUSE_LIGHT += d * tint * ATTENUATION * LIGHT_COLOR / PI;
	float nl = max(ndl, 0.0);
	if (nl > 0.0) {
		vec3 H = normalize(VIEW + LIGHT);
		float ndh = max(dot(NORMAL, H), 0.0);
		float a = max(ROUGHNESS * ROUGHNESS, 0.002);
		float a2 = a * a;
		float dd = ndh * ndh * (a2 - 1.0) + 1.0;
		float D = a2 / (PI * dd * dd);
		float ndv = max(dot(NORMAL, VIEW), 0.001);
		float k = a * 0.5;
		float G = (nl / (nl * (1.0 - k) + k)) * (ndv / (ndv * (1.0 - k) + k));
		float f0 = 0.08 * v_spec;
		float F = f0 + (1.0 - f0) * pow(1.0 - max(dot(VIEW, H), 0.0), 5.0);
		SPECULAR_LIGHT += (D * G * F / (4.0 * nl * ndv + 0.001)) * nl * ATTENUATION * LIGHT_COLOR;
	}
}
