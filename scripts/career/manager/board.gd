class_name Board
extends RefCounted
## Diretoria (Etapa 9A): metas da temporada pelo prestígio/força do clube, confiança da diretoria e humor da torcida,
## reuniões/avaliações, renovação do contrato do técnico, demissão e propostas de outros clubes (pela reputação).
## Estado em `career.board`:
##   {confidence 0..100, fans 0..100, goals:[meta], season_inst (edição da liga avaliada), season_label,
##    warnings, last_meeting_week, ultimatum (bool), contract_offer {until, wage} | {}, history:[avaliações]}
## Meta: {id, kind "league_pos"|"promotion"|"avoid_relegation"|"cup_round"|"finance"|"youth", target, text, weight,
##   primary (bool), status "andamento"|"cumprida"|"falhou"}
##
## Fórmulas:
##   posição esperada = ranking da força (rating) do clube na liga; meta = esperada − folga (prestígio 5: −1, 4: 0,
##     ≤3: +1..+3); clube da 2ª divisão com força de top-4 → meta "subir"; clube fraco da 1ª → "não cair".
##   pós-jogo: confiança += (pontos − pontos esperados)·2,2 (clássico ×1,6; torcida ×1,8 no clássico);
##     pontos esperados = 3·P(vitória) + P(empate) pelo rating (±mando).
##   a cada 4 semanas (reunião): posição atual vs meta (projeção) ±3; saldo negativo −2; folha acima do limite −2.
##   confiança < 30 → advertência (ultimato); < 15 com ultimato → DEMISSÃO; fim da temporada: meta principal falhou
##     e confiança < 45 → demissão; cumpriu → +12 e oferta de renovação se o contrato termina em ≤ 1 ano.
##   Propostas de emprego: clubes cujo técnico da IA foi demitido; aceitam se reputação ≥ 18 + 12·(prestígio − 1).

const START_CONFIDENCE := 60.0
const START_FANS := 60.0


static func state(c: Dictionary) -> Dictionary:
	if not c.has("board") or not (c["board"] is Dictionary):
		c["board"] = {}
	var b: Dictionary = c["board"]
	var defaults: Dictionary = {"confidence": START_CONFIDENCE, "fans": START_FANS, "goals": [], "season_inst": "",
		"season_label": "", "warnings": 0, "last_meeting_week": -99, "ultimatum": false, "contract_offer": {}, "history": [],
		"evaluated": []}
	for k: Variant in defaults:
		if not b.has(k):
			b[k] = defaults[k]
	return b


static func _league_id(world: Dictionary, tid: String) -> String:
	return str(world["teams"].get(tid, {}).get("league_id", ""))


## Posição esperada do clube na liga pela força (1 = favorito).
static func expected_position(world: Dictionary, tid: String) -> Dictionary:
	var lid: String = _league_id(world, tid)
	var teams: Array = (world["league_teams"].get(lid, []) as Array).duplicate()
	if teams.is_empty():
		return {"pos": 1, "teams": 1}
	teams.sort_custom(func(a: Variant, b: Variant) -> bool:
		return CompetitionRunner.rating_of(world, str(a)) > CompetitionRunner.rating_of(world, str(b)))
	return {"pos": teams.find(tid) + 1, "teams": teams.size()}


## Define as metas da nova temporada.
static func set_goals(world: Dictionary, c: Dictionary, tid: String) -> Array:
	var b: Dictionary = state(c)
	var team: Dictionary = GameData.get_team(tid)
	var pr: int = int(team.get("prestige", 2))
	var lid: String = _league_id(world, tid)
	var league: Dictionary = GameData.get_league(lid)
	var exp: Dictionary = expected_position(world, tid)
	var pos: int = int(exp["pos"])
	var n: int = int(exp["teams"])
	var slack: int = {5: -1, 4: 0, 3: 1, 2: 2, 1: 3}.get(pr, 1)
	var goals: Array = []
	var promo: int = int(GameData.get_league(lid).get("promotion", 0))
	var releg: int = int(league.get("relegation", 0))
	if promo > 0 and pos <= promo + 1 and int(league.get("tier", 1)) > 1:
		goals.append({"id": "g1", "kind": "promotion", "target": promo, "text": "Conquistar o acesso (top %d)" % promo,
			"weight": 3, "primary": true, "status": "andamento"})
	elif releg > 0 and pos > n - releg - 3:
		goals.append({"id": "g1", "kind": "avoid_relegation", "target": n - releg, "text": "Evitar o rebaixamento",
			"weight": 3, "primary": true, "status": "andamento"})
	else:
		var target: int = clampi(pos + slack, 1, n)
		var txt: String = "Ser campeão da liga" if target == 1 else "Terminar a liga entre os %d primeiros" % target
		goals.append({"id": "g1", "kind": "league_pos", "target": target, "text": txt, "weight": 3, "primary": true,
			"status": "andamento"})
	if pr >= 4:
		goals.append({"id": "g2", "kind": "cup_round", "target": 8 if pr == 4 else 4,
			"text": "Chegar às %s em uma copa" % ("quartas de final" if pr == 4 else "semifinais"), "weight": 1, "primary": false,
			"status": "andamento"})
	goals.append({"id": "g3", "kind": "finance", "target": 0, "text": "Terminar a temporada com saldo positivo", "weight": 1,
		"primary": false, "status": "andamento"})
	if int(team.get("youth_rating", 60)) >= 70 or pr <= 2:
		goals.append({"id": "g4", "kind": "youth", "target": 1, "text": "Promover pelo menos 1 jovem da base", "weight": 1,
			"primary": false, "status": "andamento"})
	b["goals"] = goals
	b["ultimatum"] = false
	b["warnings"] = 0
	var texts: Array = []
	for g: Variant in goals:
		texts.append(str((g as Dictionary)["text"]))
	CareerEvents.record(c, "board_goals", {"team": tid, "goals": texts}, [tid])
	return goals


