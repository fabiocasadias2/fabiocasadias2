class_name CareerYouth
extends RefCounted
## Categorias de base da Carreira de Jogador (Agente 8): dos 15 aos 17 anos o jogador defende o clube formador no
## campeonato da categoria (Sub-15 / Sub-17 / Sub-20). Os elencos são as bases dos clubes no world
## (CompetitionRunner.youth_squad — mesma fonte de dados), a tabela e os jogos ficam em career.youth.
## Jogos: turno e returno com 8 clubes (14 rodadas, sábados, semanas 5..44). Partidas da base podem ser jogadas em
## 3D (MatchConfig com is_youth) ou simuladas (MatchSimulator).

const TEAMS := 8
const FIRST_WEEK := 5
const ROUND_GAP := 3
const DAY := 5


static func category_for_age(age: int) -> String:
	if age <= 15:
		return "Sub-15"
	if age <= 17:
		return "Sub-17"
	return "Sub-20"


## Clubes do campeonato de base: o clube formador + os 7 mais próximos em força da mesma liga/país.
static func pick_teams(world: Dictionary, club_id: String) -> Array:
	var team: Dictionary = GameData.get_team(club_id)
	var lid: String = str(team.get("league_id", ""))
	var pool: Array = []
	for tid: Variant in world.get("league_teams", {}).get(lid, []):
		if str(tid) != club_id and world["teams"].has(str(tid)):
			pool.append(str(tid))
	if pool.size() < TEAMS - 1:
		for t: Dictionary in GameData.teams_in_country(str(team.get("country_id", ""))):
			var id: String = str(t["id"])
			if id != club_id and not id in pool and world["teams"].has(id):
				pool.append(id)
	var r0: float = float(team.get("youth_rating", 60))
	pool.sort_custom(func(a: String, b: String) -> bool:
		return absf(float(GameData.get_team(a).get("youth_rating", 60)) - r0) < absf(float(GameData.get_team(b).get("youth_rating", 60)) - r0))
	var out: Array = [club_id]
	for i: int in mini(TEAMS - 1, pool.size()):
		out.append(pool[i])
	return out


## Cria a temporada de base do ano (tabela zerada + calendário de turno e returno).
static func new_season(c: Dictionary, world: Dictionary, year: int) -> void:
	var club: String = str(c.get("club_id", ""))
	var teams: Array = pick_teams(world, club)
	var rng: RandomNumberGenerator = RngUtil.make("%s|youth|%d" % [c.get("seed", ""), year])
	teams = [teams[0]] + RngUtil.shuffled(rng, teams.slice(1))
	var n: int = teams.size()
	if n % 2 == 1:
		teams.append("")
		n += 1
	var rounds: Array = []
	var arr: Array = teams.duplicate()
	for r: int in n - 1:
		var pairs: Array = []
		for i: int in n / 2:
			var h: String = str(arr[i])
			var a: String = str(arr[n - 1 - i])
			if r % 2 == 1:
				var t: String = h
				h = a
				a = t
			if h != "" and a != "":
				pairs.append([h, a])
		rounds.append(pairs)
		arr = [arr[0]] + [arr[n - 1]] + arr.slice(1, n - 1)
	var fixtures: Array = []
	var base_abs: int = SeasonCalendar.to_abs(int(world["base_year"]), year, 0)
	var total: int = rounds.size() * 2
	for leg: int in 2:
		for r2: int in rounds.size():
			var idx: int = leg * rounds.size() + r2
			var wk: int = mini(FIRST_WEEK + idx * ROUND_GAP, 50)
			if total > 14:
				wk = mini(FIRST_WEEK + idx * 2, 50)
			for p: Variant in rounds[r2]:
				var pa: Array = p
				var h2: String = str(pa[0]) if leg == 0 else str(pa[1])
				var a2: String = str(pa[1]) if leg == 0 else str(pa[0])
				fixtures.append({"w": base_abs + wk, "d": DAY, "h": h2, "a": a2, "hg": -1, "ag": -1, "r": idx})
	var table: Dictionary = {}
	for t2: Variant in teams:
		if str(t2) != "":
			table[str(t2)] = {"p": 0, "w": 0, "d": 0, "l": 0, "gf": 0, "ga": 0, "pts": 0}
	var age: int = int(CompetitionRunner.get_player(world, str(c.get("player_id", ""))).get("age", 15))
	c["youth"] = {"year": year, "category": category_for_age(age), "teams": teams.filter(func(x: Variant) -> bool: return str(x) != ""),
		"fixtures": fixtures, "table": table, "champion": "", "stats": {"apps": 0, "goals": 0, "assists": 0, "rating_sum": 0.0}}


static func comp_name(c: Dictionary) -> String:
	var y: Dictionary = c.get("youth", {})
	var country: Dictionary = GameData.get_country(str(GameData.get_team(str(c.get("club_id", ""))).get("country_id", "")))
	return "Campeonato %s %s" % [str(y.get("category", "Sub-17")), str(country.get("adjective", "Nacional")).capitalize()]


