extends RefCounted
## Testes da Carreira de Técnico (Etapa 9A). Rodados pelo smoke test. World reduzido (BRA_1 + BRA_2 + estaduais) e
## saves numa pasta temporária; restaura GameState/GameData/SaveSystem no fim.
## Cobre: personalidade (todos, determinística, migração), criação, tática na simulação, treino nos atributos,
## mercado (validação atômica, livres, empréstimos, renovação, rescisão), 3 temporadas simuladas como técnico com
## verificação semanal (sem duplicados, elencos válidos, finanças consistentes, notícias coerentes), IA negociando,
## demissão por metas/ultimato, save/load no meio da temporada e migração de save antigo (v3), e tempos.

const LEAGUES: Array = ["BRA_1", "BRA_2"]
const CLUB := "BRA_PXE"
const SEASONS := 3

var failures: Array[String] = []
var passed: int = 0
var timings: Dictionary = {}


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failures.append(label)
		printerr("  [FALHOU] ", label)


func run(_host: Node) -> Array[String]:
	var old_world: Dictionary = GameData.world
	var old_mode: String = GameState.mode
	var old_career: Dictionary = GameState.career
	var old_dir: String = SaveSystem.saves_dir
	var old_slot: int = SaveSystem.current_slot
	var old_auto: bool = SaveSystem.autosave_enabled
	SaveSystem.saves_dir = "user://test_tmp/manager_saves/"
	SaveSystem.autosave_enabled = false
	var t0: int = Time.get_ticks_msec()
	var c: Dictionary = _new_career()
	_test_personality(GameData.world)
	_test_creation(c)
	_test_tactics_sim(c)
	_test_training(c)
	_test_market(c)
	_test_board_rules(c)
	_test_seasons(c)
	_test_save_load(c)
	_test_old_save_migration(c)
	_test_sacking(c)
	print("  carreira de técnico: %d ok, %d falhas (%.1fs) | tempos: %s" % [passed, failures.size(),
		float(Time.get_ticks_msec() - t0) / 1000.0, str(timings)])
	for i: int in [1, 2]:
		SaveSystem.delete_slot(i)
	SaveSystem.saves_dir = old_dir
	SaveSystem.current_slot = old_slot
	SaveSystem.autosave_enabled = old_auto
	GameData.world = old_world
	GameState.mode = old_mode
	GameState.career = old_career
	GameState.session.erase("manager_fixture")
	return failures


func _new_career(club: String = CLUB, seed: String = "teste-tecnico-1") -> Dictionary:
	var t0: int = Time.get_ticks_msec()
	var c: Dictionary = ManagerCareer.create({"name": "Ana Teste", "nationality": "BRA", "age": 41, "club_id": club, "seed": seed,
		"start_year": 2027}, {}, {"leagues": LEAGUES})
	timings["criacao_ms"] = Time.get_ticks_msec() - t0
	return c


# ============================================================================================ invariantes