## Pontos esperados de um jogo (0..3) pela diferença de força e mando.
static func expected_points(diff: float, home: bool, neutral: bool) -> float:
	var d: float = diff + (0.0 if neutral else (3.0 if home else -3.0))
	var pw: float = clampf(0.36 + d * 0.025, 0.05, 0.9)
	var pd: float = clampf(0.27 - absf(d) * 0.006, 0.08, 0.3)
	return 3.0 * pw + pd


## Reação ao resultado de um jogo do técnico.
static func on_match(c: Dictionary, outcome: String, diff: float, home: bool, neutral: bool, rival: bool, knockout_out: bool) -> void:
	var b: Dictionary = state(c)
	var pts: float = {"V": 3.0, "E": 1.0, "D": 0.0}.get(outcome, 0.0)
	var delta: float = (pts - expected_points(diff, home, neutral)) * 2.2
	if rival:
		delta *= 1.6
	if knockout_out:
		delta -= 3.0
	b["confidence"] = clampf(float(b["confidence"]) + delta, 0.0, 100.0)
	b["fans"] = clampf(float(b["fans"]) + delta * (1.8 if rival else 1.2), 0.0, 100.0)


## Projeção da posição na liga (posição atual, ajustada pelo nº de jogos).
static func league_status(world: Dictionary, tid: String) -> Dictionary:
	var lid: String = _league_id(world, tid)
	var inst: String = CompetitionRunner.edition_id(world, lid)
	var comp: Dictionary = CompetitionRunner.get_competition(world, inst)
	if comp.is_empty() or str(comp.get("status", "")) != "running":
		return {}
	var rows: Array = []
	var groups: int = 1
	var si: int = int(comp["stage_index"])
	var st: Dictionary = comp["stages"][si] if si < (comp["stages"] as Array).size() else {}
	if not st.is_empty() and str(st.get("type", "")) != "knockout":
		groups = (st.get("groups", []) as Array).size()
	for g: int in maxi(groups, 1):
		var r: Array = CompetitionRunner.standings(world, inst, g)
		for row: Variant in r:
			if str((row as Dictionary)["team_id"]) == tid:
				rows = r
	for i: int in rows.size():
		if str((rows[i] as Dictionary)["team_id"]) == tid:
			return {"inst": inst, "pos": i + 1, "teams": rows.size(), "played": int((rows[i] as Dictionary).get("played", 0)),
				"points": int((rows[i] as Dictionary).get("points", 0))}
	return {}


