class_name TransferMarket
extends RefCounted
## Mercado de transferências (Etapa 9A): compras, vendas, empréstimos com opção de compra, jogadores livres,
## negociação em duas etapas (clube → taxa; jogador → salário/anos) com contrapropostas, renovações e rescisões.
## TODA mudança de clube passa por `execute()`, que valida tudo ANTES de mexer em qualquer dado (validação atômica) e
## então usa `CompetitionRunner.transfer_player` (o jogador sai do elenco antigo e entra no novo — nunca fica em dois).
##
## Onde ficam os dados (fonte única = world):
##   world.players[pid]: team_id, wage, contract_until, loan {from, until_week, option_fee}, last_move_week, transfer_request
##   world.free_agents: [pid] (sem clube, team_id = "")      world.loans: [pid] (emprestados agora)
##   world.teams[tid].finance (ClubFinance)                    career.market.deals: negociações do técnico
## Negociação (deal): {id, kind "compra"|"emprestimo"|"livre"|"venda", pid, from, to, fee, wage, years, loan_weeks,
##   option_fee, status "aberta"|"contraproposta"|"concluida"|"recusada"|"expirada"|"cancelada", counter {fee, wage,
##   years}, rounds, initiator "user"|"ai", week, expires, max_fee (limite oculto da IA), note}
##
## Aceitação:
##   clube vendedor: taxa ≥ 97 % do pedido (asking_price) → aceita; ≥ 80 % → contraproposta no pedido; senão recusa.
##     asking_price = valor × (contrato: 0 ano 0,35 | 1 ano 0,75 | 2 anos 1,0 | 3+ 1,15) × (titular 1,25) ×
##     (pediu para sair 0,8) × (vendedor no vermelho 0,85) × (comprador técnico: 1 − Negociador).
##   jogador: vontade = Personality.move_willingness(prestígio atual→destino, papel esperado) + (reputação do técnico
##     − 50)/200 + 0,4 se pediu para sair/livre; recusa se < −0,15. Salário ≥ pedida → aceita; ≥ 85 % → contraproposta.
##     pedida = max(salário de referência do destino × Personality.wage_demand, salário atual × 1,15) × (1 − 0,8·Negociador).
##   3 recusas com o mesmo jogador na janela → ele não negocia mais até a próxima janela.

const WINDOWS: Array = [[0, 7], [26, 35]]
const LOAN_WEEKS_DEFAULT := 22


static func market(c: Dictionary) -> Dictionary:
	if not c.has("market") or not (c["market"] is Dictionary):
		c["market"] = {}
	var m: Dictionary = c["market"]
	for k: String in ["deals", "shortlist"]:
		if not m.has(k):
			m[k] = []
	if not m.has("seq"):
		m["seq"] = 0
	if not m.has("refused"):
		m["refused"] = {}
	return m


static func ensure_world(world: Dictionary) -> void:
	if not world.has("free_agents"):
		world["free_agents"] = []
	if not world.has("loans"):
		world["loans"] = []


static func in_window(world: Dictionary) -> bool:
	var wk: int = CompetitionRunner.current_week(world)
	for win: Variant in WINDOWS:
		if wk >= int((win as Array)[0]) and wk <= int((win as Array)[1]):
			return true
	return false


## Primeira semana absoluta da janela atual (ou -1 fora da janela).
static func window_start(world: Dictionary) -> int:
	var wk: int = CompetitionRunner.current_week(world)
	for win: Variant in WINDOWS:
		if wk >= int((win as Array)[0]) and wk <= int((win as Array)[1]):
			return int(world["abs_week"]) - (wk - int((win as Array)[0]))
	return -1


static func _prestige(tid: String) -> int:
	return int(GameData.get_team(tid).get("prestige", 2))


static func _league(tid: String, world: Dictionary) -> Dictionary:
	var lid: String = str(world["teams"].get(tid, {}).get("league_id", GameData.get_team(tid).get("league_id", "")))
	return GameData.get_league(lid)


static func user_team(world: Dictionary) -> String:
	return str(world["user"].get("team_id", "")) if bool(world["user"].get("manager", false)) else ""


# ============================================================================================ preços e pedidas

static func asking_price(world: Dictionary, pid: String, c: Dictionary = {}) -> int:
	var p: Dictionary = world["players"].get(pid, {})
	if p.is_empty() or str(p.get("team_id", "")) == "":
		return 0
	var y: int = CompetitionRunner.current_year(world)
	var left: int = int(p.get("contract_until", y)) - y
	var f: float = [0.35, 0.75, 1.0][clampi(left, 0, 2)] if left < 3 else 1.15
	var tid: String = str(p["team_id"])
	if pid in world["teams"].get(tid, {}).get("lineup", []):
		f *= 1.25
	if bool(p.get("transfer_request", false)):
		f *= 0.8
	var fin: Dictionary = ClubFinance.ensure(world, tid)
	if not fin.is_empty() and int(fin["balance"]) < 0:
		f *= 0.85
	if not c.is_empty():
		f *= 1.0 - ManagerProgression.bonus(c, "negotiation")
	return Ratings.round_money(maxf(float(p.get("value", 50000)) * f, 10000.0))


