extends RefCounted
## Testes do agente de Dados (rodados pelo smoke test). Verifica JSON, referências, geração determinística,
## regras de competição (tabelas, mata-mata, acesso/rebaixamento, Copa do Mundo) e o desempenho de uma
## temporada inteira simulada.

var failures: Array[String] = []
var passed: int = 0
const SIM_BUDGET_MS := 25000  # orçamento generoso para máquinas lentas (alvo real: < 10 s)


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failures.append(label)
		printerr("  [FALHOU] ", label)


func run(host: Node) -> Array[String]:
	_test_static_data()
	_test_names_and_appearance()
	_test_ratings_traits_progression()
	_test_squads()
	_test_stage_engine()
	_test_calendar()
	_test_match_simulator()
	await host.get_tree().process_frame
	_test_world_season()
	print("  testes de dados: %d ok, %d falhas" % [passed, failures.size()])
	return failures


# ------------------------------------------------------------------------------------------ dados estáticos

func _test_static_data() -> void:
	check(GameData.is_loaded(), "dados: carregados")
	var countries: Array[Dictionary] = GameData.countries()
	check(countries.size() >= 50, "dados: >= 50 países (%d)" % countries.size())
	for cid: String in ["BRA", "ARG", "URU", "COL", "CHI", "MEX", "USA", "ENG", "ESP", "ITA", "GER", "FRA", "POR", "NED",
			"BEL", "JPN", "KOR", "KSA", "MAR", "NGA"]:
		var c: Dictionary = GameData.get_country(cid)
		check(not c.is_empty() and bool(c.get("has_league", false)), "dados: país-base com liga " + cid)
		check(not GameData.name_pool(str(c.get("name_pool", ""))).is_empty(), "dados: pool de nomes de " + cid)
	var confs: Dictionary = {}
	for c2: Dictionary in countries:
		confs[str(c2["confederation"])] = int(confs.get(str(c2["confederation"]), 0)) + 1
		for e: Dictionary in c2.get("name_pools", []):
			check(not GameData.name_pool(str(e["pool"])).is_empty(), "dados: pool %s existe" % e["pool"])
		check((c2.get("flag_colors", []) as Array).size() >= 2, "dados: cores da bandeira " + str(c2["id"]))
	check(int(confs.get("UEFA", 0)) >= 16 and int(confs.get("CONMEBOL", 0)) == 10, "dados: confederações completas")
	# ids únicos e referências
	var ids: Dictionary = {}
	for t: Dictionary in GameData.all_teams():
		check(not ids.has(t["id"]), "dados: id de time único " + str(t["id"]))
		ids[t["id"]] = true
	var expected: Dictionary = {"BRA_1": 20, "BRA_2": 20, "ENG_1": 20, "ENG_2": 24, "ESP_1": 20, "ITA_1": 20, "GER_1": 18,
		"FRA_1": 18, "POR_1": 18, "NED_1": 18, "ARG_1": 28, "MEX_1": 18, "USA_1": 28}
	for lid: String in expected:
		check(GameData.teams_in_league(lid).size() == int(expected[lid]), "dados: %s tem %d times" % [lid, expected[lid]])
	var team_ok: bool = true
	for l: Dictionary in GameData.all_leagues():
		check(not GameData.get_country(str(l["country_id"])).is_empty(), "dados: país da liga " + str(l["id"]))
		check((l["teams"] as Array).size() >= 12, "dados: liga %s com >= 12 times" % l["id"])
		for tid: Variant in l["teams"]:
			var tt: Dictionary = GameData.get_team(str(tid))
			if tt.is_empty() or str(tt["league_id"]) != str(l["id"]):
				team_ok = false
	check(team_ok, "dados: times das ligas existem e apontam para a liga")
	var shorts_ok: bool = true
	var colors_ok: bool = true
	var rivals_ok: bool = true
	for t2: Dictionary in GameData.all_teams():
		if str(t2["short"]).length() != 3:
			shorts_ok = false
		for k: String in ["primary", "secondary", "accent"]:
			if not Color.html_is_valid(str(t2["colors"][k])):
				colors_ok = false
		check(str(t2["kit_pattern"]) in Consts.KIT_PATTERNS, "dados: padrão de uniforme " + str(t2["id"]))
		check(str(t2["stadium"]["type"]) in ["arena_moderna", "estadio_classico", "estadio_pequeno"], "dados: estádio " + str(t2["id"]))
		check(int(t2["rating"]) >= 40 and int(t2["rating"]) <= 90 and int(t2["prestige"]) >= 1 and int(t2["prestige"]) <= 5,
			"dados: rating/prestígio " + str(t2["id"]))
		for r: Variant in t2.get("rival_ids", []):
			var other: Dictionary = GameData.get_team(str(r))
			if other.is_empty() or not t2["id"] in other.get("rival_ids", []):
				rivals_ok = false
	check(shorts_ok, "dados: siglas com 3 letras")
	check(colors_ok, "dados: cores válidas")
	check(rivals_ok, "dados: clássicos simétricos e existentes")
	check(GameData.get_team("BRA_RNC").get("name", "") == "Rubro-Negro Carioca", "dados: time de exemplo do Core preservado")
	# competições
	var comps: Array[Dictionary] = GameData.competitions()
	check(comps.size() >= 40, "dados: >= 40 competições (%d)" % comps.size())
	for cid2: String in ["BRA_CUP", "EST_SP", "EST_RJ", "ENG_CUP", "ENG_LCUP", "CONT_SA1", "CONT_SA2", "CONT_EU1", "CONT_EU2",
			"CONT_NA", "CWC", "WC", "EURO", "COPA_AM", "WCQ_UEFA", "WCQ_CONMEBOL", "WCQ_PO", "BRA_SC", "ESP_SC"]:
		check(not GameData.get_competition(cid2).is_empty(), "dados: competição " + cid2)
	var refs_ok: bool = true
	for d: Dictionary in comps:
		check(not (d.get("stages", []) as Array).is_empty(), "dados: fases de " + str(d["id"]))
		for e2: Dictionary in d.get("participants", []):
			for key: String in ["league", "fallback_league"]:
				if e2.has(key) and GameData.get_league(str(e2[key])).is_empty():
					refs_ok = false
			for key2: String in ["champion", "runner_up", "qualifier", "winners_of"]:
				if e2.has(key2) and GameData.get_league(str(e2[key2])).is_empty() and GameData.get_competition(str(e2[key2])).is_empty():
					refs_ok = false
			for tid2: Variant in e2.get("teams", []):
				if GameData.get_team(str(tid2)).is_empty():
					refs_ok = false
	check(refs_ok, "dados: referências das vagas (slots) válidas")
	# características
	var traits: Array[Dictionary] = GameData.get_traits()
	check(traits.size() >= 25, "dados: >= 25 características")
	var names: Array = []
	for tr: Dictionary in traits:
		names.append(tr["name"])
		for k2: Variant in tr.get("modifiers", {}):
			check(str(k2) in Traits.EFFECTS, "dados: efeito conhecido %s (%s)" % [k2, tr["id"]])
	for n: String in ["Equilibrado", "Ágil", "Veloz", "Forte", "Resistente", "Finalizador", "Artilheiro de Área", "Chute de Longe",
			"Armador", "Maestro", "Driblador", "Habilidoso", "Cabeceador", "Cobrador de Falta", "Especialista em Pênaltis", "Muralha",
			"Carrinho Preciso", "Líder", "Frio", "Paredão", "Goleiro Líbero", "Reflexo Felino", "Garçom", "Incansável", "Polivalente"]:
		check(n in names, "dados: característica " + n)


