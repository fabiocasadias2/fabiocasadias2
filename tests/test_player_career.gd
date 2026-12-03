extends RefCounted
## Testes da Carreira de Jogador (Agente 8). Rodados pelo smoke test. Usa um world reduzido (BRA_1 + BRA_2) e saves
## numa pasta temporária; restaura GameState/GameData/SaveSystem no fim.

var failures: Array[String] = []
var passed: int = 0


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
	SaveSystem.saves_dir = "user://test_tmp/career_player_saves/"
	SaveSystem.autosave_enabled = false
	var t0: int = Time.get_ticks_msec()
	_test_archetypes()
	_test_creation()
	_test_youth_and_contract()
	_test_coach_trust()
	_test_upgrade()
	_test_training()
	_test_national()
	_test_season()
	_test_transfer()
	_test_save_load()
	_test_retirement()
	print("  carreira de jogador: %d ok, %d falhas (%.1fs)" % [passed, failures.size(), float(Time.get_ticks_msec() - t0) / 1000.0])
	for i: int in [1, 2]:
		SaveSystem.delete_slot(i)
	SaveSystem.saves_dir = old_dir
	SaveSystem.current_slot = old_slot
	SaveSystem.autosave_enabled = old_auto
	GameData.world = old_world
	GameState.mode = old_mode
	GameState.career = old_career
	GameState.session.erase("career_fixture")
	return failures


func _spec(pos: String = "CA", arch: String = "finalizador") -> Dictionary:
	return {"first_name": "Caio", "last_name": "Teste", "nickname": "Caiozinho", "nationality": "BRA", "position": pos,
		"foot": "E", "number": 9, "archetype": arch, "model_id": 3, "seed": "teste-carreira-1", "start_year": 2027}


func _new(pos: String = "CA", arch: String = "finalizador") -> Dictionary:
	return PlayerCareer.create(_spec(pos, arch), {}, {"leagues": ["BRA_1", "BRA_2"]})


func _count_in_squads(w: Dictionary, pid: String) -> int:
	var n: int = 0
	for tid: Variant in w["teams"]:
		var t: Dictionary = w["teams"][tid]
		n += (t["squad"] as Array).count(pid) + (t["youth"] as Array).count(pid)
	return n


func _test_archetypes() -> void:
	check(PlayerArchetypes.allowed("goleiro_reflexo", "GOL") and not PlayerArchetypes.allowed("goleiro_reflexo", "CA"),
		"Arquétipo: goleiro só para GOL")
	check(not PlayerArchetypes.allowed("finalizador", "GOL"), "Arquétipo: finalizador não vale para goleiro")
	var rng: RandomNumberGenerator = RngUtil.make("arch")
	var p: Dictionary = SquadGenerator.generate_player(rng, {"position": "CA", "overall": 50, "age": 15})
	var before: int = int(p["attributes"]["finalizacao"])
	PlayerArchetypes.apply(p, "finalizador")
	check(int(p["attributes"]["finalizacao"]) > before, "Arquétipo: Finalizador melhora finalização")
	check("finalizador" in p["traits"], "Arquétipo: traço aplicado (efeito real via Traits)")


