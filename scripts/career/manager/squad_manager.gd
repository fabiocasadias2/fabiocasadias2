class_name SquadManager
extends RefCounted
## Elenco do técnico (Etapa 9A): escalação/banco (gravados em `world.teams[clube].lineup/bench` com `manual = true`,
## então o simulador e o MatchConfig usam exatamente o que o técnico escolheu), capitão, funções, moral, condição
## física, forma, insatisfação, crises e disputa por posição. Tudo nos PlayerData do world (fonte única):
##   morale 0–100, fitness 0–100, form 0–100, unhappy_weeks, transfer_request (bool), squad_status (titular/rotacao/
##   reserva/promessa — expectativa de minutos).
##
## Fórmulas principais:
##   moral pós-jogo (jogou): (+4 vitória | 0 | −4 derrota) + (nota − 6,5)·2, × sensibilidade (Personality) e
##     × Motivador (ManagerProgression); clássico ×1,5. Titular esperado que não jogou: −3 × (1 + ambição/20).
##   condição pós-jogo: −22 · minutos/90 · (1,25 − fôlego/200) · desgaste da tática (pressão/ritmo).
##   semana: moral → 65 (10 %), capitão líder (liderança ≥ 15) +1 para todos, insatisfeito = moral < 40;
##     4+ semanas insatisfeito → pedido de transferência (crise) conforme Personality.crisis_chance.

const MIN_SQUAD := 18
const MAX_SQUAD := 32
const MIN_GK := 2
const BENCH_SIZE := 9


static func team(world: Dictionary, tid: String) -> Dictionary:
	return world["teams"].get(tid, {})


static func available(p: Dictionary) -> bool:
	return int(p.get("injury_weeks", 0)) <= 0 and int(p.get("suspended", 0)) <= 0


static func gk_count(world: Dictionary, tid: String) -> int:
	var n: int = 0
	for p: Dictionary in CompetitionRunner.team_squad(world, tid):
		if str(p.get("position", "")) == "GOL":
			n += 1
	return n


## Valida e grava a escalação. xi = 11 ids (ordem dos slots da formação; slot 0 = goleiro), bench = até 9 ids.
## Retorna {ok, reason}.
static func set_lineup(world: Dictionary, tid: String, xi: Array, bench: Array) -> Dictionary:
	var t: Dictionary = team(world, tid)
	if t.is_empty():
		return {"ok": false, "reason": "Clube inválido"}
	if xi.size() != 11:
		return {"ok": false, "reason": "A escalação precisa de 11 jogadores"}
	if bench.size() > BENCH_SIZE:
		return {"ok": false, "reason": "No máximo %d reservas" % BENCH_SIZE}
	var seen: Dictionary = {}
	for pid: Variant in xi + bench:
		var id: String = str(pid)
		if seen.has(id):
			return {"ok": false, "reason": "Jogador repetido na escalação"}
		seen[id] = true
		if not id in t["squad"]:
			return {"ok": false, "reason": "Jogador fora do elenco"}
		var p: Dictionary = world["players"][id]
		if not available(p):
			return {"ok": false, "reason": "%s está %s" % [p["display_name"], "lesionado" if int(p.get("injury_weeks", 0)) > 0 else "suspenso"]}
	if str(world["players"][str(xi[0])].get("position", "")) != "GOL":
		return {"ok": false, "reason": "O primeiro da escalação precisa ser goleiro"}
	var xs: Array = []
	for pid2: Variant in xi:
		xs.append(str(pid2))
	var bs: Array = []
	for pid3: Variant in bench:
		bs.append(str(pid3))
	t["lineup"] = xs
	t["bench"] = bs
	t["manual"] = true
	t["dirty"] = false
	_refresh_rating(world, t)
	return {"ok": true, "reason": ""}


static func _refresh_rating(world: Dictionary, t: Dictionary) -> void:
	var s: float = 0.0
	for pid: Variant in t["lineup"]:
		s += float(world["players"][str(pid)].get("overall", 60))
	if (t["lineup"] as Array).size() > 0:
		t["rating"] = snappedf(s / float((t["lineup"] as Array).size()), 0.1)


## Escalação automática (assistente): melhor 11 para a formação, poupando quem está com condição < 70 se houver
## alternativa do mesmo nível. Mantém `manual`.
static func auto_lineup(world: Dictionary, tid: String) -> void:
	var t: Dictionary = team(world, tid)
	if t.is_empty():
		return
	var ps: Array = []
	for p: Dictionary in CompetitionRunner.team_squad(world, tid):
		var q: Dictionary = p.duplicate()  # cópia rasa só para pontuar (overall ajustado pelo cansaço)
		var fit: int = int(p.get("fitness", 100))
		if fit < 75:
			q["overall"] = int(p.get("overall", 50)) - (75 - fit) / 2
		ps.append(q)
	var formation: String = str((t.get("tactics", {}) as Dictionary).get("formation", t.get("formation", "4-4-2")))
	var lb: Array = CompetitionRunner.pick_lineup(ps, formation)
	t["formation"] = formation
	t["lineup"] = lb[0]
	t["bench"] = lb[1]
	t["manual"] = true
	t["dirty"] = false
	_refresh_rating(world, t)