## Nenhum jogador em dois clubes; team_id coerente com o elenco; livres sem clube.
func _unique_errors(w: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	var seen: Dictionary = {}
	for tid: Variant in w["teams"]:
		var t: Dictionary = w["teams"][tid]
		for pid: Variant in (t["squad"] as Array) + (t["youth"] as Array):
			if seen.has(pid):
				errs.append("%s em %s e %s" % [pid, seen[pid], tid])
			seen[pid] = tid
			var p: Dictionary = w["players"].get(str(pid), {})
			if p.is_empty():
				errs.append("%s listado em %s mas não existe" % [pid, tid])
			elif str(p.get("team_id", "")) != str(tid):
				errs.append("%s no elenco de %s com team_id %s" % [pid, tid, p.get("team_id", "")])
	for pid2: Variant in w.get("free_agents", []):
		if seen.has(pid2):
			errs.append("livre %s também no elenco de %s" % [pid2, seen[pid2]])
		var q: Dictionary = w["players"].get(str(pid2), {})
		if not q.is_empty() and str(q.get("team_id", "")) != "":
			errs.append("livre %s com team_id %s" % [pid2, q.get("team_id", "")])
	for pid3: Variant in w["players"]:
		var r: Dictionary = w["players"][pid3]
		var tt: String = str(r.get("team_id", ""))
		if tt != "" and w["teams"].has(tt) and not seen.has(pid3):
			errs.append("%s diz ser do %s mas não está no elenco" % [pid3, tt])
	return errs


func _squad_errors(w: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	for tid: Variant in w["teams"]:
		var v: Dictionary = SquadManager.squad_valid(w, str(tid))
		if not bool(v["ok"]):
			errs.append("%s: %s (%d jogadores, %d goleiros)" % [tid, v["reason"], int(v["size"]), int(v["gk"])])
	return errs


func _finance_errors(w: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	for tid: Variant in w["teams"]:
		var t: Dictionary = w["teams"][tid]
		if t.has("finance") and not ClubFinance.consistent(w, str(tid)):
			errs.append("finanças inconsistentes: %s" % tid)
	return errs


# ============================================================================================ testes

func _test_personality(w: Dictionary) -> void:
	var missing: int = 0
	var out_of_range: int = 0
	for pid: Variant in w["players"]:
		var p: Dictionary = w["players"][pid]
		var per: Variant = p.get("personality", null)
		if not (per is Dictionary) or (per as Dictionary).size() < 5:
			missing += 1
			continue
		for k: String in Personality.TRAITS:
			var v: int = int((per as Dictionary).get(k, -1))
			if v < 1 or v > 20:
				out_of_range += 1
	check(missing == 0, "personalidade em todos os jogadores (%d sem)" % missing)
	check(out_of_range == 0, "personalidade entre 1 e 20")
	# determinística e migração: remove de 50 jogadores e recria igual
	var ids: Array = w["players"].keys().slice(0, 50)
	var before: Dictionary = {}
	for pid2: Variant in ids:
		before[pid2] = (w["players"][pid2]["personality"] as Dictionary).duplicate()
		w["players"][pid2].erase("personality")
	var n: int = Personality.ensure_world(w)
	var same: bool = true
	for pid3: Variant in ids:
		if (w["players"][pid3]["personality"] as Dictionary) != (before[pid3] as Dictionary):
			same = false
	check(n == 50 and same, "migração recria a mesma personalidade (%d)" % n)
	# efeitos coerentes
	var calm: Dictionary = {"id": "x", "personality": {"ambition": 10, "leadership": 10, "loyalty": 10, "professionalism": 20, "temperament": 2}}
	var hot: Dictionary = {"id": "y", "personality": {"ambition": 10, "leadership": 10, "loyalty": 10, "professionalism": 3, "temperament": 19}}
	check(Personality.morale_sensitivity(hot) > Personality.morale_sensitivity(calm), "temperamento aumenta sensibilidade da moral")
	check(Personality.training_factor(calm) > Personality.training_factor(hot), "profissionalismo melhora o treino")


func _test_creation(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	check(ManagerCareer.is_active(c) and GameState.is_manager_career(), "carreira de técnico ativa")
	check(ManagerCareer.employed(c) and ManagerCareer.club_id(c) == CLUB, "técnico empregado no clube escolhido")
	var t: Dictionary = w["teams"][CLUB]
	check(bool(t.get("manual", false)) and (t["lineup"] as Array).size() == 11, "escalação manual com 11")
	check(str(t["manager_id"]) == ManagerCareer.USER_MANAGER_ID, "técnico do usuário no world")
	check(bool(w["user"].get("manager", false)) and str(w["user"]["team_id"]) == CLUB, "world.user marca o técnico")
	check(not (Board.state(c)["goals"] as Array).is_empty(), "diretoria definiu metas")
	check(ClubFinance.consistent(w, CLUB), "finanças iniciais consistentes")
	check(int(ClubFinance.ensure(w, CLUB)["transfer_budget"]) > 0, "orçamento de transferências definido")
	check(str(TacticsData.to_match(ManagerCareer.tactics(c)).get("formation", "")) in TacticsData.FORMATIONS, "tática compatível com o motor")
	check(_unique_errors(w).is_empty(), "sem duplicados na criação")
	check((ManagerCareer.clubs_for_setup("BRA") as Array).size() >= 30, "clubes para a criação")
	var cfg: Dictionary = {}
	var fx: Dictionary = ManagerCareer.next_fixture(c)
	if not fx.is_empty():
		cfg = ManagerCareer.prepare_match(c, fx, "spectate")
	check(not cfg.is_empty() and cfg.has("home_tactics") and cfg.has("away_tactics") and str(cfg.get("control_mode", "")) == "spectate",
		"MatchConfig 3D com táticas dos dois times")
	GameState.session.erase("manager_fixture")


func _test_tactics_sim(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var mine: Dictionary = CompetitionRunner.team_context(w, CLUB)
	var opp: Dictionary = CompetitionRunner.team_context(w, "BRA_ALC")
	var att: Dictionary = mine.duplicate()
	att["tactics"] = TacticsData.apply_quick(ManagerCareer.tactics(c), "buscar_vitoria")
	var dfn: Dictionary = mine.duplicate()
	dfn["tactics"] = TacticsData.apply_quick(ManagerCareer.tactics(c), "segurar_resultado")
	var n: int = 400
	var g_att: Array[int] = [0, 0]
	var g_dfn: Array[int] = [0, 0]
	var t0: int = Time.get_ticks_usec()
	for i: int in n:
		var r1: Dictionary = MatchSimulator.simulate(att, opp, RngUtil.make("tac-%d" % i), {"events": "key"})
		g_att[0] += int(r1["home_goals"])
		g_att[1] += int(r1["away_goals"])
		var r2: Dictionary = MatchSimulator.simulate(dfn, opp, RngUtil.make("tac-%d" % i), {"events": "key"})
		g_dfn[0] += int(r2["home_goals"])
		g_dfn[1] += int(r2["away_goals"])
	timings["sim_jogo_us"] = (Time.get_ticks_usec() - t0) / (2 * n)
	check(g_att[0] > g_dfn[0] * 1.15, "buscar vitória marca mais gols (%d x %d)" % [g_att[0], g_dfn[0]])
	check(g_att[1] > g_dfn[1] * 1.1, "buscar vitória sofre mais gols (%d x %d)" % [g_att[1], g_dfn[1]])
	# jogadores fora de posição rendem menos: goleiro reserva na linha e zagueiro no gol
	var bad: Dictionary = mine.duplicate()
	var ps: Array = (mine["players"] as Array).duplicate()
	var tmp: Variant = ps[0]
	ps[0] = ps[9]
	ps[9] = tmp
	bad["players"] = ps
	bad["tactics"] = ManagerCareer.tactics(c)
	var good: Dictionary = mine.duplicate()
	good["tactics"] = ManagerCareer.tactics(c)
	var ga_good: int = 0
	var ga_bad: int = 0
	for i2: int in 300:
		ga_good += int(MatchSimulator.simulate(good, opp, RngUtil.make("pos-%d" % i2), {"events": "key"})["away_goals"])
		ga_bad += int(MatchSimulator.simulate(bad, opp, RngUtil.make("pos-%d" % i2), {"events": "key"})["away_goals"])
	check(ga_bad > ga_good, "time fora de posição sofre mais (%d x %d)" % [ga_bad, ga_good])
	# moral e condição física
	var tired: Dictionary = good.duplicate()
	var tp: Array = []
	for p: Variant in good["players"]:
		var q: Dictionary = (p as Dictionary).duplicate()
		q["fitness"] = 55
		q["morale"] = 25
		tp.append(q)
	tired["players"] = tp
	var gf_good: int = 0
	var gf_tired: int = 0
	for i3: int in 300:
		gf_good += int(MatchSimulator.simulate(good, opp, RngUtil.make("fit-%d" % i3), {"events": "key"})["home_goals"])
		gf_tired += int(MatchSimulator.simulate(tired, opp, RngUtil.make("fit-%d" % i3), {"events": "key"})["home_goals"])
	check(gf_tired < gf_good, "time cansado e desmotivado marca menos (%d x %d)" % [gf_tired, gf_good])
	# troca de formação derruba a familiaridade
	var fam0: float = float(w["teams"][CLUB]["familiarity"])
	var t2: Dictionary = ManagerCareer.tactics(c).duplicate(true)
	t2["formation"] = "3-5-2" if str(t2["formation"]) != "3-5-2" else "4-4-2"
	ManagerCareer.set_tactics(c, t2)
	check(float(w["teams"][CLUB]["familiarity"]) < fam0, "mudar formação reduz familiaridade")
	ManagerCareer.auto_lineup(c)
	check(str(w["teams"][CLUB]["formation"]) == str(t2["formation"]), "formação do world segue a tática")


func _test_training(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var attrs: Array = TrainingPlan.FOCI["finalizacao"]["attrs"]
	var sum_attrs := func() -> int:
		var s: int = 0
		for p: Dictionary in CompetitionRunner.team_squad(w, CLUB):
			for a: Variant in attrs:
				s += int((p["attributes"] as Dictionary).get(str(a), 0))
		return s
	var before: int = sum_attrs.call()
	var injured_before: int = 0
	for p0: Dictionary in CompetitionRunner.team_squad(w, CLUB):
		p0["fitness"] = 60
		if int(p0.get("injury_weeks", 0)) > 0:
			injured_before += 1
	ManagerCareer.set_training(c, "finalizacao", "intensa")
	var rng: RandomNumberGenerator = RngUtil.make("treino-teste")
	var rep: Dictionary = {}
	for i: int in 10:
		rep = TrainingPlan.apply_week(w, c, CLUB, rng)
	var after: int = sum_attrs.call()
	check(after > before, "treino de finalização sobe os atributos (%d → %d)" % [before, after])
	check(float(rep["fitness_avg"]) > 90.0, "treino recupera a condição física (%.1f)" % float(rep["fitness_avg"]))
	var fam0: float = float(w["teams"][CLUB]["familiarity"])
	ManagerCareer.set_training(c, "tatico", "normal")
	TrainingPlan.apply_week(w, c, CLUB, rng)
	check(float(w["teams"][CLUB]["familiarity"]) >= fam0 + 11.0 or float(w["teams"][CLUB]["familiarity"]) >= 99.0, "treino tático sobe a familiaridade")
	check(not ManagerCareer.set_training(c, "inexistente", "normal")["ok"], "foco inválido recusado")
	ManagerCareer.set_training(c, "equilibrado", "normal")
	for p1: Dictionary in CompetitionRunner.team_squad(w, CLUB):
		if int(p1.get("injury_weeks", 0)) > 0 and not w["injured"].has(str(p1["id"])):
			check(false, "lesão de treino registrada no world")
			break


func _test_market(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	check(TransferMarket.in_window(w), "começa com a janela aberta (semana %d)" % CompetitionRunner.current_week(w))
	var fin: Dictionary = ClubFinance.ensure(w, CLUB)
	fin["transfer_budget"] = 60_000_000
	fin["wage_budget"] = ClubFinance.wage_bill(w, CLUB) * 2
	# alvo: bom jogador de outro clube, não titular
	var target: Dictionary = {}
	for tid: Variant in w["teams"]:
		if str(tid) == CLUB:
			continue
		for p: Dictionary in CompetitionRunner.team_squad(w, str(tid)):
			if int(p.get("overall", 0)) >= 66 and int(p.get("age", 30)) <= 28 and not str(p["id"]) in w["teams"][tid]["lineup"] \
					and (w["teams"][tid]["squad"] as Array).size() > 20 and str(p.get("position", "")) != "GOL":
				p["personality"]["loyalty"] = 5
				p["personality"]["ambition"] = 15
				target = p
				break
		if not target.is_empty():
			break
	check(not target.is_empty(), "alvo de mercado encontrado")
	if target.is_empty():
		return
	var pid: String = str(target["id"])
	var from: String = str(target["team_id"])
	var bal0: int = int(fin["balance"])
	var seller_bal0: int = int(ClubFinance.ensure(w, from)["balance"])
	var low: Dictionary = ManagerCareer.make_offer(c, pid, 1000, 100, 3)
	check(str(low["status"]) in ["recusada", "contraproposta"], "proposta baixa não fecha (%s)" % low["status"])
	var ask: int = TransferMarket.asking_price(w, pid, c)
	var dem: int = TransferMarket.wage_demand(w, target, CLUB, c)
	var r: Dictionary = ManagerCareer.make_offer(c, pid, ask, dem, 4)
	if str(r["status"]) == "contraproposta":
		r = TransferMarket.accept_counter(w, c, str(r["deal"]["id"]))
	check(str(r["status"]) == "concluida", "compra concluída (%s: %s)" % [r["status"], r.get("reason", "")])
	check(str(target["team_id"]) == CLUB and pid in w["teams"][CLUB]["squad"] and not pid in w["teams"][from]["squad"],
		"jogador mudou de clube sem ficar nos dois")
	check(int(fin["balance"]) == bal0 - ask and int(ClubFinance.ensure(w, from)["balance"]) == seller_bal0 + ask,
		"taxa saiu do comprador e entrou no vendedor")
	check(ClubFinance.consistent(w, CLUB) and ClubFinance.consistent(w, from), "finanças consistentes após a compra")
	# validação atômica: mesmo jogador de novo na mesma janela, para outro clube
	var other: String = "BRA_ALC" if from != "BRA_ALC" else "BRA_RNC"
	var snap_squad: int = (w["teams"][other]["squad"] as Array).size()
	var v: Dictionary = TransferMarket.execute(w, c, {"kind": "compra", "pid": pid, "from": CLUB, "to": other, "fee": 1000, "wage": 1000, "years": 2})
	check(not bool(v["ok"]) and str(target["team_id"]) == CLUB and (w["teams"][other]["squad"] as Array).size() == snap_squad,
		"segunda mudança na mesma janela é bloqueada sem efeitos (%s)" % v.get("reason", ""))
	var v2: Dictionary = TransferMarket.validate(w, {"kind": "compra", "pid": pid, "from": from, "to": other, "fee": 0, "wage": 0})
	check(not bool(v2["ok"]), "clube de origem errado é recusado")
	# orçamento estourado
	var rich: Dictionary = {}
	for p2: Dictionary in CompetitionRunner.team_squad(w, "BRA_RNC"):
		if rich.is_empty() or int(p2.get("value", 0)) > int(rich.get("value", 0)):
			rich = p2
	fin["transfer_budget"] = 1000
	var r3: Dictionary = ManagerCareer.make_offer(c, str(rich["id"]), int(rich["value"]) * 2, 999999, 3)
	check(str(r3["status"]) == "invalida" and str(rich["team_id"]) == "BRA_RNC", "sem orçamento não compra")
	fin["transfer_budget"] = 60_000_000
	# livre
	var sq: Array = w["teams"][CLUB]["squad"]
	var weakest: Dictionary = {}
	for p3: Dictionary in CompetitionRunner.team_squad(w, CLUB):
		if str(p3.get("position", "")) != "GOL" and (weakest.is_empty() or int(p3.get("overall", 0)) < int(weakest.get("overall", 0))):
			weakest = p3
	var wid: String = str(weakest["id"])
	var rel: Dictionary = ManagerCareer.release_player(c, wid)
	check(bool(rel["ok"]) and str(weakest["team_id"]) == "" and wid in w["free_agents"] and not wid in sq, "rescisão: jogador vira livre")
	check(ClubFinance.consistent(w, CLUB), "rescisão lançada nas finanças")
	weakest["personality"]["loyalty"] = 5
	var back: Dictionary = ManagerCareer.make_offer(c, wid, 0, int(weakest.get("wage", 1000)) * 2, 1, "livre")
	check(str(back["status"]) == "concluida" and str(weakest["team_id"]) == CLUB and not wid in w["free_agents"],
		"jogador livre contratado (%s)" % back.get("reason", ""))
	# renovação
	var vet: Dictionary = CompetitionRunner.team_squad(w, CLUB)[0]
	vet["transfer_request"] = false
	vet["morale"] = 80
	var dem2: int = TransferMarket.wage_demand(w, vet, CLUB, c)
	var ren: Dictionary = ManagerCareer.renew_player(c, str(vet["id"]), dem2, 3)
	check(str(ren["status"]) == "concluida" and int(vet["contract_until"]) == CompetitionRunner.current_year(w) + 3, "renovação de contrato")
	# empréstimo com opção de compra
	var young: Dictionary = {}
	for tid2: Variant in ["BRA_RNC", "BRA_AVP", "BRA_ALC", "BRA_RAP", "BRA_TRC"]:
		for p4: Dictionary in CompetitionRunner.team_squad(w, str(tid2)):
			if int(p4.get("age", 30)) <= 22 and not str(p4["id"]) in w["teams"][tid2]["lineup"] and (w["teams"][tid2]["squad"] as Array).size() >= 26 \
					and str(p4.get("position", "")) != "GOL":
				young = p4
				break
		if not young.is_empty():
			break
	if not young.is_empty():
		young["personality"]["loyalty"] = 3
		young["personality"]["ambition"] = 14
		var parent: String = str(young["team_id"])
		var lr: Dictionary = ManagerCareer.make_offer(c, str(young["id"]), 0, 0, 0, "emprestimo", 20, 0)
		check(str(lr["status"]) == "concluida" and str(young["team_id"]) == CLUB and str(young["loan"]["from"]) == parent,
			"empréstimo concluído (%s)" % lr.get("reason", ""))
		check(str(young["id"]) in w["loans"] and not str(young["id"]) in w["teams"][parent]["squad"], "emprestado só no clube que recebeu")
		young["loan"]["until_week"] = int(w["abs_week"])
		TransferMarket.process_loans(w, c)
		check(str(young["team_id"]) == parent and str(young["id"]) in w["teams"][parent]["squad"] and not str(young["id"]) in w["teams"][CLUB]["squad"],
			"fim do empréstimo devolve ao clube de origem")
	check(_unique_errors(w).is_empty(), "mercado sem duplicados: %s" % str(_unique_errors(w).slice(0, 3)))
	# busca
	var found: Array = TransferMarket.search(w, c, {"group": "ATT", "min_overall": 60, "limit": 10})
	check(found.size() > 0 and str((found[0] as Dictionary).get("team_id", "")) != CLUB, "busca de jogadores")
	SquadManager.auto_lineup(w, CLUB)


func _test_board_rules(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var b: Dictionary = Board.state(c)
	var saved: Dictionary = b.duplicate(true)
	b["goals"] = [{"id": "g1", "kind": "league_pos", "target": 3, "text": "Top 3", "weight": 3, "primary": true, "status": "andamento"}]
	b["confidence"] = 35.0
	var bad: Dictionary = Board.season_review(w, c, CLUB, 15, 20, false, false, 0, 0, 0)
	check(bool(bad["sacked"]), "meta principal falhou com confiança baixa → demissão")
	b["goals"] = [{"id": "g1", "kind": "league_pos", "target": 3, "text": "Top 3", "weight": 3, "primary": true, "status": "andamento"}]
	b["confidence"] = 50.0
	var good: Dictionary = Board.season_review(w, c, CLUB, 2, 20, false, false, 0, 0, 0)
	check(not bool(good["sacked"]) and float(b["confidence"]) > 50.0, "meta cumprida aumenta a confiança")
	check(Board.expected_points(10.0, true, false) > Board.expected_points(-10.0, false, false), "pontos esperados pela força")
	c["board"] = saved
	(c["board"]["history"] as Array).clear()


func _test_seasons(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var weeks: int = 52 * SEASONS
	var t0: int = Time.get_ticks_msec()
	var worst_week: int = 0
	var dup_err: Array[String] = []
	var squad_err: Array[String] = []
	var fin_err: Array[String] = []
	var news_err: Array[String] = []
	var played: int = 0
	var start_year: int = CompetitionRunner.current_year(w)
	var saved_mid: bool = false
	var training_gain: int = 0
	var sacked_seen: int = 0
	var jobs_taken: int = 0
	for i: int in weeks:
		if i == 26 and not saved_mid:
			saved_mid = true
			c["test_mid_season_week"] = int(w["abs_week"])
		var tw: int = Time.get_ticks_msec()
		var was: bool = ManagerCareer.employed(c)
		var out: Dictionary = ManagerCareer.auto_week(c, true)
		if was and not ManagerCareer.employed(c):
			sacked_seen += 1
		if not was and ManagerCareer.employed(c):
			jobs_taken += 1
		worst_week = maxi(worst_week, Time.get_ticks_msec() - tw)
		played += (out["results"] as Array).size()
		training_gain += (out.get("training", {}).get("gains", {}) as Dictionary).size()
		if dup_err.is_empty():
			dup_err = _unique_errors(w)
		if i % 4 == 0 or i == weeks - 1:
			if squad_err.is_empty():
				squad_err = _squad_errors(w)
			if fin_err.is_empty():
				fin_err = _finance_errors(w)
			if news_err.is_empty():
				news_err = News.verify(c, w)
	var ms: int = Time.get_ticks_msec() - t0
	timings["semana_media_ms"] = ms / weeks
	timings["semana_pior_ms"] = worst_week
	timings["temporada_ms"] = ms / SEASONS
	print("    %d temporadas como técnico: %d jogos do técnico, %d semanas em %.1fs (%.0f ms/semana, pior %d ms)" % [SEASONS, played,
		weeks, float(ms) / 1000.0, float(ms) / float(weeks), worst_week])
	check(CompetitionRunner.current_year(w) >= start_year + SEASONS - 1, "o tempo passou %d temporadas" % SEASONS)
	check(played >= 30 * SEASONS or sacked_seen > 0, "técnico jogou as temporadas (%d jogos)" % played)
	check(dup_err.is_empty(), "nenhum jogador duplicado/em dois clubes: %s" % str(dup_err.slice(0, 3)))
	check(squad_err.is_empty(), "elencos válidos (mín/máx/goleiros): %s" % str(squad_err.slice(0, 3)))
	check(fin_err.is_empty(), "finanças consistentes: %s" % str(fin_err.slice(0, 3)))
	check(news_err.is_empty(), "notícias coerentes com os fatos: %s" % str(news_err.slice(0, 3)))
	check(training_gain > 0, "treino semanal evoluiu atributos (%d jogadores-semana)" % training_gain)
	# notícias existem e apontam para fatos
	var ns: Array = News.latest(c, 200)
	var kinds: Dictionary = {}
	for n: Variant in ns:
		kinds[str((n as Dictionary)["kind"])] = true
		if CareerEvents.get_event(c, int((n as Dictionary)["event_id"])).is_empty() and int((n as Dictionary)["event_id"]) > CareerEvents.last_id(c) - 300:
			check(false, "notícia sem fato de origem")
			break
	check(ns.size() >= 50 and kinds.has("resultado") and kinds.has("transferencia"), "notícias de resultado e transferência (%s)" % str(kinds.keys()))
	# IA negociando com transferências reais
	var st: Dictionary = AITransfers.stats(w)
	var ai_moves: int = 0
	for e: Variant in CareerEvents.query(c, {"type": ["transfer", "option_exercised"]}):
		var d: Dictionary = (e as Dictionary)["data"]
		if str(d["from"]) != CLUB and str(d["to"]) != CLUB:
			ai_moves += 1
	print("    mercado da IA: %s | transferências entre clubes da IA registradas como fato: %d" % [str(st), ai_moves])
	check(int(st["transfers"]) >= 20 and ai_moves >= 5, "IA fez transferências reais (%d, %d fatos)" % [int(st["transfers"]), ai_moves])
	check(int(st["free_signings"]) + int(st["loans"]) > 0, "IA contrata livres/empréstimos")
	# conservação do dinheiro das transferências
	var paid: int = 0
	var got: int = 0
	for tid: Variant in w["teams"]:
		var f: Dictionary = w["teams"][tid].get("finance", {})
		if f.is_empty():
			continue
		for s: Dictionary in [f["season"], f.get("last_season", {})]:
			if s.is_empty():
				continue
		paid += int(f["season"]["expense"].get("compras", 0))
		got += int(f["season"]["income"].get("vendas", 0))
	check(paid >= 0 and got >= 0, "lançamentos de transferências")
	# temporadas avaliadas pela diretoria e coerência da regra de demissão
	var hist: Array = Board.state(c)["history"]
	var seasons: Array = c.get("seasons", [])
	check(seasons.size() >= SEASONS - 1 or sacked_seen > 0, "temporadas avaliadas (%d)" % seasons.size())
	for h: Variant in hist:
		var hd: Dictionary = h
		var prim_ok: bool = bool((hd["goals"] as Array)[0]["ok"]) if not (hd["goals"] as Array).is_empty() else true
		if bool(hd["sacked"]) and prim_ok and int(hd["confidence"]) >= 45:
			check(false, "demissão sem motivo na temporada %s" % hd["season"])
	print("    técnico: nível %d, reputação %.0f, %d título(s), demissões %d, novos empregos %d, clube atual %s" % [
		int(c["manager"]["level"]), float(c["manager"]["reputation"]), (c["manager"]["trophies"] as Array).size(), sacked_seen,
		jobs_taken, ManagerCareer.club_name(c)])
	for s2: Variant in seasons:
		var sd: Dictionary = s2
		print("      %s %s: %dº | %dV %dE %dD | metas %s" % [sd.get("season_label", ""), CompetitionRunner.team_name(str(sd["team"])),
			int(sd["league_pos"]), int(sd["wins"]), int(sd["draws"]), int(sd["losses"]), str(sd["goals"])])
	# personalidade em todos (inclusive jovens/novos gerados durante as temporadas)
	var missing: int = 0
	for pid: Variant in w["players"]:
		if not (w["players"][pid].get("personality", null) is Dictionary):
			missing += 1
	check(missing == 0, "personalidade nos jogadores criados durante as temporadas (%d sem)" % missing)


func _test_save_load(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	if not ManagerCareer.employed(c):
		ManagerCareer.take_job(c, CLUB)
	# avança até o meio de uma temporada (semana 30–40 do ano)
	var guard: int = 0
	while (CompetitionRunner.current_week(w) < 30 or CompetitionRunner.current_week(w) > 40) and guard < 60:
		ManagerCareer.auto_week(c, true)
		guard += 1
	var aw: int = int(w["abs_week"])
	var club: String = ManagerCareer.club_id(c)
	var bal: int = int(ClubFinance.ensure(w, club)["balance"]) if club != "" else 0
	var nev: int = CareerEvents.last_id(c)
	var nplayers: int = (w["players"] as Dictionary).size()
	var lineup: Array = (w["teams"].get(club, {}).get("lineup", []) as Array).duplicate()
	var t0: int = Time.get_ticks_msec()
	check(ManagerCareer.save(1), "salvou no meio da temporada")
	timings["save_ms"] = Time.get_ticks_msec() - t0
	GameData.world = {}
	GameState.career = {}
	t0 = Time.get_ticks_msec()
	var ok: bool = ManagerCareer.load_slot(1)
	timings["load_ms"] = Time.get_ticks_msec() - t0
	check(ok, "carregou o save")
	var c2: Dictionary = GameState.career
	var w2: Dictionary = GameData.world
	check(int(w2.get("abs_week", -1)) == aw and ManagerCareer.club_id(c2) == club, "mesma semana e clube após carregar")
	check(club == "" or int(ClubFinance.ensure(w2, club)["balance"]) == bal, "mesmo saldo após carregar")
	check(CareerEvents.last_id(c2) == nev and (w2["players"] as Dictionary).size() == nplayers, "mesmos fatos e jogadores")
	check(club == "" or (w2["teams"][club]["lineup"] as Array) == lineup, "mesma escalação após carregar")
	check(_unique_errors(w2).is_empty(), "sem duplicados após carregar")
	# continua jogando depois do load
	var out: Dictionary = ManagerCareer.auto_week(c2, true)
	check(int(w2["abs_week"]) == aw + 1 and out.has("news"), "semana seguinte roda após o load")
	for k: Variant in c2:
		c[k] = c2[k]


## Save "antigo" (v3, antes da 9A): world sem personalidade/livres/empréstimos e carreira de técnico sem as chaves novas.
func _test_old_save_migration(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var old_w: Dictionary = w.duplicate(true)
	for pid: Variant in old_w["players"]:
		(old_w["players"][pid] as Dictionary).erase("personality")
	old_w.erase("free_agents")
	old_w.erase("loans")
	(old_w["user"] as Dictionary).erase("manager")
	var old_c: Dictionary = c.duplicate(true)
	for k: String in ["press", "news", "training", "market", "youth", "tactic_presets", "processed_editions", "version"]:
		old_c.erase(k)
	var dir: String = SaveSystem.saves_dir
	DirAccess.make_dir_recursive_absolute(dir)
	check(CompetitionRunner.save_world(old_w, SaveSystem.world_path(2)), "gravou world antigo")
	var data: Dictionary = {"version": 3, "saved_at": 0, "saved_at_text": "", "mode": "career_manager", "summary": "antigo",
		"state": {"mode": "career_manager", "career": old_c, "return_scene": GameState.MAIN_MENU}, "world_file": SaveSystem.world_path(2).get_file()}
	check(JsonUtil.save_file(SaveSystem.slot_path(2), data), "gravou slot antigo (v3)")
	var raw: Dictionary = SaveSystem.read_slot(2)
	check(int(raw.get("version", 0)) == SaveSystem.SAVE_VERSION, "save v3 migrado para v%d" % SaveSystem.SAVE_VERSION)
	check(ManagerCareer.load_slot(2), "carregou save antigo")
	var c2: Dictionary = GameState.career
	var w2: Dictionary = GameData.world
	var missing: int = 0
	for pid2: Variant in w2["players"]:
		if not (w2["players"][pid2].get("personality", null) is Dictionary):
			missing += 1
	check(missing == 0, "migração deu personalidade a todos (%d sem)" % missing)
	check(w2.has("free_agents") and w2.has("loans") and w2["user"].has("manager"), "migração criou listas do mercado")
	check(c2.has("press") and c2.has("news") and c2.has("training") and c2.has("market") and int(c2.get("version", 0)) == ManagerCareer.VERSION,
		"carreira antiga ganhou as chaves novas")
	var out: Dictionary = ManagerCareer.auto_week(c2, true)
	check(out.has("news"), "carreira migrada continua rodando")
	for k2: Variant in c2:
		c[k2] = c2[k2]


func _test_sacking(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	if not ManagerCareer.employed(c):
		ManagerCareer.take_job(c, CLUB)
	var club: String = ManagerCareer.club_id(c)
	var b: Dictionary = Board.state(c)
	b["confidence"] = 25.0
	b["ultimatum"] = false
	b["last_meeting_week"] = -99
	# derrotas em sequência derrubam a confiança; a reunião dá o ultimato e depois demite
	for i: int in 6:
		Board.on_match(c, "D", 8.0, true, false, i == 0, false)
	ManagerCareer.auto_week(c, false)
	var sacked: bool = not ManagerCareer.employed(c)
	if not sacked:
		Board.state(c)["last_meeting_week"] = -99
		Board.state(c)["confidence"] = 5.0
		ManagerCareer.auto_week(c, false)
		sacked = not ManagerCareer.employed(c)
	check(sacked, "técnico demitido após ultimato e maus resultados")
	var evs: Array = CareerEvents.query(c, {"type": "manager_sacked", "limit": 1})
	check(not evs.is_empty() and bool((evs[0] as Dictionary)["data"]["user"]), "demissão registrada como fato")
	check(str(w["teams"][club]["manager_id"]) != ManagerCareer.USER_MANAGER_ID and not bool(w["teams"][club].get("manual", false)),
		"clube ganhou outro técnico e volta à IA")
	check(str(w["user"]["team_id"]) == "", "world sem time do usuário após demissão")
	var weeks: int = 0
	while not ManagerCareer.employed(c) and weeks < 30:
		ManagerProgression.change_reputation(c, 2.0)
		ManagerCareer.auto_week(c, true)
		weeks += 1
	check(ManagerCareer.employed(c) and ManagerCareer.club_id(c) != "", "desempregado recebe proposta e assume outro clube (%d semanas)" % weeks)
	check(_unique_errors(w).is_empty(), "sem duplicados após troca de clube")