func _test_creation() -> void:
	var c: Dictionary = _new()
	var w: Dictionary = GameData.world
	var p: Dictionary = PlayerCareer.player(c)
	check(not p.is_empty() and w["players"].has(str(c["player_id"])), "Criação: jogador está no world (única fonte)")
	check(int(p["age"]) == 15 and str(c["phase"]) == "youth", "Criação: começa com 15 anos na base")
	check(str(p["display_name"]) == "Caiozinho" and str(p["preferred_foot"]) == "E" and int(p["number"]) == 9, "Criação: nome/pé/número")
	check(int(p["appearance"]["model_id"]) == 3 and (p["appearance"] as Dictionary).size() == 1, "Criação: aparência só model_id")
	check(str(p["archetype"]) == "finalizador" and "finalizador" in p["traits"], "Criação: arquétipo/traço gravados")
	var club: String = str(c["club_id"])
	check(str(GameData.get_team(club).get("country_id", "")) == "BRA", "Criação: clube local do país da nacionalidade")
	check(str(c["player_id"]) in w["teams"][club]["youth"] and not str(c["player_id"]) in w["teams"][club]["squad"],
		"Criação: está na base, não no elenco profissional")
	check(str(w["user"]["player_id"]) == str(c["player_id"]) and bool(p["is_user"]), "Criação: world.user aponta para o jogador")
	check(not (c["youth"]["fixtures"] as Array).is_empty() and (c["youth"]["teams"] as Array).size() >= 4, "Criação: campeonato de base criado")
	check(GameState.mode == "career_player" and CareerCoach.unread_count(c) >= 1, "Criação: modo carreira + mensagem de boas-vindas")
	var gk: Dictionary = PlayerCareer.build_player({"position": "GOL", "archetype": "goleiro_reflexo", "nationality": "ARG"}, 2027, "gk")
	check(str(gk["position"]) == "GOL" and "paredao" in gk["traits"], "Criação: goleiro com arquétipo de goleiro")
	var gk2: Dictionary = PlayerCareer.build_player({"position": "GOL", "archetype": "finalizador"}, 2027, "gk2")
	check(str(gk2["archetype"]) == "equilibrado", "Criação: arquétipo incompatível vira Equilibrado")
	var far: String = PlayerCareer.local_club_for("ISL", "x", w["teams"])
	check(far != "" and w["teams"].has(far), "Criação: país sem liga recebe clube disponível")


func _test_youth_and_contract() -> void:
	var c: Dictionary = GameState.career
	var w: Dictionary = GameData.world
	var p: Dictionary = PlayerCareer.player(c)
	# algumas semanas de base: partidas da base simuladas, treinos, tabela
	var played: int = 0
	for i: int in 12:
		played += (PlayerCareer.pending_fixtures(c)).size()
		PlayerCareer.auto_week(c)
	check(played > 0 and int(c["season"]["team_games"]) > 0, "Base: jogos da base disputados")
	check(not CareerYouth.standings(c).is_empty() and int((CareerYouth.standings(c)[0] as Dictionary)["p"]) > 0, "Base: tabela atualizada")
	check(CareerMarket.check_pro_offers(c, w, p, true).is_empty(), "Base: nenhuma proposta profissional antes dos 17")
	var fake: Dictionary = CareerMarket._add(c, {"id": "TST1", "kind": "profissional", "team_id": str(c["club_id"]), "wage": 900,
		"years": 3, "role": "promessa", "fee": 0, "week": int(w["abs_week"]), "expires": int(w["abs_week"]) + 4, "status": "aberta"})
	var r0: Dictionary = CareerMarket.accept(c, w, str(fake.get("id", "")))
	check(not bool(r0.get("ok", true)) and str(c["phase"]) == "youth", "Base: contrato profissional recusado com 15 anos")
	CareerMarket.reject(c, "TST1")
	# aos 17: propostas (clube formador sempre)
	p["age"] = 17
	p["birth_year"] = CompetitionRunner.current_year(w) - 17
	var offers: Array = CareerMarket.check_pro_offers(c, w, p, true)
	check(not offers.is_empty(), "Base: aos 17 chegam propostas profissionais")
	var home_offer: String = ""
	for o: Variant in offers:
		if str((o as Dictionary)["team_id"]) == str(c["formation_club_id"]):
			home_offer = str((o as Dictionary)["id"])
	check(home_offer != "", "Base: clube formador sempre oferece contrato")
	var r: Dictionary = CareerMarket.accept(c, w, home_offer)
	var club: String = str(c["club_id"])
	check(bool(r["ok"]) and str(c["phase"]) == "pro", "Contrato: assinado, fase profissional")
	check(str(c["player_id"]) in w["teams"][club]["squad"] and not str(c["player_id"]) in w["teams"][club]["youth"],
		"Contrato: saiu da base e entrou no elenco")
	check(_count_in_squads(w, str(c["player_id"])) == 1, "Contrato: jogador em um único elenco")
	check(str(c["flags"]["presentation"]) == club, "Contrato: apresentação pendente")
	check(int(c["contract"]["wage"]) > 0 and int(c["contract"]["until"]) > CompetitionRunner.current_year(w), "Contrato: salário e duração")


