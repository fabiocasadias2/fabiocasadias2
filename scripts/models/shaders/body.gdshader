shader_type spatial;
// Corpo do jogador/personagem: UM material compartilhado por todos; cores e opções por instância
// (GeometryInstance3D.set_instance_shader_parameter). As regiões vêm de campos por vértice gerados no
// pipeline (tools/model_pipeline): COLOR = (gola, cintura, AO, cabeça), CUSTOM0 = (t do braço, t da perna,
// couro cabeludo, frente do rosto), UV = posição de repouso (x,y) do corpo jovem, UV2 = coordenadas do rosto (m).
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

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
// x = padrão de pintura da chuteira (0 liso,1 faixa lateral,2 degradê,3 respingos,4 cano bicolor,5 bico)
instance uniform vec4 boot_params = vec4(0.0);
instance uniform vec3 gloves_color : source_color = vec3(0.95, 0.95, 0.95);
// x = padrão (0 liso,1 listras verticais,2 listras horizontais,3 faixa diagonal,4 meio a meio,5 aros,
//     6 terno,7 camiseta casual,8 árbitro,9 regata/infância), y = manga (t do braço: 0.3 curta, 1.0 longa),
//     z = calção (t da perna: 0.24 curto, 1.0 calça), w = início do meião (t da perna; 0.48 normal, 0.30 alto)
instance uniform vec4 kit_params = vec4(0.0, 0.30, 0.24, 0.48);
// x = barba (0..8), y = sobrancelha (0..4), z = cabelo pintado no couro (0 nada, 0.5 raspado, 1 cheio), w = entradas (0..1)
instance uniform vec4 face_params = vec4(0.0, 1.0, 1.0, 0.0);
// x = grisalho (0..1), y = rugas (0..1), z = luvas (0/1), w = munhequeira (0/1)
instance uniform vec4 age_params = vec4(0.0, 0.0, 0.0, 0.0);
// x = tatuagem (0/1), y = pés descalços/tênis (0 chuteira, 1 tênis, 2 sapato), z = brilho da pele, w = sujeira (0..1)
instance uniform vec4 extra_params = vec4(0.0, 0.0, 0.0, 0.0);

varying vec4 v_c0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ellipse(vec2 p, vec2 c, vec2 r) {
	vec2 d = (p - c) / r;
	return dot(d, d);
}

void vertex() {
	v_c0 = CUSTOM0;
}

