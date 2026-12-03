class_name News
extends RefCounted
## Notícias (Etapa 9A): manchetes, rumores, crises, resultados e notícias de jogadores geradas SÓ a partir dos fatos de
## CareerEvents (cada notícia guarda o `event_id` de origem e usa apenas os dados do fato) — por construção nunca
## contradizem o jogo. Rumor = fato de interesse real (transfer_interest: um clube da IA tentou e não fechou).
## Estado em `career.news = {last_event: id, list:[notícia]}`; notícia:
##   {id, event_id, week, date, kind "resultado"|"transferencia"|"rumor"|"crise"|"base"|"diretoria"|"imprensa"|
##    "lesao"|"mundo"|"carreira", headline, body, teams:[], players:[]}
## `verify(c, world)` confere as notícias contra o estado atual do world (usado pelos testes).

const KEEP := 160


static func state(c: Dictionary) -> Dictionary:
	if not c.has("news") or not (c["news"] is Dictionary):
		c["news"] = {"last_event": 0, "list": []}
	return c["news"]


static func latest(c: Dictionary, n: int = 30, kind: String = "") -> Array:
	var lst: Array = state(c)["list"]
	var out: Array = []
	for i: int in range(lst.size() - 1, -1, -1):
		if kind != "" and str((lst[i] as Dictionary)["kind"]) != kind:
			continue
		out.append(lst[i])
		if out.size() >= n:
			break
	return out


static func _tn(id: String) -> String:
	return CompetitionRunner.team_name(id) if id != "" else "sem clube"


## Gera as notícias de todos os fatos novos (desde a última chamada). `club` = clube do técnico (para o tom).
static func generate(c: Dictionary, club: String) -> Array:
	var ns: Dictionary = state(c)
	var made: Array = []
	var evs: Array = CareerEvents.query(c, {"since_id": int(ns["last_event"])})
	evs.reverse()
	for e: Variant in evs:
		var n: Dictionary = from_event(e, club)
		if not n.is_empty():
			n["id"] = int((e as Dictionary)["id"])
			(ns["list"] as Array).append(n)
			made.append(n)
		ns["last_event"] = maxi(int(ns["last_event"]), int((e as Dictionary)["id"]))
	while (ns["list"] as Array).size() > KEEP:
		(ns["list"] as Array).remove_at(0)
	return made