## Salário de referência do jogador no clube de destino.
static func reference_wage(world: Dictionary, p: Dictionary, to_tid: String) -> int:
	var lg: Dictionary = _league(to_tid, world)
	return Ratings.wage(int(p.get("overall", 50)), int(p.get("age", 25)), float(lg.get("wage_factor", 0.4)), _prestige(to_tid))


static func wage_demand(world: Dictionary, p: Dictionary, to_tid: String, c: Dictionary = {}) -> int:
	var renewing: bool = str(p.get("team_id", "")) == to_tid
	var base: float = float(reference_wage(world, p, to_tid)) * Personality.wage_demand(p, renewing)
	var cur: float = float(p.get("wage", 0))
	var d: float = maxf(base, cur * (1.05 if renewing else 1.15))
	if renewing and int(p.get("morale", 70)) < 45:
		d *= 1.15
	if not c.is_empty():
		d *= 1.0 - 0.8 * ManagerProgression.bonus(c, "negotiation")
	return maxi(int(Ratings.round_money(d)), 150)


## Vontade do jogador de ir para `to_tid`: {ok, score, reason}.
static func player_willing(world: Dictionary, p: Dictionary, to_tid: String, manager_rep: float = 50.0) -> Dictionary:
	var from: String = str(p.get("team_id", ""))
	var cur_pr: int = _prestige(from) if from != "" else 1
	var role: String = CareerMarket.expected_role(world, to_tid, p)
	var s: float = Personality.move_willingness(p, cur_pr, _prestige(to_tid), role) + (manager_rep - 50.0) / 200.0
	if from == "" or bool(p.get("transfer_request", false)):
		s += 0.4
	var lp_to: int = int(_league(to_tid, world).get("prestige", 2))
	var lp_from: int = int(_league(from, world).get("prestige", 2)) if from != "" else 1
	s += float(lp_to - lp_from) * 0.12
	if s < -0.15:
		var why: String = "não quer deixar o clube" if Personality.value(p, "loyalty") >= 14 else \
			("não aceita ser reserva" if role == "reserva" else "não se interessa pelo projeto")
		return {"ok": false, "score": s, "reason": "%s %s" % [p.get("display_name", "Jogador"), why]}
	return {"ok": true, "score": s, "reason": ""}


# ============================================================================================ validação atômica

## Valida um negócio SEM alterar nada. {ok, reason}
static func validate(world: Dictionary, deal: Dictionary) -> Dictionary:
	ensure_world(world)
	var pid: String = str(deal.get("pid", ""))
	var p: Dictionary = world["players"].get(pid, {})
	var kind: String = str(deal.get("kind", "compra"))
	var from: String = str(deal.get("from", ""))
	var to: String = str(deal.get("to", ""))
	if p.is_empty():
		return {"ok": false, "reason": "Jogador não existe"}
	if not world["teams"].has(to):
		return {"ok": false, "reason": "Clube de destino inválido"}
	if to == from:
		return {"ok": false, "reason": "O jogador já é do clube"}
	if str(p.get("team_id", "")) != from:
		return {"ok": false, "reason": "%s não pertence mais a esse clube" % p["display_name"]}
	if bool(p.get("is_user", false)):
		return {"ok": false, "reason": "Jogador protegido"}
	if kind == "livre":
		if from != "" or not pid in world["free_agents"]:
			return {"ok": false, "reason": "%s não está livre" % p["display_name"]}
	else:
		if not world["teams"].has(from):
			return {"ok": false, "reason": "Clube de origem inválido"}
		var tf: Dictionary = world["teams"][from]
		if not pid in tf["squad"] and not pid in tf["youth"]:
			return {"ok": false, "reason": "%s não está no elenco do clube" % p["display_name"]}
		if not in_window(world):
			return {"ok": false, "reason": "Janela de transferências fechada"}
		if not (p.get("loan", {}) as Dictionary).is_empty() and kind != "opcao":
			return {"ok": false, "reason": "%s está emprestado" % p["display_name"]}
		var ws: int = window_start(world)
		if int(p.get("last_move_week", -999)) >= ws and kind != "opcao":
			return {"ok": false, "reason": "%s já mudou de clube nesta janela" % p["display_name"]}
		if pid in tf["squad"]:
			if (tf["squad"] as Array).size() - 1 < SquadManager.MIN_SQUAD:
				return {"ok": false, "reason": "O %s ficaria com menos de %d jogadores" % [CompetitionRunner.team_name(from), SquadManager.MIN_SQUAD]}
			if str(p.get("position", "")) == "GOL" and SquadManager.gk_count(world, from) - 1 < SquadManager.MIN_GK:
				return {"ok": false, "reason": "O %s ficaria sem goleiros suficientes" % CompetitionRunner.team_name(from)}
	var tt: Dictionary = world["teams"][to]
	if pid in tt["squad"] or pid in tt["youth"]:
		return {"ok": false, "reason": "Jogador já está no clube de destino"}
	if (tt["squad"] as Array).size() + 1 > SquadManager.MAX_SQUAD:
		return {"ok": false, "reason": "O %s já tem %d jogadores" % [CompetitionRunner.team_name(to), SquadManager.MAX_SQUAD]}
	var fin: Dictionary = ClubFinance.ensure(world, to)
	var fee: int = int(deal.get("fee", 0))
	if fee > int(fin["transfer_budget"]):
		return {"ok": false, "reason": "Orçamento de transferências insuficiente (%s)" % Ratings.format_money(int(fin["transfer_budget"]))}
	if fee > 0 and fee > int(fin["balance"]) + int(fin["revenue_base"]) / 4:
		return {"ok": false, "reason": "Caixa insuficiente"}
	var wage: int = int(deal.get("wage", p.get("wage", 0)))
	var bill: int = ClubFinance.wage_bill(world, to)
	var limit: int = int(fin["wage_budget"])
	if to != user_team(world):
		limit = int(float(limit) * 1.15)
	if bill + wage > limit and wage > 0:
		return {"ok": false, "reason": "Folha salarial estouraria o limite (%s/sem)" % Ratings.format_money(limit)}
	return {"ok": true, "reason": ""}