## Reunião periódica (a cada 4 semanas): compara a campanha com as metas e as finanças. Retorna o veredito.
static func meeting(world: Dictionary, c: Dictionary, tid: String) -> String:
	var b: Dictionary = state(c)
	var aw: int = int(world["abs_week"])
	if aw - int(b["last_meeting_week"]) < 4:
		return ""
	b["last_meeting_week"] = aw
	var verdict: String = "neutra"
	var ls: Dictionary = league_status(world, tid)
	var primary: Dictionary = {}
	for g: Variant in b["goals"]:
		if bool((g as Dictionary).get("primary", false)):
			primary = g
	if not ls.is_empty() and int(ls["played"]) >= 4 and not primary.is_empty():
		var pos: int = int(ls["pos"])
		var target: int = int(primary["target"])
		var ok: bool = true
		match str(primary["kind"]):
			"league_pos", "promotion":
				ok = pos <= target + 2
				if pos <= target:
					b["confidence"] = clampf(float(b["confidence"]) + 2.0, 0.0, 100.0)
					verdict = "satisfeita"
			"avoid_relegation":
				ok = pos <= target
		if not ok:
			b["confidence"] = clampf(float(b["confidence"]) - 3.0, 0.0, 100.0)
			verdict = "preocupada"
	var fin: Dictionary = ClubFinance.ensure(world, tid)
	if int(fin["balance"]) < 0:
		b["confidence"] = clampf(float(b["confidence"]) - 2.0, 0.0, 100.0)
		verdict = "preocupada"
	if ClubFinance.wage_bill(world, tid) > int(fin["wage_budget"]) * 11 / 10:
		b["confidence"] = clampf(float(b["confidence"]) - 2.0, 0.0, 100.0)
	CareerEvents.record(c, "board_meeting", {"team": tid, "confidence": roundi(float(b["confidence"])), "verdict": verdict}, [tid])
	if float(b["confidence"]) < 30.0 and not bool(b["ultimatum"]):
		b["ultimatum"] = true
		b["warnings"] = int(b["warnings"]) + 1
		CareerEvents.record(c, "board_warning", {"team": tid, "confidence": roundi(float(b["confidence"]))}, [tid])
	elif float(b["confidence"]) >= 40.0:
		b["ultimatum"] = false
	return verdict


## Demissão imediata? (ultimato não cumprido)
static func should_sack(c: Dictionary) -> bool:
	var b: Dictionary = state(c)
	return bool(b["ultimatum"]) and float(b["confidence"]) < 15.0


## Avaliação de fim de temporada. `final_pos`/`teams` da liga, `promoted`/`relegated`, `best_ko` = menor número de
## vagas alcançado num mata-mata de copa (8 = quartas...), `youth_promoted` na temporada, `trophies`.
## Retorna {sacked: bool, goals:[{text, ok}], score}.
static func season_review(world: Dictionary, c: Dictionary, tid: String, final_pos: int, teams: int, promoted: bool,
		relegated: bool, best_ko: int, youth_promoted: int, trophies: int) -> Dictionary:
	var b: Dictionary = state(c)
	var res: Array = []
	var primary_ok: bool = true
	var score: float = 0.0
	for g: Variant in b["goals"]:
		var gd: Dictionary = g
		var ok: bool = false
		match str(gd["kind"]):
			"league_pos":
				ok = final_pos > 0 and final_pos <= int(gd["target"])
			"promotion":
				ok = promoted
			"avoid_relegation":
				ok = not relegated
			"cup_round":
				ok = best_ko > 0 and best_ko <= int(gd["target"])
			"finance":
				ok = int(ClubFinance.ensure(world, tid)["balance"]) >= 0
			"youth":
				ok = youth_promoted >= int(gd["target"])
		gd["status"] = "cumprida" if ok else "falhou"
		res.append({"text": gd["text"], "ok": ok})
		score += float(gd["weight"]) * (1.0 if ok else -1.0)
		if bool(gd.get("primary", false)) and not ok:
			primary_ok = false
	score += float(trophies) * 2.0
	b["confidence"] = clampf(float(b["confidence"]) + score * 4.0, 0.0, 100.0)
	var sacked: bool = (not primary_ok and float(b["confidence"]) < 45.0) or relegated
	(b["history"] as Array).append({"season": b["season_label"], "team": tid, "position": final_pos, "teams": teams,
		"goals": res, "confidence": roundi(float(b["confidence"])), "sacked": sacked})
	CareerEvents.record(c, "season_end", {"team": tid, "league": _league_id(world, tid), "position": final_pos, "teams": teams,
		"goals": res, "season": b["season_label"]}, [tid])
	return {"sacked": sacked, "goals": res, "score": score}


## Oferta de renovação do técnico (a diretoria chama quando o contrato acaba em ≤ 1 ano e a confiança está alta).
static func maybe_offer_renewal(world: Dictionary, c: Dictionary) -> bool:
	var b: Dictionary = state(c)
	var con: Dictionary = c.get("contract", {})
	var y: int = CompetitionRunner.current_year(world)
	if not (b["contract_offer"] as Dictionary).is_empty() or con.is_empty():
		return false
	if int(con.get("until", y + 5)) - y > 1 or float(b["confidence"]) < 62.0:
		return false
	b["contract_offer"] = {"until": y + 2 + (1 if float(b["confidence"]) > 80.0 else 0),
		"wage": Ratings.round_money(float(con.get("wage", 5000)) * (1.1 + float(b["confidence"]) * 0.002)), "expires": int(world["abs_week"]) + 6}
	return true


# ============================================================================================ técnicos da IA e empregos