## Garante uma escalação válida antes dos jogos (conserta lesionados/suspensos/vendidos sem desfazer as escolhas).
static func ensure_lineup(world: Dictionary, tid: String) -> void:
	var t: Dictionary = team(world, tid)
	if (t.get("lineup", []) as Array).size() < 11:
		auto_lineup(world, tid)
		return
	CompetitionRunner.repair_manual_lineup(world, tid)
	_refresh_rating(world, t)


## Melhor capitão pela personalidade (liderança/profissionalismo/idade/overall) entre os titulares.
static func suggest_captain(world: Dictionary, tid: String) -> String:
	var best: String = ""
	var bv: float = -1.0
	for pid: Variant in team(world, tid).get("lineup", []):
		var p: Dictionary = world["players"].get(str(pid), {})
		var v: float = Personality.captain_score(p)
		if v > bv:
			bv = v
			best = str(pid)
	return best


## Papel esperado de minutos pela comparação com os titulares do mesmo setor (reaproveita CareerMarket).
static func expected_status(world: Dictionary, tid: String, p: Dictionary) -> String:
	return CareerMarket.expected_role(world, tid, p)


## Linhas para a tela de elenco (9B): dados do world + status.
static func squad_rows(world: Dictionary, tid: String) -> Array:
	var t: Dictionary = team(world, tid)
	var out: Array = []
	var y: int = CompetitionRunner.current_year(world)
	var tac: Dictionary = t.get("tactics", {})
	for p: Dictionary in CompetitionRunner.team_squad(world, tid):
		var pid: String = str(p["id"])
		var st: Dictionary = CompetitionRunner.player_season_stats(p, y)
		out.append({"id": pid, "name": str(p["display_name"]), "position": str(p["position"]), "age": int(p.get("age", 0)),
			"overall": int(p.get("overall", 0)), "potential": int(p.get("potential", 0)), "morale": int(p.get("morale", 70)),
			"fitness": int(p.get("fitness", 100)), "form": int(p.get("form", 60)), "value": int(p.get("value", 0)),
			"wage": int(p.get("wage", 0)), "contract_until": int(p.get("contract_until", y)), "number": int(p.get("number", 0)),
			"injury_weeks": int(p.get("injury_weeks", 0)), "suspended": int(p.get("suspended", 0)),
			"starter": pid in t.get("lineup", []), "bench": pid in t.get("bench", []),
			"captain": str(tac.get("captain", "")) == pid, "role": str((tac.get("roles", {}) as Dictionary).get(pid, "")),
			"status": str(p.get("squad_status", "")), "unhappy": int(p.get("unhappy_weeks", 0)) > 0,
			"transfer_request": bool(p.get("transfer_request", false)), "loan_from": str((p.get("loan", {}) as Dictionary).get("from", "")),
			"personality": Personality.of(p).duplicate(), "labels": Personality.labels(p),
			"apps": int(st["apps"]), "goals": int(st["goals"]), "assists": int(st["assists"]), "avg_rating": float(st["avg_rating"])})
	return out


## Consequências de uma partida para o elenco do técnico.
## res = MatchResult (com minutes/ratings), side = "home"|"away", outcome = "V"|"E"|"D".
static func after_match(world: Dictionary, c: Dictionary, tid: String, res: Dictionary, outcome: String, rival: bool) -> void:
	var t: Dictionary = team(world, tid)
	var minutes: Dictionary = res.get("minutes", {})
	var ratings: Dictionary = res.get("ratings", {})
	var tac: Dictionary = t.get("tactics", {})
	var fat: float = float(TacticsData.sim_modifiers(tac, {}, 60.0).get("fatigue", 1.0)) if not tac.is_empty() else 1.0
	var mot: float = ManagerProgression.bonus(c, "morale")
	var base: float = {"V": 4.0, "E": 0.0, "D": -4.0}.get(outcome, 0.0)
	if base > 0.0:
		base *= 1.0 + mot
	elif base < 0.0:
		base *= 1.0 - mot * 0.6
	if rival:
		base *= 1.5
	for p: Dictionary in CompetitionRunner.team_squad(world, tid):
		var pid: String = str(p["id"])
		var sens: float = Personality.morale_sensitivity(p)
		var mins: int = int(minutes.get(pid, 90 if ratings.has(pid) else 0))
		if mins > 0 or ratings.has(pid):
			var r: float = float(ratings.get(pid, 6.5))
			var dm: float = (base + (r - 6.5) * 2.0) * sens
			p["morale"] = clampi(roundi(float(p.get("morale", 70)) + dm), 5, 100)
			var stamina: float = float((p.get("attributes", {}) as Dictionary).get("folego", 65))
			var drain: float = 22.0 * float(mins) / 90.0 * (1.25 - stamina / 200.0) * fat * Traits.modifier(p, "stamina_drain")
			p["fitness"] = clampi(roundi(float(p.get("fitness", 100)) - drain), 20, 100)
		else:
			if str(p.get("squad_status", "")) == "titular" and available(p):
				var amb: float = float(Personality.value(p, "ambition")) / 20.0
				p["morale"] = clampi(roundi(float(p.get("morale", 70)) - 3.0 * (1.0 + amb) * sens), 5, 100)


