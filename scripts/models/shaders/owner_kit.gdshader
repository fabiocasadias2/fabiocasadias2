shader_type spatial;
// Uniforme dos MODELOS DO DONO (Agente 3E, OwnerModelAdapter). Um ShaderMaterial por superfície de cada modelo,
// COMPARTILHADO por todos os jogadores daquele modelo; a cor do time vem por instance uniform (sem duplicar material).
// A textura original do dono é preservada: a cor final = textura × cor do time (pinte as partes do uniforme de
// branco/cinza claro na textura; sombras, costuras e escudos pintados em tons escuros continuam aparecendo).
//   slot 0 = máscara (mask_tex: R camisa, G calção, B meião, A chuteira), 1 camisa, 2 detalhe da camisa (gola,
//   punhos, frisos → cor secundária), 3 calção, 4 meião, 5 chuteira, 6 luvas do goleiro.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform int slot = 1;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool use_vertex_color = false;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform bool has_normal = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform bool has_roughness_tex = false;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 roughness_channel = vec4(0.0, 1.0, 0.0, 0.0);
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float tint_strength : hint_range(0.0, 1.0) = 1.0;
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);

instance uniform vec3 shirt_color : source_color = vec3(0.78, 0.06, 0.18);
instance uniform vec3 shirt2_color : source_color = vec3(1.0, 1.0, 1.0);
instance uniform vec3 shorts_color : source_color = vec3(1.0, 1.0, 1.0);
instance uniform vec3 socks_color : source_color = vec3(0.78, 0.06, 0.18);
instance uniform vec3 boots_color : source_color = vec3(0.08, 0.08, 0.08);
instance uniform vec3 gloves_color : source_color = vec3(0.95, 0.95, 0.95);
instance uniform vec3 shirt3_color : source_color = vec3(0.1, 0.1, 0.1);
// x = padrão da camisa (0 liso, 1 listras verticais, 2 horizontais, 3 faixa diagonal, 4 meio a meio, 5 aros),
// y = sujeira (0..1), z = goleiro
instance uniform vec4 kit_params = vec4(0.0);

// CUSTOM0.xyz = posição de repouso do vértice em metros (gravada pelo OwnerModelAdapter): padrões e sujeira
varying vec3 v_rest;

void vertex() {
	v_rest = CUSTOM0.xyz;
}

vec3 shirt_pattern(vec3 p) {
	int pt = int(kit_params.x + 0.5);
	bool arm = abs(p.x) > 0.215;
	if (arm) {
		return (pt == 4 && p.x > 0.0) ? shirt2_color : shirt_color;
	}
	vec3 c = shirt_color;
	if (pt == 1) {
		c = fract(p.x / 0.075 + 0.25) > 0.5 ? shirt2_color : shirt_color;
	} else if (pt == 2) {
		c = fract(p.y / 0.055) > 0.5 ? shirt2_color : shirt_color;
	} else if (pt == 3) {
		c = abs(p.x * 0.9 + (p.y - 1.20) * 0.75) < 0.05 ? shirt2_color : shirt_color;
	} else if (pt == 4) {
		c = p.x > 0.0 ? shirt2_color : shirt_color;
	} else if (pt == 5) {
		c = fract((p.y - 0.86) / 0.13) > 0.5 ? shirt2_color : shirt_color;
	}
	return c;
}

void fragment() {
	vec2 uv = UV * uv1_scale.xy + uv1_offset.xy;
	vec4 base = texture(albedo_tex, uv) * albedo;
	if (use_vertex_color) {
		base *= COLOR;
	}
	vec3 tint = vec3(1.0);
	if (slot == 0) {
		vec4 m = texture(mask_tex, uv);
		tint = mix(tint, shirt_pattern(v_rest), m.r);
		tint = mix(tint, shorts_color, m.g);
		tint = mix(tint, socks_color, m.b);
		tint = mix(tint, boots_color, m.a);
	} else if (slot == 1) {
		tint = shirt_pattern(v_rest);
	} else if (slot == 2) {
		tint = shirt2_color;
	} else if (slot == 3) {
		tint = shorts_color;
	} else if (slot == 4) {
		tint = socks_color;
	} else if (slot == 5) {
		tint = boots_color;
	} else if (slot == 6) {
		tint = gloves_color;
	}
	vec3 col = base.rgb * mix(vec3(1.0), tint, tint_strength);
	// sujeira de jogo: terra nas pernas/calção (mesma ideia do placeholder)
	float dirt = kit_params.y * smoothstep(0.75, 0.15, v_rest.y);
	col = mix(col, col * vec3(0.55, 0.45, 0.33), clamp(dirt, 0.0, 0.8));
	ALBEDO = col;
	float r = roughness;
	if (has_roughness_tex) {
		r *= dot(texture(roughness_tex, uv), roughness_channel);
	}
	ROUGHNESS = r;
	METALLIC = metallic;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, uv).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
}
