shader_type spatial;
// Corpo do jogador/personagem (Agente 3B, semi-realista). UM material compartilhado por todos; cores e opções
// por instância (set_instance_shader_parameter). Texturas compartilhadas 2048² (bake do high-poly do meshy_a):
//   nrm_tex  = normal map tangent-space (verde +Y)            mask_tex = (AO·cílios, cavidade, lábios, olho)
//   olho: 0 pele, 0,3 esclera, 0,47–0,77 íris (fibras), 1 pupila
// Campos por vértice: COLOR = (gola, cintura, -, cabeça), CUSTOM0 = (t do braço, t da perna, couro cabeludo,
// frente do rosto), CUSTOM1 = posição de repouso (x, y) para padrões do uniforme, UV2 = rosto (x, y-olhos) em m.
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D nrm_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mask_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D detail_skin : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_cloth : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float detail_strength = 1.0;

instance uniform vec3 skin_color : source_color = vec3(0.77, 0.54, 0.39);
instance uniform vec3 hair_color : source_color = vec3(0.23, 0.14, 0.09);
instance uniform vec3 eye_color : source_color = vec3(0.37, 0.23, 0.11);
instance uniform vec3 shirt1 : source_color = vec3(0.9, 0.1, 0.1);
instance uniform vec3 shirt2 : source_color = vec3(1.0, 1.0, 1.0);
instance uniform vec3 shirt3 : source_color = vec3(0.1, 0.1, 0.1);
instance uniform vec3 shorts_color : source_color = vec3(1.0, 1.0, 1.0);
instance uniform vec3 socks_color : source_color = vec3(0.9, 0.1, 0.1);
instance uniform vec3 boots_color : source_color = vec3(0.08, 0.08, 0.08);
instance uniform vec3 boots2 : source_color = vec3(1.0, 1.0, 1.0);
// x = pintura da chuteira (0 liso,1 faixa lateral,2 degradê,3 respingos,4 cano bicolor,5 bico), yzw = cor do solado/travas (linear)
instance uniform vec4 boot_params = vec4(0.0);
instance uniform vec3 gloves_color : source_color = vec3(0.95, 0.95, 0.95);
// x = padrão (0 liso,1 listras verticais,2 listras horizontais,3 faixa diagonal,4 meio a meio,5 aros,
//     6 terno,7 camiseta casual,8 árbitro,9 regata/infância), y = manga (t do braço: 0.36 curta, 1.0 longa),
//     z = calção (t da perna: 0.29 curto, 1.0 calça), w = início do meião (t da perna; 0.48 normal, 0.30 alto)
instance uniform vec4 kit_params = vec4(0.0, 0.36, 0.29, 0.48);
// x = barba (0..8), y = sobrancelha (0..4), z = cabelo pintado no couro (0 nada, 0.5 raspado, 1 cheio), w = entradas (0..1)
instance uniform vec4 face_params = vec4(0.0, 1.0, 1.0, 0.0);
// x = grisalho (0..1), y = rugas (0..1), z = luvas (0/1), w = munhequeira (0/1)
instance uniform vec4 age_params = vec4(0.0, 0.0, 0.0, 0.0);
// x = tatuagem (0/1), y = pés: 0 chuteira, 1 tênis, 2 sapato, 3 descalço; z = brilho da pele (suor), w = sujeira (0..1)
instance uniform vec4 extra_params = vec4(0.0, 0.0, 0.0, 0.0);

varying vec4 v_c0;
varying vec3 v_p;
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
	v_p = CUSTOM1.xyz;
}

vec3 shirt_pattern(vec2 p, int pt, bool arm) {
	vec3 c = shirt1;
	if (arm) {
		if (pt == 4) {
			c = p.x > 0.0 ? shirt2 : shirt1;
		}
		return c;
	}
	if (pt == 1) {
		c = step(0.5, fract(p.x / 0.075 + 0.25)) > 0.5 ? shirt2 : shirt1;
	} else if (pt == 2) {
		c = step(0.5, fract(p.y / 0.055)) > 0.5 ? shirt2 : shirt1;
	} else if (pt == 3) {
		float d = abs(p.x * 0.9 + (p.y - 1.06) * 0.75);
		c = d < 0.05 ? shirt2 : shirt1;
	} else if (pt == 4) {
		c = p.x > 0.0 ? shirt2 : shirt1;
	} else if (pt == 5) {
		c = step(0.5, fract((p.y - 0.86) / 0.13)) > 0.5 ? shirt2 : shirt1;
	}
	return c;
}

