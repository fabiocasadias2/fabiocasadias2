class_name CareerNational
extends RefCounted
## Seleção nacional na Carreira de Jogador (Agente 8).
## - Principal: usa as convocações do world (CompetitionRunner.call_up / is_called_up). A carreira decide, por
##   desempenho e reputação, se o usuário é FORÇADO na lista (`world.nations[cid].force`) antes da semana FIFA; o
##   resto (eliminatórias, Copa, torneios continentais, amistosos) vem do calendário do world.
## - Base (Sub-17 / Sub-20): convocações próprias da carreira nas datas FIFA, com jogos (amistosos e torneio
##   continental da categoria) contra seleções da mesma confederação; elencos de base gerados de forma
##   determinística (SquadGenerator.generate_youth) só para a partida — não entram no world.

const YOUTH_TOURNAMENTS: Dictionary = {"CONMEBOL": "Sul-Americano", "UEFA": "Europeu", "CONCACAF": "Pré-Mundial da CONCACAF",
	"AFC": "Copa da Ásia", "CAF": "Copa Africana"}


static func level_for_age(age: int) -> String:
	if age <= 17:
		return "Sub-17"
	if age <= 20:
		return "Sub-20"
	return ""


## Overall mínimo para a convocação da base (cresce com a idade e com a força do país).
static func youth_threshold(country_id: String, age: int) -> int:
	var r: float = float(GameData.get_country(country_id).get("national_team_rating", 70))
	return roundi(47.0 + float(age - 15) * 4.0 + (r - 70.0) * 0.35)


## Merece a convocação da base? (overall/forma/nota média na base ou reputação)
static func youth_deserves(c: Dictionary, p: Dictionary) -> bool:
	var age: int = int(p.get("age", 15))
	if level_for_age(age) == "":
		return false
	var need: int = youth_threshold(str(p.get("nationality", "")), age)
	var ovr: int = int(p.get("overall", 40))
	var avg: float = PlayerCareer.season_avg(c)
	if ovr >= need and int(p.get("form", 60)) >= 55:
		return true
	return ovr >= need - 3 and avg >= 7.2 or float(c.get("reputation", 0)) >= 35.0


## Merece a seleção principal? Compara com os convocados do mesmo setor.
static func senior_deserves(c: Dictionary, world: Dictionary, p: Dictionary) -> bool:
	var cid: String = str(p.get("nationality", ""))
	var n: Dictionary = world.get("nations", {}).get(cid, {})
	if n.is_empty() or int(p.get("age", 15)) < 17:
		return false
	var g: String = Ratings.position_group(str(p.get("position", "MC")))
	var vals: Array[int] = []
	for pid: Variant in n.get("squad", []):
		if str(pid) == str(p["id"]):
			continue
		var q: Dictionary = world["players"].get(str(pid), {})
		if Ratings.position_group(str(q.get("position", ""))) == g:
			vals.append(int(q.get("overall", 0)))
	vals.sort()
	var worst: int = vals[0] if not vals.is_empty() else int(float(n.get("rating", 70)) - 6.0)
	var rep: float = float(c.get("reputation", 0))
	return (int(p.get("overall", 0)) >= worst - 1 and int(p.get("form", 60)) >= 66) or rep >= 72.0


## Antes de avançar o world: força/retira o usuário da próxima convocação principal conforme o merecimento.
static func update_senior_force(c: Dictionary, world: Dictionary, p: Dictionary) -> void:
	var cid: String = str(p.get("nationality", ""))
	var n: Dictionary = world.get("nations", {}).get(cid, {})
	if n.is_empty():
		return
	var force: Array = n.get("force", [])
	var pid: String = str(p["id"])
	var ok: bool = str(c.get("phase", "")) != "retired" and senior_deserves(c, world, p)
	if ok and not pid in force:
		force.append(pid)
	elif not ok and pid in force:
		force.erase(pid)
	n["force"] = force