## Contexto de time de base para o simulador (11 + reservas da base do clube). `user` entra com o status dado.
static func team_ctx(world: Dictionary, tid: String, user: Dictionary = {}, status: String = "") -> Dictionary:
	var squad: Array[Dictionary] = CompetitionRunner.youth_squad(world, tid)
	var others: Array = []
	for p: Dictionary in squad:
		if user.is_empty() or str(p["id"]) != str(user.get("id", "")):
			others.append(p)
	var team: Dictionary = GameData.get_team(tid)
	var lb: Array = CompetitionRunner.pick_lineup(others, "4-3-3")
	var xi: Array = lb[0]
	var bench: Array = lb[1]
	if not user.is_empty() and status != "fora":
		var uid: String = str(user["id"])
		if status == "titular":
			var g: String = Ratings.position_group(str(user.get("position", "MC")))
			var swap: int = -1
			var worst: int = 999
			for i: int in xi.size():
				var q: Dictionary = world["players"].get(str(xi[i]), {})
				if Ratings.position_group(str(q.get("position", ""))) == g and int(q.get("overall", 0)) < worst:
					worst = int(q.get("overall", 0))
					swap = i
			if swap < 0:
				swap = xi.size() - 1
			bench.push_front(xi[swap])
			xi[swap] = uid
		else:
			bench.push_front(uid)
	var players: Array = []
	for pid: Variant in xi + bench.slice(0, 9):
		var pd: Dictionary = world["players"].get(str(pid), {})
		if not pd.is_empty():
			players.append(pd)
	return {"id": tid, "players": players, "formation": "4-3-3", "rating": float(team.get("youth_rating", 55)) * 0.85,
		"is_national": false}


## Registra um resultado na tabela da base.
static func add_result(c: Dictionary, fx: Dictionary, hg: int, ag: int) -> void:
	fx["hg"] = hg
	fx["ag"] = ag
	var table: Dictionary = c["youth"]["table"]
	for side: Array in [[str(fx["h"]), hg, ag], [str(fx["a"]), ag, hg]]:
		var row: Dictionary = table.get(str(side[0]), {})
		if row.is_empty():
			continue
		row["p"] = int(row["p"]) + 1
		row["gf"] = int(row["gf"]) + int(side[1])
		row["ga"] = int(row["ga"]) + int(side[2])
		if int(side[1]) > int(side[2]):
			row["w"] = int(row["w"]) + 1
			row["pts"] = int(row["pts"]) + 3
		elif int(side[1]) == int(side[2]):
			row["d"] = int(row["d"]) + 1
			row["pts"] = int(row["pts"]) + 1
		else:
			row["l"] = int(row["l"]) + 1


## Tabela ordenada: [{team_id, team_name, p, w, d, l, gf, ga, pts}].
static func standings(c: Dictionary) -> Array:
	var table: Dictionary = c.get("youth", {}).get("table", {})
	var rows: Array = []
	for tid: Variant in table:
		var r: Dictionary = (table[tid] as Dictionary).duplicate()
		r["team_id"] = str(tid)
		r["team_name"] = CompetitionRunner.team_name(str(tid))
		rows.append(r)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["pts"]) != int(b["pts"]):
			return int(a["pts"]) > int(b["pts"])
		var da: int = int(a["gf"]) - int(a["ga"])
		var db: int = int(b["gf"]) - int(b["ga"])
		if da != db:
			return da > db
		return int(a["gf"]) > int(b["gf"]))
	return rows


## Simula os jogos da base de uma semana que NÃO envolvem o usuário (os dele são tratados pela carreira).
static func simulate_others(c: Dictionary, world: Dictionary, abs_week: int) -> void:
	var y: Dictionary = c.get("youth", {})
	var club: String = str(c.get("club_id", ""))
	for i: int in (y.get("fixtures", []) as Array).size():
		var fx: Dictionary = y["fixtures"][i]
		if int(fx["w"]) != abs_week or int(fx["hg"]) >= 0 or str(fx["h"]) == club or str(fx["a"]) == club:
			continue
		var rng: RandomNumberGenerator = RngUtil.make("%s|yfx|%d|%d" % [c.get("seed", ""), int(y.get("year", 0)), i])
		var r: Dictionary = MatchSimulator.simulate(team_ctx(world, str(fx["h"])), team_ctx(world, str(fx["a"])), rng, {"events": "key"})
		add_result(c, fx, int(r["home_goals"]), int(r["away_goals"]))


## Fecha a temporada da base se todos os jogos foram disputados (define o campeão). true se acabou agora.
static func check_finished(c: Dictionary) -> bool:
	var y: Dictionary = c.get("youth", {})
	if y.is_empty() or str(y.get("champion", "")) != "":
		return false
	for fx: Variant in y.get("fixtures", []):
		if int((fx as Dictionary)["hg"]) < 0:
			return false
	var st: Array = standings(c)
	if st.is_empty():
		return false
	y["champion"] = str((st[0] as Dictionary)["team_id"])
	return true