## Técnicos da IA também caem: clubes muito abaixo do esperado trocam de técnico (fato registrado) e passam a ter
## vaga — é daí que saem as propostas de emprego para o usuário. Roda a cada 4 semanas.
static func ai_manager_changes(world: Dictionary, c: Dictionary, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var ut: String = str(c.get("club_id", ""))
	for lid: Variant in world["league_teams"]:
		var inst: String = CompetitionRunner.edition_id(world, str(lid))
		var comp: Dictionary = CompetitionRunner.get_competition(world, inst)
		if comp.is_empty() or str(comp.get("status", "")) != "running":
			continue
		var rows: Array = CompetitionRunner.standings(world, inst, 0)
		if rows.size() < 8 or int((rows[0] as Dictionary).get("played", 0)) < 6:
			continue
		var by_rating: Array = (world["league_teams"][lid] as Array).duplicate()
		by_rating.sort_custom(func(a: Variant, b: Variant) -> bool:
			return CompetitionRunner.rating_of(world, str(a)) > CompetitionRunner.rating_of(world, str(b)))
		for i: int in rows.size():
			var tid: String = str((rows[i] as Dictionary)["team_id"])
			if tid == ut:
				continue
			var exp: int = by_rating.find(tid) + 1
			if i + 1 - exp >= 6 and i + 1 > rows.size() / 2 and rng.randf() < 0.18:
				var t: Dictionary = world["teams"].get(tid, {})
				var old: Dictionary = world["managers"].get(str(t.get("manager_id", "")), {})
				var mrng: RandomNumberGenerator = RngUtil.make("%s|newmgr|%s|%d" % [world["seed"], tid, int(world["abs_week"])])
				var mgr: Dictionary = SquadGenerator.generate_manager(mrng, "MGR-%s-%d" % [tid, int(world["abs_week"])],
					str(GameData.get_team(tid).get("country_id", "BRA")), int(GameData.get_team(tid).get("prestige", 2)))
				mgr["team_id"] = tid
				world["managers"][mgr["id"]] = mgr
				if not old.is_empty():
					old["team_id"] = ""
				t["manager_id"] = mgr["id"]
				t["formation"] = mgr["formation"]
				t["dirty"] = true
				out.append(CareerEvents.record(c, "manager_sacked", {"manager": str(old.get("name", "?")), "team": tid,
					"user": false, "reason": "campanha ruim"}, [tid]))
				out.append(CareerEvents.record(c, "manager_hired", {"manager": str(mgr["name"]), "team": tid, "user": false}, [tid]))
				var vac: Array = c.get("vacancies", [])
				vac.append({"team": tid, "week": int(world["abs_week"])})
				c["vacancies"] = vac.slice(maxi(vac.size() - 12, 0))
	return out


## Reputação mínima que um clube exige do técnico.
static func required_reputation(tid: String) -> float:
	return 18.0 + 12.0 * float(int(GameData.get_team(tid).get("prestige", 2)) - 1)


## Propostas de emprego (semanal): vagas recentes + clubes aleatórios (desempregado) compatíveis com a reputação.
static func job_offers(world: Dictionary, c: Dictionary, rng: RandomNumberGenerator, unemployed: bool) -> Array:
	var rep: float = ManagerProgression.reputation(c)
	var offers: Array = c.get("job_offers", [])
	var aw: int = int(world["abs_week"])
	var keep: Array = []
	for o: Variant in offers:
		if int((o as Dictionary).get("expires", 0)) >= aw:
			keep.append(o)
	offers = keep
	var cands: Array = []
	for v: Variant in c.get("vacancies", []):
		var tid: String = str((v as Dictionary)["team"])
		if aw - int((v as Dictionary)["week"]) <= 6 and tid != str(c.get("club_id", "")):
			cands.append(tid)
	if unemployed and rng.randf() < 0.5:
		var ids: Array = world["teams"].keys()
		for k: int in 6:
			cands.append(str(ids[rng.randi_range(0, ids.size() - 1)]))
	var made: Array = []
	for tid2: Variant in cands:
		var t: String = str(tid2)
		if not world["teams"].has(t) or t == str(c.get("club_id", "")):
			continue
		var need: float = required_reputation(t)
		if rep < need or (not unemployed and rep < need + 8.0) or rng.randf() > (0.6 if unemployed else 0.15):
			continue
		var dup: bool = false
		for o2: Variant in offers:
			if str((o2 as Dictionary)["team"]) == t:
				dup = true
		if dup:
			continue
		var pr: int = int(GameData.get_team(t).get("prestige", 2))
		var o3: Dictionary = {"team": t, "prestige": pr, "wage": Ratings.round_money(2500.0 * pow(2.0, float(pr)) * (0.8 + rep / 100.0)),
			"until": CompetitionRunner.current_year(world) + 2, "expires": aw + 3}
		offers.append(o3)
		made.append(o3)
		CareerEvents.record(c, "job_offer", {"team": t, "prestige": pr}, [t])
		if offers.size() >= 3:
			break
	c["job_offers"] = offers
	return made
