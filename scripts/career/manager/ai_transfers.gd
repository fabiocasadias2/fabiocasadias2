class_name AITransfers
extends RefCounted
## Mercado inteligente dos clubes da IA (Etapa 9A). Roda nas semanas de janela (TransferMarket.WINDOWS): a cada
## semana ~1/3 dos clubes avalia o elenco e age conforme CARÊNCIA, IDADE, FINANÇAS e REPUTAÇÃO:
##   1. elenco inchado (> 30) → libera os mais fracos/velhos fora da escalação (viram livres);
##   2. carência por setor (mínimos GK 3, DEF 7, MID 7, ATT 4) ou titular fraco (< força do time − 5) → procura
##      reforço no índice de jogadores do setor: overall na faixa do time, ≤ 31 anos, vindo de clube de prestígio até
##      1 acima, preço (TransferMarket.asking_price) dentro do orçamento, jogador disposto (Personality) e validação
##      atômica (TransferMarket.validate) → transferência real via TransferMarket.execute;
##   3. sem dinheiro → jogador livre do setor (overall ≥ força − 10) ou empréstimo de jovem de clube maior;
##   4. alvo no elenco do técnico → vira PROPOSTA para o técnico decidir (TransferMarket.incoming_offer).
## Toda tentativa relevante vira fato: transfer (concluída), transfer_interest (interesse que não fechou).
## Estatísticas acumuladas em world.market_stats {transfers, loans, free_signings, releases, fees, offers_to_user}.

const NEEDS: Dictionary = {"GK": 3, "DEF": 7, "MID": 7, "ATT": 4}
const GROUP_POS: Dictionary = {"GK": "GOL", "DEF": "ZAG", "MID": "MC", "ATT": "CA"}
const NOTABLE_OVR := 72
const MAX_SQUAD_AI := 30
const CLUBS_PER_WEEK_DIV := 3


static func stats(world: Dictionary) -> Dictionary:
	if not world.has("market_stats"):
		world["market_stats"] = {"transfers": 0, "loans": 0, "free_signings": 0, "releases": 0, "fees": 0, "offers_to_user": 0,
			"interest": 0}
	return world["market_stats"]


## Índice por setor: {grupo: [[overall, pid], ...] ordenado}. Só jogadores de elencos profissionais.
static func build_index(world: Dictionary) -> Dictionary:
	var idx: Dictionary = {"GK": [], "DEF": [], "MID": [], "ATT": []}
	for tid: Variant in world["teams"]:
		for pid: Variant in world["teams"][tid]["squad"]:
			var p: Dictionary = world["players"].get(str(pid), {})
			if p.is_empty() or bool(p.get("is_user", false)):
				continue
			(idx[Ratings.position_group(str(p.get("position", "MC")))] as Array).append([int(p.get("overall", 0)), str(pid)])
	for g: Variant in idx:
		(idx[g] as Array).sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	return idx


static func _lower_bound(arr: Array, v: int) -> int:
	var lo: int = 0
	var hi: int = arr.size()
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		if int(arr[mid][0]) < v:
			lo = mid + 1
		else:
			hi = mid
	return lo


static func _notable(world: Dictionary, c: Dictionary, p: Dictionary, teams: Array) -> bool:
	if int(p.get("overall", 0)) >= NOTABLE_OVR:
		return true
	var ut: String = TransferMarket.user_team(world)
	var lg: String = str(world["teams"].get(ut, {}).get("league_id", ""))
	for t: Variant in teams:
		if str(t) == ut or (lg != "" and str(world["teams"].get(str(t), {}).get("league_id", "")) == lg):
			return true
	return c.is_empty()