## Executa o negócio (valida antes; se não passar, NADA muda). {ok, reason, event}
static func execute(world: Dictionary, c: Dictionary, deal: Dictionary) -> Dictionary:
	var v: Dictionary = validate(world, deal)
	if not bool(v["ok"]):
		return {"ok": false, "reason": v["reason"]}
	var pid: String = str(deal["pid"])
	var p: Dictionary = world["players"][pid]
	var kind: String = str(deal.get("kind", "compra"))
	var from: String = str(deal.get("from", ""))
	var to: String = str(deal["to"])
	var fee: int = int(deal.get("fee", 0))
	var y: int = CompetitionRunner.current_year(world)
	var aw: int = int(world["abs_week"])
	var ut: String = user_team(world)
	var name: String = str(p["display_name"])
	if fee > 0:
		ClubFinance.transfer_fee(world, to, from, fee, "%s: %s → %s" % [name, CompetitionRunner.team_name(from), CompetitionRunner.team_name(to)], ut)
	CompetitionRunner.transfer_player(world, pid, to)
	p["youth"] = false
	p["last_move_week"] = aw
	p["transfer_request"] = false
	p["unhappy_weeks"] = 0
	p["morale"] = clampi(int(p.get("morale", 65)) + 8, 30, 100)
	p["wage"] = int(deal.get("wage", p.get("wage", 0)))
	world["free_agents"].erase(pid)
	var ev_kind: String = kind
	if kind == "emprestimo":
		p["loan"] = {"from": from, "until_week": aw + int(deal.get("loan_weeks", LOAN_WEEKS_DEFAULT)),
			"option_fee": int(deal.get("option_fee", 0)), "parent_contract": int(p.get("contract_until", y))}
		if not pid in world["loans"]:
			world["loans"].append(pid)
	else:
		p["loan"] = {}
		world["loans"].erase(pid)
		p["contract_until"] = y + clampi(int(deal.get("years", 3)), 1, 5)
		if kind == "opcao":
			ev_kind = "compra"
	var lg: Dictionary = _league(to, world)
	p["_league_prestige"] = int(lg.get("prestige", 2))
	var ev_type: String = "option_exercised" if kind == "opcao" else "transfer"
	var ev: Dictionary = CareerEvents.record(c, ev_type, {"pid": pid, "name": name, "from": from, "to": to, "fee": fee,
		"wage": int(p["wage"]), "years": int(deal.get("years", 0)), "kind": ev_kind,
		"loan_until": int((p.get("loan", {}) as Dictionary).get("until_week", -1)), "position": str(p.get("position", "")),
		"overall": int(p.get("overall", 0))}, [from, to], [pid])
	_cancel_other_deals(c, pid, str(deal.get("id", "")))
	return {"ok": true, "reason": "", "event": ev}


static func _cancel_other_deals(c: Dictionary, pid: String, keep_id: String) -> void:
	if c.is_empty():
		return
	for d: Variant in market(c)["deals"]:
		var dd: Dictionary = d
		if str(dd["pid"]) == pid and str(dd["id"]) != keep_id and str(dd["status"]) in ["aberta", "contraproposta"]:
			dd["status"] = "cancelada"


