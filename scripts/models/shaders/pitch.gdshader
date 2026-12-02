shader_type spatial;
// Gramado (ou terra) com listras de corte e linhas de cal EXATAS (seção 4 do contrato) calculadas por pixel
// a partir da posição no mundo local do campo (centro na origem, X = comprimento, Z = largura).
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec2 field_half = vec2(52.5, 34.0);
uniform float line_w = 0.12;
uniform vec3 grass_a : source_color = vec3(0.17, 0.42, 0.15);
uniform vec3 grass_b : source_color = vec3(0.21, 0.5, 0.18);
uniform vec3 line_color : source_color = vec3(0.95, 0.95, 0.92);
uniform float stripe_len = 5.25;
uniform float dirt = 0.0;          // 0 grama, 1 terra (várzea)
uniform vec3 dirt_color : source_color = vec3(0.55, 0.38, 0.24);
uniform float wobble = 0.0;        // linhas irregulares (várzea)
uniform float line_alpha = 1.0;
uniform float detail = 1.0;        // ruído de grama (grass_detail)
uniform bool lines_on = true;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float seg_line(float d, float w) {
	float aa = fwidth(d) * 1.2;
	return 1.0 - smoothstep(w * 0.5 - aa, w * 0.5 + aa, abs(d));
}

float rect_lines(vec2 p, vec2 c, vec2 h, float w) {
	// contorno de um retângulo (centro c, meia-extensão h)
	vec2 q = abs(p - c) - h;
	float outside = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	return seg_line(outside, w);
}

float lines(vec2 p) {
	float L = field_half.x;
	float W = field_half.y;
	float w = line_w;
	float m = 0.0;
	vec2 pw = p + wobble * vec2(sin(p.y * 0.35) * 0.25 + sin(p.y * 1.3) * 0.08, sin(p.x * 0.4) * 0.25);
	// limites externos e linha do meio (linhas ficam DENTRO do campo: borda externa nas medidas)
	m = max(m, rect_lines(pw, vec2(0.0), vec2(L - w * 0.5, W - w * 0.5), w));
	if (abs(pw.y) < W) { m = max(m, seg_line(pw.x, w)); }
	// círculo central (r 9,15) e marca central
	float r = length(pw);
	m = max(m, seg_line(r - 9.15, w));
	m = max(m, 1.0 - smoothstep(0.14, 0.17, r));
	for (int s = -1; s <= 1; s += 2) {
		float gx = float(s) * L;
		// grande área 16,5 x 40,32 e pequena 5,5 x 18,32 (a partir da linha de fundo)
		vec2 big_c = vec2(gx - float(s) * 16.5 * 0.5, 0.0);
		vec2 small_c = vec2(gx - float(s) * 5.5 * 0.5, 0.0);
		if (abs(pw.x) <= L) {
			m = max(m, rect_lines(pw, big_c, vec2(16.5 * 0.5 - w * 0.5, 40.32 * 0.5 + w * 0.5), w));
			m = max(m, rect_lines(pw, small_c, vec2(5.5 * 0.5 - w * 0.5, 18.32 * 0.5 + w * 0.5), w));
		}
		// marca do pênalti a 11 m e meia-lua (r 9,15 fora da grande área)
		vec2 ps = vec2(gx - float(s) * 11.0, 0.0);
		float dp = length(pw - ps);
		m = max(m, 1.0 - smoothstep(0.13, 0.16, dp));
		if ((pw.x - (gx - float(s) * 16.5)) * float(s) < 0.0) {
			m = max(m, seg_line(dp - 9.15, w));
		}
		// arcos de escanteio r = 1
		for (int t = -1; t <= 1; t += 2) {
			vec2 cc = vec2(gx, float(t) * W);
			float dc = length(pw - cc);
			if (abs(pw.x) < L && abs(pw.y) < W) {
				m = max(m, seg_line(dc - 1.0, w));
			}
		}
	}
	return m;
}

void fragment() {
	vec2 p = lp.xz;
	float stripe = step(0.5, fract(p.x / (stripe_len * 2.0) + 0.5 + 0.0001));
	vec3 g = mix(grass_a, grass_b, stripe);
	float n = vnoise(p * 1.3) * 0.5 + vnoise(p * 6.0) * 0.3 + vnoise(p * 23.0) * 0.2;
	g *= 0.86 + 0.24 * n * detail + (1.0 - detail) * 0.12;
	// terra batida na várzea
	if (dirt > 0.0) {
		float patch = smoothstep(0.45, 0.75, vnoise(p * 0.22) * 0.7 + vnoise(p * 1.7) * 0.3);
		vec3 d = dirt_color * (0.82 + 0.3 * vnoise(p * 3.0) + 0.1 * vnoise(p * 30.0));
		// grama só nas bordas e em tufos; terra batida no meio
		float edge = smoothstep(field_half.y - 6.0, field_half.y + 2.0, abs(p.y)) + smoothstep(field_half.x - 4.0, field_half.x + 4.0, abs(p.x));
		float grass_amt = clamp(patch * 0.6 + edge, 0.0, 1.0) * (1.0 - dirt * 0.35);
		g = mix(d, g * 0.85, grass_amt);
	}
	vec3 c = g;
	if (lines_on) {
		float l = lines(p);
		if (wobble > 0.0) {
			l *= 0.55 + 0.45 * vnoise(p * 2.5);
		}
		c = mix(c, line_color, l * line_alpha);
	}
	ALBEDO = c;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
}