// sobrancelha (0 fina, 1 média, 2 grossa, 3 arqueada, 4 reta): densidade com fios
float brow_mask(vec2 f, int bi) {
	float m = 0.0;
	for (int s = -1; s <= 1; s += 2) {
		float bx = f.x * float(s) - 0.0325;          // 0 no centro do olho, + para fora
		float t = clamp((bx + 0.0185) / 0.0365, 0.0, 1.0); // 0 = ponta interna, 1 = cauda
		float arch = (bi == 3) ? 0.0042 : ((bi == 4) ? 0.0008 : 0.0026);
		float cy = 0.0172 + arch * sin(t * 3.0) - 0.0018 * t * t;
		float th = (bi == 0) ? 0.0016 : ((bi == 2) ? 0.0034 : 0.0025);
		th *= mix(1.15, 0.45, t * t);
		float dy = abs(f.y - cy);
		float inside = (1.0 - smoothstep(th * 0.6, th, dy)) * smoothstep(-0.020, -0.0165, bx) * (1.0 - smoothstep(0.0165, 0.0185, bx));
		// fios: listras inclinadas
		float hair = 0.55 + 0.45 * sin((bx * 2.2 + f.y * 0.9) * 2600.0 + hash(floor(f * 3000.0)) * 2.0);
		m = max(m, inside * (0.7 + 0.3 * hair));
	}
	return m;
}

float beard_mask(vec2 f, float front, int bd) {
	float ax = abs(f.x);
	float y = f.y;
	bool lips = (y < -0.056 && y > -0.074 && ax < 0.022);
	float lowface = smoothstep(-0.03, -0.045, y);
	float cheekline = -0.045 - 0.012 * smoothstep(0.02, 0.05, ax);
	float full = smoothstep(cheekline + 0.003, cheekline - 0.003, y) * step(y, -0.03) * step(-0.135, y);
	full *= 1.0 - smoothstep(0.066, 0.074, ax) * smoothstep(0.0, 0.02, -y - 0.0);
	float must = step(y, -0.054) * step(-0.0625, y) * step(ax, 0.024);
	float goatee = step(ax, 0.02) * step(y, -0.076) * step(-0.11, y);
	float side = step(0.058, ax) * step(ax, 0.072) * step(y, 0.0) * step(-0.05, y);
	float d = 0.0;
	if (bd == 1) { d = full * 0.30; }
	else if (bd == 2) { d = max(goatee, must) * 0.9; }
	else if (bd == 3) { d = must * 0.95; }
	else if (bd == 4) { d = max(full, side) * 0.65; }
	else if (bd == 5) { d = max(full, side) * 0.92; }
	else if (bd == 6) { d = max(max(full, side), step(y, -0.09) * step(-0.17, y) * step(ax, 0.07)); }
	else if (bd == 7) { d = side * 0.9; }
	else if (bd == 8) { d = max(full * step(0.04, ax + step(y, -0.1) * 1.0), max(must, goatee)) * 0.85; }
	if (lips) { d *= 0.0; }
	return d * front;
}