## Notícia de um fato ({} = fato sem notícia).
static func from_event(ev: Dictionary, club: String) -> Dictionary:
	var d: Dictionary = ev["data"]
	var t: String = str(ev["type"])
	var kind: String = ""
	var h: String = ""
	var b: String = ""
	match t:
		"match":
			kind = "resultado"
			var home: String = _tn(str(d["home"]))
			var away: String = _tn(str(d["away"]))
			var score: String = "%s %d x %d %s" % [home, int(d["hg"]), int(d["ag"]), away]
			if int(d.get("hp", -1)) >= 0:
				score += " (pênaltis %d x %d)" % [int(d["hp"]), int(d["ap"])]
			var mine: String = _tn(str(d["club"]))
			match str(d["result"]):
				"V":
					h = ("%s vence o clássico" % mine) if bool(d.get("rival", false)) else "%s vence: %s" % [mine, score]
				"E":
					h = "Empate: %s" % score
				_:
					h = ("%s perde o clássico" % mine) if bool(d.get("rival", false)) else "%s é derrotado: %s" % [mine, score]
			b = "%s — %s, %s." % [score, str(d.get("comp_name", "")), str(d.get("round", ""))]
			var sc: Array = d.get("scorers", [])
			if not sc.is_empty():
				var names: Array = []
				for s: Variant in sc:
					names.append(str((s as Array)[1]))
				b += " Gols: %s." % ", ".join(names)
		"injury":
			kind = "lesao"
			h = "%s se lesiona e desfalca o %s" % [d["name"], _tn(str(d["team"]))]
			b = "Previsão de %d semana(s) fora (%s)." % [int(d["weeks"]), "no jogo" if str(d.get("cause", "")) == "jogo" else "no treino"]
		"red_card":
			kind = "resultado"
			h = "%s é expulso e vai desfalcar o %s" % [d["name"], _tn(str(d["team"]))]
		"transfer":
			kind = "transferencia"
			match str(d["kind"]):
				"emprestimo":
					h = "%s é emprestado ao %s" % [d["name"], _tn(str(d["to"]))]
					b = "O %s cede o jogador por empréstimo." % _tn(str(d["from"]))
				"livre":
					h = "%s, sem clube, assina com o %s" % [d["name"], _tn(str(d["to"]))]
					b = "Contrato até %d." % (int(ev["year"]) + int(d.get("years", 1)))
				_:
					h = "%s troca o %s pelo %s" % [d["name"], _tn(str(d["from"])), _tn(str(d["to"]))]
					b = "Negócio de %s." % Ratings.format_money(int(d["fee"]))
		"option_exercised":
			kind = "transferencia"
			h = "%s exerce opção e compra %s" % [_tn(str(d["to"])), d["name"]]
			b = "Valor pago ao %s: %s." % [_tn(str(d["from"])), Ratings.format_money(int(d["fee"]))]
		"loan_return":
			kind = "transferencia"
			h = "%s volta ao %s após empréstimo" % [d["name"], _tn(str(d["to"]))]
		"release":
			kind = "transferencia"
			h = "%s é dispensado pelo %s" % [d["name"], _tn(str(d["team"]))]
		"contract_expired":
			kind = "transferencia"
			h = "Contrato de %s com o %s chega ao fim" % [d["name"], _tn(str(d["team"]))]
		"contract_renewed":
			kind = "transferencia"
			h = "%s renova com o %s até %d" % [d["name"], _tn(str(d["team"])), int(d["until"])]
		"transfer_interest":
			kind = "rumor"
			h = "Rumor: %s quer %s, do %s" % [_tn(str(d["to"])), d["name"], _tn(str(d["from"]))]
			b = "A negociação não avançou por enquanto."
		"offer_received":
			kind = "rumor"
			h = "%s faz proposta por %s" % [_tn(str(d["from"])), d["name"]]
			b = "Oferta de %s ao %s." % [Ratings.format_money(int(d["fee"])), _tn(str(d["to"]))]
		"offer_rejected":
			kind = "transferencia"
			h = "%s recusa proposta do %s por %s" % [_tn(str(d["to"])), _tn(str(d["from"])), d["name"]]
		"transfer_request":
			kind = "crise"
			h = "%s pede para deixar o %s" % [d["name"], _tn(str(d["team"]))]
		"player_unhappy":
			kind = "crise"
			h = "%s vive momento de insatisfação no %s" % [d["name"], _tn(str(d["team"]))]
		"squad_conflict":
			kind = "crise"
			h = "Clima tenso: %s e %s discutem no treino" % [d["a_name"], d["b_name"]]
		"position_dispute":
			kind = "crise"
			h = "%s e %s disputam a posição no %s" % [d["a_name"], d["b_name"], _tn(str(d["team"]))]
		"youth_promoted":
			kind = "base"
			h = "%s sobe da base para o profissional do %s" % [d["name"], _tn(str(d["team"]))]
		"prospect_found":
			kind = "base"
			h = "Olheiros do %s observam jovem promessa (%s, %d anos)" % [_tn(str(d["team"])), d["position"], int(d["age"])]
		"prospect_signed":
			kind = "base"
			h = "%s contrata %s para a base" % [_tn(str(d["team"])), d["name"]]
		"trophy":
			kind = "carreira"
			h = "%s é campeão: %s %s!" % [_tn(str(d["team"])), d["comp"], d["season"]]
		"season_end":
			kind = "diretoria"
			h = "%s termina a temporada em %dº lugar" % [_tn(str(d["team"])), int(d["position"])] if int(d["position"]) > 0 else \
				"%s encerra a temporada" % _tn(str(d["team"]))
			var ok: int = 0
			for g: Variant in d["goals"]:
				if bool((g as Dictionary)["ok"]):
					ok += 1
			b = "Metas cumpridas: %d de %d." % [ok, (d["goals"] as Array).size()]
		"board_goals":
			kind = "diretoria"
			h = "Diretoria do %s define metas: %s" % [_tn(str(d["team"])), str((d["goals"] as Array)[0]) if not (d["goals"] as Array).is_empty() else ""]
		"board_warning":
			kind = "diretoria"
			h = "Diretoria do %s dá ultimato ao técnico" % _tn(str(d["team"]))
		"board_meeting":
			if str(d["verdict"]) == "neutra":
				return {}
			kind = "diretoria"
			h = "Diretoria do %s %s com a campanha" % [_tn(str(d["team"])), "satisfeita" if str(d["verdict"]) == "satisfeita" else "preocupada"]
		"manager_sacked":
			kind = "carreira" if bool(d.get("user", false)) else "mundo"
			h = "%s é demitido do %s" % [d["manager"], _tn(str(d["team"]))]
		"manager_hired":
			kind = "carreira" if bool(d.get("user", false)) else "mundo"
			h = "%s é o novo técnico do %s" % [d["manager"], _tn(str(d["team"]))]
		"manager_contract":
			kind = "carreira"
			h = "Técnico renova com o %s até %d" % [_tn(str(d["team"])), int(d["until"])]
		"job_offer":
			kind = "carreira"
			h = "%s sonda o técnico" % _tn(str(d["team"]))
		"press":
			kind = "imprensa"
			h = "\"%s\"" % str(d["quote"])
			b = "Técnico do %s responde: %s" % [_tn(str(d.get("team", club))), str(d.get("question", ""))]
		"level_up":
			kind = "carreira"
			h = "Técnico chega ao nível %d na carreira" % int(d["level"])
		"promoted":
			kind = "carreira"
			h = "%s conquista o acesso!" % _tn(str(d["team"]))
		"relegated":
			kind = "crise"
			h = "%s é rebaixado" % _tn(str(d["team"]))
		"bad_run":
			kind = "crise"
			h = "Crise no %s: %d derrotas nos últimos %d jogos" % [_tn(str(d["team"])), int(d["losses"]), int(d["games"])]
		"league_leader":
			kind = "mundo"
			h = "%s lidera o(a) %s com %d pontos" % [_tn(str(d["team"])), d["comp"], int(d["points"])]
		"world_news":
			kind = "mundo"
			h = str(d["text"])
		"retired":
			kind = "mundo"
			h = "%s encerra a carreira aos %d anos" % [d["name"], int(d["age"])]
		_:
			return {}
	return {"event_id": int(ev["id"]), "week": int(ev["week"]), "date": str(ev["date"]), "kind": kind, "headline": h,
		"body": b, "teams": (ev["teams"] as Array).duplicate(), "players": (ev["players"] as Array).duplicate()}


