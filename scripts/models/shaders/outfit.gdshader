shader_type spatial;
// Roupa + calçados do jogador gerado (Agente 3D: CgOutfit/CgBoot). UM material compartilhado; cores por instância.
// A forma (golas, barras dobradas, costuras, dobras, cadarços, travas) é GEOMETRIA; o shader só pinta a cor do
// time/padrões e dá o toque do tecido (trama procedural fraca, só complemento) e do couro/borracha.
// Atributos: CUSTOM0 = (região, volta/lado, distância à borda | altura no pé, lado),
//   UV = roupa: posição de repouso (x, y) em m | calçado: (z/0,3, y/0,13); UV2 = roupa: (t do braço, t da perna)
//   | calçado: (x lateral/0,06, z/0,24).
// Regiões: 10 camisa, 11 manga, 12 gola/punho, 13 costura, 20 calção, 21 barra/cós, 30 meião, 31 punho do meião,
//   40 calça, 41 barra da calça, 50 cabedal, 51 painel, 52 solado, 53 travas, 54 cadarço, 55 língua, 56 pesponto,
//   57 forro, 58 contraforte.
render_mode blend_mix, depth_draw_opaque, cull_disabled;

instance uniform vec3 shirt1 : source_color = vec3(0.9, 0.1, 0.1);
instance uniform vec3 shirt2 : source_color = vec3(1.0, 1.0, 1.0);
instance uniform vec3 shirt3 : source_color = vec3(0.1, 0.1, 0.1);
instance uniform vec3 shorts_color : source_color = vec3(1.0, 1.0, 1.0);
instance uniform vec3 socks_color : source_color = vec3(0.9, 0.1, 0.1);
instance uniform vec3 boots_color : source_color = vec3(0.08, 0.08, 0.08);
instance uniform vec3 boots2 : source_color = vec3(1.0, 1.0, 1.0);
instance uniform vec3 sole_color : source_color = vec3(0.8, 0.8, 0.8);
// x = padrão da camisa (0 liso,1 listras verticais,2 horizontais,3 faixa diagonal,4 meio a meio,5 aros,6 terno,
//     7 casual,8 árbitro,9 infância), y = pintura da chuteira (0 liso,1 faixa lateral,2 degradê,3 respingos,
//     4 cano bicolor,5 bico), z = sujeira, w = goleiro (acolchoado nos cotovelos)
instance uniform vec4 kit_params = vec4(0.0);

varying vec4 v_c0;
varying vec2 v_uv2;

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
}

vec3 shirt_pattern(vec2 p, int pt, bool arm) {
	vec3 c = shirt1;
	if (arm) {
		return (pt == 4 && p.x > 0.0) ? shirt2 : shirt1;
	}
	if (pt == 1) {
		c = fract(p.x / 0.075 + 0.25) > 0.5 ? shirt2 : shirt1;
	} else if (pt == 2) {
		c = fract(p.y / 0.055) > 0.5 ? shirt2 : shirt1;
	} else if (pt == 3) {
		c = abs(p.x * 0.9 + (p.y - 1.20) * 0.75) < 0.05 ? shirt2 : shirt1;
	} else if (pt == 4) {
		c = p.x > 0.0 ? shirt2 : shirt1;
	} else if (pt == 5) {
		c = fract((p.y - 0.86) / 0.13) > 0.5 ? shirt2 : shirt1;
	}
	return c;
}

