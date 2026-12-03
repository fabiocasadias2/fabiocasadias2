class_name MatchStats
extends RefCounted
## Estatísticas da partida (Agente 5): por time e por jogador, posse, eventos com minuto e notas 0–10
## calculadas pelo desempenho real (gols, assistências, finalizações, passes, desarmes, defesas, cartões,
## gols sofridos, resultado, minutos jogados).

const TEAM_KEYS: Array[String] = ["goals", "shots", "shots_on_target", "passes", "passes_completed", "tackles",
	"interceptions", "fouls", "corners", "offsides", "saves", "yellow", "red", "goal_kicks", "throw_ins", "subs", "handballs"]
const PLAYER_KEYS: Array[String] = ["goals", "own_goals", "assists", "shots", "shots_on_target", "passes",
	"passes_completed", "tackles", "tackles_failed", "interceptions", "dribbles", "fouls", "fouled", "saves",
	"goals_conceded", "yellow", "red", "offsides", "touches", "blocks", "key_passes", "handballs"]

var team: Dictionary = {"home": {}, "away": {}}
var players: Dictionary = {}      # pid -> {stats..., side, name, position, minutes_on, minutes_off}
var possession_time: Dictionary = {"home": 0.0, "away": 0.0}
var events: Array[Dictionary] = []


func _init() -> void:
	for s: String in ["home", "away"]:
		for k: String in TEAM_KEYS:
			team[s][k] = 0


func register(fb: Footballer, minute_on: float) -> void:
	if players.has(fb.pid):
		players[fb.pid]["minutes_on"] = minute_on
		players[fb.pid]["minutes_off"] = -1.0
		return
	var d: Dictionary = {"side": fb.side, "name": fb.display_name, "position": fb.role, "minutes_on": minute_on,
		"minutes_off": -1.0, "overall": fb.overall}
	for k: String in PLAYER_KEYS:
		d[k] = 0
	players[fb.pid] = d


func add_team(side: String, key: String, n: int) -> void:
	if team.has(side):
		team[side][key] = int(team[side].get(key, 0)) + n


func add_player(fb: Footballer, key: String, n: int) -> void:
	if fb == null or not players.has(fb.pid):
		return
	players[fb.pid][key] = int(players[fb.pid].get(key, 0)) + n
	if key in ["shots", "shots_on_target", "passes", "passes_completed", "tackles", "interceptions", "saves", "yellow", "red"]:
		add_team(fb.side, key, n)


func set_off(pid: String, minute: float) -> void:
	if players.has(pid):
		players[pid]["minutes_off"] = minute


func possession_pct(side: String) -> float:
	var tot: float = possession_time["home"] + possession_time["away"]
	if tot <= 0.0:
		return 50.0
	return possession_time[side] / tot * 100.0


func minutes_played(pid: String, final_minute: float) -> float:
	var d: Dictionary = players.get(pid, {})
	if d.is_empty():
		return 0.0
	var off: float = float(d["minutes_off"])
	if off < 0.0:
		off = final_minute
	return maxf(0.0, off - float(d["minutes_on"]))


## Nota 0–10 pelo desempenho.
func rating(pid: String, goals_for: int, goals_against: int, final_minute: float) -> float:
	var d: Dictionary = players.get(pid, {})
	if d.is_empty():
		return 6.0
	var r: float = 6.0
	r += int(d["goals"]) * 1.0 + int(d["assists"]) * 0.6 - int(d["own_goals"]) * 0.9
	r += int(d["shots_on_target"]) * 0.12 + (int(d["shots"]) - int(d["shots_on_target"])) * -0.03
	r += int(d["passes_completed"]) * 0.025 - (int(d["passes"]) - int(d["passes_completed"])) * 0.05
	r += int(d["key_passes"]) * 0.15
	r += int(d["tackles"]) * 0.14 - int(d["tackles_failed"]) * 0.03 + int(d["interceptions"]) * 0.1
	r += int(d["dribbles"]) * 0.07 + int(d["blocks"]) * 0.1
	r += int(d["saves"]) * 0.35
	r -= int(d["fouls"]) * 0.06 + int(d["yellow"]) * 0.35 + int(d["red"]) * 1.5 + int(d["offsides"]) * 0.05
	var pos: String = str(d["position"])
	var grp: String = Ratings.position_group(pos)
	if grp == "GK":
		r -= goals_against * 0.4
		if goals_against == 0:
			r += 0.6
	elif grp == "DEF":
		r -= goals_against * 0.18
		if goals_against == 0:
			r += 0.35
	if goals_for > goals_against:
		r += 0.3
	elif goals_for < goals_against:
		r -= 0.3
	var mins: float = minutes_played(pid, final_minute)
	var w: float = clampf(mins / 60.0, 0.25, 1.0)
	r = 6.0 + (r - 6.0) * (0.6 + 0.4 * w)
	return snappedf(clampf(r, 3.0, 10.0), 0.1)
