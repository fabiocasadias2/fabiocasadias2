class_name YouthAcademy
extends RefCounted
## Categorias de base do técnico (Etapa 9A): olheiros, descoberta de promessas, desenvolvimento e promoção.
## Fonte única: os jogadores da base são `world.teams[clube].youth` (CompetitionRunner.youth_squad) e os olheiros
## `world.scouts[clube]` (CompetitionRunner.team_scouts). Estado leve em `career.youth`:
##   {assignments:{scout_id: país}, prospects:[promessa], promoted:{ano: n}, seq}
## Promessa = relatório do olheiro (ainda NÃO é jogador do world): {id, name, age, nationality, position,
##   est_overall [min,max], est_potential [min,max], seed, found_week, expires}. Ao assinar (`sign_prospect`) vira um
##   jogador real da base (SquadGenerator.generate_player com a mesma seed) — antes disso não existe no mundo.
##
## Fórmulas:
##   descoberta/semana por olheiro: 6 % + julgamento de potencial·0,4 %; talento ~ youth_rating do clube e Formador.
##   faixa estimada = valor real ± (21 − julgamento)/2.
##   desenvolvimento semanal da base: XP = 18 · (0,7 + youth_rating/200) · (1 + Formador) → atributos recomendados.
##   virada do ano (semana 0): 4 jovens novos entram (15–16 anos); quem tem 19+ e não foi promovido é dispensado.

const PROSPECT_KEEP := 8


static func state(c: Dictionary) -> Dictionary:
	if not c.has("youth") or not (c["youth"] is Dictionary):
		c["youth"] = {}
	var y: Dictionary = c["youth"]
	if not y.has("assignments") or not (y["assignments"] is Dictionary):
		y["assignments"] = {}
	if not y.has("prospects"):
		y["prospects"] = []
	if not y.has("promoted"):
		y["promoted"] = {}
	if not y.has("seq"):
		y["seq"] = 0
	return y


static func players(world: Dictionary, tid: String) -> Array[Dictionary]:
	return CompetitionRunner.youth_squad(world, tid)


static func scouts(world: Dictionary, tid: String) -> Array:
	return CompetitionRunner.team_scouts(world, tid)


## Envia um olheiro para observar um país (vazio = país do clube).
static func assign_scout(c: Dictionary, scout_id: String, country_id: String) -> void:
	(state(c)["assignments"] as Dictionary)[scout_id] = country_id


static func promoted_in(c: Dictionary, year: int) -> int:
	return int((state(c)["promoted"] as Dictionary).get(str(year), 0))


