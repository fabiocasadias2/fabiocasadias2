class_name HairBuilder
extends RefCounted
## Cortes de cabelo (16 ids de AppearanceIds) em HAIR CARDS (Agente 3B): malhas geradas offline sobre o couro
## cabeludo real do modelo (tools/model_pipeline/hair.py -> assets/models/player/hair/<id>_lod<k>.res), no espaço
## local do osso Head (jovem; o PlayerAvatar escala com a idade). Casca base escura + cards com textura alpha de
## mechas (hair_cards.png). Entradas do veterano: o shader recolhe os cards/casca da testa quando `recede` > limiar
## (UV2.x de cada card) — a mesma malha serve para todas as idades.
##
##   HairBuilder.build("topete", lod, recede) -> ArrayMesh (compartilhada; `recede` vai como instance uniform)
## A faixa de cabelo (acessório) continua procedural, no espaço de ESFERA UNITÁRIA do crânio (`dir`/`hairline`).
##   HairBuilder.scalp_paint("raspado") -> 0 (careca), 0.5 (raspado/laterais raspadas), 1 (base cheia)

const STYLES: Array[String] = ["careca", "raspado", "militar", "moicano", "topete", "black_power", "dreads",
	"trancas_nago", "rabo_cavalo", "coque_samurai", "cacheado_curto", "liso_longo", "franja", "undercut",
	"descolorido", "ondulado_medio"]

static var _cache: Dictionary = {}


static func has_mesh(style: String) -> bool:
	return style != "careca" and style != "raspado"


static func scalp_paint(style: String) -> float:
	match style:
		"careca":
			return 0.0
		"raspado", "moicano", "undercut", "coque_samurai":
			return 0.5
	return 1.0


## Pontas descoloridas (shader `tips`).
static func tips(style: String) -> float:
	return 1.0 if style == "descolorido" else 0.0


static func dir(a: float, e: float) -> Vector3:
	return Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e))


## Linha do cabelo (elevação) por azimute; `recede` (0..1) sobe a testa e as entradas (veterano).
static func hairline(a: float, recede: float) -> float:
	var aa: float = absf(a)
	var e: float
	if aa < 1.0:
		e = lerpf(0.6, 0.34, smoothstep(0.0, 1.0, aa))
		e += recede * (0.16 + 0.2 * sin(aa / 1.0 * PI))
	elif aa < 1.85:
		e = lerpf(0.34, 0.2, smoothstep(1.0, 1.4, aa))
	else:
		e = lerpf(0.2, -0.6, smoothstep(1.95, 2.75, aa))
	return e


const MESH_PATH := "res://assets/models/player/hair/%s_lod%d.res"


static func build(style: String, lod: int = 0, _recede: float = 0.0) -> ArrayMesh:
	if not has_mesh(style):
		return null
	var key: String = "%s|%d" % [style, clampi(lod, 0, 2)]
	if not _cache.has(key):
		var path: String = MESH_PATH % [style, clampi(lod, 0, 2)]
		_cache[key] = load(path) as ArrayMesh if ResourceLoader.exists(path) else null
	return _cache[key]


## Faixa de cabelo (acessório "faixa"): anel em volta da cabeça, cor de detalhe (COLOR.g = 1).
static func headband(lod: int = 0) -> ArrayMesh:
	var key: String = "headband|%d" % lod
	if _cache.has(key):
		return _cache[key]
	var d := MeshUtil.new_data()
	var na: int = [32, 20, 12][clampi(lod, 0, 2)]
	var rows: Array[float] = [-0.09, 0.09]
	var idx: Array = []
	for i: int in na:
		var a: float = -PI + TAU * float(i) / float(na)
		var eh: float = hairline(a, 0.0)
		var e0: float = clampf(eh - 0.02, 0.05, 0.4) if absf(a) < 1.9 else 0.25
		var col: Array = []
		for r: float in rows:
			col.append(d.add_vertex(dir(a, e0 + r) * 1.22, Color(1, 1, 0.5)))
		idx.append(col)
	for i: int in na:
		var i2: int = (i + 1) % na
		d.quad(idx[i][0], idx[i][1], idx[i2][1], idx[i2][0])
	var m: ArrayMesh = d.commit()
	_cache[key] = m
	return m


static func clear_cache() -> void:
	_cache.clear()