func _test_names_and_appearance() -> void:
	check(AppearanceIds.HAIR_STYLES.size() == 1, "aparência: 1 corte (decisão do dono)")
	check(AppearanceIds.FACES.size() >= 12, "aparência: >= 12 rostos")
	check(AppearanceIds.BEARDS.size() >= 9 and AppearanceIds.ids(AppearanceIds.BEARDS).has("nenhuma"), "aparência: barbas + nenhuma")
	check(AppearanceIds.BOOTS.size() >= 12, "aparência: >= 12 chuteiras")
	check(AppearanceIds.SKIN_TONES.size() == 10, "aparência: 10 tons de pele")
	var styles: Array[String] = AppearanceIds.ids(AppearanceIds.HAIR_STYLES)
	for sid: String in ["careca", "raspado", "militar", "moicano", "topete", "black_power", "dreads", "trancas_nago", "rabo_cavalo",
			"coque_samurai", "cacheado_curto", "liso_longo", "franja", "undercut", "descolorido", "ondulado_medio"]:
		var old: Dictionary = AppearanceIds.default_appearance()
		old["hair_style"] = sid
		check(AppearanceIds.is_valid(old) and AppearanceIds.hair_style_id(sid) in styles, "aparência: corte antigo aceito " + sid)
	for tex: String in AppearanceIds.HAIR_STYLE_WEIGHTS:
		for st: Variant in AppearanceIds.HAIR_STYLE_WEIGHTS[tex]:
			check(str(st) in styles, "aparência: peso de corte válido " + str(st))
	check(AppearanceIds.is_valid(AppearanceIds.default_appearance()), "aparência: padrão válida")
	var rng: RandomNumberGenerator = RngUtil.make("nomes")
	var pool: Dictionary = GameData.name_pool("pt_br")
	var seen: Dictionary = {}
	for i: int in 200:
		var nm: Dictionary = SquadGenerator.make_name(rng, pool)
		seen[str(nm["first_name"]) + " " + str(nm["last_name"])] = true
		check(str(nm["display_name"]) != "", "nomes: display_name preenchido")
	check(seen.size() >= 190, "nomes: variedade (%d nomes distintos em 200)" % seen.size())