## Uma semana do mercado da IA. Retorna o resumo {transfers, loans, free, releases, offers}.
static func run_week(world: Dictionary, c: Dictionary) -> Dictionary:
	var out: Dictionary = {"transfers": 0, "loans": 0, "free": 0, "releases": 0, "offers": 0}
	if not TransferMarket.in_window(world):
		return out
	TransferMarket.ensure_world(world)
	var aw: int = int(world["abs_week"])
	var rng: RandomNumberGenerator = RngUtil.make("%s|aimkt|%d" % [world["seed"], aw])
	var idx: Dictionary = build_index(world)
	var ut: String = TransferMarket.user_team(world)
	var ids: Array = world["teams"].keys()
	ids.sort()
	var offers_this_week: int = 0
	for i: int in ids.size():
		var tid: String = str(ids[i])
		if tid == ut or (i + aw) % CLUBS_PER_WEEK_DIV != 0:
			continue
		out["releases"] = int(out["releases"]) + _trim(world, c, tid)
		var need: String = _need(world, tid, rng)
		if need == "":
			continue
		var r: String = _buy(world, c, tid, need, idx, rng, offers_this_week < 1)
		match r:
			"transfer":
				out["transfers"] = int(out["transfers"]) + 1
			"offer":
				out["offers"] = int(out["offers"]) + 1
				offers_this_week += 1
			_:
				var r2: String = _free_or_loan(world, c, tid, need, idx, rng)
				if r2 == "free":
					out["free"] = int(out["free"]) + 1
				elif r2 == "loan":
					out["loans"] = int(out["loans"]) + 1
	var st: Dictionary = stats(world)
	st["transfers"] = int(st["transfers"]) + int(out["transfers"])
	st["loans"] = int(st["loans"]) + int(out["loans"])
	st["free_signings"] = int(st["free_signings"]) + int(out["free"])
	st["releases"] = int(st["releases"]) + int(out["releases"])
	st["offers_to_user"] = int(st["offers_to_user"]) + int(out["offers"])
	return out


## Elenco acima de MAX_SQUAD_AI: libera os piores (fora da escalação, sem ser o 3º goleiro).
static func _trim(world: Dictionary, c: Dictionary, tid: String) -> int:
	var t: Dictionary = world["teams"][tid]
	var n: int = (t["squad"] as Array).size() - MAX_SQUAD_AI
	if n <= 0:
		return 0
	var cand: Array = []
	for p: Dictionary in CompetitionRunner.team_squad(world, tid):
		if str(p["id"]) in t["lineup"] or not (p.get("loan", {}) as Dictionary).is_empty():
			continue
		if str(p.get("position", "")) == "GOL" and SquadManager.gk_count(world, tid) <= 3:
			continue
		cand.append(p)
	cand.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("overall", 0)) - float(maxi(int(a.get("age", 25)) - 29, 0)) * 2.0 < float(b.get("overall", 0)) - float(maxi(int(b.get("age", 25)) - 29, 0)) * 2.0)
	var done: int = 0
	for p2: Dictionary in cand.slice(0, n):
		TransferMarket.make_free_agent(world, str(p2["id"]))
		done += 1
		if _notable(world, c, p2, [tid]) and not c.is_empty():
			CareerEvents.record(c, "release", {"pid": p2["id"], "name": p2["display_name"], "team": tid, "reason": "dispensa"}, [tid], [p2["id"]])
	return done


