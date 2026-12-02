extends Node
## GameData — banco de dados do mundo do futebol (autoload "GameData"). Dono: agente de DADOS.
##
## Dados estáticos (data/*.json, lidos uma vez, indexados por id):
##   countries() -> Array[Dictionary]                    get_country(id)
##   all_leagues() / leagues_in_country(cid) (por tier)  get_league(id)        top_league(cid) -> Dictionary
##   all_teams() / teams_in_league(lid) / teams_in_country(cid) / teams_in_state(uf)   get_team(id)   team_colors(id)
##   competitions() / get_competition(id)                 (definições de copas/continentais/seleções)
##   get_traits() / get_trait(id)                         name_pool(id) (data/names/<id>.json, carregado sob demanda)
##   countries_in_confederation(conf) / confederations() / countries_with_leagues()
##   competitions_for_team(team_id) -> Array[String]      (edições ativas no world; sem world, as definições possíveis)
##   national_team(cid) -> {id, name, confederation, rating, flag_colors, squad:[PlayerData]} (squad só com world)
##   is_loaded(), reload(), sinal data_loaded
##
## Mundo em memória (estado dinâmico da carreira, ver CompetitionRunner):
##   world: Dictionary                 — {} quando não há carreira carregada
##   new_world(seed, start_year, options) -> Dictionary   (cria, guarda em `world` e devolve)
##   set_world(dict) (ex.: ao carregar um save; normaliza números do JSON) / clear_world() / has_world()

signal data_loaded
signal world_changed

const DATA_DIR := "res://data/"
const NAMES_DIR := "res://data/names/"

var world: Dictionary = {}

var _countries: Array[Dictionary] = []
var _leagues: Array[Dictionary] = []
var _teams: Array[Dictionary] = []
var _competitions: Array[Dictionary] = []
var _traits: Array[Dictionary] = []

var _country_by_id: Dictionary = {}
var _league_by_id: Dictionary = {}
var _team_by_id: Dictionary = {}
var _competition_by_id: Dictionary = {}
var _trait_by_id: Dictionary = {}
var _teams_by_league: Dictionary = {}
var _name_pools: Dictionary = {}
var _loaded: bool = false


func _ready() -> void:
	reload()


func reload() -> void:
	_countries = _load_list("countries.json")
	_leagues = _load_list("leagues.json")
	_teams = _load_list("teams.json")
	_competitions = _load_list("competitions.json")
	_traits = _load_list("traits.json")
	_country_by_id = _index(_countries)
	_league_by_id = _index(_leagues)
	_team_by_id = _index(_teams)
	_competition_by_id = _index(_competitions)
	_trait_by_id = _index(_traits)
	_teams_by_league = {}
	for t: Dictionary in _teams:
		var lid: String = str(t.get("league_id", ""))
		if not _teams_by_league.has(lid):
			_teams_by_league[lid] = []
		(_teams_by_league[lid] as Array).append(t)
	_name_pools = {}
	_loaded = not _teams.is_empty()
	data_loaded.emit()


func is_loaded() -> bool:
	return _loaded


func _load_list(file_name: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var raw: Variant = JsonUtil.load_file(DATA_DIR + file_name, [])
	if raw is Dictionary and (raw as Dictionary).has("items"):
		raw = raw["items"]
	if raw is Array:
		for item: Variant in raw:
			if item is Dictionary and (item as Dictionary).has("id"):
				out.append(JsonUtil.normalize_numbers(item))
	return out


func _index(list: Array[Dictionary]) -> Dictionary:
	var d: Dictionary = {}
	for item: Dictionary in list:
		d[str(item["id"])] = item
	return d


# ------------------------------------------------------------------------------------------ API estática

func countries() -> Array[Dictionary]:
	return _countries


func all_leagues() -> Array[Dictionary]:
	return _leagues


func all_teams() -> Array[Dictionary]:
	return _teams


func competitions() -> Array[Dictionary]:
	return _competitions


func get_traits() -> Array[Dictionary]:
	return _traits


func get_country(id: String) -> Dictionary:
	return _country_by_id.get(id, {})


func get_league(id: String) -> Dictionary:
	return _league_by_id.get(id, {})


func get_team(id: String) -> Dictionary:
	return _team_by_id.get(id, {})


func get_competition(id: String) -> Dictionary:
	return _competition_by_id.get(id, {})


func get_trait(id: String) -> Dictionary:
	return _trait_by_id.get(id, {})


func leagues_in_country(country_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l: Dictionary in _leagues:
		if str(l.get("country_id", "")) == country_id:
			out.append(l)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("tier", 1)) < int(b.get("tier", 1)))
	return out


func top_league(country_id: String) -> Dictionary:
	var ls: Array[Dictionary] = leagues_in_country(country_id)
	return ls[0] if not ls.is_empty() else {}


