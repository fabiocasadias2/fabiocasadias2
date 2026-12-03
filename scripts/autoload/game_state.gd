extends Node
## GameState — estado global da sessão de jogo (autoload "GameState").
## Tudo aqui é serializável em JSON (sem objetos Godot dentro de `career`).

signal match_finished(result: Dictionary)
signal career_updated
signal mode_changed(mode: String)

const MAIN_MENU := "res://scenes/menus/main_menu.tscn"
const MATCH_SCENE := "res://scenes/match/match.tscn"

## "none" | "quick_match" | "career_player" | "career_manager" | "training"
var mode: String = "none":
	set(value):
		if value != mode:
			mode = value
			mode_changed.emit(value)
## MatchConfig (seção 4 da arquitetura) — preenchido antes de abrir a partida.
var pending_match: Dictionary = {}
## MatchResult (seção 4) — preenchido pela partida ao terminar.
var last_match_result: Dictionary = {}
## Dados da carreira atual (JSON puro).
var career: Dictionary = {}
## Cena para onde voltar depois da partida/treino/cutscene.
var return_scene: String = MAIN_MENU
## Dados livres de sessão (não salvos) para comunicação entre telas.
var session: Dictionary = {}


func reset() -> void:
	mode = "none"
	pending_match = {}
	last_match_result = {}
	career = {}
	return_scene = MAIN_MENU
	session = {}


## MatchConfig completo com valores padrão (Settings) e os overrides dados.
## Os elencos (home_squad/away_squad) ficam vazios se não informados — o motor da partida
## deve gerá-los (agente de Dados: squad_generator) quando vierem vazios.
func build_match_config(home_team_id: String, away_team_id: String, overrides: Dictionary = {}) -> Dictionary:
	var home: Dictionary = GameData.get_team(home_team_id)
	var ms: Dictionary = Settings.match_settings
	var cfg: Dictionary = {
		"home_team_id": home_team_id,
		"away_team_id": away_team_id,
		"home_squad": [],
		"away_squad": [],
		"home_formation": "4-3-3",
		"away_formation": "4-4-2",
		"user_side": "home",
		"control_mode": "team",
		"user_player_id": "",
		"user_on_bench": false,
		"half_minutes": float(ms.get("half_minutes", 5.0)),
		"extra_time": bool(ms.get("extra_time", false)),
		"extra_half_minutes": float(ms.get("extra_half_minutes", 2.5)),
		"penalties": bool(ms.get("penalties", true)),
		"competition_id": "",
		"competition_name": "Amistoso",
		"stage_name": "",
		"stadium": home.get("stadium", {"name": "Estádio Municipal", "type": "estadio_pequeno", "capacity": 15000}),
		"weather": str(ms.get("weather", "limpo")),
		"time_of_day": str(ms.get("time_of_day", "tarde")),
		"difficulty": str(ms.get("difficulty", "semi")),
		"is_training": false,
		"is_youth": false,
	}
	for k: Variant in overrides.keys():
		cfg[k] = overrides[k]
	return cfg


## MatchResult vazio com todas as chaves do contrato.
static func empty_match_result() -> Dictionary:
	return {
		"home_goals": 0, "away_goals": 0, "home_pens": 0, "away_pens": 0,
		"winner_team_id": "",
		"events": [],
		"ratings": {},
		"stats": {
			"possession_home": 50.0, "shots_home": 0, "shots_away": 0, "shots_on_target_home": 0,
			"shots_on_target_away": 0, "corners_home": 0, "corners_away": 0, "fouls_home": 0, "fouls_away": 0,
			"passes_home": 0, "passes_away": 0,
		},
		"user_player": {
			"minutes": 0, "goals": 0, "assists": 0, "shots": 0, "passes": 0, "passes_completed": 0,
			"tackles": 0, "saves": 0, "rating": 6.0, "cards": 0,
		},
		"abandoned": false,
	}


## Chamado pela partida ao terminar: guarda o resultado e emite `match_finished`.
## Completa chaves faltantes com os padrões e calcula `winner_team_id` se vazio.
func finish_match(result: Dictionary) -> void:
	var full: Dictionary = empty_match_result()
	for k: Variant in result.keys():
		if full.has(k) and full[k] is Dictionary and result[k] is Dictionary:
			(full[k] as Dictionary).merge(result[k], true)
		else:
			full[k] = result[k]
	if str(full.get("winner_team_id", "")) == "" and not pending_match.is_empty():
		var hg: int = int(full["home_goals"]) * 100 + int(full["home_pens"])
		var ag: int = int(full["away_goals"]) * 100 + int(full["away_pens"])
		if hg > ag:
			full["winner_team_id"] = str(pending_match.get("home_team_id", ""))
		elif ag > hg:
			full["winner_team_id"] = str(pending_match.get("away_team_id", ""))
	last_match_result = full
	match_finished.emit(full)


## Notifica que `career` mudou (o SaveSystem faz autosave por semana quando chamado com autosave=true).
func notify_career_changed(autosave: bool = false) -> void:
	career_updated.emit()
	if autosave:
		SaveSystem.autosave()


func is_career() -> bool:
	return mode == "career_player" or mode == "career_manager"


## Carreira de Técnico ativa (Etapa 9A: ManagerCareer, `career.kind == "manager"`).
func is_manager_career() -> bool:
	return mode == "career_manager" and str(career.get("kind", "")) == "manager"


## Estado serializável (usado pelo SaveSystem).
func to_dict() -> Dictionary:
	return {"mode": mode, "career": career.duplicate(true), "return_scene": return_scene}


func from_dict(d: Dictionary) -> void:
	mode = str(d.get("mode", "none"))
	career = (d.get("career", {}) as Dictionary).duplicate(true) if d.get("career", {}) is Dictionary else {}
	return_scene = str(d.get("return_scene", MAIN_MENU))
	pending_match = {}
	last_match_result = {}
	career_updated.emit()