# ============================================================================================ técnico: comprar / emprestar / livres

static func _new_deal(c: Dictionary, fields: Dictionary) -> Dictionary:
	var m: Dictionary = market(c)
	m["seq"] = int(m["seq"]) + 1
	var w: Dictionary = GameData.world
	var d: Dictionary = {"id": "D%d" % int(m["seq"]), "kind": "compra", "pid": "", "from": "", "to": "", "fee": 0, "wage": 0,
		"years": 3, "loan_weeks": LOAN_WEEKS_DEFAULT, "option_fee": 0, "status": "aberta", "counter": {}, "rounds": 0,
		"initiator": "user", "week": int(w.get("abs_week", 0)), "expires": int(w.get("abs_week", 0)) + 2, "max_fee": 0, "note": ""}
	d.merge(fields, true)
	(m["deals"] as Array).append(d)
	while (m["deals"] as Array).size() > 120:
		(m["deals"] as Array).remove_at(0)
	return d


static func find_deal(c: Dictionary, id: String) -> Dictionary:
	for d: Variant in market(c)["deals"]:
		if str((d as Dictionary)["id"]) == id:
			return d
	return {}


static func open_deals(c: Dictionary) -> Array:
	var out: Array = []
	for d: Variant in market(c)["deals"]:
		if str((d as Dictionary)["status"]) in ["aberta", "contraproposta"]:
			out.append(d)
	return out


static func _refused(c: Dictionary, world: Dictionary, pid: String) -> bool:
	var r: Dictionary = market(c)["refused"]
	return int(r.get(pid, -1)) >= int(world["abs_week"])


static func _bump_refusal(c: Dictionary, world: Dictionary, d: Dictionary) -> void:
	d["rounds"] = int(d["rounds"]) + 1
	if int(d["rounds"]) >= 3:
		var r: Dictionary = market(c)["refused"]
		r[str(d["pid"])] = int(world["abs_week"]) + 8


## Proposta do técnico. kind: "compra" | "emprestimo" (loan_weeks, option_fee) | "livre".
## Retorna {status: "concluida"|"contraproposta"|"recusada"|"invalida", reason, deal, counter}.
static func offer(world: Dictionary, c: Dictionary, pid: String, fee: int, wage: int, years: int, kind: String = "compra",
		loan_weeks: int = LOAN_WEEKS_DEFAULT, option_fee: int = 0) -> Dictionary:
	var to: String = user_team(world)
	var p: Dictionary = world["players"].get(pid, {})
	if p.is_empty() or to == "":
		return {"status": "invalida", "reason": "Jogador ou clube inválido", "deal": {}}
	if _refused(c, world, pid):
		return {"status": "recusada", "reason": "%s não quer mais negociar nesta janela" % p["display_name"], "deal": {}}
	var from: String = str(p.get("team_id", ""))
	if from == "" and kind != "livre":
		kind = "livre"
	var d: Dictionary = _new_deal(c, {"kind": kind, "pid": pid, "from": from, "to": to, "fee": fee if kind == "compra" else 0,
		"wage": wage, "years": years, "loan_weeks": loan_weeks, "option_fee": option_fee})
	return _negotiate(world, c, d)


## Aceita a contraproposta pendente (usa os valores do `counter`).
static func accept_counter(world: Dictionary, c: Dictionary, deal_id: String) -> Dictionary:
	var d: Dictionary = find_deal(c, deal_id)
	if d.is_empty() or str(d["status"]) != "contraproposta":
		return {"status": "invalida", "reason": "Sem contraproposta", "deal": d}
	var ct: Dictionary = d["counter"]
	for k: Variant in ct:
		d[k] = ct[k]
	d["counter"] = {}
	if str(d["initiator"]) == "ai":
		return _finish(world, c, d)
	return _negotiate(world, c, d)


## Nova rodada de uma negociação em contraproposta com valores novos do técnico.
static func improve(world: Dictionary, c: Dictionary, deal_id: String, fee: int, wage: int, years: int) -> Dictionary:
	var d: Dictionary = find_deal(c, deal_id)
	if d.is_empty() or not str(d["status"]) in ["aberta", "contraproposta"]:
		return {"status": "invalida", "reason": "Negociação encerrada", "deal": d}
	d["fee"] = fee if str(d["kind"]) == "compra" else 0
	d["wage"] = wage
	d["years"] = years
	return _negotiate(world, c, d)