## Times da liga. Com world carregado, usa a composição ATUAL (após acessos/rebaixamentos).
func teams_in_league(league_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not world.is_empty() and (world.get("league_teams", {}) as Dictionary).has(league_id):
		for tid: Variant in world["league_teams"][league_id]:
			var t0: Dictionary = get_team(str(tid))
			if not t0.is_empty():
				out.append(t0)
		return out
	var league: Dictionary = get_league(league_id)
	if league.has("teams") and league["teams"] is Array and not (league["teams"] as Array).is_empty():
		for tid: Variant in league["teams"]:
			var t: Dictionary = get_team(str(tid))
			if not t.is_empty():
				out.append(t)
		return out
	for t2: Variant in _teams_by_league.get(league_id, []):
		out.append(t2)
	return out


func teams_in_country(country_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t: Dictionary in _teams:
		if str(t.get("country_id", "")) == country_id:
			out.append(t)
	return out


func teams_in_state(state: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t: Dictionary in _teams:
		if str(t.get("state", "")) == state:
			out.append(t)
	return out


## Cores do time como Color (primary/secondary/accent), com fallback.
func team_colors(team_id: String) -> Dictionary:
	var t: Dictionary = get_team(team_id)
	var c: Dictionary = t.get("colors", {})
	return {
		"primary": JsonUtil.color(c.get("primary", ""), Color("#2a64c8")),
		"secondary": JsonUtil.color(c.get("secondary", ""), Color.WHITE),
		"accent": JsonUtil.color(c.get("accent", ""), Color("#202020")),
	}


func confederations() -> Array[String]:
	return ["CONMEBOL", "CONCACAF", "UEFA", "AFC", "CAF"]


func countries_in_confederation(conf: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in _countries:
		if str(c.get("confederation", "")) == conf:
			out.append(c)
	return out


func countries_with_leagues() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in _countries:
		if bool(c.get("has_league", false)):
			out.append(c)
	return out


## Pool de nomes (data/names/<id>.json). Cacheado após a primeira leitura.
func name_pool(id: String) -> Dictionary:
	if _name_pools.has(id):
		return _name_pools[id]
	var raw: Variant = JsonUtil.load_file(NAMES_DIR + id + ".json", {})
	var d: Dictionary = raw if raw is Dictionary else {}
	if not d.is_empty():
		d = JsonUtil.normalize_numbers(d)
		d["id"] = id
	_name_pools[id] = d
	return d


## Seleção: dados estáticos + força atual e convocados (se houver world).
func national_team(country_id: String) -> Dictionary:
	var c: Dictionary = get_country(country_id)
	if c.is_empty():
		return {}
	var out: Dictionary = {"id": country_id, "name": c["name"], "confederation": c.get("confederation", ""),
		"flag_colors": c.get("flag_colors", []), "rating": float(c.get("national_team_rating", 65)), "squad": []}
	if not world.is_empty() and (world.get("nations", {}) as Dictionary).has(country_id):
		out["rating"] = float(world["nations"][country_id]["rating"])
		out["squad"] = CompetitionRunner.national_squad(world, country_id)
		out["coach"] = CompetitionRunner.manager_of(world, country_id)
	return out


## Competições do time: com world, as edições EM ANDAMENTO em que está inscrito; sem world, as definições
## que podem incluí-lo (liga do time, copas do país, estaduais).
func competitions_for_team(team_id: String) -> Array[String]:
	var out: Array[String] = []
	if not world.is_empty():
		for c: Variant in CompetitionRunner.competitions_for_team(world, team_id):
			out.append(str(c))
		return out
	var t: Dictionary = get_team(team_id)
	if t.is_empty():
		return out
	if str(t.get("league_id", "")) != "":
		out.append(str(t["league_id"]))
	for d: Dictionary in _competitions:
		if bool(d.get("national", false)):
			continue
		var hit: bool = false
		for e: Dictionary in d.get("participants", []):
			if e.has("teams") and team_id in e["teams"]:
				hit = true
			elif e.has("league") and str(e["league"]) == str(t.get("league_id", "")):
				hit = true
		if hit:
			out.append(str(d["id"]))
	return out


# ------------------------------------------------------------------------------------------ mundo

func has_world() -> bool:
	return not world.is_empty()


## Cria um mundo novo (todas as ligas, elencos, calendário) e o deixa em `world`.
func new_world(seed: String, start_year: int, options: Dictionary = {}) -> Dictionary:
	world = CompetitionRunner.create_world(seed, start_year, options)
	world_changed.emit()
	return world


## Usa um world vindo de um save (JSON): normaliza números (floats inteiros -> int).
func set_world(w: Dictionary) -> void:
	world = JsonUtil.normalize_numbers(w) if not w.is_empty() else {}
	world_changed.emit()


func clear_world() -> void:
	world = {}
	world_changed.emit()
