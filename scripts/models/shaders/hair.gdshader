shader_type spatial;
// Cabelos/acessórios rígidos presos ao osso Head. Cor por instância; COLOR.r = sombreamento das mechas (AO),
// COLOR.g = 1 onde a cor é fixa (faixa de cabelo, usa accent_color), COLOR.b = variação de mecha.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

instance uniform vec3 hair_color : source_color = vec3(0.23, 0.14, 0.09);
instance uniform vec3 accent_color : source_color = vec3(1.0, 1.0, 1.0);
instance uniform float grey = 0.0;
instance uniform float tips = 0.0; // pontas descoloridas (0..1)

void fragment() {
	vec3 hc = mix(hair_color, vec3(0.63, 0.62, 0.61), grey);
	float strand = COLOR.b;
	vec3 c = hc * (0.78 + 0.38 * strand);
	c = mix(c, vec3(0.93, 0.88, 0.74), tips * smoothstep(0.55, 1.0, strand));
	c *= mix(0.55, 1.0, COLOR.r);
	if (COLOR.g > 0.5) {
		c = accent_color;
	}
	ALBEDO = c;
	ROUGHNESS = COLOR.g > 0.5 ? 0.8 : 0.55;
	SPECULAR = 0.42;
}