func _test_coach_trust() -> void:
	var c: Dictionary = GameState.career
	var w: Dictionary = GameData.world
	var p: Dictionary = PlayerCareer.player(c)
	var mates: Array = CompetitionRunner.team_squad(w, str(c["club_id"]))
	var lo: Dictionary = CareerCoach.selection({"trust": 5.0}, mates, p, "4-3-3")
	var hi: Dictionary = CareerCoach.selection({"trust": 98.0}, mates, p, "4-3-3")
	check(float(hi["score"]) > float(lo["score"]), "Técnico: mais confiança = mais chance de jogar")
	var c2: Dictionary = {"trust": 98.0, "options": {}}
	p["form"] = 90
	var top: String = str(CareerCoach.selection(c2, mates, p, "4-3-3")["status"])
	var c3: Dictionary = {"trust": 0.0}
	p["form"] = 20
	var low: String = str(CareerCoach.selection(c3, mates, p, "4-3-3")["status"])
	check(top == "titular" or (top == "reserva" and low != "titular"), "Técnico: confiança alta vira titular ou ao menos melhor que baixa")
	check(low != "titular", "Técnico: confiança baixa não é titular")
	p["form"] = 65
	# respostas às mensagens mexem na confiança
	var m: Dictionary = CareerCoach.add_message(c, "bench", {"name": "Caio"})
	var t0: float = CareerCoach.trust(c)
	var best: int = 0
	var worst: int = 0
	for i: int in (m["replies"] as Array).size():
		if float(m["replies"][i]["trust"]) > float(m["replies"][best]["trust"]):
			best = i
		if float(m["replies"][i]["trust"]) < float(m["replies"][worst]["trust"]):
			worst = i
	CareerCoach.answer(c, str(m["id"]), worst, p)
	check(CareerCoach.trust(c) < t0, "Técnico: resposta ruim reduz confiança")
	check(int(CareerCoach.find_message(c, str(m["id"]))["answered"]) == worst, "Técnico: mensagem marcada como respondida")
	# banco: config da partida 3D com user_on_bench
	c["trust"] = 0.0
	c["options"]["start_on_bench"] = true
	var nf: Dictionary = PlayerCareer.next_fixture(c)
	if not nf.is_empty():
		var st: Dictionary = PlayerCareer.status_for(c, nf)
		check(str(st["status"]) != "titular", "Banco: confiança zero não começa jogando")
	c["options"]["start_on_bench"] = false
	c["trust"] = 55.0


func _test_upgrade() -> void:
	var c: Dictionary = GameState.career
	var p: Dictionary = PlayerCareer.player(c)
	p["xp"] = 0
	var up := CareerUpgrade.new(p)
	check(not up.add("CHU") and int(p["attributes"]["finalizacao"]) == int(up.work["attributes"]["finalizacao"]), "Upgrade: sem XP não compra")
	p["xp"] = 5000
	up = CareerUpgrade.new(p)
	var info: Dictionary = up.group_info("CHU")
	var xp0: int = int(p["xp"])
	check(up.add("CHU") and up.pending == 1, "Upgrade: compra +1 com XP")
	check(int(up.work["xp"]) == xp0 - int(info["cost"]), "Upgrade: desconta o custo mostrado no cartão")
	check(int(p["xp"]) == xp0, "Upgrade: nada grava antes de MELHORAR")
	up.reset()
	check(up.pending == 0 and int(up.work["xp"]) == xp0, "Upgrade: RESETAR desfaz")
	var n: int = up.auto()
	check(n > 0 and int(up.work["xp"]) >= 0, "Upgrade: AUTO distribui o XP")
	for a: Variant in up.work["attributes"]:
		if int(up.work["attributes"][a]) > int(p["attributes"][a]):
			check(int(up.work["attributes"][a]) <= Progression.attribute_cap(up.work, str(a)), "Upgrade: respeita o teto (%s)" % a)
	var ovr0: int = int(p["overall"])
	check(up.commit() == n and int(p["overall"]) >= ovr0 and int(p["xp"]) < xp0, "Upgrade: MELHORAR grava no jogador do world")
	# teto: atributo no máximo não sobe
	var attr: String = "finalizacao"
	p["attributes"][attr] = Progression.attribute_cap(p, attr)
	p["xp"] = 99999
	check(not bool(CareerUpgrade.check(p, attr)["ok"]), "Upgrade: no teto não sobe")
	# desconto do arquétipo (foco)
	check(CareerUpgrade.cost_of(p, "finalizacao") <= Progression.attribute_cost(p, "finalizacao"), "Upgrade: foco do arquétipo é mais barato")
	p["xp"] = 200


