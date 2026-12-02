class_name MaterialCache
extends RefCounted
## Cache estático de StandardMaterial3D. Materiais iguais (mesma cor/parâmetros) são
## compartilhados por todo o jogo => menos memória e menos trocas de estado na GPU (mobile).
##
##   mesh_instance.material_override = MaterialCache.color(Color("#1a7f3c"))
##   MaterialCache.color(Color.WHITE, 0.4, 0.1)                 # rugosidade/metálico
##   MaterialCache.unshaded(Color.YELLOW)                       # sem luz (linhas, UI 3D)
##   MaterialCache.emissive(Color.WHITE, 3.0)                   # refletores
##   MaterialCache.transparent(Color(1, 1, 1, 0.4))             # rede do gol, vidro
##   MaterialCache.vertex_color()                               # um material p/ meshes com cores por vértice
##   MaterialCache.textured(tex, Color.WHITE)                   # textura gerada (camisa, gramado)
##
## IMPORTANTE: os materiais devolvidos são COMPARTILHADOS. Não altere suas propriedades;
## se precisar de um material único, use `.duplicate()` (ou `make_unique(...)`).

static var _cache: Dictionary = {}
static var _hits: int = 0


static func _key(parts: Array) -> String:
	return "|".join(parts.map(func(p: Variant) -> String: return str(p)))


static func _color_key(c: Color) -> String:
	return c.to_html(true)


static func _get_or_create(key: String, builder: Callable) -> StandardMaterial3D:
	if _cache.has(key):
		_hits += 1
		return _cache[key]
	var mat: StandardMaterial3D = builder.call()
	mat.resource_name = key
	_cache[key] = mat
	return mat


## Material opaco iluminado de cor sólida.
static func color(c: Color, roughness: float = 0.85, metallic: float = 0.0) -> StandardMaterial3D:
	var key: String = _key(["col", _color_key(c), snappedf(roughness, 0.01), snappedf(metallic, 0.01)])
	return _get_or_create(key, func() -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = roughness
		m.metallic = metallic
		m.metallic_specular = 0.3
		return m)


## Material sem iluminação (barato). `double_sided` desativa culling.
static func unshaded(c: Color, double_sided: bool = false) -> StandardMaterial3D:
	var key: String = _key(["unshaded", _color_key(c), double_sided])
	return _get_or_create(key, func() -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		if c.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if double_sided:
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		return m)


## Material emissivo (refletores, placar, telão).
static func emissive(c: Color, energy: float = 2.0) -> StandardMaterial3D:
	var key: String = _key(["emis", _color_key(c), snappedf(energy, 0.01)])
	return _get_or_create(key, func() -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
		return m)


## Material transparente (alpha blend), opcionalmente sem iluminação e dupla face.
static func transparent(c: Color, unshaded_mode: bool = false, double_sided: bool = true) -> StandardMaterial3D:
	var key: String = _key(["transp", _color_key(c), unshaded_mode, double_sided])
	return _get_or_create(key, func() -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if unshaded_mode:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if double_sided:
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		return m)


## Material que usa as cores dos vértices como albedo (para meshes de SurfaceTool com set_color).
## Permite desenhar muitos objetos de cores diferentes com UM material.
static func vertex_color(roughness: float = 0.85, unshaded_mode: bool = false) -> StandardMaterial3D:
	var key: String = _key(["vcol", snappedf(roughness, 0.01), unshaded_mode])
	return _get_or_create(key, func() -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = roughness
		if unshaded_mode:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		return m)


## Material com textura (gerada em código). A chave usa o id da instância da textura.
static func textured(tex: Texture2D, tint: Color = Color.WHITE, roughness: float = 0.85, filter_nearest: bool = false) -> StandardMaterial3D:
	var key: String = _key(["tex", tex.get_instance_id(), _color_key(tint), snappedf(roughness, 0.01), filter_nearest])
	return _get_or_create(key, func() -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		m.albedo_color = tint
		m.roughness = roughness
		if filter_nearest:
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		return m)


## Material a partir de um dicionário de parâmetros genérico:
## {color, roughness, metallic, unshaded, emission, emission_energy, alpha, double_sided, vertex_color}
static func from_params(p: Dictionary) -> StandardMaterial3D:
	var c: Color = p.get("color", Color.WHITE)
	var parts: Array = ["params", _color_key(c)]
	var keys: Array = p.keys()
	keys.sort()
	for k: Variant in keys:
		if k != "color":
			parts.append("%s=%s" % [k, p[k]])
	return _get_or_create(_key(parts), func() -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = float(p.get("roughness", 0.85))
		m.metallic = float(p.get("metallic", 0.0))
		if bool(p.get("unshaded", false)):
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if p.has("emission"):
			m.emission_enabled = true
			m.emission = p["emission"]
			m.emission_energy_multiplier = float(p.get("emission_energy", 1.0))
		if c.a < 1.0 or p.has("alpha"):
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			if p.has("alpha"):
				m.albedo_color.a = float(p["alpha"])
		if bool(p.get("double_sided", false)):
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if bool(p.get("vertex_color", false)):
			m.vertex_color_use_as_albedo = true
		return m)


## Cópia independente (não compartilhada) de um material do cache.
static func make_unique(mat: StandardMaterial3D) -> StandardMaterial3D:
	return mat.duplicate() as StandardMaterial3D


static func count() -> int:
	return _cache.size()


static func hits() -> int:
	return _hits


## Libera todos os materiais do cache (ex.: ao sair da partida). Meshes que ainda usam
## os materiais continuam funcionando (referência contada).
static func clear() -> void:
	_cache.clear()
	_hits = 0
