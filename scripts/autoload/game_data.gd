extends Node
## GameData — banco de dados do mundo do futebol (autoload "GameData").
## Dono: agente de DADOS. O Core criou esta versão funcional mínima que apenas lê os JSON
## de res://data/ e indexa por id. O agente de Dados pode expandir (competições, nomes, traits...)
## mantendo esta API pública:
##   countries() -> Array[Dictionary]
##   get_country(id) / get_league(id) / get_team(id) / get_competition(id) -> Dictionary ({} se não existir)
##   leagues_in_country(country_id) -> Array[Dictionary]  (ordenadas por tier)
##   teams_in_league(league_id) -> Array[Dictionary]      (na ordem de leagues.json "teams", ou por league_id)
##   all_teams() / all_leagues() / competitions() -> Array[Dictionary]
##   get_traits() -> Array[Dictionary], get_trait(id)
##   is_loaded() -> bool, reload()

signal data_loaded

const DATA_DIR := "res://data/"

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


# ------------------------------------------------------------------------------------------ API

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


func teams_in_league(league_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var league: Dictionary = get_league(league_id)
	if league.has("teams") and league["teams"] is Array and not (league["teams"] as Array).is_empty():
		for tid: Variant in league["teams"]:
			var t: Dictionary = get_team(str(tid))
			if not t.is_empty():
				out.append(t)
		return out
	for t: Dictionary in _teams:
		if str(t.get("league_id", "")) == league_id:
			out.append(t)
	return out


func teams_in_country(country_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t: Dictionary in _teams:
		if str(t.get("country_id", "")) == country_id:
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