## Semana da base: desenvolvimento, olheiros descobrindo promessas e validade dos relatórios.
static func weekly(world: Dictionary, c: Dictionary, tid: String, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var ys: Dictionary = state(c)
	var team: Dictionary = GameData.get_team(tid)
	var yr: float = float(team.get("youth_rating", 60))
	var form_b: float = ManagerProgression.bonus(c, "youth")
	for p: Dictionary in players(world, tid):
		var xp: int = roundi(18.0 * (0.7 + yr / 200.0) * (1.0 + form_b) * Personality.training_factor(p))
		Progression.add_xp(p, xp)
		var recs: Array[String] = Progression.recommended_upgrades(p, 2)
		for a: String in recs:
			if not Progression.upgrade(p, a):
				break
	# relatórios vencidos
	var aw: int = int(world["abs_week"])
	var keep: Array = []
	for pr: Variant in ys["prospects"]:
		if int((pr as Dictionary).get("expires", 0)) >= aw:
			keep.append(pr)
	ys["prospects"] = keep
	# olheiros
	for s: Variant in scouts(world, tid):
		var sd: Dictionary = s
		if (ys["prospects"] as Array).size() >= PROSPECT_KEEP:
			break
		var jp: int = int(sd.get("judging_potential", 10))
		if rng.randf() > 0.06 + float(jp) * 0.004:
			continue
		var country: String = str((ys["assignments"] as Dictionary).get(str(sd["id"]), team.get("country_id", "BRA")))
		var pr2: Dictionary = _make_prospect(world, c, tid, sd, country, rng)
		(ys["prospects"] as Array).append(pr2)
		out.append(CareerEvents.record(c, "prospect_found", {"name": pr2["name"], "age": pr2["age"], "nationality": country,
			"position": pr2["position"], "team": tid, "scout": str(sd.get("name", ""))}, [tid]))
	return out


static func _make_prospect(world: Dictionary, c: Dictionary, tid: String, scout: Dictionary, country: String,
		rng: RandomNumberGenerator) -> Dictionary:
	var ys: Dictionary = state(c)
	ys["seq"] = int(ys["seq"]) + 1
	var seed: String = "%s|prospect|%s|%d" % [world["seed"], tid, int(ys["seq"])]
	var p: Dictionary = _generate(world, tid, seed, country, c)
	var jp: int = int(scout.get("judging_potential", 10))
	var ja: int = int(scout.get("judging_ability", 10))
	var err_p: int = maxi((21 - jp) / 2, 1)
	var err_a: int = maxi((21 - ja) / 2, 1)
	return {"id": "PR%d" % int(ys["seq"]), "seed": seed, "nationality": country, "name": p["display_name"], "age": p["age"],
		"position": p["position"], "est_overall": [int(p["overall"]) - err_a, int(p["overall"]) + err_a],
		"est_potential": [int(p["potential"]) - err_p, mini(int(p["potential"]) + err_p, 95)],
		"found_week": int(world["abs_week"]), "expires": int(world["abs_week"]) + 10, "scout": str(scout.get("name", ""))}


static func _generate(world: Dictionary, tid: String, seed: String, country: String, c: Dictionary) -> Dictionary:
	var rng: RandomNumberGenerator = RngUtil.make(seed)
	var team: Dictionary = GameData.get_team(tid)
	var yr: float = float(team.get("youth_rating", 60))
	var age: int = rng.randi_range(15, 17)
	var positions: Array[String] = ["GOL", "ZAG", "LD", "LE", "VOL", "MC", "MEI", "PD", "PE", "CA"]
	var talent: float = clampf(rng.randf() * 0.85 + (yr - 55.0) / 120.0 + ManagerProgression.bonus(c, "youth") * 0.15, 0.0, 1.0)
	var lg: Dictionary = GameData.get_league(str(world["teams"].get(tid, {}).get("league_id", "")))
	var p: Dictionary = SquadGenerator.generate_player(rng, {
		"id": "%s-Y%s" % [tid, RngUtil.short_id(seed)], "position": positions[rng.randi_range(0, positions.size() - 1)],
		"overall": roundi(rng.randfn(38.0 + yr * 0.16 + float(age - 15) * 3.0, 4.0)), "age": age, "nationality": country,
		"team_id": tid, "year": CompetitionRunner.current_year(world), "talent": talent,
		"league_prestige": int(lg.get("prestige", 2)), "wage_factor": float(lg.get("wage_factor", 0.3)) * 0.3,
		"team_prestige": int(team.get("prestige", 2)), "contract_years": 3})
	return p


## Assina a promessa: vira jogador real da base do clube. {ok, reason, pid}
static func sign_prospect(world: Dictionary, c: Dictionary, tid: String, prospect_id: String) -> Dictionary:
	var ys: Dictionary = state(c)
	var found: Dictionary = {}
	for pr: Variant in ys["prospects"]:
		if str((pr as Dictionary)["id"]) == prospect_id:
			found = pr
	if found.is_empty():
		return {"ok": false, "reason": "Relatório não encontrado"}
	if (world["teams"][tid]["youth"] as Array).size() >= 24:
		return {"ok": false, "reason": "A base está cheia (24)"}
	var p: Dictionary = _generate(world, tid, str(found["seed"]), str(found["nationality"]), c)
	if world["players"].has(str(p["id"])):
		return {"ok": false, "reason": "Jogador já contratado"}
	p["youth"] = true
	p["number"] = 0
	p["team_id"] = tid
	world["players"][p["id"]] = p
	(world["teams"][tid]["youth"] as Array).append(str(p["id"]))
	(ys["prospects"] as Array).erase(found)
	ClubFinance.post(world, tid, "base", -Ratings.round_money(float(p.get("value", 50000)) * 0.15 + 5000.0),
		"Contratação para a base: %s" % p["display_name"], true)
	CareerEvents.record(c, "prospect_signed", {"pid": p["id"], "name": p["display_name"], "team": tid}, [tid], [p["id"]])
	return {"ok": true, "reason": "", "pid": str(p["id"])}


## Promove um jogador da base para o elenco profissional. {ok, reason}
static func promote(world: Dictionary, c: Dictionary, tid: String, pid: String) -> Dictionary:
	var t: Dictionary = world["teams"][tid]
	var p: Dictionary = world["players"].get(pid, {})
	if p.is_empty() or not pid in t["youth"]:
		return {"ok": false, "reason": "Jogador não está na base"}
	if (t["squad"] as Array).size() >= SquadManager.MAX_SQUAD:
		return {"ok": false, "reason": "Elenco cheio (%d)" % SquadManager.MAX_SQUAD}
	if int(p.get("age", 15)) < 16:
		return {"ok": false, "reason": "Muito novo para o profissional (mínimo 16 anos)"}
	(t["youth"] as Array).erase(pid)
	p["youth"] = false
	p["from_youth"] = true
	p["number"] = 0
	var lg: Dictionary = GameData.get_league(str(t.get("league_id", "")))
	p["wage"] = Ratings.wage(int(p.get("overall", 50)), int(p.get("age", 17)), float(lg.get("wage_factor", 0.3)),
		int(GameData.get_team(tid).get("prestige", 2)))
	p["contract_until"] = CompetitionRunner.current_year(world) + 3
	CompetitionRunner.add_player(world, p, tid)
	var ys: Dictionary = state(c)
	var yk: String = str(CompetitionRunner.current_year(world))
	(ys["promoted"] as Dictionary)[yk] = int((ys["promoted"] as Dictionary).get(yk, 0)) + 1
	ManagerProgression.add_xp(c, 25, "base")
	CareerEvents.record(c, "youth_promoted", {"pid": pid, "name": p["display_name"], "team": tid, "overall": int(p.get("overall", 0)),
		"potential": int(p.get("potential", 0))}, [tid], [pid])
	return {"ok": true, "reason": ""}


## Virada do ano na base: entram jovens novos, saem os que passaram da idade sem promoção.
static func new_year(world: Dictionary, c: Dictionary, tid: String) -> Dictionary:
	var t: Dictionary = world["teams"][tid]
	var y: int = CompetitionRunner.current_year(world)
	var released: int = 0
	for pid: Variant in (t["youth"] as Array).duplicate():
		var p: Dictionary = world["players"].get(str(pid), {})
		if p.is_empty():
			(t["youth"] as Array).erase(pid)
			continue
		if int(p.get("age", 15)) >= 20:
			(t["youth"] as Array).erase(pid)
			CompetitionRunner.remove_player(world, str(pid))
			released += 1
	var gen: Array[Dictionary] = SquadGenerator.generate_youth(GameData.get_team(tid), y, 4, str(world["seed"]), "N")
	var added: int = 0
	for p2: Dictionary in gen:
		if world["players"].has(str(p2["id"])) or (t["youth"] as Array).size() >= 24:
			continue
		p2["age"] = mini(int(p2["age"]), 16)
		p2["birth_year"] = y - int(p2["age"])
		world["players"][p2["id"]] = p2
		(t["youth"] as Array).append(str(p2["id"]))
		added += 1
	return {"added": added, "released": released}