# ------------------------------------------------------------------------------------------ fórmulas

func _test_ratings_traits_progression() -> void:
	var gk_attrs: Dictionary = {}
	for a: String in Consts.ATTRIBUTES:
		gk_attrs[a] = 30
	for g: String in ["gol_reflexo", "gol_mergulho", "gol_manejo", "gol_posicionamento", "gol_reposicao", "reacao"]:
		gk_attrs[g] = 85
	check(Ratings.overall(gk_attrs, "GOL") >= 80, "ratings: goleiro bom tem overall alto como GOL")
	check(Ratings.overall(gk_attrs, "CA") < 50, "ratings: goleiro como atacante é ruim")
	check(Ratings.market_value(90, 26, 90, 5, "CA") > Ratings.market_value(80, 26, 80, 5, "CA"), "ratings: valor cresce com overall")
	check(Ratings.market_value(80, 20, 90, 4) > Ratings.market_value(80, 33, 80, 4), "ratings: jovem promissor vale mais que veterano")
	var v90: int = Ratings.market_value(90, 26, 90, 5, "CA")
	check(v90 >= 60_000_000 and v90 <= 250_000_000, "ratings: craque vale dezenas de milhões (%s)" % Ratings.format_money(v90))
	check(Ratings.wage(85, 27, 1.8, 5) > Ratings.wage(85, 27, 0.3, 5), "ratings: salário depende da liga")
	check(Ratings.format_money(12_500_000) == "€ 12,5 mi", "ratings: formato de dinheiro")
	var rng: RandomNumberGenerator = RngUtil.make("prog")
	var p: Dictionary = SquadGenerator.generate_player(rng, {"id": "T1", "position": "CA", "overall": 62, "age": 18,
		"nationality": "BRA", "potential": 85, "year": 2027})
	check(Traits.modifier({"traits": []}, "shot_accuracy") == 1.0, "traits: neutro = 1.0")
	check(Traits.modifier({"traits": ["finalizador"]}, "shot_accuracy") > 1.0, "traits: Finalizador melhora finalização")
	check(Traits.modifier({"traits": ["resistente"]}, "stamina_drain") < 1.0, "traits: Resistente cansa menos")
	check(not Traits.can_unlock({"position": "ZAG", "overall": 80, "traits": [], "attributes": {"gol_reflexo": 90, "gol_mergulho": 90}},
		"reflexo_felino"), "traits: restrição de posição (GOL)")
	check(Progression.training_xp(10.0, p) > Progression.training_xp(5.0, p), "progressão: nota maior dá mais XP")
	check(Progression.match_xp(p, 90, 8.0, 1, 0) > Progression.match_xp(p, 20, 6.0), "progressão: XP de partida")
	var cost_low: int = Progression.attribute_cost(p, "finalizacao")
	(p["attributes"] as Dictionary)["finalizacao"] = 85
	check(Progression.attribute_cost(p, "finalizacao") > cost_low, "progressão: custo cresce com o valor")
	(p["attributes"] as Dictionary)["finalizacao"] = 60
	Progression.refresh_derived(p)
	Progression.add_xp(p, 5000)
	var before: int = int(p["attributes"]["finalizacao"])
	check(Progression.upgrade(p, "finalizacao"), "progressão: compra ponto com XP")
	check(int(p["attributes"]["finalizacao"]) == before + 1 and int(p["xp"]) < 5000, "progressão: ponto aplicado e XP gasto")
	p["potential"] = int(p["overall"])
	var blocked: bool = true
	for i: int in 30:
		if Progression.upgrade(p, "finalizacao") and int(p["overall"]) > int(p["potential"]):
			blocked = false
	check(blocked and int(p["overall"]) <= int(p["potential"]), "progressão: teto pelo potencial")
	var old: Dictionary = SquadGenerator.generate_player(rng, {"id": "T2", "position": "PD", "overall": 80, "age": 34, "nationality": "ESP"})
	var spd: int = int(old["attributes"]["velocidade"])
	Progression.age_decline(old, rng)
	check(int(old["attributes"]["velocidade"]) < spd, "progressão: declínio físico após os 30")
	check(Progression.retirement_chance({"age": 41, "overall": 70}) >= 1.0 and Progression.retirement_chance({"age": 25}) == 0.0,
		"progressão: aposentadoria")