## Confere as notícias com o estado do world. Retorna as contradições encontradas (vazio = coerente).
## Regras: resultado = placar do jogo; transferência/opção/retorno = jogador no clube de destino (se não houve outra
## mudança depois); dispensa/vencimento = jogador fora do clube; promoção da base = no elenco profissional.
static func verify(c: Dictionary, world: Dictionary) -> Array[String]:
	var bad: Array[String] = []
	var last_move: Dictionary = {}  # pid -> id do último fato de mudança de clube
	for e: Variant in CareerEvents.all(c):
		var ev: Dictionary = e
		if str(ev["type"]) in ["transfer", "option_exercised", "loan_return", "release", "contract_expired", "youth_promoted"]:
			last_move[str(ev["data"].get("pid", ""))] = int(ev["id"])
	for n: Variant in state(c)["list"]:
		var nd: Dictionary = n
		var ev2: Dictionary = CareerEvents.get_event(c, int(nd["event_id"]))
		if ev2.is_empty():
			continue  # fato antigo já podado do registro
		var d: Dictionary = ev2["data"]
		var t: String = str(ev2["type"])
		var pid: String = str(d.get("pid", ""))
		var p: Dictionary = world["players"].get(pid, {})
		var latest: bool = int(last_move.get(pid, -1)) == int(ev2["id"])
		match t:
			"match":
				var info: Dictionary = CompetitionRunner.fixture_info(world, str(d["ref"]))
				if not info.is_empty() and (int(info["home_goals"]) != int(d["hg"]) or int(info["away_goals"]) != int(d["ag"])):
					bad.append("placar diferente: %s" % nd["headline"])
			"transfer", "option_exercised", "loan_return":
				if latest and not p.is_empty() and str(p.get("team_id", "")) != str(d["to"]):
					bad.append("jogador não está no destino: %s" % nd["headline"])
			"release", "contract_expired":
				if latest and not p.is_empty() and str(p.get("team_id", "")) == str(d["team"]):
					bad.append("jogador dispensado continua no clube: %s" % nd["headline"])
			"youth_promoted":
				if latest and not p.is_empty() and str(p.get("team_id", "")) == str(d["team"]) and \
						not pid in world["teams"].get(str(d["team"]), {}).get("squad", []):
					bad.append("promovido fora do elenco: %s" % nd["headline"])
	return bad