static func _negotiate(world: Dictionary, c: Dictionary, d: Dictionary) -> Dictionary:
	var p: Dictionary = world["players"][str(d["pid"])]
	var kind: String = str(d["kind"])
	var from: String = str(d["from"])
	# validação prévia (janela, elenco, orçamento) para dar o motivo certo antes de negociar
	var pre: Dictionary = validate(world, d)
	if not bool(pre["ok"]):
		d["status"] = "recusada"
		d["note"] = pre["reason"]
		return {"status": "invalida", "reason": pre["reason"], "deal": d}
	# 1) clube vendedor
	if kind == "compra":
		var ask: int = asking_price(world, str(d["pid"]), c)
		if int(d["fee"]) < int(float(ask) * 0.97):
			_bump_refusal(c, world, d)
			if int(d["fee"]) >= int(float(ask) * 0.8):
				d["status"] = "contraproposta"
				d["counter"] = {"fee": ask}
				d["note"] = "O %s pede %s" % [CompetitionRunner.team_name(from), Ratings.format_money(ask)]
				return {"status": "contraproposta", "reason": d["note"], "deal": d, "counter": d["counter"]}
			d["status"] = "recusada"
			d["note"] = "O %s recusou a proposta" % CompetitionRunner.team_name(from)
			return {"status": "recusada", "reason": d["note"], "deal": d}
	elif kind == "emprestimo":
		var tf: Dictionary = world["teams"][from]
		var key: bool = str(d["pid"]) in tf.get("lineup", [])
		if key or (int(p.get("age", 25)) > 24 and (tf["squad"] as Array).size() < 26):
			d["status"] = "recusada"
			d["note"] = "O %s não libera %s por empréstimo" % [CompetitionRunner.team_name(from), p["display_name"]]
			return {"status": "recusada", "reason": d["note"], "deal": d}
		if int(d["option_fee"]) > 0 and int(d["option_fee"]) < int(float(asking_price(world, str(d["pid"]), c)) * 0.9):
			d["status"] = "contraproposta"
			d["counter"] = {"option_fee": asking_price(world, str(d["pid"]), c)}
			d["note"] = "Opção de compra mínima: %s" % Ratings.format_money(int(d["counter"]["option_fee"]))
			return {"status": "contraproposta", "reason": d["note"], "deal": d, "counter": d["counter"]}
	# 2) jogador
	var will: Dictionary = player_willing(world, p, str(d["to"]), ManagerProgression.reputation(c))
	if not bool(will["ok"]):
		d["status"] = "recusada"
		d["note"] = will["reason"]
		_bump_refusal(c, world, d)
		return {"status": "recusada", "reason": will["reason"], "deal": d}
	if kind != "emprestimo":
		var dem: int = wage_demand(world, p, str(d["to"]), c)
		if float(will["score"]) > 0.4:
			dem = int(float(dem) * 0.93)
		if int(d["wage"]) < dem:
			_bump_refusal(c, world, d)
			if int(d["wage"]) >= int(float(dem) * 0.85) and int(d["rounds"]) < 3:
				d["status"] = "contraproposta"
				d["counter"] = {"wage": dem, "years": clampi(int(d["years"]), 1, 5)}
				d["note"] = "%s pede %s por semana" % [p["display_name"], Ratings.format_money(dem)]
				return {"status": "contraproposta", "reason": d["note"], "deal": d, "counter": d["counter"]}
			d["status"] = "recusada"
			d["note"] = "%s recusou o salário" % p["display_name"]
			return {"status": "recusada", "reason": d["note"], "deal": d}
	else:
		d["wage"] = int(p.get("wage", 0))
	return _finish(world, c, d)


static func _finish(world: Dictionary, c: Dictionary, d: Dictionary) -> Dictionary:
	var r: Dictionary = execute(world, c, d)
	if not bool(r["ok"]):
		d["status"] = "recusada"
		d["note"] = r["reason"]
		return {"status": "invalida", "reason": r["reason"], "deal": d}
	d["status"] = "concluida"
	return {"status": "concluida", "reason": "", "deal": d, "event": r["event"]}


# ============================================================================================ propostas recebidas (IA → técnico)

## Cria uma proposta de um clube da IA por um jogador do técnico (chamado por AITransfers).
static func incoming_offer(world: Dictionary, c: Dictionary, pid: String, buyer: String, fee: int, max_fee: int) -> Dictionary:
	var p: Dictionary = world["players"][pid]
	for d0: Variant in open_deals(c):
		if str((d0 as Dictionary)["pid"]) == pid and str((d0 as Dictionary)["to"]) == buyer:
			return {}
	var d: Dictionary = _new_deal(c, {"kind": "venda", "pid": pid, "from": str(p["team_id"]), "to": buyer, "fee": fee,
		"wage": maxi(wage_demand(world, p, buyer), int(p.get("wage", 0))), "years": 3, "initiator": "ai", "max_fee": max_fee})
	CareerEvents.record(c, "offer_received", {"deal_id": d["id"], "pid": pid, "name": p["display_name"], "from": buyer,
		"to": str(p["team_id"]), "fee": fee}, [buyer, str(p["team_id"])], [pid])
	return d