func _test_squads() -> void:
	var team: Dictionary = GameData.get_team("BRA_RNC")
	var a: Array[Dictionary] = SquadGenerator.generate_squad(team, 2027, "seed-x")
	var b: Array[Dictionary] = SquadGenerator.generate_squad(team, 2027, "seed-x")
	var c: Array[Dictionary] = SquadGenerator.generate_squad(team, 2028, "seed-x")
	check(JSON.stringify(a) == JSON.stringify(b), "elenco: mesma seed = mesmo elenco")
	check(JSON.stringify(a) != JSON.stringify(c), "elenco: seed diferente = elenco diferente")
	check(a.size() >= 23 and a.size() <= 28, "elenco: 23–28 jogadores (%d)" % a.size())
	var numbers: Dictionary = {}
	var gks: int = 0
	var groups: Dictionary = {}
	var all_valid: bool = true
	for p: Dictionary in a:
		check(not numbers.has(p["number"]) and int(p["number"]) >= 1 and int(p["number"]) <= 99, "elenco: número único %d" % p["number"])
		numbers[p["number"]] = true
		if p["position"] == "GOL":
			gks += 1
		var g: String = Ratings.position_group(str(p["position"]))
		groups[g] = int(groups.get(g, 0)) + 1
		if not AppearanceIds.is_valid(p["appearance"]):
			all_valid = false
		for k: String in ["id", "first_name", "last_name", "display_name", "nationality", "birth_year", "age", "position",
				"alt_positions", "preferred_foot", "weak_foot", "skill_moves", "height_cm", "weight_kg", "attributes", "traits",
				"overall", "potential", "value", "wage", "contract_until", "morale", "form", "fitness", "appearance", "team_id", "number"]:
			if not p.has(k):
				all_valid = false
		if (p["attributes"] as Dictionary).size() < Consts.ATTRIBUTES.size():
			all_valid = false
	check(all_valid, "elenco: PlayerData completo e aparência com ids válidos")
	check(gks >= 2, "elenco: pelo menos 2 goleiros")
	check(int(groups.get("DEF", 0)) >= 6 and int(groups.get("MID", 0)) >= 5 and int(groups.get("ATT", 0)) >= 4, "elenco: distribuição de posições")
	var lb: Array = CompetitionRunner.pick_lineup(a, "4-3-3")
	check((lb[0] as Array).size() == 11, "elenco: escalação com 11")
	var s: float = 0.0
	for pid: Variant in lb[0]:
		for p2: Dictionary in a:
			if p2["id"] == pid:
				s += float(p2["overall"])
	var avg: float = s / 11.0
	check(absf(avg - float(team["rating"])) <= 4.5, "elenco: média dos titulares ~ rating do time (%.1f x %d)" % [avg, team["rating"]])
	# goleiros altos, laterais mais baixos (média)
	var h_gk: float = 0.0
	var h_wing: float = 0.0
	var ng: int = 0
	var nw: int = 0
	for t: Dictionary in [GameData.get_team("ENG_ART"), GameData.get_team("ESP_MER"), GameData.get_team("ITA_VSE")]:
		for p3: Dictionary in SquadGenerator.generate_squad(t, 2027, "alt"):
			if p3["position"] == "GOL":
				h_gk += float(p3["height_cm"])
				ng += 1
			elif p3["position"] in ["PD", "PE", "LD", "LE"]:
				h_wing += float(p3["height_cm"])
				nw += 1
	check(h_gk / maxf(ng, 1) > h_wing / maxf(nw, 1) + 6.0, "elenco: altura coerente com a posição")
	var youth: Array[Dictionary] = SquadGenerator.generate_youth(team, 2027, 14, "seed-x")
	var ages_ok: bool = true
	for y: Dictionary in youth:
		if int(y["age"]) < 15 or int(y["age"]) > 19:
			ages_ok = false
	check(youth.size() == 14 and ages_ok, "base: 14 jovens de 15 a 19 anos")
	var mgr: Dictionary = SquadGenerator.generate_manager(RngUtil.make("m"), "M1", "ITA", 5)
	check(str(mgr["formation"]) in Consts.formation_names() and str(mgr["name"]) != "", "técnico gerado com formação válida")


