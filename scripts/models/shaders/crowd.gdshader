shader_type spatial;
// Torcedor = um quad (2 triângulos) por instância de MultiMesh, silhueta desenhada no fragmento.
// COLOR (instância) = camisa; INSTANCE_CUSTOM = (fase, tom de pele 0..1, variação de forma, "torce" 0..1).
// `excitement` (0..1) controla pulos e braços levantados (gol).
render_mode cull_disabled, diffuse_lambert, specular_disabled, shadows_disabled;

uniform float excitement = 0.0;
uniform float clap = 0.0;

varying vec4 v_c;
varying vec3 v_col;
varying float v_arms;

void vertex() {
	v_c = INSTANCE_CUSTOM;
	v_col = COLOR.rgb;
	float ph = INSTANCE_CUSTOM.x * 6.2831;
	float ex = excitement * INSTANCE_CUSTOM.w;
	float jump = ex * max(0.0, sin(TIME * (6.5 + INSTANCE_CUSTOM.z * 2.0) + ph)) * 0.32;
	float sway = (0.02 + clap * 0.03) * sin(TIME * (1.2 + clap * 5.0) + ph);
	VERTEX.y += jump;
	VERTEX.x += sway * (1.0 - UV.y);
	v_arms = clamp(ex * 1.4 + clap * 0.5 * step(0.5, fract(INSTANCE_CUSTOM.x * 7.0)), 0.0, 1.0);
}

float box(vec2 p, vec2 c, vec2 h, float r) {
	vec2 q = abs(p - c) - h + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y);
	float w = 0.18 + v_c.z * 0.06;
	float d_body = box(p, vec2(0.5, 0.33), vec2(w, 0.33), 0.08);
	float d_head = length(p - vec2(0.5, 0.79)) - 0.115;
	float arm_up = v_arms;
	// braços: para baixo (junto ao corpo) ou levantados (acima da cabeça)
	float ay = mix(0.36, 0.83, arm_up);
	float d_arm_l = box(p, vec2(0.5 - w - 0.035, ay), vec2(0.045, mix(0.2, 0.22, arm_up)), 0.04);
	float d_arm_r = box(p, vec2(0.5 + w + 0.035, ay), vec2(0.045, mix(0.2, 0.22, arm_up)), 0.04);
	float d = min(min(d_body, d_head), min(d_arm_l, d_arm_r));
	if (d > 0.0) {
		discard;
	}
	vec3 skin = mix(vec3(0.95, 0.78, 0.65), vec3(0.3, 0.19, 0.12), v_c.y);
	vec3 c = v_col;
	if (d_head < 0.0) {
		c = skin;
		if (p.y > 0.84 && v_c.z > 0.3) {
			c = vec3(0.12, 0.08, 0.05);
		}
	} else if (min(d_arm_l, d_arm_r) < 0.0 && p.y > 0.58) {
		c = arm_up > 0.5 ? skin : v_col;
	}
	c *= 0.65 + 0.35 * p.y;
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