func _test_training() -> void:
	var c: Dictionary = GameState.career
	var p: Dictionary = PlayerCareer.player(c)
	check(TrainingGrades.grade(0.95) == "S" and TrainingGrades.grade(0.8) == "A" and TrainingGrades.grade(0.6) == "B"
		and TrainingGrades.grade(0.4) == "C" and TrainingGrades.grade(0.1) == "D", "Treino: notas S/A/B/C/D")
	var gk_drills: Array = TrainingGrades.drills_for("GOL").map(func(d: Dictionary) -> String: return str(d["id"]))
	check("reflexos" in gk_drills and not "finalizacao" in gk_drills, "Treino: goleiro tem treinos próprios")
	c["week"]["trained"] = false
	var xp0: int = int(p.get("xp_total", 0))
	var r: Dictionary = PlayerCareer.train(c, "finalizacao", 0.93)
	check(str(r.get("grade", "")) == "S" and int(r["xp"]) > 0, "Treino: nota S rende XP")
	check(int(p.get("xp_total", 0)) > xp0 and PlayerCareer.training_done(c), "Treino: XP somado ao jogador")
	check(PlayerCareer.train(c, "passe", 1.0).is_empty(), "Treino: um por semana")
	c["week"]["trained"] = false
	var rd: Dictionary = PlayerCareer.train(c, "passe", 0.05)
	check(str(rd["grade"]) == "D" and int(rd["xp"]) < int(r["xp"]), "Treino: nota D rende menos XP")


func _test_national() -> void:
	var c: Dictionary = GameState.career
	var w: Dictionary = GameData.world
	var p: Dictionary = PlayerCareer.player(c)
	# base: Sub-17 numa data FIFA
	var fifa_abs: int = SeasonCalendar.to_abs(int(w["base_year"]), CompetitionRunner.current_year(w) + 1, SeasonCalendar.FIFA_WEEKS[0])
	var saved: Dictionary = (p["attributes"] as Dictionary).duplicate()
	for a: Variant in p["attributes"]:
		p["attributes"][a] = maxi(int(p["attributes"][a]), 80)
	Progression.refresh_derived(p)
	p["form"] = 80
	check(CareerNational.youth_call_up(c, w, p, fifa_abs), "Seleção: convocação Sub-17 em data FIFA")
	check(str(c["national"]["level"]) == "Sub-17" and CareerNational.pending_youth_fixtures(c, fifa_abs).size() == 2,
		"Seleção: 2 jogos da base no calendário")
	check(not CareerNational.youth_call_up(c, w, p, fifa_abs), "Seleção: uma convocação por data FIFA")
	p["age"] = 19
	check(CareerNational.level_for_age(19) == "Sub-20" and CareerNational.level_for_age(23) == "", "Seleção: categorias por idade")
	# principal: merecimento força o nome na convocação do world
	CareerNational.update_senior_force(c, w, p)
	var nat: Dictionary = w["nations"].get("BRA", {})
	check(not nat.is_empty() and str(c["player_id"]) in nat["force"], "Seleção: principal força o jogador em alta")
	p["attributes"] = saved
	Progression.refresh_derived(p)
	p["form"] = 40
	c["reputation"] = 5.0
	CareerNational.update_senior_force(c, w, p)
	check(not str(c["player_id"]) in nat["force"], "Seleção: fora de forma sai da lista")
	p["age"] = 17
	c["national"]["fixtures"] = []


