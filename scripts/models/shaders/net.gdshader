shader_type spatial;
// Rede do gol: malha quadriculada recortada (alpha scissor), ondulação barata por vértice.
// Impacto por instância: impact (xyz = ponto local, w = TIME do impacto), strength.
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform vec3 net_color : source_color = vec3(0.95, 0.95, 0.95);
uniform float cells = 9.0; // células por metro
instance uniform vec4 impact = vec4(0.0, 0.0, 0.0, -100.0);
instance uniform float strength = 0.0;

void vertex() {
	float wind = sin(TIME * 1.7 + VERTEX.y * 2.0 + VERTEX.z * 1.3) * 0.012 * UV2.x;
	float dt = TIME - impact.w;
	float d = distance(VERTEX, impact.xyz);
	float wave = strength * exp(-dt * 3.0) * exp(-d * 1.4) * sin(dt * 18.0 - d * 6.0) * step(0.0, dt);
	VERTEX += NORMAL * (wind + wave * 0.35) * UV2.x;
}

void fragment() {
	vec2 g = fract(UV * cells);
	float line = min(min(g.x, 1.0 - g.x), min(g.y, 1.0 - g.y));
	if (line > 0.09) {
		discard;
	}
	ALBEDO = net_color;
	ROUGHNESS = 0.9;
}