## Nas datas FIFA: decide a convocação da base e cria os jogos da semana (2 jogos: qui e dom). Retorna true se convocou.
static func youth_call_up(c: Dictionary, world: Dictionary, p: Dictionary, abs_week: int) -> bool:
	var nat: Dictionary = c.get("national", {})
	var wk: int = SeasonCalendar.week_of_year(abs_week)
	if not wk in SeasonCalendar.FIFA_WEEKS or int(nat.get("youth_week", -1)) == abs_week:
		return false
	nat["youth_week"] = abs_week
	var level: String = level_for_age(int(p.get("age", 15)))
	if level == "" or CompetitionRunner.is_called_up(world, str(p["id"])) or not youth_deserves(c, p):
		nat["youth_called"] = false
		return false
	nat["youth_called"] = true
	nat["level"] = level
	var cid: String = str(p.get("nationality", ""))
	var conf: String = str(GameData.get_country(cid).get("confederation", "CONMEBOL"))
	var rivals: Array = []
	for cc: Dictionary in GameData.countries_in_confederation(conf):
		if str(cc["id"]) != cid:
			rivals.append(str(cc["id"]))
	if rivals.is_empty():
		for cc2: Dictionary in GameData.countries():
			if str(cc2["id"]) != cid:
				rivals.append(str(cc2["id"]))
	var rng: RandomNumberGenerator = RngUtil.make("%s|ynat|%d" % [c.get("seed", ""), abs_week])
	var tourn: bool = wk >= 36
	var cname: String = ("%s %s" % [YOUTH_TOURNAMENTS.get(conf, "Torneio Continental"), level]) if tourn else ("Amistoso %s" % level)
	var fx: Array = nat.get("fixtures", [])
	for i: int in 2:
		var opp: String = str(rivals[rng.randi_range(0, rivals.size() - 1)])
		var home: bool = rng.randf() < 0.5
		fx.append({"id": "N%d_%d" % [abs_week, i], "w": abs_week, "d": 3 if i == 0 else 6, "h": cid if home else opp,
			"a": opp if home else cid, "hg": -1, "ag": -1, "comp": cname, "level": level})
	while fx.size() > 30:
		fx.pop_front()
	nat["fixtures"] = fx
	c["national"] = nat
	return true


## Contexto de seleção de base para o simulador (elenco gerado; o usuário entra com o status dado).
static func youth_ctx(c: Dictionary, world: Dictionary, cid: String, level: String, user: Dictionary = {}, status: String = "") -> Dictionary:
	var r: float = float(GameData.get_country(cid).get("national_team_rating", 70))
	var age_cap: int = 17 if level == "Sub-17" else 20
	var fake: Dictionary = {"id": "%s_%s" % [cid, level.replace("-", "")], "country_id": cid, "rating": r - 12.0,
		"youth_rating": clampf(r - 2.0 + float(age_cap - 17) * 3.0, 40.0, 95.0), "prestige": 3}
	var gen: Array[Dictionary] = SquadGenerator.generate_youth(fake, CompetitionRunner.current_year(world), 18,
		str(world.get("seed", "")), level.replace("-", ""))
	var others: Array = []
	for p: Dictionary in gen:
		p["age"] = mini(int(p["age"]), age_cap)
		p["nationality"] = cid
		others.append(p)
	var lb: Array = CompetitionRunner.pick_lineup(others, "4-3-3")
	var by_id: Dictionary = {}
	for p2: Variant in others:
		by_id[str((p2 as Dictionary)["id"])] = p2
	var xi: Array = []
	var bench: Array = []
	for pid: Variant in lb[0]:
		xi.append(by_id[pid])
	for pid2: Variant in lb[1]:
		bench.append(by_id[pid2])
	if not user.is_empty() and status != "fora":
		if status == "titular":
			var g: String = Ratings.position_group(str(user.get("position", "MC")))
			var k: int = xi.size() - 1
			for i: int in xi.size():
				if Ratings.position_group(str((xi[i] as Dictionary).get("position", ""))) == g:
					k = i
			bench.push_front(xi[k])
			xi[k] = user
		else:
			bench.push_front(user)
	return {"id": cid, "players": xi + bench.slice(0, 9), "formation": "4-3-3", "rating": r - 10.0, "is_national": true}


static func pending_youth_fixtures(c: Dictionary, abs_week: int) -> Array:
	var out: Array = []
	for f: Variant in c.get("national", {}).get("fixtures", []):
		var fx: Dictionary = f
		if int(fx["w"]) == abs_week and int(fx["hg"]) < 0:
			out.append(fx)
	return out
