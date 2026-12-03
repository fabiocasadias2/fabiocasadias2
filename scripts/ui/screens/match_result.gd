extends UIScreen
## Tela de resultado/estatísticas de uma partida (fora da partida): usa MatchStatsView com
## GameState.last_match_result e GameState.pending_match (config da última partida).
## Payload opcional: {"result": {...}, "config": {...}, "next": "res://..."}; {"demo": true} gera um exemplo (QA/capturas).
## A Carreira (Etapa 8) pode abrir esta tela depois de simular um jogo.

const SCENE := "res://scenes/menus/match_result.tscn"

var view: MatchStatsView


func _init() -> void:
	ghost_title = "Resultado"


func _build() -> void:
	var r: Dictionary = SceneRouter.payload.get("result", GameState.last_match_result)
	var cfg: Dictionary = SceneRouter.payload.get("config", GameState.pending_match)
	if bool(SceneRouter.payload.get("demo", false)) or r.is_empty():
		var d: Array = demo_data()
		r = d[0]
		cfg = d[1]
	var v: VBoxContainer = UIKit.vbox(12)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.add_child(v)
	v.add_child(UIKit.vsep(36))
	view = MatchStatsView.new()
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(view)
	view.setup(r, cfg, str(cfg.get("user_player_id", "")))
	var bar: HBoxContainer = make_bottom_bar()
	v.add_child(bar)
	var b: Button = UIKit.button("Continuar", "PrimaryButton", "check", Vector2(300, 72))
	b.name = "ContinueButton"
	b.pressed.connect(on_back)
	bar.add_child(b)


func on_back() -> void:
	var next: String = str(SceneRouter.payload.get("next", GameState.return_scene))
	SceneRouter.goto(next if SceneRouter.scene_exists(next) and next != SCENE else GameState.MAIN_MENU)


## Resultado de exemplo (2 times reais do banco de dados, números plausíveis).
static func demo_data() -> Array:
	var teams: Array[Dictionary] = GameData.all_teams()
	var hid: String = str(teams[0]["id"]) if teams.size() > 0 else ""
	var aid: String = str(teams[1]["id"]) if teams.size() > 1 else ""
	var r: Dictionary = GameState.empty_match_result()
	r["home_goals"] = 2
	r["away_goals"] = 1
	r["stats"] = {"possession_home": 56.0, "possession_away": 44.0, "shots_home": 14, "shots_away": 9, "shots_on_target_home": 6,
		"shots_on_target_away": 3, "corners_home": 7, "corners_away": 4, "fouls_home": 11, "fouls_away": 13, "passes_home": 412,
		"passes_away": 331, "yellow_home": 2, "yellow_away": 3}
	r["player_stats"] = {"p1": {"name": "Zezinho"}, "p2": {"name": "Reis"}, "p3": {"name": "Leandro"}}
	r["events"] = [{"minute": 12, "type": "goal", "team": "home", "player_id": "p1"},
		{"minute": 38, "type": "yellow", "team": "away", "player_id": "p2"},
		{"minute": 51, "type": "goal", "team": "away", "player_id": "p2"},
		{"minute": 83, "type": "goal", "team": "home", "player_id": "p3"}]
	r["user_player"] = {"minutes": 90, "goals": 1, "assists": 1, "rating": 8.4}
	var cfg: Dictionary = {"home_team_id": hid, "away_team_id": aid, "competition_name": "Amistoso", "user_player_id": "p1"}
	return [r, cfg]