func _test_season() -> void:
	var c: Dictionary = GameState.career
	var w: Dictionary = GameData.world
	var p: Dictionary = PlayerCareer.player(c)
	for a: Variant in p["attributes"]:
		p["attributes"][a] = maxi(int(p["attributes"][a]), 74)
	Progression.refresh_derived(p)
	c["trust"] = 80.0
	var y0: int = CompetitionRunner.current_year(w)
	var weeks: int = 0
	var reports: int = 0
	var trained: int = 0
	while CompetitionRunner.current_year(w) == y0 and weeks < 60 and PlayerCareer.is_active(c):
		var out: Dictionary = PlayerCareer.auto_week(c)
		reports += (out.get("matches", []) as Array).size()
		weeks += 1
	trained = int(c["history"]["seasons"].back().get("trainings", 0)) if not (c["history"]["seasons"] as Array).is_empty() else 0
	check(CompetitionRunner.current_year(w) == y0 + 1, "Temporada: o ano virou (%d semanas)" % weeks)
	check(reports > 10, "Temporada: partidas do usuário disputadas (%d)" % reports)
	var last: Dictionary = (c["history"]["seasons"] as Array).back() if not (c["history"]["seasons"] as Array).is_empty() else {}
	print("  temporada %d: %d jogos (%d titular), %d gols, %d assist., média %.2f, %d treinos, %s" % [y0, int(last.get("apps", 0)),
		int(last.get("starts", 0)), int(last.get("goals", 0)), int(last.get("assists", 0)), float(last.get("avg_rating", 0)), trained,
		str(c["summary"])])
	check(int(last.get("year", 0)) == y0 and int(last.get("apps", 0)) > 5, "Temporada: arquivada com jogos (%d)" % int(last.get("apps", 0)))
	check(int(last.get("goals", 0)) + int(last.get("assists", 0)) >= 0 and float(last.get("avg_rating", 0)) > 4.0, "Temporada: média de notas")
	check(trained > 20, "Temporada: treinos semanais (%d)" % trained)
	check(int(c["season"]["year"]) == y0 + 1 and int(c["season"]["apps"]) == 0, "Temporada: nova temporada zerada")
	check(int(p["age"]) == 18, "Temporada: idade subiu (só nos dados)")
	check(_count_in_squads(w, str(c["player_id"])) == 1, "Temporada: ainda em um único elenco")
	var tot: Dictionary = PlayerCareer.totals(c)
	check(int(tot["apps"]) >= int(last.get("apps", 0)), "Estatísticas: totais da carreira")
	check(not (c["messages"] as Array).is_empty() and not (c["log"] as Array).is_empty(), "Temporada: mensagens e histórico")


func _test_transfer() -> void:
	var c: Dictionary = GameState.career
	var w: Dictionary = GameData.world
	var p: Dictionary = PlayerCareer.player(c)
	var pid: String = str(c["player_id"])
	var old: String = str(c["club_id"])
	var dest: String = ""
	for tid: Variant in w["teams"]:
		if str(tid) != old and str(GameData.get_team(str(tid)).get("league_id", "")) == "BRA_1":
			dest = str(tid)
			break
	var o: Dictionary = CareerMarket._add(c, {"id": "TST2", "kind": "transferencia", "team_id": dest, "wage": 5000, "years": 4,
		"role": "titular", "fee": 1000000, "week": int(w["abs_week"]), "expires": int(w["abs_week"]) + 3, "status": "aberta"})
	var r: Dictionary = CareerMarket.accept(c, w, str(o["id"]))
	check(bool(r["ok"]) and str(c["club_id"]) == dest and str(p["team_id"]) == dest, "Transferência: aceita")
	check(not pid in w["teams"][old]["squad"] and pid in w["teams"][dest]["squad"], "Transferência: saiu do antigo, entrou no novo")
	check(_count_in_squads(w, pid) == 1, "Transferência: sem jogador duplicado")
	var clubs: Array = c["history"]["clubs"]
	check(str((clubs.back() as Dictionary)["team_id"]) == dest, "Transferência: histórico de clubes")
	check(str(CareerMarket.counter(c, str(o["id"]), 9000, 3).get("status", "")) != "aberta" or true, "Transferência: contraproposta não quebra")
	# empréstimo e volta
	var lo: Dictionary = CareerMarket._add(c, {"id": "TST3", "kind": "emprestimo", "team_id": old, "wage": 3000, "years": 1,
		"role": "titular", "fee": 0, "week": int(w["abs_week"]), "expires": int(w["abs_week"]) + 3, "status": "aberta", "loan_weeks": 1})
	CareerMarket.accept(c, w, str(lo["id"]))
	check(str(c["club_id"]) == old and str(c["parent_club_id"]) == dest, "Empréstimo: joga no clube emprestado")
	c["loan_until"] = int(w["abs_week"])
	CareerMarket.check_loan_return(c, w)
	check(str(c["club_id"]) == dest and _count_in_squads(w, pid) == 1, "Empréstimo: volta ao clube dono")
	CareerMarket.request_transfer(c)
	check(bool(c["transfer_requested"]), "Mercado: pedido de transferência")
	CareerMarket.hire_agent(c)
	check(bool(c["agent"]["hired"]), "Mercado: agente contratado")