# ------------------------------------------------------------------------------------------ competição

func _test_stage_engine() -> void:
	var teams: Array = []
	for i: int in 20:
		teams.append("T%d" % i)
	var rounds: Array = StageEngine.round_robin(teams, 2)
	check(rounds.size() == 38, "berger: 38 rodadas para 20 times em 2 turnos")
	var pairs: Dictionary = {}
	var round_ok: bool = true
	for r: Array in rounds:
		var seen: Dictionary = {}
		for p: Array in r:
			if seen.has(p[0]) or seen.has(p[1]):
				round_ok = false
			seen[p[0]] = true
			seen[p[1]] = true
			pairs[str(p[0]) + ">" + str(p[1])] = int(pairs.get(str(p[0]) + ">" + str(p[1]), 0)) + 1
		if seen.size() != 20:
			round_ok = false
	check(round_ok, "berger: cada time joga 1 vez por rodada")
	check(pairs.size() == 380, "berger: todos os confrontos com mando e contramando (%d)" % pairs.size())
	var odd: Array = StageEngine.berger(["A", "B", "C", "D", "E"])
	check(odd.size() == 5 and (odd[0] as Array).size() == 2, "berger: número ímpar com folga")
	# desempate por confronto direto (Espanha)
	var table: Dictionary = {}
	StageEngine.add_result(table, "A", "B", 2, 0)
	StageEngine.add_result(table, "B", "A", 1, 0)
	StageEngine.add_result(table, "A", "C", 0, 4)
	StageEngine.add_result(table, "B", "C", 0, 1)
	# A e B: 3 pts; B tem saldo melhor (-2 x -3), A venceu o confronto direto (2-1 no agregado)
	var res: Array = [["A", "B", 2, 0], ["B", "A", 1, 0], ["A", "C", 0, 4], ["B", "C", 0, 1]]
	var by_h2h: Array = StageEngine.rank(["A", "B", "C"], table, ["points", "h2h", "goal_diff"], res)
	var by_gd: Array = StageEngine.rank(["A", "B", "C"], table, ["points", "goal_diff", "h2h"], res)
	check(by_h2h[0] == "C" and by_h2h[1] == "A" and by_gd[1] == "B", "desempate: confronto direto x saldo de gols")
	check(StageEngine.bracket_order(8) == [1, 8, 4, 5, 2, 7, 3, 6], "chave: ordem dos cabeças de chave")
	var slots: Array = StageEngine.group_cross_slots(["A1", "B1", "C1", "D1", "A2", "B2", "C2", "D2"], 4)
	check(slots == ["A1", "B2", "C1", "D2", "B1", "A2", "D1", "C2"], "chave: cruzamento de grupos")
	var groups: Array = StageEngine.draw_groups(RngUtil.make("g"), ["a1", "a2", "b1", "b2", "c1", "c2", "d1", "d2"], 2,
		{"a1": "X", "a2": "X"}, {})
	check((groups[0] as Array).size() == 4 and not ("a1" in groups[0] and "a2" in groups[0]), "sorteio: potes e conflito de país")


func _test_calendar() -> void:
	var d: Dictionary = SeasonCalendar.date_of(2027, 0, 0)
	var unix: int = Time.get_unix_time_from_datetime_dict({"year": d["year"], "month": d["month"], "day": d["day"], "hour": 12})
	check(int(Time.get_datetime_dict_from_unix_time(unix)["weekday"]) == 1, "calendário: semana começa na segunda")
	check(SeasonCalendar.is_world_cup_year(2026) and not SeasonCalendar.is_world_cup_year(2027) and SeasonCalendar.is_world_cup_year(2030),
		"calendário: Copa do Mundo a cada 4 anos")
	check(SeasonCalendar.runs_in_year(GameData.get_competition("WC"), 2030) and not SeasonCalendar.runs_in_year(GameData.get_competition("WC"), 2028),
		"calendário: edição da Copa só em ano de Copa")
	check(SeasonCalendar.runs_in_year(GameData.get_competition("EURO"), 2028) and SeasonCalendar.runs_in_year(GameData.get_competition("WCQ_UEFA"), 2028),
		"calendário: Euro e eliminatórias em 2028")
	check(SeasonCalendar.season_label("europeu", 2026) == "2026/27", "calendário: rótulo europeu")
	var blocked: Dictionary = SeasonCalendar.league_blocked(2026, "UEFA", 52, 103)
	var slots: Array = SeasonCalendar.allocate(38, [66, 101], [64, 103], blocked, {}, -1)
	var uniq: Dictionary = {}
	var ok: bool = slots.size() == 38
	var last: int = -1
	for s: Array in slots:
		var code: int = int(s[0]) * 10 + int(s[1])
		if uniq.has(code) or blocked.has(int(s[0])) or code <= last:
			ok = false
		uniq[code] = true
		last = code
	check(ok, "calendário: 38 datas únicas, ordenadas, fora das datas FIFA")