## Resposta do técnico a uma proposta recebida: "accept" | "reject" | "counter" (com `fee`).
static func respond(world: Dictionary, c: Dictionary, deal_id: String, action: String, fee: int = 0) -> Dictionary:
	var d: Dictionary = find_deal(c, deal_id)
	if d.is_empty() or str(d["initiator"]) != "ai" or not str(d["status"]) in ["aberta", "contraproposta"]:
		return {"status": "invalida", "reason": "Proposta encerrada", "deal": d}
	var p: Dictionary = world["players"].get(str(d["pid"]), {})
	match action:
		"accept":
			return _finish(world, c, d)
		"reject":
			d["status"] = "recusada"
			CareerEvents.record(c, "offer_rejected", {"deal_id": d["id"], "pid": d["pid"], "name": p.get("display_name", ""),
				"from": d["to"], "to": d["from"], "fee": int(d["fee"])}, [str(d["to"]), str(d["from"])], [str(d["pid"])])
			# quem queria sair fica chateado
			if bool(p.get("transfer_request", false)) or Personality.value(p, "ambition") >= 15:
				p["morale"] = clampi(int(p.get("morale", 70)) - 8, 5, 100)
			return {"status": "recusada", "reason": "", "deal": d}
		"counter":
			var neg: float = ManagerProgression.bonus(c, "negotiation")
			if fee <= int(float(d["max_fee"]) * (1.0 + neg)):
				d["fee"] = fee
				return _finish(world, c, d)
			if fee <= int(float(d["max_fee"]) * 1.3):
				d["status"] = "contraproposta"
				d["counter"] = {"fee": int(float(d["max_fee"]) * (1.0 + neg))}
				return {"status": "contraproposta", "reason": "Oferecem no máximo %s" % Ratings.format_money(int(d["counter"]["fee"])),
					"deal": d, "counter": d["counter"]}
			d["status"] = "recusada"
			return {"status": "recusada", "reason": "O %s desistiu" % CompetitionRunner.team_name(str(d["to"])), "deal": d}
	return {"status": "invalida", "reason": "Ação inválida", "deal": d}


## Expira propostas antigas (semanal).
static func expire_deals(world: Dictionary, c: Dictionary) -> void:
	var aw: int = int(world["abs_week"])
	for d: Variant in market(c)["deals"]:
		var dd: Dictionary = d
		if str(dd["status"]) in ["aberta", "contraproposta"] and (int(dd["expires"]) < aw or not in_window(world)) and str(dd["kind"]) != "livre":
			dd["status"] = "expirada"


# ============================================================================================ contratos

## Renovação com um jogador do técnico. {status: "concluida"|"contraproposta"|"recusada", reason, counter}
static func renew(world: Dictionary, c: Dictionary, pid: String, wage: int, years: int) -> Dictionary:
	var tid: String = user_team(world)
	var p: Dictionary = world["players"].get(pid, {})
	if p.is_empty() or str(p.get("team_id", "")) != tid:
		return {"status": "invalida", "reason": "Jogador não é do clube"}
	if not (p.get("loan", {}) as Dictionary).is_empty():
		return {"status": "invalida", "reason": "Jogador emprestado"}
	if bool(p.get("transfer_request", false)):
		return {"status": "recusada", "reason": "%s pediu para sair e não quer renovar" % p["display_name"]}
	var dem: int = wage_demand(world, p, tid, c)
	var status: String = str(p.get("squad_status", CareerMarket.expected_role(world, tid, p)))
	if status == "reserva" and Personality.value(p, "ambition") >= 14:
		dem = int(float(dem) * 1.15)
	var fin: Dictionary = ClubFinance.ensure(world, tid)
	var bill_after: int = ClubFinance.wage_bill(world, tid) - int(p.get("wage", 0)) + wage
	if bill_after > int(fin["wage_budget"]) and wage > int(p.get("wage", 0)):
		return {"status": "invalida", "reason": "Folha salarial estouraria o limite"}
	if wage < dem:
		if wage >= int(float(dem) * 0.85):
			return {"status": "contraproposta", "reason": "%s pede %s por semana" % [p["display_name"], Ratings.format_money(dem)],
				"counter": {"wage": dem, "years": years}}
		p["morale"] = clampi(int(p.get("morale", 70)) - 4, 5, 100)
		return {"status": "recusada", "reason": "%s recusou a renovação" % p["display_name"]}
	var y: int = CompetitionRunner.current_year(world)
	p["wage"] = wage
	p["contract_until"] = y + clampi(years, 1, 5)
	p["morale"] = clampi(int(p.get("morale", 70)) + 5, 5, 100)
	CareerEvents.record(c, "contract_renewed", {"pid": pid, "name": p["display_name"], "team": tid, "wage": wage,
		"until": int(p["contract_until"])}, [tid], [pid])
	return {"status": "concluida", "reason": ""}