vec3 shirt_pattern(vec2 p, float pattern, float arm_t) {
	vec3 c = shirt1;
	int pt = int(pattern + 0.5);
	if (arm_t > -0.2) {
		// mangas: cor principal, punho com detalhe
		if (pt == 1 || pt == 4) {
			c = (pt == 4 && p.x > 0.0) ? shirt2 : shirt1;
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

void fragment() {
	float arm_t = v_c0.x;
	float leg_t = v_c0.y;
	float scalp = v_c0.z;
	float front = v_c0.w;
	float collar = COLOR.r;
	float waist = COLOR.g;
	float ao = COLOR.b;
	float is_head = COLOR.a;
	vec2 p = UV;
	vec2 f = UV2;
	float pattern = kit_params.x;
	int pt = int(pattern + 0.5);
	float sleeve = kit_params.y;
	float shorts_len = kit_params.z;
	float sock_top = kit_params.w;
	float grey = age_params.x;
	vec3 hc = mix(hair_color, vec3(0.62, 0.61, 0.6), grey);
	vec3 col = skin_color;
	float rough = 0.72;
	bool is_arm = arm_t > -0.2;
	bool is_leg = leg_t > -0.2;
	bool shirt;
	if (is_arm) {
		shirt = arm_t < sleeve;
	} else {
		shirt = collar > 0.5 && waist > 0.5 && !is_leg && is_head < 0.5;
	}
	bool shorts = !is_arm && !shirt && is_head < 0.5 && waist <= 0.5 && leg_t < shorts_len;
	bool boot = is_leg && leg_t >= 0.93;
	bool sock = is_leg && !boot && leg_t >= sock_top && leg_t > shorts_len;
	if (shirt) {
		col = shirt_pattern(p, pattern, arm_t);
		rough = 0.85;
		// gola e punhos com a cor de detalhe
		if (!is_arm && collar < 0.64) {
			col = shirt3;
		}
		if (is_arm && arm_t > sleeve - 0.045 && pt != 6) {
			col = shirt3;
		}
		if (pt == 6) {
			// terno: paletó (shirt1), camisa branca em V (shirt2) e gravata (shirt3)
			float vx = abs(p.x);
			float vtop = 1.32 - (1.32 - p.y) * 0.0;
			bool v_open = !is_arm && p.y > 1.02 + vx * 3.2 && collar > 0.5;
			if (v_open) {
				col = shirt2;
				if (vx < 0.012 + (1.30 - p.y) * 0.03 && p.y < 1.29) {
					col = shirt3;
				}
			}
			if (is_arm && arm_t > 0.93) {
				col = shirt2;
			}
		} else if (pt == 8) {
			// árbitro: preto com detalhes (shirt2) nos ombros
			col = shirt1;
			if (!is_arm && p.y > 1.2 && abs(p.x) > 0.13) {
				col = shirt2;
			}
		} else if (pt == 7) {
			col = shirt1;
		}
	} else if (shorts) {
		col = shorts_color;
		rough = 0.8;
		bool pants = shorts_len > 0.6;
		if (!pants && leg_t > shorts_len - 0.035) {
			col = mix(shorts_color, shirt3, 0.7);
		}
	} else if (boot) {
		col = boots_color;
		rough = 0.45;
		int bp = int(boot_params.x + 0.5);
		if (extra_params.y < 0.5) {
			if (bp == 1 && p.y > 0.045 && p.y < 0.062) { col = boots2; }
			else if (bp == 2) { col = mix(boots_color, boots2, smoothstep(0.03, 0.13, p.y) * 0.85); }
			else if (bp == 3 && hash(floor(p * 260.0)) > 0.82) { col = boots2; }
			else if (bp == 4 && p.y > 0.095) { col = boots2; }
			else if (bp == 5 && leg_t > 1.0 && p.y < 0.07 && hash(floor(p * 40.0)) > 0.0 && abs(p.x) > 0.0 && p.y > 0.03) { col = mix(boots_color, boots2, 0.8); }
		}
		if (p.y < 0.028) {
			col = extra_params.y > 0.5 ? vec3(0.92) : boots_color * 0.35;
		}
		if (extra_params.y > 1.5) {
			col = boots_color;
			rough = 0.3;
		}
	} else if (sock) {
		col = socks_color;
		rough = 0.9;
		if (leg_t < sock_top + 0.035) {
			col = mix(socks_color, shirt3, 0.6);
		}
	}
	// luvas de goleiro e munhequeira
	if (is_arm && arm_t > 0.965 && age_params.z > 0.5) {
		col = gloves_color;
		rough = 0.6;
	} else if (is_arm && !shirt && arm_t > 0.86 && arm_t < 0.95 && age_params.w > 0.5) {
		col = shirt3;
	}
	// tatuagem no braço esquerdo (padrão tribal procedural)
	if (is_arm && !shirt && extra_params.x > 0.5 && p.x < 0.0 && arm_t > 0.32 && arm_t < 0.78) {
		float a = sin(p.y * 160.0 + sin(p.x * 120.0) * 2.0);
		float b = sin(p.y * 70.0 - p.x * 90.0);
		if (a * b > 0.35) {
			col = mix(col, vec3(0.08, 0.1, 0.14), 0.75);
		}
	}
	bool skin = !shirt && !shorts && !boot && !sock;
	if (is_head > 0.5) {
		// cabelo pintado no couro cabeludo (raspado / base sob o corte)
		float hairline = 0.066 + face_params.w * (0.012 + 0.03 * smoothstep(0.0, 0.045, abs(f.x)));
		bool recede_cut = front > 0.55 && f.y < hairline;
		if (scalp > 0.5 && face_params.z > 0.01 && !recede_cut && (f.y > 0.03 || front < 0.25)) {
			float g = hash(floor(f * 900.0));
			float dens = face_params.z >= 0.99 ? 1.0 : 0.55 + 0.35 * g;
			col = mix(col, hc * (0.85 + 0.2 * g), dens);
			rough = 0.95;
		}
		if (front > 0.5 && is_head > 0.985) {
			// olhos
			for (int s = -1; s <= 1; s += 2) {
				vec2 ec = vec2(0.0025 + float(s) * 0.0305, 0.0295);
				float e = ellipse(f, ec, vec2(0.0115, 0.0052));
				if (e < 1.0) {
					col = vec3(0.93, 0.9, 0.86);
					float ir = length(f - ec - vec2(0.0, -0.0003));
					if (ir < 0.0048) {
						col = eye_color * (0.75 + 0.25 * smoothstep(0.0, 0.0048, ir));
					}
					if (ir < 0.0021) {
						col = vec3(0.02);
					}
					if (length(f - ec - vec2(0.0015, 0.0016)) < 0.0011) {
						col = vec3(1.0);
					}
					rough = 0.15;
				}
				// pálpebra superior / cílios
				if (e >= 0.75 && e < 1.6 && f.y > ec.y) {
					col = mix(col, vec3(0.05, 0.03, 0.02), 0.85);
				}
				// sobrancelha
				int bi = int(face_params.y + 0.5);
				float bx = (f.x - ec.x) * float(s);
				float arch = (bi == 3) ? 0.006 : ((bi == 4) ? 0.0 : 0.003);
				float by = 0.0445 + arch * (1.0 - pow(abs(bx + 0.002) / 0.016, 2.0)) - bx * 0.08 * float(bi == 3);
				float th = (bi == 0) ? 0.0013 : ((bi == 2) ? 0.0036 : 0.0024);
				if (abs(bx) < 0.0165 - float(bi == 0) * 0.002 && abs(f.y - by) < th * (1.0 - 0.5 * smoothstep(0.0, 0.016, bx))) {
					col = mix(col, hc * 0.7, 0.92);
					rough = 0.95;
				}
			}
			// boca: lábios e linha
			vec2 mc = vec2(0.0025, -0.0405);
			float lips = ellipse(f, mc, vec2(0.0215, 0.0062));
			if (lips < 1.0) {
				col = mix(col, skin_color * vec3(0.82, 0.55, 0.52), 0.55 * (1.0 - lips));
			}
			if (abs(f.y - mc.y + 0.0004) < 0.0009 && abs(f.x - mc.x) < 0.021) {
				col *= 0.45;
			}
			// rugas (idade)
			float wr = age_params.y;
			if (wr > 0.01) {
				if (f.y > 0.052 && f.y < 0.072 && abs(f.x) < 0.04 && sin(f.y * 1100.0) > 0.86) {
					col *= 1.0 - 0.18 * wr;
				}
				vec2 nl = f - vec2(0.0025, -0.02);
				float naso = abs(abs(nl.x) - 0.017 - nl.y * -0.25);
				if (naso < 0.0012 && nl.y < 0.004 && nl.y > -0.028) {
					col *= 1.0 - 0.22 * wr;
				}
				for (int s = -1; s <= 1; s += 2) {
					vec2 cf = f - vec2(0.0025 + float(s) * 0.046, 0.029);
					if (abs(cf.x) < 0.006 && abs(sin(atan(cf.y, cf.x * float(s)) * 9.0)) < 0.25 && length(cf) < 0.007) {
						col *= 1.0 - 0.2 * wr;
					}
				}
			}
		}
		// barba
		int bd = int(face_params.x + 0.5);
		if (bd > 0 && front > 0.25 && scalp < 0.5 && is_head > 0.985) {
			float ax = abs(f.x - 0.0025);
			bool lips_area = ellipse(f, vec2(0.0025, -0.0405), vec2(0.022, 0.0068)) < 1.0;
			float upper = -0.014 - 0.0 * ax;
			bool full = f.y < upper + smoothstep(0.035, 0.065, ax) * 0.05 && f.y > -0.115 && !lips_area
				&& !(ax < 0.016 && f.y > -0.026);
			bool mustache = f.y < -0.0225 && f.y > -0.0355 && ax < 0.024 && !lips_area;
			bool goatee = ax < 0.021 && f.y < -0.047 && f.y > -0.088;
			bool sideburn = ax > 0.054 && ax < 0.068 && f.y < 0.032 && f.y > -0.022;
			float dens = 0.0;
			if (bd == 1) { dens = full ? 0.32 : 0.0; }
			else if (bd == 2) { dens = (goatee || mustache) ? 0.9 : 0.0; }
			else if (bd == 3) { dens = mustache ? 0.95 : 0.0; }
			else if (bd == 4) { dens = (full || sideburn) ? 0.7 : 0.0; }
			else if (bd == 5) { dens = (full || sideburn) ? 0.92 : 0.0; }
			else if (bd == 6) { dens = (full || sideburn || (f.y < -0.06 && f.y > -0.14 && ax < 0.06)) ? 1.0 : 0.0; }
			else if (bd == 7) { dens = sideburn ? 0.9 : 0.0; }
			else if (bd == 8) { dens = (full && (f.y < -0.07 || ax > 0.045)) || mustache || goatee ? 0.85 : 0.0; }
			if (dens > 0.0) {
				float g = hash(floor(f * 1400.0));
				col = mix(col, hc * (0.8 + 0.3 * g), dens * (0.75 + 0.25 * g));
				rough = 0.95;
			}
		}
	}
	// sujeira de jogo (joelhos/meião)
	if (extra_params.w > 0.0 && is_leg && leg_t > 0.35) {
		float g = hash(floor(p * 140.0));
		col = mix(col, vec3(0.32, 0.25, 0.16), extra_params.w * 0.35 * g);
	}
	ALBEDO = col * mix(1.0, ao, 0.55);
	ROUGHNESS = skin ? 0.62 - extra_params.z * 0.2 : rough;
	SPECULAR = skin ? 0.38 : 0.3;
}