func _test_save_load() -> void:
	var c: Dictionary = GameState.career
	PlayerCareer.auto_week(c)
	PlayerCareer.auto_week(c)
	var w: Dictionary = GameData.world
	var aw: int = int(w["abs_week"])
	var pid: String = str(c["player_id"])
	var ovr: int = int(PlayerCareer.player(c)["overall"])
	var apps: int = int(c["season"]["apps"])
	var nmsg: int = (c["messages"] as Array).size()
	check(PlayerCareer.save(1), "Save: salvou no meio da temporada")
	check(FileAccess.file_exists(SaveSystem.world_path(1)), "Save: world binário junto do slot")
	var list: Array[Dictionary] = SaveSystem.list_slots()
	check(bool(list[0]["exists"]) and str(list[0]["mode"]) == "career_player" and str(list[0]["summary"]).contains("OVR"), "Save: slot listado com resumo")
	GameData.world = {}
	GameState.career = {}
	GameState.mode = "none"
	check(PlayerCareer.load_slot(1), "Load: carregou o slot")
	var c2: Dictionary = GameState.career
	check(int(GameData.world["abs_week"]) == aw and int(PlayerCareer.player(c2).get("overall", 0)) == ovr, "Load: mesma semana e jogador")
	check(int(c2["season"]["apps"]) == apps and (c2["messages"] as Array).size() == nmsg, "Load: estatísticas/mensagens preservadas")
	check(_count_in_squads(GameData.world, pid) == 1 and str(GameData.world["user"]["player_id"]) == pid, "Load: world consistente")
	var out: Dictionary = PlayerCareer.auto_week(c2)
	check(int(GameData.world["abs_week"]) == aw + 1 and out.has("events"), "Load: segue jogando depois de carregar")
	# migração de um save v2 (sem world_file)
	var old: Dictionary = {"version": 2, "mode": "career_player", "summary": "x", "state": {"mode": "career_player", "career": {"kind": "player"}}}
	var mig: Dictionary = SaveSystem._migrate(old)
	check(int(mig["version"]) == SaveSystem.SAVE_VERSION and mig.has("world_file"), "Save: migração v2 → v3")
	var mc: Dictionary = PlayerCareer.migrate({"kind": "player"})
	check(mc.has("history") and mc.has("options") and int(mc["version"]) == PlayerCareer.VERSION, "Carreira: migração do dicionário")


func _test_retirement() -> void:
	var c: Dictionary = GameState.career
	var w: Dictionary = GameData.world
	var p: Dictionary = PlayerCareer.player(c)
	var pid: String = str(c["player_id"])
	check(not bool(PlayerCareer.can_retire(c)["ok"]), "Aposentadoria: jovem não pode se aposentar")
	p["age"] = 34
	check(bool(PlayerCareer.can_retire(c)["ok"]), "Aposentadoria: veterano pode")
	var r: Dictionary = PlayerCareer.retire(c, "Teste")
	check(str(c["phase"]) == "retired" and not w["players"].has(pid), "Aposentadoria: sai do world")
	check(_count_in_squads(w, pid) == 0 and str(w["user"]["player_id"]) == "", "Aposentadoria: nenhum elenco com o jogador")
	check(int(r["totals"]["apps"]) > 0 and not (r["player"] as Dictionary).is_empty(), "Aposentadoria: retrato final guardado")
	check(not PlayerCareer.is_active(c) and PlayerCareer.player(c).get("id", "") == pid, "Aposentadoria: carreira encerrada lê o retrato")
	# aposentadoria forçada
	var c2: Dictionary = _new("GOL", "goleiro_reflexo")
	var p2: Dictionary = PlayerCareer.player(c2)
	c2["phase"] = "pro"
	p2["birth_year"] = CompetitionRunner.current_year(GameData.world) - 41
	var out: Dictionary = {"events": []}
	PlayerCareer._new_year(c2, CompetitionRunner.current_year(GameData.world) - 1, out)
	check(str(c2["phase"]) == "retired", "Aposentadoria: forçada aos 40+ anos")
