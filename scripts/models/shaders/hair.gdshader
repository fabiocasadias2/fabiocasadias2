shader_type spatial;
// Cabelos em hair cards (Agente 3B) + faixa. Textura compartilhada de mechas (alpha + brilho do fio); cor por
// instância. UV = mechas (v 0 raiz -> 1 ponta), UV2.x = limiar de entradas (some quando recede > limiar),
// UV2.y = 1 na casca base; COLOR = (AO, faixa, variação, -); TANGENT = direção do fio (brilho anisotrópico).
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D cards_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform vec3 hair_color : source_color = vec3(0.23, 0.14, 0.09);
instance uniform vec3 accent_color : source_color = vec3(1.0, 1.0, 1.0);
instance uniform float grey = 0.0;
instance uniform float tips = 0.0; // pontas descoloridas (0..1)
instance uniform float recede = 0.0; // entradas (0..1)

varying float v_shell;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	v_shell = UV2.y;
	if (COLOR.g < 0.5 && recede > UV2.x) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	// normal sempre "para fora" nos dois lados do card (o lado de trás não fica escuro/azulado)
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 hc = hair_color;
	float var = COLOR.b;
	if (COLOR.g > 0.5) {
		ALBEDO = accent_color;
		ROUGHNESS = 0.8;
	} else if (v_shell > 0.5) {
		// casca base: escura, com fios finos procedurais
		float g = hash(floor(VERTEX.xz * 1800.0) + floor(VERTEX.y * 600.0));
		float g2 = hash(floor(VERTEX.xy * 700.0));
		vec3 c = hc * (0.38 + 0.3 * g * g2 + 0.1 * g) * mix(0.6, 1.0, COLOR.r);
		c = mix(c, vec3(0.5, 0.49, 0.48) * (0.6 + 0.3 * g), grey * step(0.55 - grey * 0.3, g));
		ALBEDO = c;
		// borda da linha do cabelo irregular (fios), sem degrau de polígono
		float edge = clamp((COLOR.r - 0.6) / 0.4, 0.0, 1.0);
		float hn = hash(floor(VERTEX.xy * 1400.0));
		ALPHA = smoothstep(0.0, 1.0, edge * 1.4 - hn * 0.8);
		ALPHA_SCISSOR_THRESHOLD = 0.4;
		ROUGHNESS = 0.9;
		SPECULAR = 0.12;
	} else {
		vec4 tx = texture(cards_tex, UV);
		float v = UV.y;
		float strand = tx.r;
		vec3 c = hc * (0.55 + 0.6 * strand) * (0.85 + 0.3 * var);
		// grisalho: fios brancos espalhados
		float gs = hash(vec2(floor(UV.x * 1024.0), var * 37.0));
		c = mix(c, vec3(0.62, 0.61, 0.6) * (0.7 + 0.4 * strand), grey * step(1.0 - grey * 0.9, gs));
		c = mix(c, vec3(0.93, 0.86, 0.66) * (0.7 + 0.4 * strand), tips * smoothstep(0.35, 0.8, v));
		// sombra de raiz (AO por card) e oclusão perto do couro
		c *= mix(0.4, 1.0, COLOR.r) * mix(0.6, 1.0, smoothstep(0.0, 0.4, v));
		ALBEDO = c;
		ALPHA = tx.a;
		ALPHA_SCISSOR_THRESHOLD = 0.42;
		ROUGHNESS = 0.55;
		SPECULAR = 0.2;
		// brilho anisotrópico ao longo do fio (TANGENT = direção do fio)
		ANISOTROPY = 0.6;
		ANISOTROPY_FLOW = vec2(1.0, 0.0);
		BACKLIGHT = c * 0.35;
	}
}