## Rescisão: paga 50 % dos salários restantes e o jogador vira livre. {ok, reason, cost}
static func release(world: Dictionary, c: Dictionary, pid: String, reason: String = "rescisão") -> Dictionary:
	var tid: String = user_team(world)
	var p: Dictionary = world["players"].get(pid, {})
	if p.is_empty() or str(p.get("team_id", "")) != tid:
		return {"ok": false, "reason": "Jogador não é do clube"}
	if not (p.get("loan", {}) as Dictionary).is_empty():
		return {"ok": false, "reason": "Jogador emprestado: devolva ao fim do empréstimo"}
	var t: Dictionary = world["teams"][tid]
	if (t["squad"] as Array).size() - 1 < SquadManager.MIN_SQUAD:
		return {"ok": false, "reason": "Elenco ficaria com menos de %d jogadores" % SquadManager.MIN_SQUAD}
	if str(p.get("position", "")) == "GOL" and SquadManager.gk_count(world, tid) - 1 < SquadManager.MIN_GK:
		return {"ok": false, "reason": "O clube ficaria sem goleiros suficientes"}
	var y: int = CompetitionRunner.current_year(world)
	var weeks_left: int = maxi(int(p.get("contract_until", y)) - y, 0) * 52 + (52 - CompetitionRunner.current_week(world)) / 2
	var cost: int = int(float(weeks_left) * float(p.get("wage", 0)) * 0.5)
	ClubFinance.post(world, tid, "rescisoes", -cost, "Rescisão de %s" % p["display_name"], true)
	make_free_agent(world, pid)
	CareerEvents.record(c, "release", {"pid": pid, "name": p["display_name"], "team": tid, "reason": reason, "cost": cost}, [tid], [pid])
	return {"ok": true, "reason": "", "cost": cost}


## Tira o jogador do clube e coloca na lista de livres (sem apagar do world).
static func make_free_agent(world: Dictionary, pid: String) -> void:
	ensure_world(world)
	var p: Dictionary = world["players"].get(pid, {})
	if p.is_empty():
		return
	var tid: String = str(p.get("team_id", ""))
	if world["teams"].has(tid):
		var t: Dictionary = world["teams"][tid]
		(t["squad"] as Array).erase(pid)
		(t["youth"] as Array).erase(pid)
		(t["lineup"] as Array).erase(pid)
		(t["bench"] as Array).erase(pid)
		t["dirty"] = true
	p["team_id"] = ""
	p["loan"] = {}
	p["youth"] = false
	p["transfer_request"] = false
	p["free_since"] = int(world["abs_week"])
	world["loans"].erase(pid)
	if not pid in world["free_agents"]:
		world["free_agents"].append(pid)


# ============================================================================================ empréstimos

## Fim de empréstimos (semanal): o jogador volta ao clube de origem; o clube da IA que tem opção pode comprá-lo.
static func process_loans(world: Dictionary, c: Dictionary) -> Array:
	ensure_world(world)
	var out: Array = []
	var aw: int = int(world["abs_week"])
	var ut: String = user_team(world)
	for pid: Variant in (world["loans"] as Array).duplicate():
		var p: Dictionary = world["players"].get(str(pid), {})
		var loan: Dictionary = p.get("loan", {})
		if p.is_empty() or loan.is_empty():
			world["loans"].erase(pid)
			continue
		if int(loan.get("until_week", 0)) > aw:
			continue
		var parent: String = str(loan["from"])
		var holder: String = str(p.get("team_id", ""))
		# opção de compra da IA: compra se o jogador rende e o dinheiro dá
		var opt: int = int(loan.get("option_fee", 0))
		if opt > 0 and holder != ut and world["teams"].has(holder) and parent != ut:
			var fin: Dictionary = ClubFinance.ensure(world, holder)
			if int(fin["transfer_budget"]) >= opt and str(pid) in world["teams"][holder].get("lineup", []):
				var ok: Dictionary = _force_permanent(world, c, str(pid), holder, parent, opt)
				if bool(ok["ok"]):
					out.append(ok["event"])
					continue
		world["loans"].erase(pid)
		p["loan"] = {}
		if not world["teams"].has(parent) or (world["teams"][parent]["squad"] as Array).size() >= SquadManager.MAX_SQUAD:
			# clube de origem cheio: o jogador fica no clube atual em definitivo, sem custo
			p["contract_until"] = int(loan.get("parent_contract", CompetitionRunner.current_year(world) + 1))
			continue
		CompetitionRunner.transfer_player(world, str(pid), parent)
		p["last_move_week"] = aw
		out.append(CareerEvents.record(c, "loan_return", {"pid": pid, "name": p["display_name"], "from": holder, "to": parent},
			[holder, parent], [pid]))
	return out