## Setor de maior carência ("" se nenhuma): falta numérica ou titular fraco.
static func _need(world: Dictionary, tid: String, rng: RandomNumberGenerator) -> String:
	var t: Dictionary = world["teams"][tid]
	if (t["squad"] as Array).size() >= SquadManager.MAX_SQUAD - 1:
		return ""
	var counts: Dictionary = {"GK": 0, "DEF": 0, "MID": 0, "ATT": 0}
	for p: Dictionary in CompetitionRunner.team_squad(world, tid):
		var g: String = Ratings.position_group(str(p.get("position", "MC")))
		counts[g] = int(counts[g]) + 1
	for g2: String in ["GK", "DEF", "MID", "ATT"]:
		if int(counts[g2]) < int(NEEDS[g2]):
			return g2
	# titular fraco: chance de buscar melhoria proporcional ao dinheiro
	var fin: Dictionary = ClubFinance.ensure(world, tid)
	var rating: float = float(t.get("rating", 60))
	var worst: String = ""
	var wv: float = 999.0
	for pid: Variant in t.get("lineup", []):
		var q: Dictionary = world["players"].get(str(pid), {})
		var o: float = float(q.get("overall", 60)) + float(maxi(30 - int(q.get("age", 25)), 0)) * 0.2
		if o < wv:
			wv = o
			worst = Ratings.position_group(str(q.get("position", "MC")))
	if worst != "" and wv < rating - 5.0 and rng.randf() < 0.35 + clampf(float(fin["transfer_budget"]) / 2.0e7, 0.0, 0.4):
		return worst
	return ""


static func _buy(world: Dictionary, c: Dictionary, tid: String, group: String, idx: Dictionary, rng: RandomNumberGenerator,
		allow_user_offer: bool) -> String:
	var t: Dictionary = world["teams"][tid]
	var fin: Dictionary = ClubFinance.ensure(world, tid)
	var budget: int = int(fin["transfer_budget"])
	if budget < 20000:
		return ""
	var rating: int = roundi(float(t.get("rating", 60)))
	var arr: Array = idx[group]
	var lo: int = _lower_bound(arr, rating - 3)
	var hi: int = _lower_bound(arr, rating + 6)
	if hi <= lo:
		return ""
	var pr: int = int(GameData.get_team(tid).get("prestige", 2))
	var ut: String = TransferMarket.user_team(world)
	var best: Dictionary = {}
	var best_score: float = -999.0
	for k: int in 30:
		var e: Array = arr[rng.randi_range(lo, hi - 1)]
		var p: Dictionary = world["players"].get(str(e[1]), {})
		if p.is_empty():
			continue
		var from: String = str(p.get("team_id", ""))
		if from == tid or from == "" or int(p.get("age", 30)) > 31 or not (p.get("loan", {}) as Dictionary).is_empty():
			continue
		if int(GameData.get_team(from).get("prestige", 2)) > pr + 1:
			continue
		var ask: int = TransferMarket.asking_price(world, str(p["id"]))
		if ask > budget:
			continue
		var score: float = float(p.get("overall", 0)) - float(ask) / maxf(float(budget), 1.0) * 4.0 \
			+ float(maxi(27 - int(p.get("age", 25)), 0)) * 0.3 + (3.0 if bool(p.get("transfer_request", false)) else 0.0)
		if score > best_score:
			best_score = score
			best = p
	if best.is_empty():
		return ""
	var pid: String = str(best["id"])
	var from2: String = str(best["team_id"])
	var ask2: int = TransferMarket.asking_price(world, pid)
	if from2 == ut:
		if not allow_user_offer or c.is_empty():
			return ""
		var fee0: int = Ratings.round_money(float(ask2) * rng.randf_range(0.8, 1.02))
		var d: Dictionary = TransferMarket.incoming_offer(world, c, pid, tid, fee0, Ratings.round_money(float(ask2) * rng.randf_range(1.05, 1.25)))
		return "offer" if not d.is_empty() else ""
	var will: Dictionary = TransferMarket.player_willing(world, best, tid, 50.0)
	var fee: int = Ratings.round_money(float(ask2) * rng.randf_range(1.0, 1.08))
	var wage: int = TransferMarket.wage_demand(world, best, tid)
	var deal: Dictionary = {"kind": "compra", "pid": pid, "from": from2, "to": tid, "fee": mini(fee, budget), "wage": wage,
		"years": rng.randi_range(2, 5)}
	var notable: bool = _notable(world, c, best, [tid, from2])
	if not bool(will["ok"]):
		if notable and not c.is_empty() and rng.randf() < 0.5:
			stats(world)["interest"] = int(stats(world)["interest"]) + 1
			CareerEvents.record(c, "transfer_interest", {"pid": pid, "name": best["display_name"], "from": from2, "to": tid},
				[from2, tid], [pid])
		return ""
	var r: Dictionary = TransferMarket.execute(world, c if notable else {}, deal)
	if bool(r["ok"]):
		stats(world)["fees"] = int(stats(world)["fees"]) + int(deal["fee"])
		return "transfer"
	return ""