void fragment() {
	float arm_t = v_c0.x;
	float leg_t = v_c0.y;
	float scalp = v_c0.z;
	float front = v_c0.w;
	float collar = COLOR.r;
	float waist = COLOR.g;
	float is_head = COLOR.a;
	vec2 p = v_p.xy;
	// gola e cintura por pixel (linhas nítidas): decote em V na frente, mais alta atrás; longe do pescoço é camisa
	{
		float back = smoothstep(-0.02, 0.04, v_p.z);
		float vd = 0.068 * pow(clamp(1.0 - abs(v_p.x) / 0.058, 0.0, 1.0), 1.15) * (1.0 - back);
		float cy = 1.330 + 0.018 * back - vd;
		float neck_r = length(vec2(v_p.x, v_p.z - 0.01));
		bool far = neck_r > 0.074 && p.y < 1.368 && v_p.z > -0.03;
		if (far) {
			is_head = 0.0;   // ombro/trapézio junto ao pescoço é camisa (sem "mancha" de pele)
		}
		collar = (p.y < cy || far) ? 1.0 : 0.0;
		// faixa da gola (1,1 cm) para a cor de detalhe
		collar = (collar > 0.5 && p.y > cy - 0.011 && !far) ? 0.75 : collar;
		waist = p.y > 0.832 ? 1.0 : 0.0;
	}
	vec2 f = UV2;
	vec4 msk = texture(mask_tex, UV);
	vec3 nm = texture(nrm_tex, UV).rgb;
	float ao = msk.r;
	float cav = msk.g;
	float lips = msk.b;
	float eye = msk.a;
	int pt = int(kit_params.x + 0.5);
	float sleeve = kit_params.y;
	float shorts_len = kit_params.z;
	float sock_top = kit_params.w;
	float grey = age_params.x;
	vec3 hc = mix(hair_color, vec3(0.62, 0.61, 0.6), grey);
	// albedo realista da pele (a paleta do catálogo é "cor percebida"; sem isto a pele clara estoura na luz)
	vec3 skin_alb = skin_color * 0.84;
	vec3 col = skin_alb;
	float rough = 0.55;
	float spec = 0.35;
	bool is_arm = arm_t > -0.2;
	bool is_leg = leg_t > -0.2;
	bool shirt;
	if (is_arm) {
		shirt = arm_t < sleeve;
	} else {
		shirt = collar > 0.5 && waist > 0.5 && is_head < 0.5;
	}
	int feet = int(extra_params.y + 0.5);
	bool shorts = !is_arm && !shirt && is_head < 0.5 && waist <= 0.5 && leg_t < shorts_len;
	bool boot = is_leg && leg_t >= 0.93 && feet != 3;
	bool sock = is_leg && !boot && leg_t >= sock_top && leg_t > shorts_len && feet != 3;
	bool cloth = shirt || shorts || sock;
	if (shirt) {
		col = shirt_pattern(p, pt, is_arm);
		rough = 0.82;
		spec = 0.25;
		// gola (faixa de 1,1 cm abaixo da linha da gola) e punho com a cor de detalhe
		if (!is_arm && collar < 0.999 && pt != 6 && pt != 7) {
			col = shirt3;
		}
		if (is_arm && arm_t > sleeve - 0.04 && pt != 6) {
			col = shirt3;
		}
		if (pt == 6) {
			// terno: paletó (shirt1), camisa branca em V (shirt2) e gravata (shirt3)
			float vx = abs(p.x);
			bool v_open = !is_arm && p.y > 1.02 + vx * 3.2;
			col = shirt1;
			if (v_open) {
				col = shirt2;
				if (vx < 0.012 + (1.30 - p.y) * 0.03 && p.y < 1.30) {
					col = shirt3;
				}
			}
			if (is_arm && arm_t > 0.93) {
				col = shirt2;
			}
			rough = 0.7;
		} else if (pt == 8) {
			col = shirt1;
			if (!is_arm && p.y > 1.2 && abs(p.x) > 0.13) {
				col = shirt2;
			}
			if (!is_arm && collar < 0.999) {
				col = shirt2;
			}
		} else if (pt == 7) {
			col = shirt1;
		}
	} else if (shorts) {
		col = shorts_color;
		rough = 0.78;
		spec = 0.25;
		bool pants = shorts_len > 0.6;
		if (!pants && leg_t > shorts_len - 0.03) {
			col = mix(shorts_color, shirt3, 0.75);
		}
		// listras laterais do calção (o modelo tem 3 frisos)
		if (!pants && pt != 7 && pt != 9 && abs(abs(p.x) - 0.168) < 0.012 && p.y > 0.62) {
			col = mix(col, shirt3, 0.7);
		}
	} else if (boot) {
		col = boots_color;
		rough = 0.35;
		spec = 0.5;
		int bp = int(boot_params.x + 0.5);
		if (feet == 0) {
			if (bp == 1 && p.y > 0.045 && p.y < 0.065) { col = boots2; }
			else if (bp == 2) { col = mix(boots_color, boots2, smoothstep(0.03, 0.13, p.y) * 0.85); }
			else if (bp == 3 && hash(floor(p * 260.0)) > 0.82) { col = boots2; }
			else if (bp == 4 && p.y > 0.095) { col = boots2; }
			else if (bp == 5 && p.y < 0.07 && p.y > 0.025) { col = mix(boots_color, boots2, 0.8); }
		}
		// sola (com travas na geometria/normal map)
		if (p.y < 0.026) {
			int sc = int(boot_params.y + 0.5);
			col = feet == 1 ? vec3(0.92) : boot_params.yzw;
			rough = 0.6;
		}
		if (feet == 2) {
			col = boots_color;
			rough = 0.25;
			spec = 0.6;
		} else if (feet == 1) {
			rough = 0.75;
			spec = 0.3;
		}
	} else if (sock) {
		col = socks_color;
		rough = 0.92;
		spec = 0.2;
		if (leg_t < sock_top + 0.035) {
			col = mix(socks_color, shirt3, 0.6);
		}
	}
	// luvas de goleiro e munhequeira
	if (is_arm && arm_t > 0.955 && age_params.z > 0.5) {
		col = gloves_color;
		rough = 0.65;
		cloth = true;
	} else if (is_arm && !shirt && arm_t > 0.86 && arm_t < 0.95 && age_params.w > 0.5) {
		col = shirt3;
		cloth = true;
	}
	// tatuagem no braço esquerdo (padrão tribal procedural)
	if (is_arm && !shirt && extra_params.x > 0.5 && p.x < 0.0 && arm_t > 0.40 && arm_t < 0.78) {
		float a = sin(p.y * 160.0 + sin(p.x * 120.0) * 2.0);
		float b = sin(p.y * 70.0 - p.x * 90.0);
		if (a * b > 0.35) {
			col = mix(col, vec3(0.08, 0.1, 0.14), 0.75);
		}
	}
	bool skin = !cloth && !boot;
	float skin_f = skin ? 1.0 : 0.0;
	float wr = age_params.y;
	vec2 wn = vec2(0.0);  // perturbação de normal (rugas)
	if (skin) {
		// variação de tom: manchas suaves, rubor nas bochechas/nariz/orelhas, mãos e joelhos mais rosados
		float lowf = vnoise(p * 23.0) * 0.6 + vnoise(p * 61.0) * 0.4;
		col *= 0.94 + 0.1 * lowf;
		vec3 blush = col * vec3(1.06, 0.86, 0.84);
		float bl = 0.0;
		if (is_head > 0.5) {
			bl += 0.55 * exp(-pow((abs(f.x) - 0.042) / 0.018, 2.0) - pow((f.y + 0.028) / 0.018, 2.0)) * front;
			bl += 0.45 * exp(-pow(f.x / 0.012, 2.0) - pow((f.y + 0.042) / 0.012, 2.0)) * front;
			bl += 0.25 * smoothstep(0.065, 0.075, abs(f.x)) * (1.0 - front);
			// olheiras/pálpebras levemente mais escuras e frias
			float lid = exp(-pow((abs(f.x) - 0.032) / 0.016, 2.0) - pow((f.y - 0.004) / 0.009, 2.0)) * front;
			col *= 1.0 - 0.10 * lid;
		}
		if (is_arm && arm_t > 0.88) { bl += 0.3; }
		if (is_leg && leg_t > 0.4 && leg_t < 0.55) { bl += 0.25; }
		col = mix(col, blush, clamp(bl, 0.0, 1.0));
		// lábios
		vec3 lipc = skin_alb * vec3(0.86, 0.56, 0.54) + vec3(0.05, 0.0, 0.0);
		col = mix(col, lipc, lips * 0.85);
		rough = mix(0.5, 0.38, lips) - extra_params.z * 0.2;
		spec = 0.32;
		if (is_head > 0.5) {
			// couro cabeludo: cabelo raspado/base pintada
			float hairline_up = face_params.w * (0.006 + 0.02 * smoothstep(0.0, 0.045, abs(f.x)));
			float recede_cut = front > 0.3 ? smoothstep(0.050 + hairline_up, 0.054 + hairline_up, f.y) : 1.0;
			float paint = scalp * recede_cut * face_params.z;
			if (paint > 0.01) {
				float g = hash(floor(UV * 2048.0));
				float dens = face_params.z >= 0.99 ? 0.92 : 0.55 + 0.3 * g;
				col = mix(col, hc * (0.75 + 0.3 * g), clamp(paint * dens, 0.0, 1.0));
				rough = 0.9;
			}
			// sobrancelhas
			int bi = int(face_params.y + 0.5);
			float bm = brow_mask(f, bi) * front;
			col = mix(col, hc * 0.55, bm * 0.92);
			// barba (por fios curtos, densidade por tipo)
			int bd = int(face_params.x + 0.5);
			if (bd > 0) {
				float dm = beard_mask(f, front, bd);
				float g = hash(floor(UV * 2048.0 * 0.9));
				col = mix(col, hc * (0.65 + 0.35 * g), dm * (0.55 + 0.45 * g));
				rough = mix(rough, 0.85, dm);
			}
			// sombra de barba bem leve em adultos (gene: hair_color escuro) — só com barba >0 ou idade
			// rugas (veterano): testa, pés de galinha, sulco nasolabial
			if (wr > 0.01) {
				float fh = sin(f.y * 1150.0) * smoothstep(0.03, 0.04, f.y) * (1.0 - smoothstep(0.055, 0.065, f.y)) * (1.0 - smoothstep(0.03, 0.05, abs(f.x)));
				wn.y += fh * 0.35 * wr;
				for (int s = -1; s <= 1; s += 2) {
					vec2 cf = f - vec2(float(s) * 0.050, 0.0);
					float rr = length(cf);
					float ang = atan(cf.y, cf.x * float(s));
					float crow = sin(ang * 14.0) * (1.0 - smoothstep(0.004, 0.011, rr)) * smoothstep(0.002, 0.004, rr) * step(0.0, cf.x * float(s));
					wn += normalize(cf + vec2(1e-5)) * crow * 0.25 * wr;
					vec2 nl = f - vec2(float(s) * 0.022, -0.05);
					float naso = abs(nl.x * float(s) - 0.004 + nl.y * 0.35);
					float fold = (1.0 - smoothstep(0.0, 0.003, naso)) * step(-0.022, nl.y) * step(nl.y, 0.018);
					col *= 1.0 - 0.10 * fold * wr;
					wn.x += float(s) * fold * 0.3 * wr;
				}
			}
			// olhos
			if (eye > 0.2) {
				vec3 sclera = vec3(0.90, 0.87, 0.83) * mix(0.82, 1.0, smoothstep(0.0, 0.012, 0.015 - abs(abs(f.x) - 0.0318)));
				vec3 c = sclera;
				float iris = smoothstep(0.38, 0.45, eye);
				float fib = clamp((eye - 0.47) / 0.30, 0.0, 1.0);
				vec3 ic = eye_color * (0.55 + 0.9 * fib);
				c = mix(c, ic, iris);
				c = mix(c, vec3(0.015), smoothstep(0.90, 0.97, eye));
				col = c;
				rough = 0.08;
				spec = 0.6;
				skin_f = 0.0;
			}
		}
	}
	// sujeira de jogo (joelhos/meião/calção)
	if (extra_params.w > 0.0 && is_leg && leg_t > 0.2) {
		float g = vnoise(p * 90.0) * 0.6 + hash(floor(p * 300.0)) * 0.4;
		col = mix(col, vec3(0.30, 0.24, 0.16), extra_params.w * 0.45 * smoothstep(0.35, 0.8, g));
	}
	// normal: bake + detalhe (poros na pele, trama no tecido) + rugas
	vec3 n;
	n.xy = nm.xy * 2.0 - 1.0;
	n.z = sqrt(max(0.0, 1.0 - dot(n.xy, n.xy)));
	vec3 dn = vec3(0.0, 0.0, 1.0);
	if (skin) {
		dn.xy = texture(detail_skin, UV * 34.0).xy * 2.0 - 1.0;
		dn.xy *= 0.55 * detail_strength * (1.0 - smoothstep(0.2, 0.3, eye));
	} else if (cloth) {
		dn.xy = texture(detail_cloth, UV * 70.0).xy * 2.0 - 1.0;
		dn.xy *= 0.8 * detail_strength;
	}
	n = normalize(vec3(n.xy + dn.xy + wn, n.z * dn.z));
	NORMAL_MAP = n * 0.5 + 0.5;
	ALBEDO = col * mix(1.0, ao, 0.7) * mix(1.0, cav, 0.35);
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = rough;
	SPECULAR = spec * mix(0.6, 1.0, cav);
	v_skin = skin_f;
	v_spec = spec;
	RIM = skin ? 0.18 : 0.12;
	RIM_TINT = 0.6;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// wrap lighting (pele: luz "atravessa" o terminador, avermelhada — SSS barato)
	float w = mix(0.12, 0.42, v_skin);
	float d = clamp((ndl + w) / (1.0 + w), 0.0, 1.0);
	float term = clamp(1.0 - abs(ndl) * 2.2, 0.0, 1.0) * v_skin;
	vec3 tint = mix(vec3(1.0), vec3(1.0, 0.62, 0.5), term * 0.55);
	DIFFUSE_LIGHT += d * tint * ATTENUATION * LIGHT_COLOR / PI;
	// especular GGX
	float nl = max(ndl, 0.0);
	if (nl > 0.0) {
		vec3 H = normalize(VIEW + LIGHT);
		float ndh = max(dot(NORMAL, H), 0.0);
		float a = max(ROUGHNESS * ROUGHNESS, 0.004);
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