func _test_match_simulator() -> void:
	var w: Dictionary = {"seed": "sim", "base_year": 2026, "abs_week": 60, "teams": {}, "players": {}, "managers": {},
		"nations": {}, "injured": {}, "user": {}}
	CompetitionRunner._add_team(w, GameData.get_team("ESP_MER"), 2027)
	CompetitionRunner._add_team(w, GameData.get_team("ESP_CAR"), 2027)
	CompetitionRunner._add_team(w, GameData.get_team("ESP_BLA"), 2027)
	var strong: Dictionary = CompetitionRunner.team_context(w, "ESP_MER")
	var weak: Dictionary = CompetitionRunner.team_context(w, "ESP_CAR")
	var peer: Dictionary = CompetitionRunner.team_context(w, "ESP_BLA")
	var r1: Dictionary = MatchSimulator.simulate(strong, weak, RngUtil.make("x"), {})
	var r2: Dictionary = MatchSimulator.simulate(strong, weak, RngUtil.make("x"), {})
	check(JSON.stringify(r1) == JSON.stringify(r2), "simulação: determinística com a mesma seed")
	for k: String in GameState.empty_match_result():
		check(r1.has(k), "simulação: MatchResult tem " + k)
	var goals_ok: bool = true
	var g_home: int = 0
	for e: Dictionary in r1["events"]:
		check(str(e["type"]) in Consts.MATCH_EVENT_TYPES, "simulação: tipo de evento válido " + str(e["type"]))
		if str(e["type"]) in ["goal", "penalty_scored", "own_goal"] and e["team"] == "home":
			g_home += 1
	check(g_home == int(r1["home_goals"]), "simulação: eventos de gol batem com o placar")
	var rng: RandomNumberGenerator = RngUtil.make("calib")
	var wins: int = 0
	var draws: int = 0
	var total: int = 0
	var n: int = 600
	for i: int in n:
		var r: Dictionary = MatchSimulator.simulate(strong, peer, rng, {"events": "key"})
		total += int(r["home_goals"]) + int(r["away_goals"])
		if int(r["home_goals"]) > int(r["away_goals"]):
			wins += 1
		elif int(r["home_goals"]) == int(r["away_goals"]):
			draws += 1
	var avg: float = float(total) / float(n)
	check(avg > 2.0 and avg < 3.4, "simulação: média de gols plausível (%.2f)" % avg)
	check(float(draws) / n > 0.15 and float(draws) / n < 0.35, "simulação: empates plausíveis (%.0f%%)" % (100.0 * draws / n))
	var fav: int = 0
	for i2: int in 300:
		var r3: Dictionary = MatchSimulator.simulate(strong, weak, rng, {"events": "key"})
		if int(r3["home_goals"]) > int(r3["away_goals"]):
			fav += 1
	check(fav > 150, "simulação: favorito em casa vence a maioria (%d/300)" % fav)
	var ko_ok: bool = true
	for i3: int in 120:
		var r4: Dictionary = MatchSimulator.simulate(peer, strong, rng, {"knockout": true, "agg_home_before": 1, "agg_away_before": 1})
		if r4["winner_team_id"] == "":
			ko_ok = false
		if int(r4["home_goals"]) == int(r4["away_goals"]) and int(r4["home_pens"]) == int(r4["away_pens"]):
			ko_ok = false
	check(ko_ok, "simulação: mata-mata nunca termina empatado (agregado + pênaltis)")
	var full: Dictionary = MatchSimulator.simulate(strong, weak, rng, {"user_player_id": str(strong["players"][9]["id"])})
	check(int(full["user_player"]["minutes"]) > 0, "simulação: estatísticas do jogador do usuário")