static func _free_or_loan(world: Dictionary, c: Dictionary, tid: String, group: String, idx: Dictionary, rng: RandomNumberGenerator) -> String:
	var t: Dictionary = world["teams"][tid]
	var rating: int = roundi(float(t.get("rating", 60)))
	# 1) livres
	var best: Dictionary = {}
	for pid: Variant in world["free_agents"]:
		var p: Dictionary = world["players"].get(str(pid), {})
		if p.is_empty() or Ratings.position_group(str(p.get("position", ""))) != group:
			continue
		if int(p.get("overall", 0)) < rating - 10 or int(p.get("age", 30)) > 33:
			continue
		if best.is_empty() or int(p.get("overall", 0)) > int(best.get("overall", 0)):
			best = p
	if not best.is_empty():
		var deal: Dictionary = {"kind": "livre", "pid": str(best["id"]), "from": "", "to": tid, "fee": 0,
			"wage": TransferMarket.reference_wage(world, best, tid), "years": rng.randi_range(1, 2)}
		var r: Dictionary = TransferMarket.execute(world, c if _notable(world, c, best, [tid]) else {}, deal)
		if bool(r["ok"]):
			return "free"
	# 2) empréstimo de jovem de clube maior
	var pr: int = int(GameData.get_team(tid).get("prestige", 2))
	var arr: Array = idx[group]
	var lo: int = _lower_bound(arr, rating - 4)
	var hi: int = _lower_bound(arr, rating + 3)
	if hi <= lo:
		return ""
	for k: int in 12:
		var e: Array = arr[rng.randi_range(lo, hi - 1)]
		var p2: Dictionary = world["players"].get(str(e[1]), {})
		if p2.is_empty() or int(p2.get("age", 30)) > 21:
			continue
		var from: String = str(p2.get("team_id", ""))
		if from == "" or from == TransferMarket.user_team(world) or from == tid:
			continue
		if int(GameData.get_team(from).get("prestige", 2)) <= pr or str(p2["id"]) in world["teams"][from].get("lineup", []):
			continue
		var deal2: Dictionary = {"kind": "emprestimo", "pid": str(p2["id"]), "from": from, "to": tid, "fee": 0,
			"wage": int(p2.get("wage", 0)), "loan_weeks": 40, "option_fee": Ratings.round_money(float(p2.get("value", 0)) * 1.2)}
		var r2: Dictionary = TransferMarket.execute(world, c if _notable(world, c, p2, [tid, from]) else {}, deal2)
		if bool(r2["ok"]):
			return "loan"
	return ""


## Fora da janela (semanal): limpa a lista de livres (aposenta quem está velho ou parado há muito tempo).
static func cleanup_free_agents(world: Dictionary, c: Dictionary) -> int:
	TransferMarket.ensure_world(world)
	var aw: int = int(world["abs_week"])
	var n: int = 0
	for pid: Variant in (world["free_agents"] as Array).duplicate():
		var p: Dictionary = world["players"].get(str(pid), {})
		if p.is_empty():
			world["free_agents"].erase(pid)
			continue
		if int(p.get("age", 25)) >= 34 or aw - int(p.get("free_since", aw)) > 40:
			if int(p.get("overall", 0)) >= NOTABLE_OVR and not c.is_empty():
				CareerEvents.record(c, "retired", {"pid": pid, "name": p["display_name"], "age": int(p.get("age", 0))}, [], [pid])
			world["free_agents"].erase(pid)
			CompetitionRunner.remove_player(world, str(pid))
			n += 1
	return n