## Semana do elenco: deriva de moral/condição, status de minutos, capitão, insatisfação, crises e disputas.
## Retorna a lista de eventos criados.
static func weekly(world: Dictionary, c: Dictionary, tid: String, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var t: Dictionary = team(world, tid)
	var tac: Dictionary = t.get("tactics", {})
	var cap: Dictionary = world["players"].get(str(tac.get("captain", "")), {})
	var cap_bonus: int = 1 if not cap.is_empty() and str(cap.get("team_id", "")) == tid and Personality.value(cap, "leadership") >= 15 else 0
	var disc: float = ManagerProgression.bonus(c, "discipline")
	var squad: Array[Dictionary] = CompetitionRunner.team_squad(world, tid)
	for p: Dictionary in squad:
		p["squad_status"] = expected_status(world, tid, p)
		var m: float = float(p.get("morale", 70))
		m += (65.0 - m) * 0.1 + float(cap_bonus)
		p["morale"] = clampi(roundi(m), 5, 100)
		if int(p["morale"]) < 40:
			p["unhappy_weeks"] = int(p.get("unhappy_weeks", 0)) + 1
		else:
			p["unhappy_weeks"] = maxi(int(p.get("unhappy_weeks", 0)) - 1, 0)
		var uw: int = int(p.get("unhappy_weeks", 0))
		if uw == 2:
			out.append(CareerEvents.record(c, "player_unhappy", {"pid": p["id"], "name": p["display_name"], "team": tid,
				"morale": int(p["morale"])}, [tid], [p["id"]]))
		if uw >= 4 and not bool(p.get("transfer_request", false)) and rng.randf() < Personality.crisis_chance(p) * 4.0 * (1.0 - disc):
			p["transfer_request"] = true
			out.append(CareerEvents.record(c, "transfer_request", {"pid": p["id"], "name": p["display_name"], "team": tid},
				[tid], [p["id"]]))
		elif bool(p.get("transfer_request", false)) and int(p["morale"]) >= 70:
			p["transfer_request"] = false
	# conflito no vestiário: explosivo + insatisfeito
	for p2: Dictionary in squad:
		if int(p2.get("unhappy_weeks", 0)) >= 2 and Personality.value(p2, "temperament") >= 14 \
				and rng.randf() < 0.06 * (1.0 - disc):
			var other: Dictionary = squad[rng.randi_range(0, squad.size() - 1)]
			if str(other["id"]) == str(p2["id"]):
				continue
			p2["morale"] = clampi(int(p2["morale"]) - 5, 5, 100)
			other["morale"] = clampi(int(other.get("morale", 70)) - 4, 5, 100)
			out.append(CareerEvents.record(c, "squad_conflict", {"a": p2["id"], "a_name": p2["display_name"], "b": other["id"],
				"b_name": other["display_name"], "team": tid}, [tid], [p2["id"], other["id"]]))
			break
	# disputa por posição: titular e reserva do mesmo posto com overall a até 2 pontos (1 por temporada por dupla)
	var lineup: Array = t.get("lineup", [])
	var disputes: Dictionary = c.get("squad_state", {}).get("disputes", {})
	for pid: Variant in lineup:
		var a: Dictionary = world["players"].get(str(pid), {})
		for b: Dictionary in squad:
			if str(b["id"]) in lineup or str(b.get("position", "")) != str(a.get("position", "")):
				continue
			if absi(int(b.get("overall", 0)) - int(a.get("overall", 0))) > 2 or Personality.value(b, "ambition") < 12:
				continue
			var key: String = "%s|%s|%d" % [a["id"], b["id"], CompetitionRunner.current_year(world)]
			if disputes.has(key) or rng.randf() > 0.25:
				continue
			disputes[key] = true
			b["morale"] = clampi(int(b.get("morale", 70)) - 3, 5, 100)
			out.append(CareerEvents.record(c, "position_dispute", {"a": a["id"], "a_name": a["display_name"], "b": b["id"],
				"b_name": b["display_name"], "team": tid, "position": a["position"]}, [tid], [a["id"], b["id"]]))
	if not c.has("squad_state"):
		c["squad_state"] = {}
	c["squad_state"]["disputes"] = disputes
	return out


## Valida tamanho/goleiros de um elenco: {ok, size, gk, reason}.
static func squad_valid(world: Dictionary, tid: String) -> Dictionary:
	var n: int = (team(world, tid).get("squad", []) as Array).size()
	var gk: int = gk_count(world, tid)
	var reason: String = ""
	if n < MIN_SQUAD:
		reason = "Elenco com menos de %d jogadores" % MIN_SQUAD
	elif n > MAX_SQUAD:
		reason = "Elenco com mais de %d jogadores" % MAX_SQUAD
	elif gk < MIN_GK:
		reason = "Menos de %d goleiros" % MIN_GK
	return {"ok": reason == "", "size": n, "gk": gk, "reason": reason}