## Exercer a opção de compra de um jogador emprestado AO técnico.
static func exercise_option(world: Dictionary, c: Dictionary, pid: String) -> Dictionary:
	var p: Dictionary = world["players"].get(pid, {})
	var loan: Dictionary = p.get("loan", {})
	var ut: String = user_team(world)
	if loan.is_empty() or str(p.get("team_id", "")) != ut or int(loan.get("option_fee", 0)) <= 0:
		return {"ok": false, "reason": "Sem opção de compra"}
	return _force_permanent(world, c, pid, ut, str(loan["from"]), int(loan["option_fee"]))


static func _force_permanent(world: Dictionary, c: Dictionary, pid: String, holder: String, parent: String, fee: int) -> Dictionary:
	var fin: Dictionary = ClubFinance.ensure(world, holder)
	if int(fin["transfer_budget"]) < fee:
		return {"ok": false, "reason": "Orçamento insuficiente"}
	var p: Dictionary = world["players"][pid]
	var y: int = CompetitionRunner.current_year(world)
	ClubFinance.transfer_fee(world, holder, parent, fee, "Opção de compra de %s" % p["display_name"], user_team(world))
	p["loan"] = {}
	world["loans"].erase(pid)
	p["contract_until"] = y + 3
	p["last_move_week"] = int(world["abs_week"])
	var ev: Dictionary = CareerEvents.record(c, "option_exercised", {"pid": pid, "name": p["display_name"], "from": parent,
		"to": holder, "fee": fee, "kind": "compra"}, [parent, holder], [pid])
	return {"ok": true, "reason": "", "event": ev}


# ============================================================================================ busca

## Busca de jogadores para o técnico. filters: {position, group, min_overall, max_overall, max_age, max_value,
##   free_only, listed_only (pediram para sair), league_id, limit}. Retorna linhas leves para a UI.
static func search(world: Dictionary, c: Dictionary, filters: Dictionary = {}) -> Array:
	ensure_world(world)
	var ut: String = user_team(world)
	var limit: int = int(filters.get("limit", 60))
	var pos: String = str(filters.get("position", ""))
	var grp: String = str(filters.get("group", ""))
	var mino: int = int(filters.get("min_overall", 0))
	var maxo: int = int(filters.get("max_overall", 99))
	var maxa: int = int(filters.get("max_age", 99))
	var maxv: int = int(filters.get("max_value", 2_000_000_000))
	var lg: String = str(filters.get("league_id", ""))
	var src: Array = world["free_agents"] if bool(filters.get("free_only", false)) else world["players"].keys()
	var rows: Array = []
	for pid: Variant in src:
		var p: Dictionary = world["players"].get(str(pid), {})
		if p.is_empty() or str(p.get("team_id", "")) == ut or bool(p.get("is_user", false)):
			continue
		var tid: String = str(p.get("team_id", ""))
		if tid != "" and not world["teams"].has(tid):
			continue
		if bool(p.get("youth", false)):
			continue
		var o: int = int(p.get("overall", 0))
		if o < mino or o > maxo or int(p.get("age", 30)) > maxa or int(p.get("value", 0)) > maxv:
			continue
		if pos != "" and str(p.get("position", "")) != pos and not pos in p.get("alt_positions", []):
			continue
		if grp != "" and Ratings.position_group(str(p.get("position", ""))) != grp:
			continue
		if bool(filters.get("listed_only", false)) and not bool(p.get("transfer_request", false)):
			continue
		if lg != "" and str(world["teams"].get(tid, {}).get("league_id", "")) != lg:
			continue
		rows.append(p)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("overall", 0)) > int(b.get("overall", 0)))
	var out: Array = []
	for p2: Dictionary in rows.slice(0, limit):
		var tid2: String = str(p2.get("team_id", ""))
		out.append({"id": p2["id"], "name": p2["display_name"], "position": p2["position"], "age": p2.get("age", 0),
			"overall": p2.get("overall", 0), "potential": p2.get("potential", 0), "value": p2.get("value", 0),
			"wage": p2.get("wage", 0), "team_id": tid2, "team_name": CompetitionRunner.team_name(tid2) if tid2 != "" else "Livre",
			"contract_until": p2.get("contract_until", 0), "asking": asking_price(world, str(p2["id"]), c),
			"wage_demand": wage_demand(world, p2, ut, c) if ut != "" else 0, "transfer_request": bool(p2.get("transfer_request", false)),
			"on_loan": not (p2.get("loan", {}) as Dictionary).is_empty(), "labels": Personality.labels(p2)})
	return out