vec3 bump(vec3 n, vec3 p, float h) {
	vec3 dpx = dFdx(p);
	vec3 dpy = dFdy(p);
	vec3 r1 = cross(dpy, n);
	vec3 r2 = cross(n, dpx);
	float det = dot(dpx, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(abs(det) * n - g);
}

void fragment() {
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	float region = floor(v_c0.x + 0.5);
	int pt = int(kit_params.x + 0.5);
	vec2 p = UV;
	vec3 col = shirt1;
	float rough = 0.85;
	float spec = 0.25;
	float h = 0.0;
	bool cloth = region < 49.5;
	if (region < 13.5) {
		bool arm = region > 10.5 && region < 11.5;
		col = shirt_pattern(p, pt, arm);
		if (region > 11.5 && region < 12.5) {
			col = (pt == 8) ? shirt2 : shirt3;   // gola/punho
		}
		// três frisos finos sobre os ombros (da gola até a cava), paralelos à linha do ombro (pose de repouso)
		if (!arm && region < 10.5 && pt < 6) {
			float ax = abs(p.x);
			float yc = ax < 0.13 ? mix(1.522, 1.480, smoothstep(0.058, 0.13, ax)) : mix(1.480, 1.440, smoothstep(0.13, 0.185, ax));
			float dd = yc - p.y;
			float st = 0.0;
			for (int k = 0; k < 3; k++) {
				st = max(st, 1.0 - smoothstep(0.0012, 0.0024, abs(dd - (0.012 + float(k) * 0.008))));
			}
			col = mix(col, shirt3, st * smoothstep(0.085, 0.10, ax) * (1.0 - smoothstep(0.18, 0.195, ax)));
		}
		if (pt == 6) {
			// terno: paletó escuro; camisa/gravata no decote em V (gola) e punhos
			col = shirt1;
			float vx = abs(p.x);
			if (!arm && p.y > 1.30 + vx * 2.6 && vx < 0.07) {
				col = shirt2;
				if (vx < 0.010 + (1.46 - p.y) * 0.05 && p.y < 1.47) {
					col = shirt3;
				}
			}
			if (region > 11.5 && region < 12.5) {
				col = shirt2;
			}
			rough = 0.6;
		} else if (pt == 8) {
			if (!arm && p.y > 1.25 && abs(p.x) > 0.12) {
				col = shirt2;
			}
		} else if (pt == 7) {
			col = shirt1;
			rough = 0.9;
		}
		if (region > 12.5) {
			col = mix(col, col * 0.55, 0.6);   // linha da costura
			rough = 0.95;
		}
		// trama (malha esportiva) — micro relevo
		h = vnoise(p * 900.0) * 0.00004 + (sin(p.x * 2600.0) * sin(p.y * 2600.0)) * 0.00002;
		// goleiro: acolchoado nos cotovelos/ombros
		if (kit_params.w > 0.5 && arm) {
			col = mix(col, shirt3, smoothstep(0.03, 0.02, abs(v_uv2.x - 0.52)) * 0.6);
		}
	} else if (region < 21.5) {
		col = shorts_color;
		bool pants = false;
		if (region > 20.5) {
			col = mix(shorts_color, shirt3, 0.75);
		}
		// faixas laterais do calção
		float side = abs(cos(6.2831853 * v_c0.y));
		if (pt != 7 && pt != 9 && pt != 6 && side < 0.08 && sin(6.2831853 * v_c0.y) > 0.0 && v_uv2.y > -0.5) {
			col = mix(col, shirt3, 0.8);
		}
		h = vnoise(p * 800.0) * 0.00004;
		rough = 0.8;
	} else if (region < 31.5) {
		col = socks_color;
		if (region > 30.5) {
			col = mix(socks_color, shirt3, 0.55);
		}
		h = sin(v_c0.y * 6.2831853 * 60.0) * 0.00008 + vnoise(p * 700.0) * 0.00003;   // canelado
		rough = 0.95;
		spec = 0.15;
	} else if (region < 41.5) {
		col = shorts_color;
		if (region > 40.5) {
			col = shorts_color * 0.85;
		}
		h = vnoise(p * 600.0) * 0.00005;
		rough = 0.8;
	} else {
		// calçado
		float y = v_c0.z;   // altura no pé (m)
		float z = v_uv2.y * 0.24;
		float lat = v_uv2.x;
		int bp = int(kit_params.y + 0.5);
		col = boots_color;
		rough = 0.32;
		spec = 0.5;
		if (region < 50.5 || region > 57.5) {
			if (bp == 1 && y > 0.040 && y < 0.060 && z > 0.02 && z < 0.17) { col = boots2; }
			else if (bp == 2) { col = mix(boots_color, boots2, smoothstep(0.03, 0.12, y) * 0.85); }
			else if (bp == 3 && hash(floor(UV * 90.0)) > 0.82) { col = boots2; }
			else if (bp == 4 && y > 0.085) { col = boots2; }
			else if (bp == 5 && z > 0.18) { col = mix(boots_color, boots2, 0.85); }
			if (region > 57.5) {
				col = mix(col, boots2, 0.25);   // contraforte
				rough = 0.45;
			}
			h = (vnoise(UV * 700.0) - 0.5) * 0.00003;
		} else if (region < 51.5) {
			col = boots2;   // painel/ilhoses
			rough = 0.4;
		} else if (region < 53.5) {
			col = sole_color;
			rough = 0.55;
			spec = 0.35;
		} else if (region < 54.5) {
			col = mix(boots2, vec3(0.95), 0.4);   // cadarço
			rough = 0.9;
			spec = 0.15;
		} else if (region < 55.5) {
			col = boots_color * 0.9;
			rough = 0.6;
		} else if (region < 56.5) {
			col = mix(boots_color, boots2, 0.5) * 0.85;
			rough = 0.8;
		} else {
			col = boots_color * 0.35;
			rough = 0.9;
		}
	}
	// sujeira de jogo
	float dirt = kit_params.z;
	if (dirt > 0.0) {
		float g = vnoise(p * 60.0 + v_uv2 * 20.0) * 0.6 + hash(floor(p * 300.0)) * 0.4;
		float low = (region > 19.5 && region < 41.5) || region > 49.5 ? 1.0 : 0.35;
		col = mix(col, vec3(0.30, 0.24, 0.16), dirt * 0.5 * low * smoothstep(0.35, 0.8, g));
	}
	NORMAL = bump(n, VERTEX, h);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	if (cloth) {
		// tecido: brilho de borda suave (fibras)
		RIM = 0.25;
		RIM_TINT = 0.5;
	}
}