# ------------------------------------------------------------------------------------------ temporada inteira

func _test_world_season() -> void:
	var t0: int = Time.get_ticks_msec()
	var world: Dictionary = CompetitionRunner.create_world("teste-dados", 2026)
	var t_create: int = Time.get_ticks_msec() - t0
	check(int(world["abs_week"]) == SeasonCalendar.to_abs(2025, 2026, 0), "mundo: começa em janeiro do ano inicial")
	check((world["players"] as Dictionary).size() > 9000, "mundo: elencos gerados (%d jogadores)" % (world["players"] as Dictionary).size())
	check(not CompetitionRunner.edition_id(world, "ENG_1").is_empty(), "mundo: temporada europeia em andamento pré-simulada")
	var eng_start: Array = (world["league_teams"]["ENG_1"] as Array).duplicate()
	t0 = Time.get_ticks_msec()
	var played: int = CompetitionRunner.simulate_weeks(world, 52)
	var t_season: int = Time.get_ticks_msec() - t0
	print("  mundo: criação %d ms, 1 temporada (%d jogos) em %d ms" % [t_create, played, t_season])
	check(played > 7000, "temporada: milhares de jogos simulados (%d)" % played)
	check(t_season < SIM_BUDGET_MS, "temporada: tempo aceitável (%d ms)" % t_season)
	var h: Dictionary = world["history"]
	# campeões definidos para todas as ligas e competições anuais do ano
	for l: Dictionary in GameData.all_leagues():
		var lid: String = str(l["id"])
		check(h.has(lid) and str(h[lid][h[lid].size() - 1]["champion"]) != "", "temporada: campeão de " + lid)
	for cid: String in ["BRA_CUP", "EST_SP", "EST_RJ", "EST_MG", "EST_RS", "REG_NE", "CONT_SA1", "CONT_SA2", "CONT_NA", "CWC",
			"ENG_CUP", "ESP_CUP", "CONT_EU1", "CONT_EU2", "CONT_AS", "CONT_AF", "BRA_SC", "ENG_LCUP"]:
		check(h.has(cid) and str(h[cid][h[cid].size() - 1]["champion"]) != "", "temporada: campeão de " + cid)
	# Copa do Mundo no ano certo (2026) com 32 seleções
	check(h.has("WC") and int(h["WC"][0]["year"]) == 2026 and (h["WC"][0]["final_order"] as Array).size() == 32,
		"temporada: Copa do Mundo 2026 com 32 seleções")
	check(not h.has("EURO") and not h.has("COPA_AM"), "temporada: sem Euro/Copa América em 2026")
	# coerência das tabelas e mata-matas
	var tables_ok: bool = true
	var ko_ok: bool = true
	var equal_games: bool = true
	for inst: Variant in world["comps"]:
		var c: Dictionary = world["comps"][inst]
		var fixtures: Array = c["fixtures"]
		for st: Dictionary in c["stages"]:
			for g: Dictionary in st.get("groups", []):
				var gf: int = 0
				var ga: int = 0
				var played_set: Dictionary = {}
				for t: Variant in g["table"]:
					var row: Array = g["table"][t]
					gf += int(row[4])
					ga += int(row[5])
					if int(row[6]) != int(row[1]) * 3 + int(row[2]) and not st["spec"].has("carry"):
						tables_ok = false
					if int(row[0]) != int(row[1]) + int(row[2]) + int(row[3]):
						tables_ok = false
					played_set[int(row[0])] = true
				if gf != ga:
					tables_ok = false
				if str(st["status"]) == "done" and str(st["type"]) == "league" and played_set.size() > 1:
					equal_games = false
			if str(st["type"]) == "knockout" and str(st["status"]) == "done":
				for lg: Dictionary in st.get("log", []):
					for tie: Dictionary in lg["ties"]:
						if str(tie["w"]) == "":
							ko_ok = false
		for fx: Dictionary in fixtures:
			if int(fx["hg"]) < 0 or not bool(fx["k"]):
				continue
			var tie_rule: String = CompetitionRunner._tie_rule(c, fx)
			var agg: Array = CompetitionRunner._agg_before(c, fx)
			if tie_rule == "penalties" and int(fx["hg"]) + int(agg[0]) == int(fx["ag"]) + int(agg[1]) and int(fx["hp"]) == int(fx["ap"]):
				ko_ok = false
	check(tables_ok, "temporada: tabelas coerentes (PTS = 3V+E, J = V+E+D, GP = GC)")
	check(equal_games, "temporada: todos os times com o mesmo nº de jogos nos pontos corridos")
	check(ko_ok, "temporada: mata-mata sem empate final (pênaltis/agregado)")
	# acesso e rebaixamento aplicados (Inglaterra 2025/26 -> 2026/27)
	var eng_now: Array = world["league_teams"]["ENG_1"]
	var changed: int = 0
	for t2: Variant in eng_now:
		if not t2 in eng_start:
			changed += 1
	check(eng_now.size() == 20 and changed == 3, "temporada: 3 sobem e 3 descem na Inglaterra (%d)" % changed)
	var promo: Array = h["ENG_2"][h["ENG_2"].size() - 1]["promoted"]
	check(promo.size() == 3 and str(promo[2]) != "", "temporada: 2 acessos diretos + vencedor do playoff")
	var mex: Dictionary = h["MEX_1"][h["MEX_1"].size() - 1]
	check((mex["titles"] as Array).size() == 2, "temporada: México com campeões do Apertura e do Clausura")
	var rows: Array[Dictionary] = CompetitionRunner.standings(world, "BRA_1")
	check(rows.size() == 20 and int(rows[0]["played"]) == 38 and int(rows[0]["points"]) >= int(rows[19]["points"]),
		"temporada: tabela do Brasileirão com 38 rodadas")
	check(not CompetitionRunner.top_scorers(world, "BRA_1", 3).is_empty(), "temporada: artilharia")
	# virada de temporada aconteceu (julho): idades e novos jogadores
	var rnc: Array[Dictionary] = CompetitionRunner.team_squad(world, "BRA_RNC")
	check(rnc.size() >= 22 and rnc.size() <= 30, "virada: elenco reposto (%d)" % rnc.size())
	# seleções
	var bra: Array[Dictionary] = CompetitionRunner.national_squad(world, "BRA")
	check(bra.size() >= 23, "seleção: Brasil convocado (%d)" % bra.size())
	var nat_ok: bool = true
	for p: Dictionary in bra:
		if str(p["nationality"]) != "BRA":
			nat_ok = false
	check(nat_ok, "seleção: só jogadores do país")
	# próximos jogos e registro de resultado
	CompetitionRunner.simulate_weeks(world, 6)
	var nxt: Dictionary = CompetitionRunner.next_fixture(world, "ENG_ART")
	check(not nxt.is_empty() and str(nxt["date_label"]) != "", "calendário do time: próximo jogo")
	if not nxt.is_empty():
		var res: Dictionary = GameState.empty_match_result()
		res["home_goals"] = 3
		res["away_goals"] = 1
		check(CompetitionRunner.record_result(world, str(nxt["ref"]), res), "registro: resultado do usuário aceito")
		var after: Dictionary = CompetitionRunner.fixture_info(world, str(nxt["ref"]))
		check(bool(after["played"]) and int(after["home_goals"]) == 3, "registro: placar gravado")
		check(not CompetitionRunner.record_result(world, str(nxt["ref"]), res), "registro: não grava duas vezes")
		var cfg: Dictionary = CompetitionRunner.match_config(world, CompetitionRunner.next_fixture(world, "ENG_ART")["ref"])
		check((cfg.get("home_squad", []) as Array).size() >= 11 and str(cfg.get("competition_name", "")) != "", "MatchConfig a partir do calendário")
	# GameData com world
	GameData.world = world
	check(GameData.national_team("ARG")["squad"].size() >= 23, "GameData: national_team com convocados")
	check(not GameData.competitions_for_team("ENG_ART").is_empty(), "GameData: competitions_for_team")
	# salvar/carregar
	var path: String = "user://test_tmp/world_test.bin"
	t0 = Time.get_ticks_msec()
	check(CompetitionRunner.save_world(world, path), "save: world salvo")
	var loaded: Dictionary = CompetitionRunner.load_world(path)
	print("  save/load binário: %d ms, %.1f MB" % [Time.get_ticks_msec() - t0, FileAccess.get_file_as_bytes(path).size() / 1048576.0])
	check((loaded.get("players", {}) as Dictionary).size() == (world["players"] as Dictionary).size(), "save: world carregado igual")
	CompetitionRunner.simulate_weeks(loaded, 1)
	check(int(loaded["abs_week"]) == int(world["abs_week"]) + 1, "save: world carregado continua simulando")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	GameData.clear_world()
